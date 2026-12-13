begin;
set local role crm_executor;
alter default privileges revoke execute on functions from public;

create function crm.has_permission(required_code text) returns boolean
language sql stable set search_path = pg_catalog as $$
  select coalesce((auth.jwt() ->> 'aal') = 'aal2', false)
    and exists (
      select 1 from crm.profiles p
      join crm.role_permissions rp on rp.role_id = p.role_id
      where p.id = auth.uid() and p.status = 'active' and rp.permission_code = required_code
    );
$$;

create function crm.require_permission(required_code text) returns uuid
language plpgsql stable set search_path = pg_catalog as $$
begin
  if not crm.has_permission(required_code) then
    raise exception using errcode = '42501', message = 'CRM access denied';
  end if;
  return auth.uid();
end;
$$;

-- Acquire before authorization and before reading any state used in a security mutation.
-- Reject snapshots that could stay stale across the lock wait.
create function crm.lock_governance() returns void
language plpgsql set search_path = pg_catalog as $$
begin
  if current_setting('transaction_isolation') <> 'read committed' then
    raise exception using errcode = '25000', message = 'Read Committed is required';
  end if;
  perform pg_advisory_xact_lock(174401, 1);
end;
$$;

create function crm.write_audit(actor uuid, event_code text, resource text, resource_key uuid, changes jsonb default '{}')
returns void language sql set search_path = pg_catalog as $$
  insert into crm.audit_logs (actor_id, actor_type, action, resource_type, resource_id, request_id, details)
  values (actor, 'employee', event_code, resource, resource_key, gen_random_uuid(), changes);
$$;

create function crm_api.my_access()
returns table (profile_id uuid, role_code text, team_id uuid, permission_codes text[])
language sql stable security definer set search_path = pg_catalog as $$
  select p.id, r.code, p.team_id,
    array(select rp.permission_code from crm.role_permissions rp where rp.role_id = p.role_id order by rp.permission_code)
  from crm.profiles p join crm.roles r on r.id = p.role_id
  where p.id = auth.uid() and p.status = 'active' and auth.jwt() ->> 'aal' = 'aal2';
$$;

create function crm.same_active_team(candidate_team uuid) returns boolean
language sql stable set search_path = pg_catalog as $$
  select exists (
    select 1 from crm.profiles p join crm.teams t on t.id = p.team_id
    where p.id = auth.uid() and p.status = 'active' and t.status = 'active'
      and t.id = candidate_team and auth.jwt() ->> 'aal' = 'aal2'
  );
$$;

create function crm_api.profile_summary(target_id uuid)
returns table (profile_id uuid, display_name text, team_id uuid, account_status text)
language sql stable security definer set search_path = pg_catalog as $$
  select p.id, p.display_name, p.team_id, p.status
  from crm.profiles p where p.id = target_id and (
    crm.has_permission('users.read')
    or (crm.has_permission('users.read_team') and crm.same_active_team(p.team_id) and p.status = 'active')
    or (p.id = auth.uid() and p.status = 'active' and auth.jwt() ->> 'aal' = 'aal2')
  );
$$;

create function crm_api.list_security_audit(max_events integer default 50)
returns table (event_id uuid, actor_id uuid, action text, resource_type text,
               resource_id uuid, request_id uuid, details jsonb, occurred_at timestamptz)
language plpgsql stable security definer set search_path = pg_catalog as $$
begin
  perform crm.require_permission('audit.security_read');
  return query select a.id, a.actor_id, a.action, a.resource_type, a.resource_id, a.request_id, a.details, a.occurred_at
  from crm.audit_logs a order by a.occurred_at desc, a.id desc
  limit least(greatest(coalesce(max_events, 50), 1), 100);
end;
$$;

create function crm_api.create_invitation(address text, assigned_role text, assigned_team uuid default null)
returns uuid language plpgsql security definer set search_path = pg_catalog as $$
declare
  actor uuid;
  invite_id uuid;
  selected_role uuid;
  normalized text := crm.email_key(address);
  measured_at timestamptz;
begin
  perform crm.lock_governance();
  actor := crm.require_permission('invitations.manage');
  select id into strict selected_role from crm.roles where code = assigned_role and code <> 'super_admin';
  if assigned_team is not null and not exists (
    select 1 from crm.teams where id = assigned_team and status = 'active'
  ) then
    raise exception using errcode = '22023', message = 'Invalid team';
  end if;
  measured_at := clock_timestamp();
  update crm.invitations set state = 'expired'
    where email_key = normalized and state = 'pending' and expires_at <= measured_at;
  insert into crm.invitations (email_key, role_id, team_id, invited_by, created_at, expires_at)
  values (normalized, selected_role, assigned_team, actor, measured_at, measured_at + interval '48 hours')
  returning id into invite_id;
  perform crm.write_audit(actor, 'invitation.created', 'invitation', invite_id);
  return invite_id;
