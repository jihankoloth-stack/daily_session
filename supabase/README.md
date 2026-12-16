# Supabase setup

The configured project uses email and password with email confirmation enabled.
The Flutter app uses the project's publishable key. For other environments, set
`SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` through Flutter Dart defines.

## Database

The two SQL migrations in [migrations](migrations) were applied to the connected
production project through the SQL Editor. Apply them in order to a new target.
If adopting Supabase CLI deployment for the connected project, reconcile its
migration history for these two versions before running a push.

The [database checks](tests/rbac.sql) exercise the signup trigger, RLS, role
editing, and record ownership in a transaction that rolls back.

## Email links

In Supabase **Authentication → URL Configuration**, set **Site URL** to the
deployed web app and add its exact callback URL to **Redirect URLs**. Add
`com.example.dailysession://auth/callback` for the Android and iOS apps.
For a web app hosted under a path or a desktop build with a web callback,
set `SUPABASE_AUTH_REDIRECT_URL` to that allowed URL at build time. Request
password recovery from the same installed app or browser that opens the link.

## Roles and Account Provisioning

The application supports three roles in `public.profiles`: `admin`, `advisor`, and `user` (Normal User).

- **Admin & Advisor accounts:** Create manually in Supabase **Authentication → Users → Add user**, then open **Table Editor → public → profiles**, set `role` to `admin` or `advisor`, set `full_name`, and ensure `status` is `active`.
- **Normal User accounts:** Users register via the app's **Sign Up** screen, which dynamically loads active Advisors (`role = 'advisor'` and `status = 'active'`), creates the Supabase Auth user, validates the selected `advisor_id` on the backend (`daily_session_sync_profile` / `complete_user_signup`), stores `role = 'user'` and `advisor_id` in `public.profiles`, and links the pair in `public.morning_advisor_interns`.
- **Deactivating an account:** Set `status` to `inactive` in `public.profiles`. Both database RLS policies and the Flutter app immediately deny access and sign out inactive users.

## Existing records

The project's legacy workspace tables have separate identifiers and ownership.
Existing Supabase Auth accounts received a profile. Historical records and
photos from the previous backend require an export and verified mapping from
their former owner IDs to Supabase Auth UUIDs before import.
