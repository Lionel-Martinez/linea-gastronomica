-- =============================================================================
-- Update 17 — Equipo con Google (después de la 16)
--
-- El encargado entra con email y contraseña (lo crea LM Studio con add_staff).
-- Desde el panel (pantalla «Equipo») el encargado carga el email de Gmail de cada
-- empleado con su rol; el empleado entra SOLO con «Continuar con Google».
--
--   - staff_invites: invitaciones pendientes (email + rol). Nadie la lee desde la app.
--   - team_* : funciones que usa el encargado (solo de su local, nunca crean encargados).
--   - claim_staff_access(): la llama el empleado al volver de Google; si su email
--     está invitado se lo da de alta en staff.
--   - Un Google que NO fue invitado no puede ni crear la cuenta (trigger en auth.users).
-- Seguro de volver a correr.
-- =============================================================================

-- 1) Invitaciones ------------------------------------------------------------
create table if not exists public.staff_invites (
  email      text primary key check (email = lower(email) and email ~ '^[^@\s]+@[^@\s]+$'),
  tenant_id  uuid not null references public.tenants (id) on delete cascade,
  role       text not null check (role in ('counter', 'waiter', 'kitchen', 'courier')),
  created_at timestamptz not null default now()
);

create index if not exists staff_invites_tenant_idx on public.staff_invites (tenant_id);

alter table public.staff_invites enable row level security;  -- sin políticas: solo por funciones
revoke all on public.staff_invites from anon, authenticated;

