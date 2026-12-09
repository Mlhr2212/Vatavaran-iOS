-- Vatavaran backend schema (Supabase / Postgres).
-- Run this once in the Supabase dashboard: SQL Editor > New query > paste > Run.

create extension if not exists pg_trgm;

-- ---------------------------------------------------------------------------
-- Restaurants (imported from OpenStreetMap by backend/scripts/import_restaurants.py)
-- ---------------------------------------------------------------------------
create table if not exists public.restaurants (
  id            text primary key,                 -- OpenStreetMap "type/id", e.g. node/123456
  name          text not null,
  cuisine       text,                             -- OpenStreetMap value, e.g. "mexican;tacos"
  lat           double precision not null,
  lng           double precision not null,
  housenumber   text,
  street        text,
  city          text,
  postcode      text,
  county        text,
  phone         text,
  website       text,
  opening_hours text,
  is_legacy     boolean not null default false,
  updated_at    timestamptz not null default now()
);

create index if not exists restaurants_lat_lng_idx on public.restaurants (lat, lng);
create index if not exists restaurants_city_idx    on public.restaurants (city);
create index if not exists restaurants_name_trgm   on public.restaurants using gin (name gin_trgm_ops);

alter table public.restaurants enable row level security;

drop policy if exists "restaurants are public" on public.restaurants;
create policy "restaurants are public"
  on public.restaurants for select
  to anon, authenticated
  using (true);

-- ---------------------------------------------------------------------------
-- Ghost-bus reports (signed-in users only)
-- ---------------------------------------------------------------------------
create table if not exists public.ghost_reports (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null default auth.uid() references auth.users (id) on delete cascade,
  agency       text not null default 'SF',
  route        text not null,
  stop_id      text,
  stop_name    text,
  wait_minutes integer check (wait_minutes between 1 and 120),
  note         text check (char_length(note) <= 280),
  created_at   timestamptz not null default now()
);

create index if not exists ghost_reports_route_time_idx on public.ghost_reports (route, created_at desc);
create index if not exists ghost_reports_user_idx       on public.ghost_reports (user_id, created_at desc);

alter table public.ghost_reports enable row level security;

drop policy if exists "users read their own reports" on public.ghost_reports;
create policy "users read their own reports"
  on public.ghost_reports for select
  to authenticated
  using (auth.uid() = user_id);

drop policy if exists "users file their own reports" on public.ghost_reports;
create policy "users file their own reports"
  on public.ghost_reports for insert
  to authenticated
  with check (auth.uid() = user_id);

drop policy if exists "users delete their own reports" on public.ghost_reports;
create policy "users delete their own reports"
  on public.ghost_reports for delete
  to authenticated
  using (auth.uid() = user_id);

-- Everyone can see how many recent reports each route has, without seeing who filed them.
create or replace function public.ghost_report_counts(since interval default interval '3 hours')
returns table (route text, reports bigint)
language sql
security definer
set search_path = public
as $$
  select route, count(*) as reports
  from public.ghost_reports
  where created_at > now() - since
  group by route
$$;

grant execute on function public.ghost_report_counts(interval) to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Cache for the 511 proxy function. No policies on purpose: only the service role can use it.
-- ---------------------------------------------------------------------------
create table if not exists public.api_cache (
  key        text primary key,
  payload    jsonb not null,
  fetched_at timestamptz not null default now()
);

alter table public.api_cache enable row level security;
