begin;

-- This schema and all synthetic rows are rolled back at the end of the suite.
create schema phase_a_test;
grant usage on schema phase_a_test to anon, authenticated;

create function phase_a_test.ensure(condition boolean) returns void
language plpgsql set search_path = pg_catalog as $$
begin
  if condition is distinct from true then raise exception 'Security assertion failed'; end if;
end;
$$;

create function phase_a_test.expect_error(statement text, expected_state text) returns void
language plpgsql set search_path = pg_catalog as $$
begin
  begin
    execute statement;
  exception when others then
    if sqlstate = expected_state then return; end if;
    raise;
  end;
  raise exception 'Expected SQLSTATE %', expected_state;
end;
$$;

insert into auth.users (id, email, email_confirmed_at) values
  ('10000000-0000-4000-8000-000000000001', 'admin@example.invalid', now()),
  ('10000000-0000-4000-8000-000000000002', 'founder@example.invalid', now()),
  ('10000000-0000-4000-8000-000000000003', 'manager@example.invalid', now()),
  ('10000000-0000-4000-8000-000000000004', 'sales@example.invalid', now()),
  ('10000000-0000-4000-8000-000000000005', 'researcher@example.invalid', now()),
  ('10000000-0000-4000-8000-000000000006', 'viewer@example.invalid', now()),
  ('10000000-0000-4000-8000-000000000007', 'suspended@example.invalid', now()),
  ('10000000-0000-4000-8000-000000000008', 'invitee@example.invalid', now()),
  ('10000000-0000-4000-8000-000000000009', 'expired@example.invalid', now()),
  ('10000000-0000-4000-8000-000000000010', 'revoked@example.invalid', now()),
  ('10000000-0000-4000-8000-000000000011', 'stranger@example.invalid', now());

insert into crm.teams (id, slug, name) values
  ('30000000-0000-4000-8000-000000000001', 'north', 'North'), ('30000000-0000-4000-8000-000000000002', 'south', 'South');

insert into crm.profiles (id, role_id, team_id, display_name)
select seed.user_id::uuid, r.id, seed.team_id::uuid, seed.label
from (values
  ('10000000-0000-4000-8000-000000000001', 'super_admin', null, 'A'),
  ('10000000-0000-4000-8000-000000000002', 'founder_admin', null, 'F'),
  ('10000000-0000-4000-8000-000000000003', 'manager', '30000000-0000-4000-8000-000000000001', 'M'),
  ('10000000-0000-4000-8000-000000000004', 'sales_executive', '30000000-0000-4000-8000-000000000001', 'S'),
  ('10000000-0000-4000-8000-000000000005', 'lead_researcher', '30000000-0000-4000-8000-000000000002', 'R'),
  ('10000000-0000-4000-8000-000000000006', 'viewer', '30000000-0000-4000-8000-000000000002', 'V'),
  ('10000000-0000-4000-8000-000000000007', 'viewer', '30000000-0000-4000-8000-000000000002', 'X')
) as seed(user_id, role_code, team_id, label)
join crm.roles r on r.code = seed.role_code;

update crm.profiles set status = 'suspended', suspended_at = now(), suspended_by = '10000000-0000-4000-8000-000000000001'
where id = '10000000-0000-4000-8000-000000000007';

insert into crm.invitations
  (id, email_key, role_id, invited_by, auth_user_id, state, delivery_state, created_at, expires_at, revoked_at, revoked_by)
select seed.invite_id::uuid, seed.email, r.id, '10000000-0000-4000-8000-000000000001', seed.user_id::uuid, seed.state,
  'sent', now() - interval '2 days', now() + seed.until_expiry::interval,
  case when seed.state = 'revoked' then now() end,
  case when seed.state = 'revoked' then '10000000-0000-4000-8000-000000000001'::uuid end
from (values
  ('20000000-0000-4000-8000-000000000008', 'invitee@example.invalid', '10000000-0000-4000-8000-000000000008', 'pending', '1 day'),
  ('20000000-0000-4000-8000-000000000009', 'expired@example.invalid', '10000000-0000-4000-8000-000000000009', 'pending', '-1 day'),
  ('20000000-0000-4000-8000-000000000010', 'revoked@example.invalid', '10000000-0000-4000-8000-000000000010', 'revoked', '1 day'),
  ('20000000-0000-4000-8000-000000000011', 'manager@example.invalid', '10000000-0000-4000-8000-000000000003', 'pending', '1 day')
) as seed(invite_id, email, user_id, state, until_expiry)
join crm.roles r on r.code = 'viewer';

select '1..35';

set local role anon;
select phase_a_test.expect_error($statement$select * from crm_api.my_access()$statement$, '42501');
select 'ok 1 - anonymous RPC is denied';

reset role;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"10000000-0000-4000-8000-000000000011","role":"authenticated","aal":"aal2","user_metadata":{"role":"super_admin"}}', true);
select phase_a_test.ensure((select count(*) = 0 from crm_api.my_access()));
select 'ok 2 - unapproved identity has no CRM access';

