-- =============================================================================
-- Update 19 — Mesas con capacidad y zona, aviso de pago, nombres en Equipo
-- (después de la 18). Seguro de volver a correr.
--
--  1) Cada mesa tiene cuántas personas entran y si es de ADENTRO o de AFUERA.
--     El tope de pedidos activos por mesa pasa a ser esa cantidad de personas.
--  2) Pagos: el cliente avisa que transfirió (con o sin foto del comprobante) y el
--     personal lo ve como «avisó» y marca «pagado». También se puede marcar pagado
--     un pedido en efectivo o tarjeta.
--  3) Equipo: nombre de cada persona junto al email y el rol.
-- =============================================================================

-- 1) Mesas -----------------------------------------------------------------------
alter table public.settings add column if not exists default_seats int not null default 4;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'settings_default_seats_check') then
    alter table public.settings add constraint settings_default_seats_check check (default_seats between 1 and 30);
  end if;
end $$;

create table if not exists public.table_config (
  tenant_id uuid not null default public.tid() references public.tenants (id) on delete cascade,
  number    int  not null check (number between 1 and 200),
  zone      text not null default 'indoor' check (zone in ('indoor', 'outdoor')),
  seats     int  check (seats between 1 and 30),   -- null = usa la cantidad general del local
  primary key (tenant_id, number)
);

alter table public.table_config enable row level security;
drop policy if exists table_config_read  on public.table_config;
drop policy if exists table_config_write on public.table_config;
create policy table_config_read on public.table_config for select to anon, authenticated
  using (tenant_id = (select public.tid()));
create policy table_config_write on public.table_config for all to authenticated
  using (public.is_manager() and tenant_id = (select public.tid()))
  with check (public.is_manager() and tenant_id = (select public.tid()));
grant select on public.table_config to anon, authenticated;
grant insert, update, delete on public.table_config to authenticated;

-- El tope de pedidos por mesa ahora sale de las personas de cada mesa.
CREATE OR REPLACE FUNCTION public.create_order(p_table integer, p_items jsonb, p_name text, p_token uuid DEFAULT NULL::uuid, p_method text DEFAULT NULL::text, p_gate text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tables  int;
  v_max_table int;
  v_enabled boolean;
  v_methods text[];
  v_order   uuid;
  v_name    text;
  v_total   numeric(12, 2) := 0;
  v_row     jsonb;
  v_qty     int;
  v_note    text;
  v_prod    public.products%rowtype;
begin
  if not public._gate_ok(p_gate) then
    raise exception 'gate_denied';
  end if;

  -- Reintento: si ya existe un pedido con este token, es el mismo.
  if p_token is not null then
    select id into v_order from public.orders where client_token = p_token and tenant_id = public.tid();
    if found then
      return v_order;
    end if;
  end if;

  select table_count, ordering_enabled, payment_methods, default_seats
    into v_tables, v_enabled, v_methods, v_max_table
    from public.settings where tenant_id = public.tid();

  if not found then
    raise exception 'unknown_tenant';
  end if;

  if not v_enabled then
    raise exception 'ordering_disabled';
  end if;

  if p_table is null or p_table < 1 or p_table > v_tables then
    raise exception 'invalid_table';
  end if;

  v_name := left(btrim(coalesce(p_name, '')), 60);
  if char_length(v_name) < 2 then
    raise exception 'invalid_name';
  end if;

  if p_method is null or not (p_method = any (v_methods)) then
    raise exception 'invalid_payment';
  end if;

  if p_items is null
     or jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) = 0
     or jsonb_array_length(p_items) > 40 then
    raise exception 'invalid_items';
  end if;

  -- Freno contra pedidos falsos: tantos pedidos activos como personas entran en la mesa
  -- (cada mesa puede tener su propia cantidad; si no, vale la general del local).
  v_max_table := coalesce((select tc.seats from public.table_config tc
                            where tc.tenant_id = public.tid() and tc.number = p_table), v_max_table);

  if (select count(*) from public.orders
       where tenant_id = public.tid() and table_number = p_table
         and status in ('pending', 'preparing', 'ready')) >= v_max_table then
    raise exception 'table_limit';
  end if;

  begin
    insert into public.orders (table_number, customer_name, client_token, payment_method)
    values (p_table, v_name, p_token, p_method)
    returning id into v_order;
  exception when unique_violation then
    -- Dos envíos simultáneos con el mismo token: gana el primero.
    select id into v_order from public.orders where client_token = p_token and tenant_id = public.tid();
    return v_order;
  end;

  for v_row in select value from jsonb_array_elements(p_items) loop
    -- "is distinct from" (y no "<>") para que un campo ausente cuente como inválido
    if jsonb_typeof(v_row) is distinct from 'object'
       or jsonb_typeof(v_row -> 'quantity') is distinct from 'number'
       or jsonb_typeof(v_row -> 'product_id') is distinct from 'string'
       or (v_row ->> 'product_id') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
      raise exception 'invalid_items';
    end if;

    if (v_row ->> 'quantity')::numeric <> trunc((v_row ->> 'quantity')::numeric)
       or (v_row ->> 'quantity')::numeric < 1
       or (v_row ->> 'quantity')::numeric > 50 then
      raise exception 'invalid_items';
    end if;

    v_qty  := (v_row ->> 'quantity')::int;
    v_note := left(btrim(coalesce(v_row ->> 'note', '')), 200);

    select * into v_prod from public.products
     where id = (v_row ->> 'product_id')::uuid and tenant_id = public.tid();

    if not found or not v_prod.available then
      raise exception 'product_unavailable' using detail = coalesce(v_prod.name, '');
    end if;

    insert into public.order_items (order_id, product_id, name, unit_price, quantity, note)
    values (v_order, v_prod.id, v_prod.name, v_prod.price, v_qty, v_note);

    v_total := v_total + v_prod.price * v_qty;
  end loop;

  update public.orders set total = v_total where id = v_order;

  return v_order;
