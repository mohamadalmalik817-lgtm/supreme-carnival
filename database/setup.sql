-- Run on a new Supabase project. Disable public signups in Auth settings.
-- Create each employee in Auth > Users, then add their authenticated UUID in
-- public.staff with one of the two allowed roles. Never expose a service key.
create table public.staff (
  user_id uuid primary key references auth.users(id) on delete cascade,
  name text not null,
  role text not null check (role in ('manager','clerk')),
  active boolean not null default true
);
create table public.products (
  id uuid primary key default gen_random_uuid(),
  name text not null check(length(trim(name)) > 0),
  barcode text unique,
  category text not null default '',
  unit text not null default 'قطعة',
  quantity integer not null default 0 check(quantity >= 0),
  minimum integer not null default 0 check(minimum >= 0),
  cost numeric(14,2) not null default 0 check(cost >= 0),
  price numeric(14,2) not null default 0 check(price >= 0),
  updated_at timestamptz not null default now()
);
create table public.movements (
  id bigint generated always as identity primary key,
  product_id uuid not null references public.products(id),
  actor uuid not null references public.staff(user_id),
  actor_name text not null,
  delta integer not null check(delta <> 0),
  resulting_quantity integer not null check(resulting_quantity >= 0),
  note text not null default '',
  created_at timestamptz not null default now()
);
alter table public.staff enable row level security;
alter table public.products enable row level security;
alter table public.movements enable row level security;
create function public.is_staff() returns boolean language sql stable security definer
set search_path = '' as $$
  select exists(select 1 from public.staff where user_id = auth.uid() and active);
$$;
revoke all on function public.is_staff() from public;
grant execute on function public.is_staff() to authenticated;
create policy staff_own on public.staff for select to authenticated using (user_id = auth.uid());
create policy products_read on public.products for select to authenticated using(public.is_staff());
create policy products_add on public.products for insert to authenticated with check(public.is_staff() and quantity=0);
create policy products_edit on public.products for update to authenticated using(public.is_staff()) with check(public.is_staff());
create policy movements_read on public.movements for select to authenticated using(public.is_staff());
revoke all on public.staff,public.products,public.movements from anon,authenticated;
grant select on public.staff,public.products,public.movements to authenticated;
grant insert(name,barcode,category,unit,minimum,cost,price) on public.products to authenticated;
grant update(name,barcode,category,unit,minimum,cost,price) on public.products to authenticated;
create function public.apply_movement(p_product uuid,p_delta integer,p_note text)
returns integer language plpgsql security definer set search_path = '' as $$
declare qty integer; employee text;
begin
  select name into employee from public.staff where user_id=auth.uid() and active;
  if employee is null then raise exception 'Unauthorized'; end if;
  if p_delta is null or p_delta=0 then raise exception 'Invalid quantity'; end if;
  update public.products set quantity=quantity+p_delta,updated_at=now()
    where id=p_product and quantity::bigint+p_delta between 0 and 2147483647
    returning quantity into qty;
  if not found then raise exception 'Insufficient inventory or unknown product'; end if;
  insert into public.movements(product_id,actor,actor_name,delta,resulting_quantity,note)
    values (p_product,auth.uid(),employee,p_delta,qty,coalesce(p_note,''));
  return qty;
end;
$$;
revoke all on function public.apply_movement(uuid,integer,text) from public;
grant execute on function public.apply_movement(uuid,integer,text) to authenticated;
alter publication supabase_realtime add table public.products, public.movements;

-- Count adjustments use a row lock and reject stale displayed balances.
create function public.recount_product(p_product uuid,p_expected integer,p_actual integer,p_note text)
returns integer language plpgsql security definer set search_path = '' as $$
declare current_qty integer; employee text;
begin
  select name into employee from public.staff where user_id=auth.uid() and active;
  if employee is null then raise exception 'Unauthorized'; end if;
  if p_actual is null or p_actual<0 or p_expected is null or nullif(trim(p_note),'') is null then
    raise exception 'Invalid recount';
  end if;
  select quantity into current_qty from public.products where id=p_product for update;
  if not found or current_qty<>p_expected then raise exception 'Stock changed; reload'; end if;
  if p_actual=current_qty then return current_qty; end if;
  update public.products set quantity=p_actual,updated_at=now() where id=p_product;
  insert into public.movements(product_id,actor,actor_name,delta,resulting_quantity,note)
    values (p_product,auth.uid(),employee,p_actual-current_qty,p_actual,'جرد فعلي: '||p_note);
  return p_actual;
end;
$$;
revoke all on function public.recount_product(uuid,integer,integer,text) from public;
grant execute on function public.recount_product(uuid,integer,integer,text) to authenticated;
