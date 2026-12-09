-- Table privileges for the app's client roles. Row-level security (0001) still
-- decides which rows each role can see; without these grants PostgREST returns
-- "permission denied" before RLS is even checked. api_cache stays server-only.

grant select on table public.restaurants to anon, authenticated;
grant select, insert, delete on table public.ghost_reports to authenticated;
