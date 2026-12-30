-- Tayla Bless — executar uma vez no SQL Editor de um projeto Supabase dedicado.
-- Não expõe tabelas à API. Só as funções autorizadas podem ler/escrever.
begin;
create schema if not exists tb_private;
revoke all on schema tb_private from public, anon, authenticated;
create table if not exists tb_private.members (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null check (role in ('owner','staff'))
);
create table if not exists tb_private.shop (
  id integer primary key check (id=1),
  revision bigint not null default 0,
  state jsonb not null default '{"products":[],"moves":[]}'::jsonb,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id) on delete set null
);
create table if not exists tb_private.audit (
  revision bigint primary key, changed_at timestamptz not null default now(),
  actor uuid references auth.users(id) on delete set null,
  operation text not null, movement_count integer not null
);
alter table tb_private.members enable row level security;
alter table tb_private.shop enable row level security;
alter table tb_private.audit enable row level security;
revoke all on all tables in schema tb_private from public, anon, authenticated;
insert into tb_private.shop(id) values (1) on conflict do nothing;

create or replace function tb_private.role_of_caller() returns text
language sql stable security definer set search_path = '' as $$
  select role from tb_private.members where user_id=auth.uid();
$$;
create or replace function tb_private.require_owner() returns void
language plpgsql security definer set search_path = '' as $$
begin
  if tb_private.role_of_caller() is distinct from 'owner' then
    raise exception 'ACCESS_DENIED' using errcode='42501';
  end if;
end; $$;