end;
$function$;

-- 2) Pagos ---------------------------------------------------------------------
alter table public.orders add column if not exists payment_status text not null default 'unpaid';
alter table public.orders add column if not exists paid_at timestamptz;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'orders_payment_status_check') then
    alter table public.orders add constraint orders_payment_status_check
      check (payment_status in ('unpaid', 'notified', 'paid'));
  end if;
end $$;

-- Foto del comprobante (ya reducida en el celular). Solo se lee por funciones; se borra con el pedido.
create table if not exists public.order_payment_proofs (
  order_id   uuid primary key references public.orders (id) on delete cascade,
  tenant_id  uuid not null default public.tid(),
  image      text not null check (image like 'data:image/jpeg;base64,%' and char_length(image) <= 400000),
  created_at timestamptz not null default now()
);
alter table public.order_payment_proofs enable row level security;   -- sin políticas
revoke all on public.order_payment_proofs from anon, authenticated;

create or replace function public.orders_guard()
returns trigger
language plpgsql
as $$
declare
  v_role    text;
  v_allowed boolean;
begin
  -- El estado de pago solo cambia por las funciones de pago (notify_payment / set_order_paid).
  if new.payment_status is distinct from old.payment_status
     or new.paid_at is distinct from old.paid_at then
    if coalesce(current_setting('app.paying', true), '') <> '1' then
      raise exception 'not_allowed';
    end if;
  end if;

  if new.status = 'on_the_way' then
    if new.modality <> 'delivery' or new.run_id is null then
      raise exception 'invalid_status';
    end if;
  end if;

  if new.code_required is distinct from old.code_required
     or new.delivered_check is distinct from old.delivered_check then
    if coalesce(current_setting('app.delivering', true), '') <> '1' then
      raise exception 'not_allowed';
    end if;
  end if;

  if new.status = 'delivered' and old.status <> 'delivered'
     and new.code_required and new.modality = 'delivery'
     and coalesce(current_setting('app.delivering', true), '') <> '1' then
    raise exception 'code_required';
  end if;

  -- Cambios hechos directamente por una cuenta del personal: se validan por rol y por orden.
  -- (Las funciones del sistema, como start_run, hacen sus propias comprobaciones.)
  if current_user = 'authenticated' and new.status is distinct from old.status then
    v_role := public.staff_role();

    v_allowed := case
      when v_role in ('manager', 'counter') then
        (old.status = 'pending'    and new.status in ('preparing', 'cancelled'))
        or (old.status = 'preparing'  and new.status in ('ready', 'cancelled'))
        or (old.status = 'ready'      and new.status in ('delivered', 'cancelled'))
        or (old.status = 'on_the_way' and new.status in ('delivered', 'cancelled'))
      when v_role = 'waiter' then
        old.modality = 'dine_in'
        and ((old.status = 'pending' and new.status = 'preparing')
          or (old.status = 'ready' and new.status = 'delivered'))
      when v_role = 'kitchen' then
        old.status = 'preparing' and new.status = 'ready'
      when v_role = 'courier' then
        old.modality = 'delivery' and old.status = 'on_the_way' and new.status = 'delivered'
        and old.run_by is not distinct from auth.uid()
      else false
    end;

    if not coalesce(v_allowed, false) then
      raise exception 'not_allowed';
    end if;
  end if;

  if new.status in ('delivered', 'cancelled') then
    if old.status not in ('delivered', 'cancelled') then
      new.finished_at := now();
    end if;
  else
    new.finished_at := null;
  end if;

  return new;
