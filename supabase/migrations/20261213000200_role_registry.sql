begin;

insert into crm.roles (code, label, description) values
  ('super_admin', 'Super Administrator', 'Security administration and business operations'),
  ('founder_admin', 'Founder / Sales Administrator', 'Organization-wide business operations'),
  ('manager', 'Manager', 'Team-level sales operations'),
  ('sales_executive', 'Sales Executive', 'Assigned sales work'),
  ('lead_researcher', 'Lead Researcher', 'Assigned research work'),
  ('project_manager', 'Project Manager', 'Assigned delivery work'),
  ('viewer', 'Viewer', 'Assigned read-only access');

insert into crm.permissions (code, category, description, protected) values
  ('users.read', 'users', 'Read the employee directory', true),
  ('users.read_team', 'users', 'Read the active team directory', true),
  ('invitations.manage', 'invitations', 'Create, bind and revoke invitations', true),
  ('accounts.suspend', 'accounts', 'Suspend and reactivate employee profiles', true),
  ('sessions.revoke', 'sessions', 'Revoke Auth sessions when integrated', true),
  ('roles.assign', 'roles', 'Change another employee role', true),
  ('permissions.manage', 'permissions', 'Manage non-security role grants', true),
  ('audit.security_read', 'audit', 'Read security audit events', true),
  ('audit.business_read', 'audit', 'Read allowlisted business events', true),
  ('settings.security_manage', 'settings', 'Manage approved security settings', true),
  ('settings.sales_manage', 'settings', 'Manage approved sales policy settings', true),
  ('dashboard.read', 'dashboard', 'View scoped dashboard', false),
  ('companies.read', 'companies', 'View scoped companies', false),
  ('companies.write', 'companies', 'Maintain scoped companies', false),
  ('contacts.read', 'contacts', 'View scoped contacts', false),
  ('contacts.write', 'contacts', 'Maintain scoped contacts', false),
  ('leads.read', 'leads', 'View scoped leads', false),
  ('leads.write', 'leads', 'Maintain scoped leads', false),
  ('leads.assign', 'leads', 'Assign leads within authorized scope', false),
  ('duplicates.lookup', 'duplicates', 'Read global coordination projection', false),
  ('outreach.log', 'outreach', 'Record scoped outreach', false),
  ('outreach.reserve', 'outreach', 'Reserve a contact in permitted scope', false),
  ('suppression.report', 'suppression', 'Record a received opt-out', false),
  ('suppression.manage', 'suppression', 'Review and manage suppression', false),
  ('pipeline.read', 'pipeline', 'View scoped pipeline', false),
  ('pipeline.write', 'pipeline', 'Maintain scoped pipeline', false),
  ('contracts.read', 'contracts', 'View authorized contract projection', false),
  ('contracts.approve', 'contracts', 'Approve contracts', false),
  ('projects.read', 'projects', 'View scoped projects', false),
  ('projects.write', 'projects', 'Maintain scoped projects', false),
  ('revenue.read', 'revenue', 'Read authorized revenue data or aggregates', false),
  ('revenue.post', 'revenue', 'Post approved financial transactions', false);

insert into crm.role_permissions
select r.id, p.code from crm.roles r cross join crm.permissions p
where r.code = 'super_admin'
or (r.code = 'founder_admin' and (not p.protected or p.code in ('audit.business_read','settings.sales_manage')))
or (r.code = 'manager' and p.code in (
  'users.read_team','dashboard.read','companies.read','companies.write','contacts.read','contacts.write',
  'leads.read','leads.write','leads.assign','duplicates.lookup','outreach.log','outreach.reserve',
  'suppression.report','pipeline.read','pipeline.write','contracts.read','projects.read','revenue.read'
))
or (r.code = 'sales_executive' and p.code in (
  'dashboard.read','companies.read','companies.write','contacts.read','contacts.write','leads.read',
  'leads.write','duplicates.lookup','outreach.log','outreach.reserve','suppression.report',
  'pipeline.read','pipeline.write','contracts.read','projects.read'
))
or (r.code = 'lead_researcher' and p.code in (
  'dashboard.read','companies.read','companies.write','contacts.read','contacts.write',
  'leads.read','leads.write','duplicates.lookup','suppression.report'
))
or (r.code = 'project_manager' and p.code in ('dashboard.read','companies.read','contacts.read','contracts.read','projects.read','projects.write'))
or (r.code = 'viewer' and p.code in ('dashboard.read','companies.read','contacts.read','leads.read','projects.read'));

commit;
