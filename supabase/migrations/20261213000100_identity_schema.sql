begin;

create schema crm;
create schema crm_api;
revoke all on schema crm, crm_api from public, anon, authenticated, service_role;
grant usage on schema crm_api to authenticated;

create role crm_executor nologin noinherit nobypassrls;
grant crm_executor to postgres;
grant usage on schema crm, auth to crm_executor;
grant usage, create on schema crm_api to crm_executor;
grant create on schema crm to crm_executor;
grant select (id, email, email_confirmed_at) on auth.users to crm_executor;
grant execute on function auth.uid(), auth.jwt() to crm_executor;

create function crm.email_key(address text) returns text
language sql immutable strict set search_path = pg_catalog
as $$ select lower(btrim(address) collate "C") $$;

create table crm.roles (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[a-z][a-z0-9_]*$'),
  label text not null,
  description text not null,
  is_system boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table crm.permissions (
  code text primary key check (code ~ '^[a-z_]+[.][a-z_]+$'),
  description text not null,
  category text not null,
  protected boolean not null default true
);

create table crm.role_permissions (
  role_id uuid references crm.roles(id),
  permission_code text references crm.permissions(code),
  primary key (role_id, permission_code)
);
create index role_permissions_permission_idx on crm.role_permissions(permission_code);

create table crm.teams (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  name text not null check (char_length(btrim(name)) between 1 and 120),
  status text not null default 'active' check (status in ('active', 'archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table crm.profiles (
  id uuid primary key references auth.users(id),
  role_id uuid not null references crm.roles(id),
  team_id uuid references crm.teams(id),
  display_name text not null check (char_length(btrim(display_name)) between 1 and 120),
  status text not null default 'active' check (status in ('active', 'suspended')),
  suspended_at timestamptz,
  suspended_by uuid references crm.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((status = 'suspended') = (suspended_at is not null)),
  check ((suspended_at is null) = (suspended_by is null))
);
create index profiles_role_status_idx on crm.profiles(role_id, status);
create index profiles_team_status_idx on crm.profiles(team_id, status);
create index profiles_suspended_by_idx on crm.profiles(suspended_by);

create table crm.invitations (
  id uuid primary key default gen_random_uuid(),
  email_key text not null check (
    email_key = crm.email_key(email_key) and char_length(email_key) <= 254
    and email_key ~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$'
  ),
  role_id uuid not null references crm.roles(id),
  team_id uuid references crm.teams(id),
  invited_by uuid not null references crm.profiles(id),
  auth_user_id uuid references auth.users(id),
  state text not null default 'pending' check (state in ('pending', 'accepted', 'expired', 'revoked')),
  delivery_state text not null default 'queued' check (delivery_state in ('queued', 'sent', 'failed')),
  expires_at timestamptz not null,
  accepted_at timestamptz,
  revoked_at timestamptz,
  revoked_by uuid references crm.profiles(id),
  created_at timestamptz not null default now(),
  check (expires_at > created_at),
  check ((state = 'accepted') = (accepted_at is not null)),
  check (accepted_at is null or (auth_user_id is not null and accepted_at < expires_at)),
  check ((state = 'revoked') = (revoked_at is not null and revoked_by is not null)),
  check ((revoked_at is null) = (revoked_by is null))
);
create unique index invitations_pending_email_idx on crm.invitations(email_key) where state = 'pending';
create index invitations_pending_expiry_idx on crm.invitations(expires_at) where state = 'pending';
create index invitations_role_idx on crm.invitations(role_id);
create index invitations_team_idx on crm.invitations(team_id);
create index invitations_auth_user_idx on crm.invitations(auth_user_id);
create index invitations_inviter_idx on crm.invitations(invited_by);
create index invitations_revoker_idx on crm.invitations(revoked_by);

create table crm.audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references crm.profiles(id),
  actor_type text not null check (actor_type in ('employee', 'system')),
  action text not null,
  resource_type text not null,
  resource_id uuid,
  request_id uuid not null,
  details jsonb not null default '{}' check (jsonb_typeof(details) = 'object'),
  occurred_at timestamptz not null default clock_timestamp(),
  check ((actor_type = 'employee') = (actor_id is not null))
);
create index audit_actor_time_idx on crm.audit_logs(actor_id, occurred_at desc);
create index audit_resource_time_idx on crm.audit_logs(resource_type, resource_id, occurred_at desc);
create index audit_request_idx on crm.audit_logs(request_id);
create index audit_time_idx on crm.audit_logs(occurred_at desc, id desc);

create table crm.system_settings (
  key text primary key,
  value jsonb not null,
  updated_by uuid not null references crm.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (key = 'outreach_enabled' and jsonb_typeof(value) = 'boolean')
);
create index system_settings_updater_idx on crm.system_settings(updated_by);

create table crm.operation_requests (
  actor_id uuid references crm.profiles(id),
  operation text check (operation ~ '^[a-z][a-z0-9_]{0,79}$'),
  request_key uuid,
  payload_fingerprint bytea not null check (octet_length(payload_fingerprint) = 32),
  result_id uuid,
  expires_at timestamptz not null,
  created_at timestamptz not null default now(),
  primary key (actor_id, operation, request_key),
  check (expires_at > created_at)
);
create index operation_requests_expiry_idx on crm.operation_requests(expires_at);

revoke all on all tables in schema crm from public, anon, authenticated, service_role;
revoke all on function crm.email_key(text) from public, anon, authenticated, service_role;
grant execute on function crm.email_key(text) to crm_executor;

-- The non-login RPC owner is the only application execution context with table policies.
-- Infrastructure owners remain capable of migrations and recovery.
do $$
declare relation text;
begin
  foreach relation in array array[
    'roles', 'permissions', 'role_permissions', 'teams', 'profiles',
    'invitations', 'audit_logs', 'system_settings', 'operation_requests'
  ] loop
    execute format('alter table crm.%I enable row level security', relation);
    execute format('alter table crm.%I force row level security', relation);
    execute format('create policy executor_access on crm.%I to crm_executor using (true) with check (true)', relation);
  end loop;
end $$;

grant select on crm.roles, crm.permissions, crm.role_permissions, crm.teams,
  crm.profiles, crm.invitations, crm.audit_logs, crm.system_settings to crm_executor;
grant insert (id, role_id, team_id, display_name) on crm.profiles to crm_executor;
grant update (role_id, status, suspended_at, suspended_by, updated_at) on crm.profiles to crm_executor;
grant insert, update on crm.invitations to crm_executor;
grant insert, delete on crm.role_permissions to crm_executor;
grant insert on crm.audit_logs to crm_executor;
grant insert, update on crm.system_settings to crm_executor;

commit;