end;
$$;

-- El cliente avisa que transfirió (y, si quiere, adjunta la foto del comprobante).
create or replace function public.notify_payment(p_id uuid, p_proof text default null)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  o public.orders%rowtype;
begin
  select * into o from public.orders where id = p_id and tenant_id = public.tid();
  if not found then raise exception 'not_found'; end if;
  if o.payment_method <> 'transfer' or o.status = 'cancelled' then raise exception 'not_allowed'; end if;
  if o.payment_status = 'paid' then return 'paid'; end if;

  if p_proof is not null and p_proof <> '' then
    if p_proof not like 'data:image/jpeg;base64,%' or char_length(p_proof) > 400000 then
      raise exception 'invalid_proof';
    end if;
    insert into public.order_payment_proofs (order_id, tenant_id, image)
    values (o.id, o.tenant_id, p_proof)
    on conflict (order_id) do update set image = excluded.image, created_at = now();
  end if;

  perform set_config('app.paying', '1', true);
  update public.orders set payment_status = 'notified' where id = o.id;
  return 'notified';
end;
$$;

-- Lo que ve el cliente sobre el pago de su pedido.
create or replace function public.get_payment_state(p_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'payment_status', o.payment_status,
    'has_proof', exists (select 1 from public.order_payment_proofs p where p.order_id = o.id))
  from public.orders o
  where o.id = p_id and o.tenant_id = public.tid();
$$;

-- El personal marca el pedido como pagado (o lo desmarca).
create or replace function public.set_order_paid(p_id uuid, p_paid boolean default true)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  o public.orders%rowtype;
  v_role text := public.staff_role();
begin
  if v_role is null or v_role not in ('manager', 'counter', 'waiter') then raise exception 'forbidden'; end if;
  select * into o from public.orders where id = p_id and tenant_id = public.tid();
  if not found then raise exception 'not_found'; end if;
  if v_role = 'waiter' and o.modality <> 'dine_in' then raise exception 'forbidden'; end if;

  perform set_config('app.paying', '1', true);
  if p_paid then
    update public.orders set payment_status = 'paid', paid_at = now() where id = o.id;
  else
    update public.orders set payment_status = case when exists (
        select 1 from public.order_payment_proofs x where x.order_id = o.id) then 'notified' else 'unpaid' end,
      paid_at = null where id = o.id;
  end if;
end;
$$;

-- Foto del comprobante, para quien cobra.
create or replace function public.get_payment_proof(p_id uuid)
returns text
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_role text := public.staff_role();
  v_img  text;