select set_config('request.jwt.claims', '{"sub":"10000000-0000-4000-8000-000000000007","role":"authenticated","aal":"aal2","user_metadata":{"role":"super_admin"}}', true);
select phase_a_test.ensure((select count(*) = 0 from crm_api.my_access()));
select 'ok 3 - suspended profile is denied with an existing aal2 claim';

select set_config('request.jwt.claims', '{"sub":"10000000-0000-4000-8000-000000000006","role":"authenticated","aal":"aal2","user_metadata":{"role":"super_admin"}}', true);
select phase_a_test.expect_error($statement$select crm_api.assign_role('10000000-0000-4000-8000-000000000003', 'viewer')$statement$, '42501');
select 'ok 4 - viewer cannot assign roles';

select set_config('request.jwt.claims', '{"sub":"10000000-0000-4000-8000-000000000005","role":"authenticated","aal":"aal2","user_metadata":{"role":"super_admin"}}', true);
select phase_a_test.expect_error($statement$select crm_api.set_role_permission('lead_researcher', 'permissions.manage', true)$statement$, '42501');
select 'ok 5 - researcher cannot grant administrator permissions via metadata or RPC';

select set_config('request.jwt.claims', '{"sub":"10000000-0000-4000-8000-000000000004","role":"authenticated","aal":"aal2","user_metadata":{"role":"super_admin"}}', true);
select phase_a_test.expect_error($statement$select * from crm_api.list_security_audit()$statement$, '42501');
select 'ok 6 - sales cannot access security audit';

select set_config('request.jwt.claims', '{"sub":"10000000-0000-4000-8000-000000000002","role":"authenticated","aal":"aal2","user_metadata":{"role":"super_admin"}}', true);
select phase_a_test.expect_error($statement$select crm_api.set_role_permission('founder_admin', 'permissions.manage', true)$statement$, '42501');
select 'ok 7 - founder cannot modify protected grants';

select crm_api.set_sales_outreach_enabled(false);
select 'ok 8 - founder can write a sales policy setting';

select set_config('request.jwt.claims', '{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2","user_metadata":{"role":"super_admin"}}', true);
select crm_api.assign_role('10000000-0000-4000-8000-000000000006', 'sales_executive');
select 'ok 9 - super administrator can assign another employee role';

select phase_a_test.expect_error($statement$select crm_api.set_role_permission('viewer', 'permissions.manage', true)$statement$, '42501');
select 'ok 10 - super administrator cannot alter protected permission grants';

select phase_a_test.ensure((select count(*) = 2 from crm_api.list_security_audit() where action in ('profile.role_changed', 'settings.sales_changed') and resource_id is not distinct from case action when 'profile.role_changed' then '10000000-0000-4000-8000-000000000006'::uuid else null end));
select 'ok 11 - role and settings writes produced atomic, sanitized audit rows';

select set_config('request.jwt.claims', '{"sub":"10000000-0000-4000-8000-000000000008","role":"authenticated","aal":"aal1","user_metadata":{"role":"super_admin"}}', true);
select phase_a_test.ensure(crm_api.accept_invitation('20000000-0000-4000-8000-000000000008', 'Invited employee') = '10000000-0000-4000-8000-000000000008'::uuid);
select 'ok 12 - bound verified invitee may accept once at aal1';

select phase_a_test.expect_error($statement$select crm_api.accept_invitation('20000000-0000-4000-8000-000000000008', 'Repeated')$statement$, '42501');
select 'ok 13 - accepted invitation cannot be replayed';

select phase_a_test.ensure((select count(*) = 0 from crm_api.my_access()));
select 'ok 14 - new invitee remains blocked from CRM business access at aal1';

select set_config('request.jwt.claims', '{"sub":"10000000-0000-4000-8000-000000000009","role":"authenticated","aal":"aal1","user_metadata":{"role":"super_admin"}}', true);
select phase_a_test.expect_error($statement$select crm_api.accept_invitation('20000000-0000-4000-8000-000000000009', 'Expired')$statement$, '42501');
select 'ok 15 - expired invitation cannot be used';

select set_config('request.jwt.claims', '{"sub":"10000000-0000-4000-8000-000000000010","role":"authenticated","aal":"aal1","user_metadata":{"role":"super_admin"}}', true);
select phase_a_test.expect_error($statement$select crm_api.accept_invitation('20000000-0000-4000-8000-000000000010', 'Revoked')$statement$, '42501');
select 'ok 16 - revoked invitation cannot be used';

select set_config('request.jwt.claims', '{"sub":"10000000-0000-4000-8000-000000000011","role":"authenticated","aal":"aal1","user_metadata":{"role":"super_admin"}}', true);
select phase_a_test.expect_error($statement$select crm_api.accept_invitation('20000000-0000-4000-8000-000000000011', 'Other')$statement$, '42501');
select 'ok 17 - another identity cannot use a live invitation';

