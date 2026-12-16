# Morning Session Workspaces

The app opens the workspace selected by the signed-in account’s Supabase profile role. The admin assigns interns to advisors and schedules sessions. Advisors manage their own intern groups, publish individual topics, and select groups for sessions. Interns see their own assignments and group roster.

## Database and deployment

Apply the following migrations in order to a project that has the Requirement 01 migrations.

1. `20261216000300_morning_workspaces.sql` adds the Auth-linked tables, read policies, guarded write RPCs, and private Realtime events.
2. `20261216000400_morning_reminders.sql` registers the reminder job. It checks every five minutes during the 4 PM Asia/Kolkata hour. The database deduplicates reminders per session and recipient.
3. `20261216000500_morning_push_outbox.sql` adds private device registrations and an outbox that leases batches and tracks delivery attempts.

The legacy workspace tables use external identifiers. The new relationships use existing Supabase Auth profile UUIDs and preserve multiple advisor assignments for each intern. Group codes and names are case-insensitively unique per advisor. Group publication records a participant snapshot. Later group moves affect current membership and leave already published session participation intact.

Each advisor/date assignment is unique among scheduled sessions. An admin can cancel a scheduled session and then schedule that date again. The reminder and delivery claims skip cancelled sessions.

## Verification

Run `supabase/tests/morning_workspaces.sql` in an isolated database after applying the migrations. It creates test accounts and rolls back all changes. It verifies the backend workflows, permissions, and reminder deduplication. For production verification, use a separate staging project or select an unused future date in the test.

## Device delivery

In-app notifications are written transactionally with assignments or reminders. A private Realtime event prompts the inbox to refresh. Manual refresh also works.

The `morning-push` Edge Function is a dispatcher for an approved, fixed HTTPS gateway. It expects native devices to register tokens through `morning_register_push_device`. The current Flutter app does not include a native token adapter. Device delivery requires selecting and integrating that adapter for Android and iOS, then testing the gateway with real devices. Android options without the Firebase SDK include a UnifiedPush connector and a compatible distributor. iOS requires an APNs capability and a signed app.

To activate the worker after the adapter and gateway are ready, deploy the function with gateway-level JWT verification disabled and configure its own bearer authentication. Set `MORNING_PUSH_JOB_SECRET`, `MORNING_PUSH_GATEWAY_URL`, and `MORNING_PUSH_GATEWAY_SECRET` as server-only secrets. Configure a scheduled POST with the job secret in the Authorization header. The gateway must accept the dispatcher payload, preserve the idempotency header across retries, and return HTTP 410 for permanently invalid tokens. Keep provider credentials on the gateway.
