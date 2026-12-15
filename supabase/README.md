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

## Assigning a role

Open **Table Editor → public → profiles** in Supabase. Find the row by email or
Auth UUID and set `role` to `admin`, `advisor`, or `user`. Only someone
authorized to edit the table from the dashboard can make this change. The app
reads the current database role when it restores the session, refreshes the
token, or resumes from the background.

## Existing records

The project's legacy workspace tables have separate identifiers and ownership.
Existing Supabase Auth accounts received a profile. Historical records and
photos from the previous backend require an export and verified mapping from
their former owner IDs to Supabase Auth UUIDs before import.