-- Validar todos os campos que a aplicação utiliza, incluindo fotografias e o saldo do histórico.
create or replace function tb_private.validate_state(s jsonb) returns void
language plpgsql set search_path = '' as $$
declare product_item jsonb; move_item jsonb; k text;
begin
  if s is null or jsonb_typeof(s) is distinct from 'object'
    or jsonb_typeof(s->'products') is distinct from 'array'
    or jsonb_typeof(s->'moves') is distinct from 'array' then
    raise exception 'INVALID_STATE';
  end if;
  if octet_length(s::text)>12000000 or jsonb_array_length(s->'products')>2000
     or jsonb_array_length(s->'moves')>50000 then
    raise exception 'CAPACITY_LIMIT: exporta uma copia e contacta a administracao';
  end if;
  for product_item in select value from jsonb_array_elements(s->'products') loop
    if jsonb_typeof(product_item) is distinct from 'object' or jsonb_typeof(product_item->'id') is distinct from 'string'
       or length(product_item->>'id') not between 1 and 100 or jsonb_typeof(product_item->'name') is distinct from 'string'
       or length(trim(product_item->>'name')) not between 1 and 250 then raise exception 'INVALID_PRODUCT'; end if;
    foreach k in array array['sku','category','size','color'] loop
      if product_item ? k and (jsonb_typeof(product_item->k) is distinct from 'string' or length(product_item->>k)>250) then raise exception 'INVALID_PRODUCT_FIELD'; end if;
    end loop;
    foreach k in array array['qty','cost','price'] loop
      if jsonb_typeof(product_item->k) is distinct from 'number' then raise exception 'INVALID_NUMBER'; end if;
      if (product_item->>k)::numeric<0 or (product_item->>k)::numeric>1000000000000 then raise exception 'INVALID_NUMBER'; end if;
    end loop;
    if (product_item->>'qty')::numeric<>trunc((product_item->>'qty')::numeric) or (product_item->>'qty')::numeric>1000000000 then raise exception 'INVALID_QUANTITY'; end if;
    if product_item ? 'photo' and (jsonb_typeof(product_item->'photo') is distinct from 'string' or length(product_item->>'photo')>400000 or (product_item->>'photo'<>'' and product_item->>'photo' !~ '^data:image/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$')) then raise exception 'INVALID_PHOTO'; end if;
  end loop;
  if (select count(*)<>count(distinct value->>'id') from jsonb_array_elements(s->'products')) then raise exception 'DUPLICATE_PRODUCT'; end if;
  for move_item in select value from jsonb_array_elements(s->'moves') loop
    if jsonb_typeof(move_item) is distinct from 'object' or jsonb_typeof(move_item->'id') is distinct from 'string'
       or length(move_item->>'id') not between 1 and 100 or jsonb_typeof(move_item->'name') is distinct from 'string'
       or jsonb_typeof(move_item->'productId') is distinct from 'string' or jsonb_typeof(move_item->'kind') is distinct from 'string'
       or move_item->>'kind' not in ('sale','initial','in','out') or jsonb_typeof(move_item->'date') is distinct from 'string'
       or move_item->>'date' !~ '^\d{4}-\d{2}-\d{2}$' then raise exception 'INVALID_MOVEMENT'; end if;
    if (move_item->>'date')::date > (now() at time zone 'Africa/Sao_Tome')::date then raise exception 'FUTURE_DATE'; end if;
    foreach k in array array['qty','before','after','cost','price'] loop
      if jsonb_typeof(move_item->k) is distinct from 'number' then raise exception 'INVALID_MOVEMENT_NUMBER'; end if;
      if (move_item->>k)::numeric<0 or (move_item->>k)::numeric>1000000000000 then raise exception 'INVALID_MOVEMENT_NUMBER'; end if;
    end loop;
    foreach k in array array['qty','before','after'] loop
      if (move_item->>k)::numeric<>trunc((move_item->>k)::numeric) or (move_item->>k)::numeric>1000000000 then raise exception 'INVALID_MOVEMENT_QUANTITY'; end if;
    end loop;
    if (move_item->>'qty')::numeric<=0 or (move_item->>'after')::numeric<>(move_item->>'before')::numeric + case when move_item->>'kind' in ('in','initial') then (move_item->>'qty')::numeric else -(move_item->>'qty')::numeric end then raise exception 'INVALID_MOVEMENT_BALANCE'; end if;
    if move_item->>'kind'='initial' and (move_item->>'before')::numeric<>0 then raise exception 'INVALID_INITIAL'; end if;
  end loop;
  if (select count(*)<>count(distinct value->>'id') from jsonb_array_elements(s->'moves')) then raise exception 'DUPLICATE_MOVEMENT'; end if;
  if exists (
    select 1 from jsonb_array_elements(s->'moves') a(m)
    where not exists(select 1 from jsonb_array_elements(s->'products') b(p) where p->>'id'=m->>'productId')
  ) then raise exception 'UNKNOWN_PRODUCT'; end if;
  if exists (
    select 1 from (
      select (m->>'before')::numeric as before_qty,
      lag((m->>'after')::numeric,1,0::numeric) over(partition by m->>'productId' order by n) as prior_qty
      from jsonb_array_elements(s->'moves') with ordinality a(m,n)
    ) t where before_qty<>prior_qty
  ) then raise exception 'MOVEMENT_CHAIN_MISMATCH'; end if;
  if exists (
    select 1 from jsonb_array_elements(s->'products') a(p)
    left join lateral (select (m->>'after')::numeric as final_qty from jsonb_array_elements(s->'moves') with ordinality b(m,n) where m->>'productId'=p->>'id' order by n desc limit 1) v on true
    where (p->>'qty')::numeric<>coalesce(v.final_qty,0)
  ) then raise exception 'STOCK_LEDGER_MISMATCH'; end if;
end; $$;

create or replace function public.tb_read() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare r text; result jsonb;
begin
  r:=tb_private.role_of_caller();
  if r is null then raise exception 'ACCESS_DENIED' using errcode='42501'; end if;
  select jsonb_build_object('state',state,'revision',revision,'role',r) into result from tb_private.shop where id=1;
  return result;
end; $$;