begin
  if v_role is null or v_role not in ('manager', 'counter', 'waiter') then raise exception 'forbidden'; end if;
  select p.image into v_img
    from public.order_payment_proofs p
    join public.orders o on o.id = p.order_id
   where p.order_id = p_id and p.tenant_id = public.tid()
     and (v_role <> 'waiter' or o.modality = 'dine_in');
  return v_img;
end;
$$;

revoke all on function public.notify_payment(uuid, text)    from public;
revoke all on function public.get_payment_state(uuid)       from public;
revoke all on function public.set_order_paid(uuid, boolean) from public, anon;
revoke all on function public.get_payment_proof(uuid)       from public, anon;
grant execute on function public.notify_payment(uuid, text)    to anon, authenticated;
grant execute on function public.get_payment_state(uuid)       to anon, authenticated;
grant execute on function public.set_order_paid(uuid, boolean) to authenticated;
grant execute on function public.get_payment_proof(uuid)       to authenticated;

-- 3) Equipo con nombres -------------------------------------------------------------
alter table public.staff          add column if not exists full_name text not null default '';
alter table public.staff_invites  add column if not exists full_name text not null default '';
alter table public.staff_requests add column if not exists full_name text not null default '';

drop function if exists public.team_list();
create or replace function public.team_list()
returns table (kind text, ref text, email text, role text, created_at timestamptz, full_name text)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.is_manager() then raise exception 'forbidden'; end if;

  return query
    select 'staff'::text, s.user_id::text, u.email::text, s.role, s.created_at, s.full_name
      from public.staff s
      left join auth.users u on u.id = s.user_id
     where s.tenant_id = public.tid()
    union all
    select 'invite'::text, i.email, i.email, i.role, i.created_at, i.full_name
      from public.staff_invites i
     where i.tenant_id = public.tid()
    union all
    select 'request'::text, r.user_id::text, r.email, ''::text, r.created_at, r.full_name
      from public.staff_requests r
     where r.tenant_id = public.tid()
    order by 1, 5;
end;
$$;

drop function if exists public.team_invite(text, text);
create or replace function public.team_invite(p_email text, p_role text, p_name text default '')
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := lower(btrim(coalesce(p_email, '')));
  v_name  text := left(btrim(coalesce(p_name, '')), 60);
  v_tenant uuid := public.tid();
begin
  if not public.is_manager() then raise exception 'forbidden'; end if;
  if v_email !~ '^[^@\s]+@[^@\s]+$' then raise exception 'invalid_email'; end if;
  if not public.team_role_allowed(p_role) then raise exception 'role_not_allowed'; end if;
  if exists (
    select 1 from public.staff s join auth.users u on u.id = s.user_id where lower(u.email) = v_email
  ) then raise exception 'already_staff'; end if;
  if exists (select 1 from public.staff_invites i where i.email = v_email and i.tenant_id <> v_tenant)
  then raise exception 'email_in_use'; end if;
  if (select count(*) from public.staff_invites where tenant_id = v_tenant and email <> v_email) >= 30
  then raise exception 'too_many_invites'; end if;
  insert into public.staff_invites (email, tenant_id, role, full_name) values (v_email, v_tenant, p_role, v_name)
  on conflict (email) do update set role = excluded.role, full_name = excluded.full_name;
end;
$$;

