-- =============================================================================
-- Update 18 — Solicitudes de acceso con Google (después de la 17)
--
-- Cambia la regla de la 17: ya no se bloquea la creación de cuentas de Google.
-- Ahora cualquier persona puede entrar con Google en el sitio de un local, pero
-- queda como SOLICITUD PENDIENTE sin acceso a nada. El encargado la ve en
-- «Equipo», le asigna un rol (o la rechaza). Recién ahí puede ver el panel.
-- Las invitaciones por email de la 17 siguen funcionando (acceso directo).
-- Seguro de volver a correr.
-- =============================================================================

-- 1) Se quita el bloqueo de cuentas nuevas de Google ---------------------------
drop trigger if exists auth_block_uninvited on auth.users;
drop function if exists public.auth_block_uninvited();

-- 2) Solicitudes -----------------------------------------------------------------
create table if not exists public.staff_requests (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  tenant_id  uuid not null references public.tenants (id) on delete cascade,
  email      text not null,
  created_at timestamptz not null default now()
);

create index if not exists staff_requests_tenant_idx on public.staff_requests (tenant_id);

alter table public.staff_requests enable row level security;  -- sin políticas: solo por funciones
revoke all on public.staff_requests from anon, authenticated;

-- 3) Al volver de Google: acceso directo si hay invitación; si no, queda pendiente -------
-- Devuelve el rol, o 'pending' si quedó esperando al encargado.
create or replace function public.claim_staff_access()
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid    uuid := auth.uid();
  v_email  text;
  v_inv    public.staff_invites%rowtype;
  v_role   text;
  v_tenant uuid;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;

  select role into v_role from public.staff where user_id = v_uid;
  if v_role is not null then return v_role; end if;

  -- Solo cuentas que entraron con Google (no una cuenta con contraseña).
  if not exists (select 1 from auth.identities where user_id = v_uid and provider = 'google') then
    raise exception 'no_google';
  end if;

  select lower(email) into v_email from auth.users where id = v_uid;

  -- a) Invitación cargada por el encargado: acceso directo.
  select * into v_inv from public.staff_invites where email = v_email;
  if found then
    if not exists (
      select 1 from public.settings s
       where s.tenant_id = v_inv.tenant_id
         and ((s.plan in ('table', 'orders', 'full') and v_inv.role in ('counter', 'waiter', 'kitchen'))
           or (s.plan in ('orders', 'full') and v_inv.role = 'courier'))
    ) then raise exception 'plan_not_supported'; end if;

    insert into public.staff (user_id, tenant_id, role) values (v_uid, v_inv.tenant_id, v_inv.role);
    delete from public.staff_invites where email = v_email;
    delete from public.staff_requests where user_id = v_uid;
    return v_inv.role;
  end if;

  -- b) Sin invitación: solicitud al encargado del local desde el que entró.
  v_tenant := public.tid();
  if v_tenant is null then raise exception 'unknown_tenant'; end if;

  if not exists (
    select 1 from public.settings s where s.tenant_id = v_tenant and s.plan in ('table', 'orders', 'full')
  ) then raise exception 'plan_not_supported'; end if;

  if (select count(*) from public.staff_requests where tenant_id = v_tenant and user_id <> v_uid) >= 30
  then raise exception 'too_many_requests'; end if;

  insert into public.staff_requests (user_id, tenant_id, email)
  values (v_uid, v_tenant, coalesce(v_email, ''))
  on conflict (user_id) do update set tenant_id = excluded.tenant_id, email = excluded.email;

  return 'pending';
end;
$$;

-- 4) Equipo: ahora también lista solicitudes ---------------------------------------
create or replace function public.team_list()
returns table (kind text, ref text, email text, role text, created_at timestamptz)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.is_manager() then raise exception 'forbidden'; end if;

  return query
    select 'staff'::text, s.user_id::text, u.email::text, s.role, s.created_at
      from public.staff s
      left join auth.users u on u.id = s.user_id
     where s.tenant_id = public.tid()
    union all
    select 'invite'::text, i.email, i.email, i.role, i.created_at
      from public.staff_invites i
     where i.tenant_id = public.tid()
    union all
    select 'request'::text, r.user_id::text, r.email, ''::text, r.created_at
      from public.staff_requests r
     where r.tenant_id = public.tid()
    order by 1, 5;
end;
$$;

-- Aprobar una solicitud con el rol elegido.
create or replace function public.team_approve(p_user uuid, p_role text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_tenant uuid := public.tid();
begin
  if not public.is_manager() then raise exception 'forbidden'; end if;
  if not public.team_role_allowed(p_role) then raise exception 'role_not_allowed'; end if;

  if not exists (select 1 from public.staff_requests where user_id = p_user and tenant_id = v_tenant)
  then raise exception 'not_found'; end if;

  if exists (select 1 from public.staff where user_id = p_user) then raise exception 'already_staff'; end if;

  insert into public.staff (user_id, tenant_id, role) values (p_user, v_tenant, p_role);
  delete from public.staff_requests where user_id = p_user;
end;
$$;

create or replace function public.team_reject(p_user uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_manager() then raise exception 'forbidden'; end if;

  delete from public.staff_requests where user_id = p_user and tenant_id = public.tid();
  if not found then raise exception 'not_found'; end if;
end;
$$;

-- 5) Permisos ------------------------------------------------------------------------
revoke all on function public.team_list()                from public, anon;
revoke all on function public.claim_staff_access()       from public, anon;
revoke all on function public.team_approve(uuid, text)   from public, anon;
revoke all on function public.team_reject(uuid)          from public, anon;

grant execute on function public.team_list()              to authenticated;
grant execute on function public.claim_staff_access()     to authenticated;
grant execute on function public.team_approve(uuid, text) to authenticated;
grant execute on function public.team_reject(uuid)        to authenticated;