end;
$$;

create function crm_api.bind_invitation(invite_id uuid, delivered_user_id uuid)
returns void language plpgsql security definer set search_path = pg_catalog as $$
declare actor uuid;
begin
  perform crm.lock_governance();
  actor := crm.require_permission('invitations.manage');
  update crm.invitations i set auth_user_id = delivered_user_id, delivery_state = 'sent'
  where i.id = invite_id and i.state = 'pending' and i.expires_at > clock_timestamp()
    and i.auth_user_id is null and exists (
      select 1 from auth.users u where u.id = delivered_user_id and crm.email_key(u.email) = i.email_key
    );
  if not found then raise exception using errcode = '22023', message = 'Invitation cannot be bound'; end if;
  perform crm.write_audit(actor, 'invitation.bound', 'invitation', invite_id);
end;
$$;

create function crm_api.mark_invitation_delivery_failed(invite_id uuid)
returns void language plpgsql security definer set search_path = pg_catalog as $$
declare actor uuid;
begin
  perform crm.lock_governance();
  actor := crm.require_permission('invitations.manage');
  update crm.invitations set delivery_state = 'failed'
    where id = invite_id and state = 'pending' and auth_user_id is null
      and delivery_state = 'queued' and expires_at > clock_timestamp();
  if not found then raise exception using errcode = '22023', message = 'Invitation cannot be updated'; end if;
  perform crm.write_audit(actor, 'invitation.delivery_failed', 'invitation', invite_id);
end;
$$;

create function crm_api.revoke_invitation(invite_id uuid)
returns void language plpgsql security definer set search_path = pg_catalog as $$
declare actor uuid;
begin
  perform crm.lock_governance();
  actor := crm.require_permission('invitations.manage');
  update crm.invitations set state = 'revoked', revoked_at = clock_timestamp(), revoked_by = actor
    where id = invite_id and state = 'pending';
  if not found then raise exception using errcode = '22023', message = 'Invitation cannot be revoked'; end if;
  perform crm.write_audit(actor, 'invitation.revoked', 'invitation', invite_id);
end;
$$;

create function crm_api.accept_invitation(invite_id uuid, requested_name text)
returns uuid language plpgsql security definer set search_path = pg_catalog as $$
declare
  actor uuid := auth.uid();
  selected_role uuid;
  selected_team uuid;
  measured_at timestamptz;
begin
  if actor is null then raise exception using errcode = '42501', message = 'CRM access denied'; end if;
  perform crm.lock_governance();
  measured_at := clock_timestamp();
  update crm.invitations i set state = 'accepted', accepted_at = measured_at
  where i.id = invite_id and i.state = 'pending' and i.delivery_state = 'sent'
    and i.expires_at > measured_at and i.auth_user_id = actor
    and exists (
      select 1 from auth.users u where u.id = actor and u.email_confirmed_at is not null
        and crm.email_key(u.email) = i.email_key
    )
    and (i.team_id is null or exists (select 1 from crm.teams t where t.id = i.team_id and t.status = 'active'))
    and not exists (select 1 from crm.profiles p where p.id = actor)
  returning i.role_id, i.team_id into selected_role, selected_team;
  if not found then raise exception using errcode = '42501', message = 'Invitation unavailable'; end if;
  insert into crm.profiles (id, role_id, team_id, display_name)
    values (actor, selected_role, selected_team, btrim(requested_name));
  perform crm.write_audit(actor, 'invitation.accepted', 'invitation', invite_id);
  return actor;
end;
$$;

create function crm.require_surviving_admin(target_id uuid)
returns void language plpgsql stable set search_path = pg_catalog as $$
begin
  if exists (
    select 1 from crm.profiles p join crm.roles r on r.id = p.role_id
    where p.id = target_id and p.status = 'active' and r.code = 'super_admin'
  ) and not exists (
    select 1 from crm.profiles p join crm.roles r on r.id = p.role_id
    where p.id <> target_id and p.status = 'active' and r.code = 'super_admin'
  ) then
    raise exception using errcode = '23514', message = 'At least one active Super Administrator is required';
  end if;
end;
$$;