-- Cambiar el nombre de alguien del equipo (lo hace el encargado).
create or replace function public.team_set_name(p_kind text, p_ref text, p_name text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_name text := left(btrim(coalesce(p_name, '')), 60);
  v_n int;
begin
  if not public.is_manager() then raise exception 'forbidden'; end if;
  if p_kind = 'invite' then
    update public.staff_invites set full_name = v_name where email = lower(p_ref) and tenant_id = public.tid();
  elsif p_kind = 'staff' then
    update public.staff set full_name = v_name where user_id = p_ref::uuid and tenant_id = public.tid();
  elsif p_kind = 'request' then
    update public.staff_requests set full_name = v_name where user_id = p_ref::uuid and tenant_id = public.tid();
  else
    raise exception 'invalid_kind';
  end if;
  get diagnostics v_n = row_count;
  if v_n = 0 then raise exception 'not_found'; end if;
end;
$$;

-- Al volver de Google: el nombre sale de la invitación o, si no, de la cuenta de Google.
create or replace function public.claim_staff_access()
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid    uuid := auth.uid();
  v_email  text;
  v_gname  text;
  v_inv    public.staff_invites%rowtype;
  v_role   text;
  v_tenant uuid;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;

  select role into v_role from public.staff where user_id = v_uid;
  if v_role is not null then return v_role; end if;

  if not exists (select 1 from auth.identities where user_id = v_uid and provider = 'google') then
    raise exception 'no_google';
  end if;

  select lower(email), left(btrim(coalesce(raw_user_meta_data ->> 'full_name', raw_user_meta_data ->> 'name', '')), 60)
    into v_email, v_gname
    from auth.users where id = v_uid;

  select * into v_inv from public.staff_invites where email = v_email;
  if found then
    if not exists (
      select 1 from public.settings s
       where s.tenant_id = v_inv.tenant_id
         and ((s.plan in ('table', 'orders', 'full') and v_inv.role in ('counter', 'waiter', 'kitchen'))
           or (s.plan in ('orders', 'full') and v_inv.role = 'courier'))
    ) then raise exception 'plan_not_supported'; end if;

    insert into public.staff (user_id, tenant_id, role, full_name)
    values (v_uid, v_inv.tenant_id, v_inv.role, coalesce(nullif(v_inv.full_name, ''), v_gname, ''));
    delete from public.staff_invites where email = v_email;
    delete from public.staff_requests where user_id = v_uid;
    return v_inv.role;
  end if;

  v_tenant := public.tid();
  if v_tenant is null then raise exception 'unknown_tenant'; end if;

  if not exists (
    select 1 from public.settings s where s.tenant_id = v_tenant and s.plan in ('table', 'orders', 'full')
  ) then raise exception 'plan_not_supported'; end if;

  if (select count(*) from public.staff_requests where tenant_id = v_tenant and user_id <> v_uid) >= 30
  then raise exception 'too_many_requests'; end if;

  insert into public.staff_requests (user_id, tenant_id, email, full_name)
  values (v_uid, v_tenant, coalesce(v_email, ''), coalesce(v_gname, ''))
  on conflict (user_id) do update set tenant_id = excluded.tenant_id, email = excluded.email, full_name = excluded.full_name;

  return 'pending';
end;
$$;

-- Aprobar una solicitud: se puede corregir el nombre al aprobar.
drop function if exists public.team_approve(uuid, text);
create or replace function public.team_approve(p_user uuid, p_role text, p_name text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_tenant uuid := public.tid();
  v_req    public.staff_requests%rowtype;
begin
  if not public.is_manager() then raise exception 'forbidden'; end if;
  if not public.team_role_allowed(p_role) then raise exception 'role_not_allowed'; end if;

  select * into v_req from public.staff_requests where user_id = p_user and tenant_id = v_tenant;
  if not found then raise exception 'not_found'; end if;
  if exists (select 1 from public.staff where user_id = p_user) then raise exception 'already_staff'; end if;

  insert into public.staff (user_id, tenant_id, role, full_name)
  values (p_user, v_tenant, p_role, coalesce(nullif(left(btrim(coalesce(p_name, '')), 60), ''), v_req.full_name, ''));
  delete from public.staff_requests where user_id = p_user;
end;
$$;

revoke all on function public.team_list()                          from public, anon;
revoke all on function public.team_invite(text, text, text)        from public, anon;
revoke all on function public.team_set_name(text, text, text)      from public, anon;
revoke all on function public.claim_staff_access()                 from public, anon;
revoke all on function public.team_approve(uuid, text, text)       from public, anon;
grant execute on function public.team_list()                       to authenticated;
grant execute on function public.team_invite(text, text, text)     to authenticated;
grant execute on function public.team_set_name(text, text, text)   to authenticated;
grant execute on function public.claim_staff_access()              to authenticated;
grant execute on function public.team_approve(uuid, text, text)    to authenticated;
