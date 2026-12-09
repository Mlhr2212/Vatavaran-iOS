# Backend setup (Supabase, free tier)

The app talks to one Supabase project. Do these steps once.

## 1. Create the project

1. Go to <https://supabase.com>, sign in, and create a new project (free plan). Pick a region close to California.
2. In **Project Settings > API**, copy the project host (for example `abc123.supabase.co`) and the client-side **publishable** (or legacy **anon public**) key. Put them in `VataVaran/Secrets.plist` as `SUPABASE_HOST` and `SUPABASE_ANON_KEY` (that file is git-ignored). Never put a `service_role` or `sb_secret_…` key in the app.

## 2. Create the tables

1. Open **SQL Editor**, create a new query, paste the contents of `supabase/migrations/0001_init.sql`, and run it. Then do the same with `supabase/migrations/0002_grants.sql`. Both report "Success. No rows returned", which is expected.
2. This creates `restaurants`, `ghost_reports`, `api_cache`, and the row-level security rules. Anyone can read restaurants, only signed-in users can file reports, and each user sees only their own reports.

## 3. Load the restaurants

1. From the project root, run `python3 backend/scripts/import_restaurants.py`. It downloads restaurants for the nine Bay Area counties from OpenStreetMap and writes `restaurants.csv`. Expect several minutes.
2. In Supabase, open **Table Editor > restaurants > Insert > Import data from CSV** and upload `restaurants.csv`.
3. Spot-check a few places you know. OpenStreetMap is not complete, and the app will show what it has.

## 4. Email sign-in and password reset

1. **Authentication > Providers:** keep Email enabled.
2. **Authentication > URL Configuration:** add `vatavaran://auth-callback` to the redirect URLs. The password-reset email link opens the app through this address.
3. Supabase's built-in email sender is fine for development but sends only a few emails per hour. If reset emails stop arriving during testing, wait or set up custom SMTP.

## 5. 511 key

Request a 511 token at <https://511.org/open-data/token> and put it in `VataVaran/Secrets.plist` as `API_511_KEY`. The app currently calls 511 directly with this key. A Supabase function that would hold the key and cache 511 responses is planned but not built.