create function crm_api.assign_role(target_id uuid, new_role text)
returns void language plpgsql security definer set search_path = pg_catalog as $$
declare actor uuid; replacement uuid; prior uuid;
begin
  perform crm.lock_governance();
  actor := crm.require_permission('roles.assign');
  if target_id = actor then raise exception using errcode = '42501', message = 'Self role changes are prohibited'; end if;
  select id into strict replacement from crm.roles where code = new_role;
  select role_id into strict prior from crm.profiles where id = target_id;
  if prior = replacement then return; end if;
  if new_role <> 'super_admin' then perform crm.require_surviving_admin(target_id); end if;
  update crm.profiles set role_id = replacement, updated_at = clock_timestamp() where id = target_id;
  perform crm.write_audit(actor, 'profile.role_changed', 'profile', target_id,
    jsonb_build_object('previous_role_id', prior, 'new_role_id', replacement));
end;
$$;

create function crm_api.set_account_suspended(target_id uuid, suspend boolean)
returns void language plpgsql security definer set search_path = pg_catalog as $$
declare actor uuid; current_status text; next_status text;
begin
  perform crm.lock_governance();
  actor := crm.require_permission('accounts.suspend');
  if suspend is null then raise exception using errcode = '22023', message = 'Invalid account state'; end if;
  if suspend then perform crm.require_surviving_admin(target_id); end if;
  if target_id = actor then raise exception using errcode = '42501', message = 'Self suspension is prohibited'; end if;
  select status into strict current_status from crm.profiles where id = target_id;
  next_status := case when suspend then 'suspended' else 'active' end;
  if current_status = next_status then return; end if;
  update crm.profiles set status = next_status, updated_at = clock_timestamp(),
    suspended_at = case when suspend then clock_timestamp() end,
    suspended_by = case when suspend then actor end
  where id = target_id;
  perform crm.write_audit(actor, 'profile.status_changed', 'profile', target_id, jsonb_build_object('status', next_status));
end;
$$;

create function crm_api.set_role_permission(target_role text, permission_name text, enabled boolean)
returns void language plpgsql security definer set search_path = pg_catalog as $$
declare actor uuid; selected_role uuid;
begin
  perform crm.lock_governance();
  actor := crm.require_permission('permissions.manage');
  if enabled is null or target_role = 'super_admin' or not exists (
    select 1 from crm.permissions where code = permission_name and not protected
  ) then
    raise exception using errcode = '42501', message = 'Permission grant is protected';
  end if;
  select id into strict selected_role from crm.roles where code = target_role;
  if enabled then
    insert into crm.role_permissions values (selected_role, permission_name) on conflict do nothing;
  else
    delete from crm.role_permissions where role_id = selected_role and permission_code = permission_name;
  end if;
  if found then
    perform crm.write_audit(actor, 'role.permission_changed', 'role', selected_role,
      jsonb_build_object('permission', permission_name, 'enabled', enabled));
  end if;
end;
$$;

create function crm_api.set_sales_outreach_enabled(enabled boolean)
returns void language plpgsql security definer set search_path = pg_catalog as $$
declare actor uuid;
begin
  perform crm.lock_governance();
  actor := crm.require_permission('settings.sales_manage');
  if enabled is null then raise exception using errcode = '22023', message = 'Invalid setting'; end if;
  insert into crm.system_settings as s (key, value, updated_by)
  values ('outreach_enabled', to_jsonb(enabled), actor)
  on conflict (key) do update set value = excluded.value, updated_by = actor, updated_at = clock_timestamp()
  where s.value is distinct from excluded.value;
  if found then
    perform crm.write_audit(actor, 'settings.sales_changed', 'setting', null, jsonb_build_object('outreach_enabled', enabled));
  end if;
end;
$$;

reset role;
revoke create on schema crm, crm_api from crm_executor;
revoke all on all functions in schema crm_api from public, anon, service_role, authenticated;
grant execute on function
  crm_api.my_access(), crm_api.profile_summary(uuid), crm_api.list_security_audit(integer),
  crm_api.create_invitation(text, text, uuid), crm_api.bind_invitation(uuid, uuid),
  crm_api.mark_invitation_delivery_failed(uuid), crm_api.revoke_invitation(uuid),
  crm_api.accept_invitation(uuid, text), crm_api.assign_role(uuid, text),
  crm_api.set_account_suspended(uuid, boolean), crm_api.set_role_permission(text, text, boolean),
  crm_api.set_sales_outreach_enabled(boolean)
to authenticated;

commit;