-- 2) Funciones del encargado ---------------------------------------------------
-- Roles que admite cada plan (el mismo criterio que el panel).
create or replace function public.team_role_allowed(p_role text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select case
    when p_role not in ('counter', 'waiter', 'kitchen', 'courier') then false
    else coalesce((
      select case
        when s.plan in ('table', 'orders', 'full') and p_role in ('counter', 'waiter', 'kitchen') then true
        when s.plan in ('orders', 'full') and p_role = 'courier' then true
        else false
      end
      from public.settings s where s.tenant_id = public.tid() limit 1
    ), false)
  end;
$$;

-- Lista del equipo: personal con acceso + invitaciones pendientes.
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
    order by 1, 5;
end;
$$;

create or replace function public.team_invite(p_email text, p_role text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := lower(btrim(coalesce(p_email, '')));
  v_tenant uuid := public.tid();
begin
  if not public.is_manager() then raise exception 'forbidden'; end if;
  if v_email !~ '^[^@\s]+@[^@\s]+$' then raise exception 'invalid_email'; end if;
  if not public.team_role_allowed(p_role) then raise exception 'role_not_allowed'; end if;

  -- Ese mail ya tiene acceso (a este u otro local).
  if exists (
    select 1 from public.staff s join auth.users u on u.id = s.user_id where lower(u.email) = v_email
  ) then raise exception 'already_staff'; end if;

  -- Invitado en otro local.
  if exists (select 1 from public.staff_invites i where i.email = v_email and i.tenant_id <> v_tenant)
  then raise exception 'email_in_use'; end if;

  -- Tope por local, para que no se use como lista abierta.
  if (select count(*) from public.staff_invites where tenant_id = v_tenant and email <> v_email) >= 30
  then raise exception 'too_many_invites'; end if;

  insert into public.staff_invites (email, tenant_id, role) values (v_email, v_tenant, p_role)
  on conflict (email) do update set role = excluded.role;
end;
$$;

-- Cambiar el rol de alguien del equipo (nunca de un encargado, nunca a encargado).
create or replace function public.team_set_role(p_kind text, p_ref text, p_role text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_n int;
begin
  if not public.is_manager() then raise exception 'forbidden'; end if;
  if not public.team_role_allowed(p_role) then raise exception 'role_not_allowed'; end if;

  if p_kind = 'invite' then
    update public.staff_invites set role = p_role where email = lower(p_ref) and tenant_id = public.tid();
  elsif p_kind = 'staff' then
    update public.staff set role = p_role
     where user_id = p_ref::uuid and tenant_id = public.tid() and role <> 'manager' and user_id <> auth.uid();
  else
    raise exception 'invalid_kind';
  end if;

  get diagnostics v_n = row_count;
  if v_n = 0 then raise exception 'not_found'; end if;
end;
$$;

-- Quitar el acceso (o cancelar una invitación). No se puede quitar a un encargado ni a uno mismo.
create or replace function public.team_remove(p_kind text, p_ref text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_n int;
begin
  if not public.is_manager() then raise exception 'forbidden'; end if;

  if p_kind = 'invite' then
    delete from public.staff_invites where email = lower(p_ref) and tenant_id = public.tid();
  elsif p_kind = 'staff' then
    delete from public.staff
     where user_id = p_ref::uuid and tenant_id = public.tid() and role <> 'manager' and user_id <> auth.uid();
  else
    raise exception 'invalid_kind';
  end if;

  get diagnostics v_n = row_count;
  if v_n = 0 then raise exception 'not_found'; end if;
end;
$$;

-- 3) Alta del empleado al volver de Google --------------------------------------
-- Devuelve el rol. Falla con 'not_invited' si el email no fue cargado por un encargado.
create or replace function public.claim_staff_access()
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid   uuid := auth.uid();
  v_email text;
  v_inv   public.staff_invites%rowtype;
  v_role  text;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;

  select role into v_role from public.staff where user_id = v_uid;
  if v_role is not null then return v_role; end if;

  -- Solo cuentas que entraron con Google (no una cuenta con contraseña con el mismo mail).
  if not exists (select 1 from auth.identities where user_id = v_uid and provider = 'google') then
    raise exception 'not_invited';
  end if;

  select lower(email) into v_email from auth.users where id = v_uid;

  select * into v_inv from public.staff_invites where email = v_email;
  if not found then raise exception 'not_invited'; end if;

  -- Si el plan del local ya no admite ese rol, no se da el acceso.
  if not exists (
    select 1 from public.settings s
     where s.tenant_id = v_inv.tenant_id
       and ((s.plan in ('table', 'orders', 'full') and v_inv.role in ('counter', 'waiter', 'kitchen'))
         or (s.plan in ('orders', 'full') and v_inv.role = 'courier'))
  ) then raise exception 'not_invited'; end if;

  insert into public.staff (user_id, tenant_id, role) values (v_uid, v_inv.tenant_id, v_inv.role);
  delete from public.staff_invites where email = v_email;

  return v_inv.role;
end;
$$;

-- 4) Solo entran por Google los invitados -------------------------------------------
-- Una cuenta nueva de Google sin invitación no se crea. Las cuentas con email y contraseña
-- (las del encargado, cargadas por LM Studio) no se ven afectadas.
create or replace function public.auth_block_uninvited()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if coalesce(new.raw_app_meta_data ->> 'provider', '') = 'google'
     and not exists (select 1 from public.staff_invites where email = lower(coalesce(new.email, '')))
  then
    raise exception 'not_invited';
  end if;
  return new;
end;
$$;

drop trigger if exists auth_block_uninvited on auth.users;
create trigger auth_block_uninvited before insert on auth.users
  for each row execute function public.auth_block_uninvited();

-- 5) Permisos ------------------------------------------------------------------------
revoke all on function public.team_role_allowed(text)       from public, anon, authenticated;
revoke all on function public.team_list()                   from public, anon;
revoke all on function public.team_invite(text, text)       from public, anon;
revoke all on function public.team_set_role(text, text, text) from public, anon;
revoke all on function public.team_remove(text, text)       from public, anon;
revoke all on function public.claim_staff_access()          from public, anon;
revoke all on function public.auth_block_uninvited()        from public, anon, authenticated;

grant execute on function public.team_list()                    to authenticated;
grant execute on function public.team_invite(text, text)        to authenticated;
grant execute on function public.team_set_role(text, text, text) to authenticated;
grant execute on function public.team_remove(text, text)        to authenticated;
grant execute on function public.claim_staff_access()           to authenticated;