create or replace function public.tb_save(expected_revision bigint,new_state jsonb,import_backup boolean default false) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare old_shop tb_private.shop%rowtype; r text; old_count int; new_count int; stamped jsonb; m jsonb; n bigint; result jsonb;
begin
  -- Bloquear a conta e o registo da loja durante a transação. Revogação e gravação são serializadas.
  select role into r from tb_private.members where user_id=auth.uid() for share;
  if r is null then raise exception 'ACCESS_DENIED' using errcode='42501'; end if;
  select * into old_shop from tb_private.shop where id=1 for update;
  if expected_revision is distinct from old_shop.revision then raise exception 'CONFLICT: stock atualizado por outro utilizador' using errcode='40001'; end if;
  perform tb_private.validate_state(new_state);
  old_count:=jsonb_array_length(old_shop.state->'moves'); new_count:=jsonb_array_length(new_state->'moves');
  if coalesce(import_backup,false) then
    if r<>'owner' or old_count<>0 or jsonb_array_length(old_shop.state->'products')<>0 then raise exception 'IMPORT_NOT_ALLOWED' using errcode='42501'; end if;
  else
    if new_count<old_count or exists(select 1 from jsonb_array_elements(old_shop.state->'moves') with ordinality a(v,i) where v is distinct from (new_state->'moves'->((i-1)::int))) then raise exception 'HISTORY_IMMUTABLE'; end if;
    if exists(select 1 from jsonb_array_elements(old_shop.state->'products') a(p) where not exists(select 1 from jsonb_array_elements(new_state->'products') b(q) where q->>'id'=p->>'id')) then raise exception 'PRODUCT_DELETE_NOT_ALLOWED'; end if;
    if exists(select 1 from jsonb_array_elements(new_state->'moves') with ordinality a(v,i) join jsonb_array_elements(new_state->'products') b(q) on q->>'id'=v->>'productId' where i>old_count and ((v->>'price')::numeric<>(q->>'price')::numeric or (v->>'cost')::numeric<>(q->>'cost')::numeric)) then raise exception 'MOVEMENT_PRICE_MISMATCH'; end if;
  end if;
  -- Atribuir a identidade no servidor, nunca confiar na identidade enviada pelo navegador.
  select coalesce(jsonb_agg(case when i>old_count then v || jsonb_build_object('actor',auth.uid(),'recorded_at',now()) else v end order by i),'[]'::jsonb) into stamped from jsonb_array_elements(new_state->'moves') with ordinality a(v,i);
  new_state:=jsonb_set(new_state,'{moves}',stamped);
  update tb_private.shop set state=new_state,revision=old_shop.revision+1,updated_at=now(),updated_by=auth.uid() where id=1 returning jsonb_build_object('state',state,'revision',revision,'role',r) into result;
  insert into tb_private.audit(revision,actor,operation,movement_count) values(old_shop.revision+1,auth.uid(),case when coalesce(import_backup,false) then 'import' else 'save' end,new_count-old_count);
  return result;
end; $$;

create or replace function public.tb_members() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare result jsonb;
begin
  perform tb_private.require_owner();
  select coalesce(jsonb_agg(jsonb_build_object('user_id',m.user_id,'email',u.email,'role',m.role) order by m.role,u.email),'[]'::jsonb) into result from tb_private.members m join auth.users u on u.id=m.user_id;
  return result;
end; $$;
create or replace function public.tb_grant_staff(staff_email text) returns void
language plpgsql security definer set search_path = '' as $$
declare staff uuid;
begin
  perform tb_private.require_owner();
  select id into staff from auth.users where lower(email)=lower(trim(staff_email));
  if staff is null then raise exception 'ACCOUNT_NOT_FOUND'; end if;
  insert into tb_private.members(user_id,role) values(staff,'staff') on conflict(user_id) do nothing;
end; $$;
create or replace function public.tb_revoke_staff(staff_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform tb_private.require_owner();
  delete from tb_private.members where user_id=staff_id and role='staff';
end; $$;

revoke all on all functions in schema tb_private from public, anon, authenticated;
revoke all on function public.tb_read(),public.tb_save(bigint,jsonb,boolean),public.tb_members(),public.tb_grant_staff(text),public.tb_revoke_staff(uuid) from public, anon, authenticated;
grant execute on function public.tb_read(),public.tb_save(bigint,jsonb,boolean),public.tb_members(),public.tb_grant_staff(text),public.tb_revoke_staff(uuid) to authenticated;
commit;
