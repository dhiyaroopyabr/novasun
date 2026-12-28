# NOVASUN CRM: Supabase setup and connection

## What is connected now

`index.html` now signs in through Supabase Auth, checks that the signed-in user is an active `crm_members` workspace member, loads the shared `crm_data` payload, and saves CRM records and browser settings back to that workspace. The app keeps a local browser copy as a fallback. Supabase keys go in `supabase-config.js`.

The current built-in **User Management** screen still creates local app profiles; it does not create Supabase Auth identities or persist role/permission assignments as secure server-side policy. Add Auth users and workspace membership in Supabase as described below. A server-side admin function is still needed to safely provision/manage accounts and enforce module-level permissions. Until that is added, treat every active workspace member as able to access the shared CRM data; the interface's per-module permissions are not a database security boundary.

## 1. Create a Supabase project

1. Go to [Supabase](https://supabase.com/dashboard), sign in, and choose **New project**.
2. Name it `NOVASUN CRM`. Save the database password privately.
3. Select a region near your users, then create the project and wait until it is ready.

## 2. Create the database tables

1. Open **SQL Editor → New query**.
2. Paste and run the complete contents of `supabase/migrations/001_crm_workspace.sql`.
3. Confirm the query completes successfully.

## 3. Create the first administrator

1. Open **Authentication → Users → Add user**.
2. Create the administrator with their email and a strong password. Confirm the user if prompted.
3. Open **SQL Editor → New query** and run the SQL below, replacing the sample email with the exact email just created. Run it once only.

```sql
with new_workspace as (
  insert into public.crm_workspaces (workspace_name)
  values ('NOVASUN') returning id
), admin_user as (
  select id from auth.users where email = 'admin@example.com'
), add_admin as (
  insert into public.crm_members (workspace_id, user_id, role, active)
  select new_workspace.id, admin_user.id, 'admin', true
  from new_workspace cross join admin_user
  returning workspace_id
)
insert into public.crm_data (workspace_id, payload)
select workspace_id, '{}'::jsonb from add_admin;
```

The app login uses the administrator's **email and Supabase Auth password**, not the old local `admin / admin123` login.

## 4. Configure the app

1. Open **Project Settings → API** (sometimes called **API Keys**).
2. Copy the **Project URL** and the **publishable/anon key**.
3. Open `supabase-config.js` and replace `PASTE_PROJECT_REF` and `PASTE_PUBLISHABLE_OR_ANON_KEY` with those values. Keep the quotes. Never use the `service_role` or secret key in this file.
4. Host the folder on an HTTPS static host. For local work, serve the folder through a local web server; opening `index.html` directly with `file://` can block Auth redirects and browser requests.
5. Open the hosted app and sign in with the first admin email/password.

## 5. Move the old CRM data

- If the old records are still in this browser, the first sign-in to an empty workspace offers to upload that browser's current CRM data. Confirm only if this is the correct source copy.
- If you have an exported workbook, sign in, use the CRM's existing **Import Excel** action, select the NOVASUN export, review the import preview, and confirm. Existing records are retained and duplicate IDs are skipped.
- Keep your original export and browser data until you have checked the cloud records and made a fresh export from the hosted app.

The app stores its current state in one JSON payload per workspace. Large embedded photos may exceed request limits; move photo attachments to Supabase Storage before relying on large uploads.

## 6. Add another Supabase Auth member

For now, create each operator under **Authentication → Users → Add user**, then add a `crm_members` row for that user's Auth ID and the existing workspace ID. Use role `operator` or `admin`. Example (replace both IDs):

```sql
insert into public.crm_members (workspace_id, user_id, role, active)
values ('<workspace-uuid>', '<auth-user-uuid>', 'operator', true);
```

The user must sign in with their Auth email/password. Do not use the old local User Management screen to provision cloud accounts. The Supabase Auth admin function and secure, cloud-saved module permissions remain the next backend addition.

## Keys and safety

The Project URL and publishable/anon key are intended for the browser when row-level security is enabled. Never publish the database password or service-role/secret key. Keep public sign-ups disabled after creating the intended users.

## Email rate limit and password recovery

Supabase's built-in email sender is limited to 2 Auth emails per hour for the entire project. If Auth says `email rate limit exceeded`, stop requesting reset emails and wait for the limit to clear. Repeated attempts will not help. For ongoing use, configure a custom SMTP provider under **Authentication → Emails → SMTP Settings**; then review the Auth email limits in **Authentication → Rate Limits**.

For password reset links, set **Authentication → URL Configuration → Site URL** to the hosted app URL and add that same URL (including the path used by the app) to **Redirect URLs**. The current app redirects to its current page and prompts for a new password after the recovery link opens. Use the exact Vercel URL, for example `https://your-project.vercel.app/`.

### Fixing `permission denied for table crm_members`

If you ran the migration before the table grants were added, rerunning the full migration is unnecessary. Run these grants once in **SQL Editor**:

```sql
grant usage on schema public to authenticated;
grant select, update on public.crm_workspaces to authenticated;
grant select, insert, update, delete on public.crm_members to authenticated;
grant select, insert, update on public.crm_data to authenticated;
```

Row-level security remains enabled; these grants only let authenticated requests reach the existing RLS policies.
