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

## Custom SMTP Configuration (Production Email Reliability)

Supabase's built-in default SMTP service is intended only for initial exploration: it enforces a strict hourly email limit (`inbuilt_smtp_per_hour`) and restricts delivery to project team members unless Custom SMTP is configured. For production Normal User signups, email confirmation, and password resets, configure Custom SMTP in the **Supabase Dashboard** (never put SMTP credentials or service role keys in Flutter):

### Step 1: Choose a Transactional Email Provider & Verify Domain
Recommended providers: **Resend** (recommended for simplicity), **Postmark**, **AWS SES**, **Brevo**, or **ZeptoMail**.
1. Register your sending domain (e.g., `auth.yourdomain.com`) with your provider.
2. Add the provider's **DNS records** at your DNS host (Cloudflare, Route 53, GoDaddy, Namecheap, etc.):
   - **SPF (`TXT`)** — authorizes the provider's mail servers to send for your domain.
   - **DKIM (`CNAME` / `TXT`)** — cryptographically signs outgoing emails.
   - **DMARC (`TXT` at `_dmarc.yourdomain.com`)** — defines policy/reporting (e.g., `v=DMARC1; p=quarantine; rua=mailto:dmarc@yourdomain.com`).
3. Wait for domain & sender address verification (e.g., `no-reply@auth.yourdomain.com`) to show **Verified** in the provider dashboard.

### Step 2: Configure SMTP in Supabase Dashboard
1. Open **Supabase Dashboard → Project Settings → Authentication → SMTP Settings** (or **Authentication → Emails / SMTP Settings**).
2. Enable **Enable Custom SMTP**.
3. Fill in the provider's credentials:
   - **Sender email:** verified sender address (e.g., `no-reply@auth.yourdomain.com`)
   - **Sender name:** `Daily Session Manager`
   - **Host:** provider SMTP host (e.g., `smtp.resend.com`)
   - **Port:** `465` (SSL/TLS) or `587` (STARTTLS)
   - **Username:** provider SMTP username (e.g., `resend` for Resend)
   - **Password:** provider API key / SMTP password
4. Click **Save**.

### Step 3: Review Auth Rate Limits & Confirmation Settings
1. Open **Authentication → Rate Limits** in Supabase Dashboard. With Custom SMTP enabled, Supabase sets an initial limit (default 30 emails/hour); adjust to match your expected signup volume and provider quota.
2. Keep **Confirm email** enabled under **Authentication → Sign In / Providers → Email** in production so unverified addresses cannot hijack accounts. Only disable **Confirm email** temporarily in isolated dev/testing environments if explicitly authorized.

## Existing records

The project's legacy workspace tables have separate identifiers and ownership.
Existing Supabase Auth accounts received a profile. Historical records and
photos from the previous backend require an export and verified mapping from
their former owner IDs to Supabase Auth UUIDs before import.