select set_config('request.jwt.claims', '{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2","user_metadata":{"role":"super_admin"}}', true);
select phase_a_test.expect_error($statement$update crm.audit_logs set action = 'unexpected'$statement$, '42501');
select 'ok 18 - even super administrator cannot modify base audit table directly';

select phase_a_test.expect_error($statement$update crm.profiles set role_id = null$statement$, '42501');
select 'ok 19 - even super administrator cannot update base profile directly';

select phase_a_test.expect_error($statement$select crm.write_audit(null, 'unexpected', 'profile', null)$statement$, '42501');
select 'ok 20 - authenticated role cannot call private audit writer';

select set_config('request.jwt.claims', '{"sub":"10000000-0000-4000-8000-000000000003","role":"authenticated","aal":"aal2","user_metadata":{"role":"super_admin"}}', true);
select phase_a_test.ensure((select count(*) = 1 from crm_api.profile_summary('10000000-0000-4000-8000-000000000004')));
select 'ok 21 - manager can view active same-team employees';

select phase_a_test.ensure((select count(*) = 0 from crm_api.profile_summary('10000000-0000-4000-8000-000000000005')));
select 'ok 22 - manager cannot view cross-team employees';

select set_config('request.jwt.claims', '{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1","user_metadata":{"role":"super_admin"}}', true);
select phase_a_test.expect_error($statement$select crm_api.set_account_suspended('10000000-0000-4000-8000-000000000004', true)$statement$, '42501');
select 'ok 23 - super administrator still requires aal2';

select set_config('request.jwt.claims', '{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2","user_metadata":{"role":"super_admin"}}', true);
select phase_a_test.expect_error($statement$select crm_api.set_account_suspended('10000000-0000-4000-8000-000000000001', true)$statement$, '23514');
select 'ok 24 - final active super administrator cannot be suspended';

select phase_a_test.expect_error($statement$select crm_api.assign_role('10000000-0000-4000-8000-000000000001', 'viewer')$statement$, '42501');
select 'ok 25 - self role change is denied';

select crm_api.set_account_suspended('10000000-0000-4000-8000-000000000004', true);
select set_config('request.jwt.claims', '{"sub":"10000000-0000-4000-8000-000000000004","role":"authenticated","aal":"aal2","user_metadata":{"role":"super_admin"}}', true);
select phase_a_test.ensure((select count(*) = 0 from crm_api.my_access()));
select 'ok 26 - suspension takes effect for subsequent protected statements';

reset role;
select phase_a_test.ensure((
  select count(*) = 9 and bool_and(relrowsecurity and relforcerowsecurity)
  from pg_catalog.pg_class where relnamespace = 'crm'::regnamespace and relkind = 'r'
) and not exists (select 1 from pg_catalog.pg_class where relnamespace = 'crm_api'::regnamespace));
select 'ok 27 - every CRM table has forced RLS and API has no exposed relations';

select phase_a_test.ensure(has_table_privilege('crm_executor', 'crm.audit_logs', 'INSERT')
  and not has_table_privilege('crm_executor', 'crm.audit_logs', 'UPDATE,DELETE'));
select 'ok 28 - executor can append but cannot edit or delete audit records';

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}', true);
select set_config('phase_a_test.invite_id', crm_api.create_invitation('  STRANGER@example.invalid  ', 'viewer')::text, true);
select 'ok 29 - administrator can create a pending invitation';
select phase_a_test.expect_error($statement$select crm_api.create_invitation('stranger@example.invalid', 'viewer')$statement$, '23505');
select 'ok 30 - normalized address cannot have two pending invitations';
select phase_a_test.expect_error(
  $statement$select crm_api.bind_invitation(current_setting('phase_a_test.invite_id')::uuid, '10000000-0000-4000-8000-000000000010')$statement$, '22023'
);
select 'ok 31 - binding a different Auth email is rejected';
select crm_api.bind_invitation(current_setting('phase_a_test.invite_id')::uuid, '10000000-0000-4000-8000-000000000011');
select 'ok 32 - an Auth identity with a matching email can be bound';
select crm_api.revoke_invitation(current_setting('phase_a_test.invite_id')::uuid);
select 'ok 33 - administrator can revoke a pending invitation';
select phase_a_test.ensure(
  (select count(*) = 3 from crm_api.list_security_audit()
   where resource_id = current_setting('phase_a_test.invite_id')::uuid
   and action in ('invitation.created', 'invitation.bound', 'invitation.revoked') and details = '{}'::jsonb)
);
select 'ok 34 - invitation audit omits email and invite proof';
select set_config('request.jwt.claims', '{"sub":"10000000-0000-4000-8000-000000000011","role":"authenticated","aal":"aal1"}', true);
select phase_a_test.expect_error(
  $statement$select crm_api.accept_invitation(current_setting('phase_a_test.invite_id')::uuid, 'Revoked')$statement$, '42501'
);
select 'ok 35 - revocation blocks the bound identity immediately';
rollback;
