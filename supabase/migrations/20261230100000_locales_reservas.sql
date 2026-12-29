-- =====================================================================
-- Percha · locales, stock por local, reservas y separaciones con adelanto
-- existencias guarda cuánto hay y cuánto está reservado en cada local; variantes.stock y variantes.reservado son la suma.
-- Cada operación usa un solo local: el que se indique, el de la caja abierta, el de la persona o el principal.
-- =====================================================================
create table percha.locales (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  nombre text not null check (length(trim(nombre)) between 2 and 60),
  direccion text check (length(direccion) <= 200),
  ubigeo text references percha.ubigeos (codigo),
  telefono text check (length(telefono) <= 30),
  codigo_sunat text not null default '0000' check (codigo_sunat ~ '^\d{4}$'),     -- establecimiento anexo; 0000 = domicilio fiscal
  principal boolean not null default false,
  activo boolean not null default true,
  created_at timestamptz not null default now(),
  unique (tienda_id, nombre)
);
create unique index locales_principal on percha.locales (tienda_id) where principal;
insert into percha.locales (tienda_id, nombre, principal) select id, 'Principal', true from percha.tiendas;

create table percha.existencias (
  variante_id uuid not null references percha.variantes (id) on delete cascade,
  local_id uuid not null references percha.locales (id) on delete cascade,
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  stock int not null default 0,
  reservado int not null default 0 check (reservado >= 0),
  primary key (variante_id, local_id)
);
create index existencias_tienda on percha.existencias (tienda_id);
insert into percha.existencias (variante_id, local_id, tienda_id, stock)
  select v.id, l.id, v.tienda_id, v.stock from percha.variantes v join percha.locales l on l.tienda_id = v.tienda_id and l.principal where v.stock <> 0;

alter table percha.variantes add column reservado int not null default 0;
alter table percha.miembros add column local_id uuid references percha.locales (id) on delete set null;
alter table percha.cajas add column local_id uuid references percha.locales (id) on delete set null;
alter table percha.comprobantes add column local_id uuid references percha.locales (id) on delete set null;
alter table percha.ingresos add column local_id uuid references percha.locales (id) on delete set null;
alter table percha.movimientos_stock add column local_id uuid references percha.locales (id) on delete set null;
alter table percha.movimientos_stock drop constraint movimientos_stock_tipo_check, add constraint movimientos_stock_tipo_check check (tipo in ('inicial', 'ingreso', 'venta', 'devolucion', 'ajuste', 'traslado'));
alter table percha.tienda_web add column local_id uuid references percha.locales (id) on delete set null,
  add column horas_reserva int not null default 24 check (horas_reserva between 1 and 168);
alter table percha.pedidos add column local_id uuid references percha.locales (id) on delete set null, add column reserva_hasta timestamptz;
alter table percha.tiendas add column separa_dias int not null default 15 check (separa_dias between 1 and 180),
  add column separa_minimo int not null default 0 check (separa_minimo between 0 and 100);
alter table percha.comprobante_pagos drop constraint comprobante_pagos_medio_check, add constraint comprobante_pagos_medio_check check (medio in ('efectivo', 'yape', 'plin', 'tarjeta', 'transferencia', 'vale', 'adelanto'));
alter table percha.caja_movimientos drop constraint caja_movimientos_tipo_check, add constraint caja_movimientos_tipo_check check (tipo in ('venta', 'ingreso', 'egreso', 'devolucion', 'adelanto'));
update percha.cajas c set local_id = l.id from percha.locales l where l.tienda_id = c.tienda_id and l.principal;
update percha.comprobantes c set local_id = l.id from percha.locales l where l.tienda_id = c.tienda_id and l.principal;
update percha.ingresos c set local_id = l.id from percha.locales l where l.tienda_id = c.tienda_id and l.principal;
update percha.movimientos_stock c set local_id = l.id from percha.locales l where l.tienda_id = c.tienda_id and l.principal;
update percha.pedidos c set local_id = l.id from percha.locales l where l.tienda_id = c.tienda_id and l.principal;

-- ---------- Separaciones ----------
create table percha.separaciones (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  local_id uuid references percha.locales (id) on delete set null,
  numero int not null,
  clave uuid,
  estado text not null default 'abierta' check (estado in ('abierta', 'entregada', 'cancelada')),
  nombre text not null check (length(trim(nombre)) between 2 and 120),
  telefono text check (length(telefono) <= 30),
  tipo_doc text not null default '0', num_doc text not null default '-',
  total numeric(12,2) not null, pagado numeric(12,2) not null default 0,
  vence date not null,
  nota text check (length(nota) <= 300), motivo text,
  comprobante_id uuid references percha.comprobantes (id) on delete set null,
  user_id uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique (tienda_id, numero), unique (tienda_id, clave)
);
create index separaciones_abiertas on percha.separaciones (tienda_id, vence) where estado = 'abierta';
create table percha.separacion_items (
  id uuid primary key default gen_random_uuid(),
  separacion_id uuid not null references percha.separaciones (id) on delete cascade,
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  variante_id uuid references percha.variantes (id) on delete set null,
  descripcion text not null, talla text not null, color text not null,
  cantidad int not null check (cantidad > 0),
  precio numeric(10,2) not null, descuento numeric(10,2) not null default 0, total numeric(12,2) not null
);
create index separacion_items_de on percha.separacion_items (separacion_id);
create table percha.separacion_abonos (
  id uuid primary key default gen_random_uuid(),
  separacion_id uuid not null references percha.separaciones (id) on delete cascade,
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  medio text not null check (medio in ('efectivo', 'yape', 'plin', 'tarjeta', 'transferencia', 'vale')),
  monto numeric(12,2) not null check (monto <> 0),            -- negativo = se le devolvió al cliente
  referencia text check (length(referencia) <= 60),
  user_id uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create index separacion_abonos_de on percha.separacion_abonos (separacion_id);

-- Lo que nadie más puede vender: pedidos de la web por pagar y prendas separadas.
create table percha.reservas (
  id bigint generated always as identity primary key,
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  variante_id uuid not null references percha.variantes (id) on delete cascade,
  local_id uuid not null references percha.locales (id) on delete cascade,
  cantidad int not null check (cantidad > 0),
  pedido_id uuid references percha.pedidos (id) on delete cascade,
  separacion_id uuid references percha.separaciones (id) on delete cascade,
  check (num_nonnulls(pedido_id, separacion_id) = 1)
);
create index reservas_pedido on percha.reservas (pedido_id);
create index reservas_separacion on percha.reservas (separacion_id);

create table percha.traslados (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  desde_id uuid references percha.locales (id) on delete set null,
  hacia_id uuid references percha.locales (id) on delete set null,
  unidades int not null default 0,
  nota text check (length(nota) <= 300),
  user_id uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);

do $$ declare t text; begin
  foreach t in array array['locales', 'existencias', 'separaciones', 'separacion_items', 'separacion_abonos', 'reservas', 'traslados'] loop
    execute format('alter table percha.%I enable row level security', t);
    execute format('revoke all on percha.%I from anon, authenticated', t);
    execute format('grant select on percha.%I to authenticated', t);
    execute format('grant all on percha.%I to service_role', t);
    execute format('create policy leer on percha.%I for select to authenticated using (percha_privado.es_miembro(tienda_id))', t);
  end loop;
end $$;
grant update (local_id, horas_reserva) on percha.tienda_web to authenticated;
grant update (separa_dias, separa_minimo) on percha.tiendas to authenticated;

-- ---------- Qué local se usa ----------
create function percha_privado.local_en_uso(p_tienda uuid) returns uuid language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select id from percha.locales where tienda_id = p_tienda and id = nullif(current_setting('percha.local', true), '')::uuid),
    (select local_id from percha.cajas where tienda_id = p_tienda and user_id = auth.uid() and cerrada_at is null),
    (select local_id from percha.miembros where tienda_id = p_tienda and user_id = auth.uid()),
    (select id from percha.locales where tienda_id = p_tienda and principal)) $$;

-- Deja elegido el local para el resto de la operación. Quien tiene un local asignado no trabaja en otro.
create function percha_privado.usar_local(p_tienda uuid, p_local uuid) returns uuid language plpgsql security definer set search_path = '' as $$
declare v uuid := coalesce(p_local, percha_privado.local_en_uso(p_tienda)); v_suyo uuid;
begin
  if not exists (select 1 from percha.locales where id = v and tienda_id = p_tienda and activo) then raise exception 'Ese local no está disponible' using errcode = '22023'; end if;
  select local_id into v_suyo from percha.miembros where tienda_id = p_tienda and user_id = auth.uid() and rol = 'vendedor';
  if p_local is not null and v_suyo is not null and v_suyo <> v then raise exception 'Tu acceso es de otro local' using errcode = '42501'; end if;
  perform set_config('percha.local', v::text, true);
  return v;
end $$;

create function percha_privado.local_web(p_tienda uuid) returns uuid language sql stable security definer set search_path = '' as $$
  select coalesce((select w.local_id from percha.tienda_web w join percha.locales l on l.id = w.local_id and l.activo where w.tienda_id = p_tienda), (select id from percha.locales where tienda_id = p_tienda and principal)) $$;

create function percha_privado.disponible(p_variante uuid, p_local uuid) returns int language sql stable security definer set search_path = '' as $$
  select coalesce((select stock - reservado from percha.existencias where variante_id = p_variante and local_id = p_local), 0) $$;

create function percha_privado.crear_principal() returns trigger language plpgsql security definer set search_path = '' as $$
begin insert into percha.locales (tienda_id, nombre, principal) values (new.id, 'Principal', true); return new; end $$;
create trigger tiendas_local after insert on percha.tiendas for each row execute function percha_privado.crear_principal();

create function percha_privado.poner_local() returns trigger language plpgsql security definer set search_path = '' as $$
begin new.local_id := coalesce(new.local_id, percha_privado.local_en_uso(new.tienda_id)); return new; end $$;
create trigger comprobantes_local before insert on percha.comprobantes for each row execute function percha_privado.poner_local();
create trigger ingresos_local before insert on percha.ingresos for each row execute function percha_privado.poner_local();

-- ---------- Totales ----------
create function percha_privado.sumar_existencias() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  update percha.variantes set stock = stock + coalesce(new.stock, 0) - coalesce(old.stock, 0), reservado = reservado + coalesce(new.reservado, 0) - coalesce(old.reservado, 0)
   where id = coalesce(new.variante_id, old.variante_id);
  return null;
end $$;
create trigger existencias_sumar after insert or update or delete on percha.existencias for each row execute function percha_privado.sumar_existencias();

create function percha_privado.contar_reserva() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    insert into percha.existencias (variante_id, local_id, tienda_id, reservado) values (new.variante_id, new.local_id, new.tienda_id, new.cantidad)
    on conflict (variante_id, local_id) do update set reservado = percha.existencias.reservado + new.cantidad;
  else
    update percha.existencias set reservado = greatest(reservado - old.cantidad, 0) where variante_id = old.variante_id and local_id = old.local_id;
  end if;
  return null;
end $$;
create trigger reservas_contar after insert or delete on percha.reservas for each row execute function percha_privado.contar_reserva();

create or replace function percha_privado.mover_stock(p_variante uuid, p_cantidad int, p_tipo text, p_detalle text, p_ref uuid) returns int
language plpgsql security definer set search_path = '' as $$
declare v_saldo int; v_tienda uuid; v_local uuid;
begin
  if p_cantidad = 0 then return null; end if;
  select tienda_id into v_tienda from percha.variantes where id = p_variante for update;
  if not found then return null; end if;
  v_local := percha_privado.local_en_uso(v_tienda);
  insert into percha.existencias (variante_id, local_id, tienda_id, stock) values (p_variante, v_local, v_tienda, p_cantidad)
  on conflict (variante_id, local_id) do update set stock = percha.existencias.stock + p_cantidad returning stock into v_saldo;
  insert into percha.movimientos_stock (tienda_id, variante_id, tipo, cantidad, saldo, detalle, referencia_id, user_id, local_id)
  values (v_tienda, p_variante, p_tipo, p_cantidad, v_saldo, p_detalle, p_ref, auth.uid(), v_local);
  return v_saldo;
end $$;

-- ---------- Reservas ----------
-- Guarda las prendas si alcanzan. p_items: [{variante_id, cantidad}]
create function percha_privado.reservar(p_tienda uuid, p_local uuid, p_pedido uuid, p_separacion uuid, p_items jsonb) returns boolean language plpgsql security definer set search_path = '' as $$
begin
  perform 1 from percha.variantes where id in (select (x->>'variante_id')::uuid from jsonb_array_elements(p_items) x) order by id for update;
  if not (select vender_sin_stock from percha.tiendas where id = p_tienda) and exists (
    select 1 from (select (x->>'variante_id')::uuid v, sum((x->>'cantidad')::int) q from jsonb_array_elements(p_items) x where x->>'variante_id' is not null group by 1) i
     where percha_privado.disponible(i.v, p_local) < i.q) then return false; end if;
  insert into percha.reservas (tienda_id, variante_id, local_id, cantidad, pedido_id, separacion_id)
    select p_tienda, (x->>'variante_id')::uuid, p_local, sum((x->>'cantidad')::int), p_pedido, p_separacion from jsonb_array_elements(p_items) x where x->>'variante_id' is not null group by 2;
  return true;
end $$;
create function percha_privado.reservar_pedido(v percha.pedidos) returns boolean language sql security definer set search_path = '' as $$
  select percha_privado.reservar(v.tienda_id, coalesce(v.local_id, percha_privado.local_web(v.tienda_id)), v.id, null,
    (select coalesce(jsonb_agg(jsonb_build_object('variante_id', variante_id, 'cantidad', cantidad)), '[]') from percha.pedido_items where pedido_id = v.id and variante_id is not null)) $$;

-- Un pedido nuevo que no se pagó a tiempo devuelve sus prendas a la venta. El pedido sigue ahí para atenderlo.
create function percha_privado.liberar_vencidas(p_tienda uuid default null) returns int language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  delete from percha.reservas r using percha.pedidos p where p.id = r.pedido_id and p.estado = 'nuevo' and p.reserva_hasta < now() and (p_tienda is null or p.tienda_id = p_tienda);
  get diagnostics n = row_count; return n;
end $$;
select cron.schedule('percha-reservas', '*/5 * * * *', 'select percha_privado.liberar_vencidas()');

-- Al cancelar se suelta; cuando la tienda empieza a prepararlo, se guarda sin fecha límite.
create function percha_privado.pedido_reserva() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.estado = 'cancelado' then delete from percha.reservas where pedido_id = new.id;
  elsif new.estado in ('preparando', 'listo', 'enviado') and new.comprobante_id is null and not exists (select 1 from percha.reservas where pedido_id = new.id) then
    if not percha_privado.reservar_pedido(new) then raise exception 'La reserva venció y ya no hay stock de todas las prendas de este pedido' using errcode = '22023', hint = 'stock'; end if;
  end if;
  return null;
end $$;
create trigger pedidos_reserva after update of estado on percha.pedidos for each row when (old.estado is distinct from new.estado) execute function percha_privado.pedido_reserva();

-- ---------- Locales y traslados ----------
create function percha.guardar_local(p_tienda uuid, p_datos jsonb) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid := nullif(p_datos->>'id', '')::uuid; v percha.locales;
begin
  perform percha_privado.exigir(p_tienda, 'admin');
  if length(trim(coalesce(p_datos->>'nombre', ''))) < 2 then raise exception 'Escribe el nombre del local' using errcode = '22023'; end if;
  if coalesce(nullif(p_datos->>'codigo_sunat', ''), '0000') !~ '^\d{4}$' then raise exception 'El código de establecimiento de SUNAT tiene 4 dígitos' using errcode = '22023'; end if;
  if v_id is null then
    if (select count(*) from percha.locales where tienda_id = p_tienda) >= 50 then raise exception 'Llegaste al máximo de locales' using errcode = '22023'; end if;
    insert into percha.locales (tienda_id, nombre) values (p_tienda, trim(p_datos->>'nombre')) returning id into v_id;
  end if;
  select * into v from percha.locales where id = v_id and tienda_id = p_tienda for update;
  if not found then raise exception 'El local no existe' using errcode = 'P0002'; end if;
  if not coalesce((p_datos->>'activo')::boolean, true) then
    if v.principal then raise exception 'El local principal no se puede cerrar' using errcode = '22023'; end if;
    if exists (select 1 from percha.existencias where local_id = v_id and (stock <> 0 or reservado <> 0)) then raise exception 'Todavía tiene prendas: trasládalas primero' using errcode = '22023'; end if;
    if exists (select 1 from percha.cajas where local_id = v_id and cerrada_at is null) then raise exception 'Tiene una caja abierta: ciérrala primero' using errcode = '22023'; end if;
  end if;
  update percha.locales set nombre = trim(p_datos->>'nombre'), direccion = nullif(trim(p_datos->>'direccion'), ''), ubigeo = nullif(p_datos->>'ubigeo', ''), telefono = nullif(trim(p_datos->>'telefono'), ''),
    codigo_sunat = coalesce(nullif(p_datos->>'codigo_sunat', ''), '0000'), activo = coalesce((p_datos->>'activo')::boolean, true) where id = v_id;
  return v_id;
exception when unique_violation then raise exception 'Ya hay un local con ese nombre' using errcode = '23505';
end $$;

create function percha.asignar_local(p_tienda uuid, p_user uuid, p_local uuid) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform percha_privado.exigir(p_tienda, 'admin');
  if p_local is not null and not exists (select 1 from percha.locales where id = p_local and tienda_id = p_tienda and activo) then raise exception 'Ese local no está disponible' using errcode = '22023'; end if;
  update percha.miembros set local_id = p_local where tienda_id = p_tienda and user_id = p_user;
end $$;

create function percha.trasladar(p_tienda uuid, p_desde uuid, p_hacia uuid, p_items jsonb, p_nota text default null) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid; x record; v_uni int := 0; a text; b text;
begin
  perform percha_privado.exigir(p_tienda, 'admin');
  if p_desde is null or p_hacia is null or p_desde = p_hacia then raise exception 'Elige dos locales distintos' using errcode = '22023'; end if;
  select nombre into a from percha.locales where id = p_desde and tienda_id = p_tienda; select nombre into b from percha.locales where id = p_hacia and tienda_id = p_tienda and activo;
  if a is null or b is null then raise exception 'Ese local no está disponible' using errcode = '22023'; end if;
  insert into percha.traslados (tienda_id, desde_id, hacia_id, nota, user_id) values (p_tienda, p_desde, p_hacia, nullif(trim(p_nota), ''), auth.uid()) returning id into v_id;
  for x in select v.id, v.talla, v.color, p.nombre, i.q from (select (j->>'variante_id')::uuid vid, sum((j->>'cantidad')::int)::int q from jsonb_array_elements(coalesce(p_items, '[]')) j group by 1) i
             join percha.variantes v on v.id = i.vid and v.tienda_id = p_tienda join percha.prendas p on p.id = v.prenda_id order by v.id loop
    if x.q <= 0 then raise exception 'Revisa las cantidades' using errcode = '22023'; end if;
    perform 1 from percha.variantes where id = x.id for update;
    if percha_privado.disponible(x.id, p_desde) < x.q then
      raise exception 'En % solo hay % de % talla % %', a, greatest(percha_privado.disponible(x.id, p_desde), 0), x.nombre, x.talla, lower(x.color) using errcode = '22023', hint = 'stock'; end if;
    perform set_config('percha.local', p_desde::text, true); perform percha_privado.mover_stock(x.id, -x.q, 'traslado', 'A ' || b, v_id);
    perform set_config('percha.local', p_hacia::text, true); perform percha_privado.mover_stock(x.id, x.q, 'traslado', 'De ' || a, v_id);
    v_uni := v_uni + x.q;
  end loop;
  if v_uni = 0 then raise exception 'Agrega prendas al traslado' using errcode = '22023'; end if;
  update percha.traslados set unidades = v_uni where id = v_id;
  return v_id;
end $$;

-- ---------- Separar con adelanto ----------
-- Recibe dinero de una separación: valida los medios, usa vales y lo anota en la caja de quien cobra.
create function percha_privado.abonar(p_sep uuid, p_pagos jsonb) returns numeric language plpgsql security definer set search_path = '' as $$
declare s percha.separaciones; x jsonb; m numeric; v_caja uuid; v_vale percha.vales; suma numeric := 0;
begin
  select * into s from percha.separaciones where id = p_sep for update;
  v_caja := percha_privado.caja_abierta(s.tienda_id);
  for x in select * from jsonb_array_elements(coalesce(p_pagos, '[]')) loop
    m := round((x->>'monto')::numeric, 2);
    if m <= 0 then continue; end if;
    if x->>'medio' not in ('efectivo', 'yape', 'plin', 'tarjeta', 'transferencia', 'vale') then raise exception 'Elige cómo paga' using errcode = '22023'; end if;
    if x->>'medio' = 'efectivo' and v_caja is null then raise exception 'Abre tu caja para cobrar en efectivo' using errcode = '22023', hint = 'caja'; end if;
    if x->>'medio' = 'vale' then
      select * into v_vale from percha.vales where tienda_id = s.tienda_id and codigo = upper(trim(x->>'referencia')) for update;
      if not found then raise exception 'El vale % no existe', x->>'referencia' using errcode = '22023'; end if;
      if v_vale.saldo < m then raise exception 'Al vale % le quedan S/ %', v_vale.codigo, v_vale.saldo using errcode = '22023'; end if;
      update percha.vales set saldo = saldo - m where id = v_vale.id;
    end if;
    insert into percha.separacion_abonos (separacion_id, tienda_id, medio, monto, referencia, user_id) values (s.id, s.tienda_id, x->>'medio', m, nullif(trim(x->>'referencia'), ''), auth.uid());
    if v_caja is not null then insert into percha.caja_movimientos (caja_id, tienda_id, tipo, medio, monto, concepto) values (v_caja, s.tienda_id, 'adelanto', x->>'medio', m, 'Separación ' || s.numero); end if;
    suma := suma + m;
  end loop;
  if s.pagado + suma > s.total then raise exception 'Solo faltan S/ %', s.total - s.pagado using errcode = '22023', hint = 'pago'; end if;
  update percha.separaciones set pagado = pagado + suma, updated_at = now() where id = s.id;
  return suma;
end $$;

create function percha.separar(p_tienda uuid, p_datos jsonb, p_items jsonb, p_pagos jsonb) returns percha.separaciones language plpgsql security definer set search_path = '' as $$
declare v_rol text; t percha.tiendas; s percha.separaciones; x jsonb; r record; v_local uuid; v_precio numeric; v_desc numeric; q int; v_total numeric := 0; v_num int; v_abono numeric; v_doc text := coalesce(nullif(p_datos->>'tipo_doc', ''), '0'); v_vence date;
begin
  v_rol := percha_privado.exigir(p_tienda);
  if p_datos->>'clave' is not null then
    select * into s from percha.separaciones where tienda_id = p_tienda and clave = (p_datos->>'clave')::uuid;
    if found then return s; end if;
  end if;
  select * into t from percha.tiendas where id = p_tienda;
  if length(trim(coalesce(p_datos->>'nombre', ''))) < 2 then raise exception 'Escribe el nombre del cliente' using errcode = '22023'; end if;
  if regexp_replace(coalesce(p_datos->>'telefono', ''), '\D', '', 'g') !~ '^(51)?9\d{8}$' then raise exception 'Escribe el celular del cliente: tiene 9 dígitos' using errcode = '22023'; end if;
  if v_doc <> '0' and not percha_privado.documento_valido(v_doc, p_datos->>'num_doc') then raise exception 'El documento del cliente no es válido' using errcode = '22023'; end if;
  v_vence := coalesce(nullif(p_datos->>'vence', '')::date, percha_privado.hoy() + t.separa_dias);
  if v_vence < percha_privado.hoy() or v_vence > percha_privado.hoy() + 365 then raise exception 'Revisa la fecha límite' using errcode = '22023'; end if;
  if coalesce(jsonb_array_length(p_items), 0) = 0 then raise exception 'Agrega al menos una prenda' using errcode = '22023'; end if;
  v_local := percha_privado.usar_local(p_tienda, nullif(p_datos->>'local_id', '')::uuid);
  perform percha_privado.liberar_vencidas(p_tienda);
  perform pg_advisory_xact_lock(hashtext('separacion' || p_tienda::text));
  select coalesce(max(numero), 0) + 1 into v_num from percha.separaciones where tienda_id = p_tienda;
  insert into percha.separaciones (tienda_id, local_id, numero, clave, nombre, telefono, tipo_doc, num_doc, total, vence, nota, user_id)
  values (p_tienda, v_local, v_num, (p_datos->>'clave')::uuid, trim(p_datos->>'nombre'), right(regexp_replace(p_datos->>'telefono', '\D', '', 'g'), 9), v_doc, case when v_doc = '0' then '-' else upper(trim(p_datos->>'num_doc')) end, 0, v_vence, nullif(trim(p_datos->>'nota'), ''), auth.uid())
  returning * into s;
  for x in select * from jsonb_array_elements(p_items) loop
    q := (x->>'cantidad')::int;
    if coalesce(q, 0) <= 0 then raise exception 'Revisa las cantidades' using errcode = '22023'; end if;
    select va.*, p.nombre, coalesce(p.precio_oferta, p.precio) as etiqueta into r from percha.variantes va join percha.prendas p on p.id = va.prenda_id where va.id = (x->>'variante_id')::uuid and va.tienda_id = p_tienda and va.activa and p.activa;
    if not found then raise exception 'Una de las prendas ya no está disponible' using errcode = '22023'; end if;
    v_precio := coalesce(round((x->>'precio')::numeric, 2), r.etiqueta); v_desc := coalesce(round((x->>'descuento')::numeric, 2), 0);
    if v_precio <= 0 or v_desc < 0 or v_precio * q - v_desc <= 0 then raise exception 'Revisa el precio y el descuento' using errcode = '22023'; end if;
    if v_rol = 'vendedor' and v_precio * q - v_desc < round(r.etiqueta * q * (1 - t.descuento_max_vendedor / 100), 2) then
      raise exception 'Como vendedor puedes descontar hasta % %%', trim_scale(t.descuento_max_vendedor) using errcode = '42501', hint = 'descuento'; end if;
    insert into percha.separacion_items (separacion_id, tienda_id, variante_id, descripcion, talla, color, cantidad, precio, descuento, total) values (s.id, p_tienda, r.id, r.nombre, r.talla, r.color, q, v_precio, v_desc, v_precio * q - v_desc);
    v_total := v_total + v_precio * q - v_desc;
  end loop;
  if not percha_privado.reservar(p_tienda, v_local, null, s.id, p_items) then raise exception 'No hay stock suficiente de una de las prendas' using errcode = '22023', hint = 'stock'; end if;
  update percha.separaciones set total = v_total where id = s.id;
  v_abono := percha_privado.abonar(s.id, p_pagos);
  if v_abono < round(v_total * t.separa_minimo / 100, 2) then raise exception 'El adelanto mínimo es % %%: S/ %', t.separa_minimo, round(v_total * t.separa_minimo / 100, 2) using errcode = '22023', hint = 'pago'; end if;
  if v_abono >= v_total then raise exception 'Con ese pago ya está cancelado: haz la venta normal' using errcode = '22023', hint = 'pago'; end if;
  select * into s from percha.separaciones where id = s.id;
  return s;
end $$;

create function percha.abonar_separacion(p_id uuid, p_pagos jsonb) returns percha.separaciones language plpgsql security definer set search_path = '' as $$
declare s percha.separaciones;
begin
  select * into s from percha.separaciones where id = p_id for update;
  if not found then raise exception 'La separación no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(s.tienda_id);
  if s.estado <> 'abierta' then raise exception 'La separación ya está %', s.estado using errcode = '22023'; end if;
  if percha_privado.abonar(p_id, p_pagos) <= 0 then raise exception 'Escribe cuánto deja' using errcode = '22023'; end if;
  select * into s from percha.separaciones where id = p_id;
  return s;
end $$;

-- Paga lo que falta y se lleva las prendas: recién aquí se emite el comprobante, por el total.
create function percha.entregar_separacion(p_id uuid, p_datos jsonb, p_pagos jsonb) returns percha.comprobantes language plpgsql security definer set search_path = '' as $$
declare s percha.separaciones; c percha.comprobantes; lineas jsonb; pagos jsonb;
begin
  select * into s from percha.separaciones where id = p_id for update;
  if not found then raise exception 'La separación no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(s.tienda_id);
  if s.comprobante_id is not null then select * into c from percha.comprobantes where id = s.comprobante_id; return c; end if;
  if s.estado <> 'abierta' then raise exception 'La separación está %', s.estado using errcode = '22023'; end if;
  select jsonb_agg(jsonb_build_object('variante_id', va.id, 'prenda_id', va.prenda_id, 'codigo', va.sku, 'descripcion', i.descripcion || ' talla ' || i.talla || ' ' || lower(i.color), 'talla', i.talla, 'color', i.color,
      'cantidad', i.cantidad, 'precio', i.precio, 'descuento', i.descuento, 'costo', coalesce(p.costo, 0)) order by i.descripcion, i.talla)
    into lineas from percha.separacion_items i left join percha.variantes va on va.id = i.variante_id left join percha.prendas p on p.id = va.prenda_id where i.separacion_id = s.id;
  pagos := coalesce(p_pagos, '[]') || case when s.pagado > 0 then jsonb_build_array(jsonb_build_object('medio', 'adelanto', 'monto', s.pagado, 'referencia', 'Separación ' || s.numero)) else '[]' end;
  delete from percha.reservas where separacion_id = s.id;
  c := percha_privado.emitir(s.tienda_id, p_datos || jsonb_build_object('local_id', s.local_id), lineas, pagos);
  update percha.separaciones set estado = 'entregada', comprobante_id = c.id, updated_at = now() where id = s.id;
  return c;
end $$;

-- p_devolver: el medio con que se devuelve el adelanto, 'vale', o 'nada' si la tienda se lo queda.
create function percha.cancelar_separacion(p_id uuid, p_motivo text, p_devolver text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare s percha.separaciones; v_caja uuid; v_vale text;
begin
  select * into s from percha.separaciones where id = p_id for update;
  if not found then raise exception 'La separación no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(s.tienda_id, 'admin');
  if s.estado <> 'abierta' then raise exception 'La separación ya está %', s.estado using errcode = '22023'; end if;
  if length(trim(coalesce(p_motivo, ''))) < 3 then raise exception 'Escribe el motivo' using errcode = '22023'; end if;
  if s.pagado > 0 then
    if p_devolver not in ('efectivo', 'yape', 'plin', 'tarjeta', 'transferencia', 'vale', 'nada') then raise exception 'Elige qué pasa con el adelanto' using errcode = '22023'; end if;
    if p_devolver = 'vale' then
      loop
        v_vale := 'V' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 7));
        exit when not exists (select 1 from percha.vales where tienda_id = s.tienda_id and codigo = v_vale);
      end loop;
      insert into percha.vales (tienda_id, codigo, monto, saldo) values (s.tienda_id, v_vale, s.pagado, s.pagado);
      insert into percha.separacion_abonos (separacion_id, tienda_id, medio, monto, referencia, user_id) values (s.id, s.tienda_id, 'vale', -s.pagado, v_vale, auth.uid());
    elsif p_devolver <> 'nada' then
      v_caja := percha_privado.caja_abierta(s.tienda_id);
      if p_devolver = 'efectivo' and v_caja is null then raise exception 'Abre tu caja para devolver efectivo' using errcode = '22023', hint = 'caja'; end if;
      if p_devolver = 'efectivo' and s.pagado > percha_privado.efectivo_en_caja(v_caja) then raise exception 'No hay tanto efectivo en la caja' using errcode = '22023'; end if;
      insert into percha.separacion_abonos (separacion_id, tienda_id, medio, monto, user_id) values (s.id, s.tienda_id, p_devolver, -s.pagado, auth.uid());
      if v_caja is not null then insert into percha.caja_movimientos (caja_id, tienda_id, tipo, medio, monto, concepto) values (v_caja, s.tienda_id, 'devolucion', p_devolver, -s.pagado, 'Separación ' || s.numero || ' cancelada'); end if;
    end if;
  end if;
  delete from percha.reservas where separacion_id = s.id;
  update percha.separaciones set estado = 'cancelada', motivo = trim(p_motivo), updated_at = now() where id = s.id;
  return jsonb_build_object('vale', v_vale);
end $$;

-- ---------- Funciones que ahora miran el local y las reservas ----------
drop function percha.ajustar_stock(uuid, jsonb, text);
drop function percha.abrir_caja(uuid, numeric);

create or replace function percha_privado.emitir(p_tienda uuid, p_datos jsonb, p_lineas jsonb, p_pagos jsonb) returns percha.comprobantes
language plpgsql security definer set search_path = '' as $$
declare t percha.tiendas; v percha.comprobantes; c jsonb := coalesce(p_datos->'cliente', '{}'); v_tipo text := p_datos->>'tipo'; v_serie text; v_num int;
  x jsonb; i int := 0; v_pagado numeric := 0; v_caja uuid; v_var percha.variantes; v_vale percha.vales; v_local uuid; v_hay int; v_ahora timestamp := now() at time zone 'America/Lima';
begin
  select * into t from percha.tiendas where id = p_tienda;
  v_local := percha_privado.usar_local(p_tienda, nullif(p_datos->>'local_id', '')::uuid);
  perform percha_privado.liberar_vencidas(p_tienda);
  if v_tipo is null or v_tipo not in ('01', '03', 'NV') then raise exception 'Elige boleta, factura o nota de venta' using errcode = '22023'; end if;
  if t.ruc is null and t.sunat_entorno = 'produccion' and v_tipo <> 'NV' then
    raise exception 'Sin RUC solo se dan notas de venta. Cuando tengas tu RUC, regístralo en Ajustes' using errcode = '22023'; end if;
  if coalesce(c->>'tipo_doc', '0') <> '0' then
    if not percha_privado.documento_valido(c->>'tipo_doc', c->>'num_doc') then raise exception 'El documento del cliente no es válido' using errcode = '22023'; end if;
    if length(trim(coalesce(c->>'nombre', ''))) < 2 then raise exception 'Escribe el nombre del cliente' using errcode = '22023'; end if;
  end if;
  if v_tipo = '01' and coalesce(c->>'tipo_doc', '') <> '6' then raise exception 'La factura necesita el RUC del cliente' using errcode = '22023'; end if;
  if v_tipo = '03' and coalesce(c->>'tipo_doc', '') = '6' and left(c->>'num_doc', 2) = '20' then
    raise exception 'Para una empresa con RUC 20 emite factura' using errcode = '22023'; end if;

  -- Stock: se bloquean las variantes en orden para que dos ventas a la vez no vendan la misma prenda.
  for v_var in select * from percha.variantes where id in (select (l->>'variante_id')::uuid from jsonb_array_elements(p_lineas) l) order by id for update loop
    v_hay := percha_privado.disponible(v_var.id, v_local);
    if not t.vender_sin_stock and v_hay < (select sum((l->>'cantidad')::int) from jsonb_array_elements(p_lineas) l where (l->>'variante_id')::uuid = v_var.id) then
      raise exception 'No hay stock suficiente de % talla % color % (quedan %)', (select nombre from percha.prendas where id = v_var.prenda_id),
        v_var.talla, v_var.color, greatest(v_hay, 0) using errcode = '22023', hint = 'stock'; end if;
  end loop;

  select s.serie, s.numero into v_serie, v_num from percha_privado.siguiente_numero(p_tienda, t.sunat_entorno, v_tipo, null) s;
  insert into percha.comprobantes (tienda_id, entorno, tipo, serie, numero, fecha_emision, hora_emision, estado, cliente_id, cliente_tipo_doc, cliente_num_doc,
      cliente_nombre, cliente_direccion, total, pedido_id, user_id, nota, clave)
  values (p_tienda, t.sunat_entorno, v_tipo, v_serie, v_num, v_ahora::date, v_ahora::time, case when v_tipo = 'NV' then 'registrado' else 'emitido' end,
      percha_privado.registrar_cliente(p_tienda, c), coalesce(c->>'tipo_doc', '0'), case when coalesce(c->>'tipo_doc', '0') = '0' then '-' else upper(c->>'num_doc') end,
      coalesce(nullif(trim(c->>'nombre'), ''), 'Cliente varios'), nullif(trim(c->>'direccion'), ''), 1, (p_datos->>'pedido_id')::uuid, auth.uid(),
      nullif(trim(p_datos->>'nota'), ''), (p_datos->>'clave')::uuid)
  returning * into v;

  for x in select * from jsonb_array_elements(p_lineas) loop
    i := i + 1;
    perform percha_privado.agregar_linea(v, i, x, t.afectacion_igv);
    if x->>'variante_id' is not null then
      perform percha_privado.mover_stock((x->>'variante_id')::uuid, -(x->>'cantidad')::int, 'venta', v_serie || '-' || v_num, v.id); end if;
  end loop;
  perform percha_privado.totalizar(v.id);
  select * into v from percha.comprobantes where id = v.id;
  if v_tipo = '03' and v.total > 700 and v.cliente_tipo_doc = '0' then
    raise exception 'Una boleta de más de S/ 700 necesita el DNI del cliente' using errcode = '22023', hint = 'cliente'; end if;

  v_caja := percha_privado.caja_abierta(p_tienda);
  for x in select * from jsonb_array_elements(coalesce(p_pagos, '[]')) loop
    if (x->>'monto')::numeric <= 0 then continue; end if;
    v_pagado := v_pagado + round((x->>'monto')::numeric, 2);
    if x->>'medio' = 'efectivo' and v_caja is null then
      raise exception 'Abre tu caja para cobrar en efectivo' using errcode = '22023', hint = 'caja'; end if;
    if x->>'medio' = 'vale' then
      select * into v_vale from percha.vales where tienda_id = p_tienda and codigo = upper(trim(x->>'referencia')) for update;
      if not found then raise exception 'El vale % no existe', x->>'referencia' using errcode = '22023'; end if;
      if v_vale.saldo < (x->>'monto')::numeric then raise exception 'Al vale % le quedan S/ %', v_vale.codigo, v_vale.saldo using errcode = '22023'; end if;
      update percha.vales set saldo = saldo - round((x->>'monto')::numeric, 2) where id = v_vale.id;
    end if;
    insert into percha.comprobante_pagos (comprobante_id, tienda_id, medio, monto, referencia)
    values (v.id, p_tienda, x->>'medio', round((x->>'monto')::numeric, 2), nullif(trim(x->>'referencia'), ''));
    -- Un adelanto ya entró a la caja el día que se recibió.
    if v_caja is not null and x->>'medio' <> 'adelanto' then
      insert into percha.caja_movimientos (caja_id, tienda_id, tipo, medio, monto, concepto, comprobante_id)
      values (v_caja, p_tienda, 'venta', x->>'medio', round((x->>'monto')::numeric, 2), 'Venta ' || v_serie || '-' || v_num, v.id);
    end if;
  end loop;
  if v_pagado <> v.total then
    raise exception 'El cobro (S/ %) no coincide con el total (S/ %)', v_pagado, v.total using errcode = '22023', hint = 'pago'; end if;
  return v;
end $$;

create or replace function percha_privado.deshacer_venta(v percha.comprobantes) returns void language plpgsql security definer set search_path = '' as $$
declare it record; p record; v_caja uuid;
begin
  perform set_config('percha.local', coalesce(v.local_id::text, ''), true);      -- las prendas vuelven al local que las vendió
  for it in select * from percha.comprobante_items where comprobante_id = v.id and variante_id is not null loop
    perform percha_privado.mover_stock(it.variante_id, it.cantidad, 'devolucion', 'Anulación ' || v.serie || '-' || v.numero, v.id);
  end loop;
  for p in select * from percha.comprobante_pagos where comprobante_id = v.id loop
    if p.medio = 'vale' then
      update percha.vales set saldo = least(monto, saldo + p.monto) where tienda_id = v.tienda_id and codigo = upper(p.referencia);
    end if;
    -- El dinero sale de la caja donde entró, si sigue abierta.
    select m.caja_id into v_caja from percha.caja_movimientos m join percha.cajas c on c.id = m.caja_id
     where m.comprobante_id = v.id and m.tipo = 'venta' and c.cerrada_at is null limit 1;
    if v_caja is not null then
      insert into percha.caja_movimientos (caja_id, tienda_id, tipo, medio, monto, concepto, comprobante_id)
      values (v_caja, v.tienda_id, 'devolucion', p.medio, -p.monto, 'Anulación ' || v.serie || '-' || v.numero, v.id); end if;
  end loop;
  update percha.pedidos set comprobante_id = null, updated_at = now() where comprobante_id = v.id;
end $$;

create or replace function percha.ajustar_stock(p_tienda uuid, p_ajustes jsonb, p_motivo text, p_local uuid default null) returns int
language plpgsql security definer set search_path = '' as $$
declare x jsonb; v percha.variantes; n int := 0; v_local uuid; v_hay int;
begin
  perform percha_privado.exigir(p_tienda, 'admin');
  v_local := percha_privado.usar_local(p_tienda, p_local);
  if length(trim(coalesce(p_motivo, ''))) < 3 then raise exception 'Escribe el motivo del ajuste' using errcode = '22023'; end if;
  for x in select * from jsonb_array_elements(p_ajustes) loop
    select * into v from percha.variantes where id = (x->>'variante_id')::uuid and tienda_id = p_tienda for update;
    if not found then raise exception 'Una de las tallas no es de esta tienda' using errcode = '22023'; end if;
    if (x->>'stock')::int < 0 then raise exception 'El stock no puede quedar negativo' using errcode = '22023'; end if;
    v_hay := coalesce((select stock from percha.existencias where variante_id = v.id and local_id = v_local), 0);
    if (x->>'stock')::int <> v_hay then
      perform percha_privado.mover_stock(v.id, (x->>'stock')::int - v_hay, 'ajuste', trim(p_motivo), null); n := n + 1;
    end if;
  end loop;
  return n;
end $$;

create or replace function percha.ingresar_mercaderia(p_tienda uuid, p_datos jsonb, p_items jsonb) returns uuid
language plpgsql security definer set search_path = '' as $$
declare x jsonb; v percha.variantes; v_id uuid; v_uni int := 0; v_total numeric := 0; q int; c numeric;
begin
  perform percha_privado.exigir(p_tienda, 'admin');
  perform percha_privado.usar_local(p_tienda, nullif(p_datos->>'local_id', '')::uuid);
  if coalesce(jsonb_array_length(p_items), 0) = 0 then raise exception 'Agrega prendas al ingreso' using errcode = '22023'; end if;
  insert into percha.ingresos (tienda_id, proveedor, documento, nota, user_id)
  values (p_tienda, nullif(trim(p_datos->>'proveedor'), ''), nullif(trim(p_datos->>'documento'), ''), nullif(trim(p_datos->>'nota'), ''), auth.uid())
  returning id into v_id;
  for x in select * from jsonb_array_elements(p_items) loop
    q := (x->>'cantidad')::int; c := coalesce(nullif(x->>'costo', '')::numeric, 0);
    if q <= 0 or c < 0 then raise exception 'Revisa las cantidades y costos' using errcode = '22023'; end if;
    select * into v from percha.variantes where id = (x->>'variante_id')::uuid and tienda_id = p_tienda for update;
    if not found then raise exception 'Una de las tallas no es de esta tienda' using errcode = '22023'; end if;
    perform percha_privado.mover_stock(v.id, q, 'ingreso', coalesce(nullif(trim(p_datos->>'proveedor'), ''), 'Ingreso de mercadería'), v_id);
    if c > 0 then update percha.prendas set costo = c where id = v.prenda_id; end if;
    v_uni := v_uni + q; v_total := v_total + q * c;
  end loop;
  update percha.ingresos set unidades = v_uni, total = v_total where id = v_id;
  return v_id;
end $$;

create or replace function percha.abrir_caja(p_tienda uuid, p_monto numeric, p_local uuid default null) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  perform percha_privado.exigir(p_tienda);
  if p_monto is null or p_monto < 0 then raise exception 'El monto inicial no puede ser negativo' using errcode = '22023'; end if;
  insert into percha.cajas (tienda_id, user_id, monto_inicial, local_id) values (p_tienda, auth.uid(), p_monto, percha_privado.usar_local(p_tienda, p_local)) returning id into v_id;
  return v_id;
exception when unique_violation then raise exception 'Ya tienes una caja abierta' using errcode = '23505';
end $$;

create or replace function percha_privado.catalogo_web(p_tienda uuid, p_precios boolean) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', p.id, 'nombre', p.nombre, 'descripcion', p.descripcion, 'categoria_id', p.categoria_id, 'publico', p.publico, 'silueta', p.silueta, 'marca', p.marca,
      'material', p.material, 'cuidados', p.cuidados, 'precio', case when p_precios then p.precio end, 'precio_oferta', case when p_precios then p.precio_oferta end,
      'destacada', p.destacada, 'created_at', p.created_at,
      'fotos', (select coalesce(jsonb_agg(jsonb_build_object('path', f.path, 'color', f.color) order by f.orden, f.id), '[]') from percha.prenda_fotos f where f.prenda_id = p.id),
      'variantes', (select coalesce(jsonb_agg(jsonb_build_object('id', v.id, 'talla', v.talla, 'talla_orden', v.talla_orden, 'color', v.color, 'color_hex', v.color_hex, 'color_orden', v.color_orden,
                      'stock', greatest(least(percha_privado.disponible(v.id, percha_privado.local_web(p_tienda)), 10), 0)) order by v.color_orden, v.color, v.talla_orden, v.talla), '[]') from percha.variantes v where v.prenda_id = p.id and v.activa)
    ) order by p.created_at desc, p.codigo), '[]')
  from percha.prendas p where p.tienda_id = p_tienda and p.activa and p.web_estado = 'publicada'
$$;

create or replace function percha.crear_pedido(p_clave text, p_datos jsonb, p_items jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare t percha.tiendas; w percha.tienda_web; v percha.pedidos; x record; z jsonb; c percha.cupones; v_sub numeric := 0; v_desc numeric := 0; v_env numeric := 0; d numeric;
  v_tel text := regexp_replace(coalesce(p_datos->>'telefono', ''), '\D', '', 'g'); v_tdoc text := coalesce(nullif(p_datos->>'tipo_doc', ''), '0');
  v_num int; v_metodo text := p_datos->>'metodo_pago'; v_local uuid;
begin
  select * into t from percha_privado.tienda_en_linea(p_clave);
  if t.id is null then raise exception 'La tienda no está disponible' using errcode = 'P0002'; end if;
  select * into w from percha.tienda_web where tienda_id = t.id;
  if not w.mostrar_precios then raise exception 'Esta tienda atiende sus pedidos por WhatsApp' using errcode = '22023'; end if;
  if length(trim(coalesce(p_datos->>'nombre', ''))) not between 3 and 120 then raise exception 'Escribe tu nombre completo' using errcode = '22023', hint = 'nombre'; end if;
  if v_tel ~ '^519[0-9]{8}$' then v_tel := substr(v_tel, 3); end if;
  if v_tel !~ '^9[0-9]{8}$' then raise exception 'Escribe un celular de 9 dígitos' using errcode = '22023', hint = 'telefono'; end if;
  if nullif(trim(p_datos->>'correo'), '') is not null and p_datos->>'correo' !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'Revisa tu correo' using errcode = '22023', hint = 'correo'; end if;
  if v_tdoc <> '0' and not percha_privado.documento_valido(v_tdoc, p_datos->>'num_doc') then raise exception 'Revisa el número de documento' using errcode = '22023', hint = 'num_doc'; end if;
  if not coalesce((p_datos->>'acepta')::boolean, false) then
    raise exception 'Acepta el uso de tus datos para atender el pedido' using errcode = '22023', hint = 'acepta'; end if;
  if v_metodo is null or not (case v_metodo when 'yape' then w.yape is not null when 'plin' then w.plin is not null when 'transferencia' then w.cuenta_bancaria is not null
      when 'contraentrega' then w.contraentrega else false end) then raise exception 'Elige una forma de pago disponible' using errcode = '22023', hint = 'metodo_pago'; end if;

  -- Freno a pedidos masivos
  if (select count(*) from percha.pedidos where tienda_id = t.id and telefono = v_tel and estado = 'nuevo' and created_at > now() - interval '1 hour') >= 3
     or (select count(*) from percha.pedidos where tienda_id = t.id and created_at > now() - interval '1 hour') >= 120 then
    raise exception 'Hay varios pedidos sin confirmar. Escríbenos por WhatsApp para ayudarte' using errcode = '22023'; end if;
  if coalesce(jsonb_array_length(p_items), 0) not between 1 and 40 then raise exception 'Tu bolsa está vacía' using errcode = '22023'; end if;

  v_local := percha_privado.local_web(t.id);
  perform percha_privado.liberar_vencidas(t.id);
  perform pg_advisory_xact_lock(hashtext('pedido' || t.id::text));
  select coalesce(max(numero), 0) + 1 into v_num from percha.pedidos where tienda_id = t.id;
  insert into percha.pedidos (tienda_id, numero, nombre, telefono, correo, tipo_doc, num_doc, entrega, zona, direccion, distrito, referencia, metodo_pago, operacion, nota, subtotal, total, local_id, reserva_hasta)
  values (t.id, v_num, trim(p_datos->>'nombre'), v_tel, nullif(trim(p_datos->>'correo'), ''), v_tdoc, case when v_tdoc = '0' then '-' else upper(trim(p_datos->>'num_doc')) end,
    coalesce(p_datos->>'entrega', ''), null, nullif(left(trim(p_datos->>'direccion'), 200), ''), nullif(left(trim(p_datos->>'distrito'), 80), ''), nullif(left(trim(p_datos->>'referencia'), 200), ''),
    v_metodo, nullif(left(trim(p_datos->>'operacion'), 40), ''), nullif(left(trim(p_datos->>'nota'), 300), ''), 0, 0, v_local, now() + make_interval(hours => w.horas_reserva))
  returning * into v;

  for x in select va.id, va.talla, va.color, percha_privado.disponible(va.id, v_local) stock, p.nombre, coalesce(p.precio_oferta, p.precio) precio, p.activa and va.activa and p.web_estado = 'publicada' as vale, i.q
             from (select (j->>'variante_id')::uuid as vid, sum((j->>'cantidad')::int)::int as q from jsonb_array_elements(p_items) j group by 1) i
             left join percha.variantes va on va.id = i.vid and va.tienda_id = t.id left join percha.prendas p on p.id = va.prenda_id loop
    if x.id is null or not x.vale then raise exception 'Una prenda de tu bolsa ya no está disponible' using errcode = '22023', hint = 'stock'; end if;
    if x.q not between 1 and 50 then raise exception 'Revisa las cantidades' using errcode = '22023'; end if;
    if x.stock < x.q and not t.vender_sin_stock then
      raise exception 'De % talla % color % quedan % unidades', x.nombre, x.talla, x.color, greatest(x.stock, 0) using errcode = '22023', hint = 'stock'; end if;
    insert into percha.pedido_items (pedido_id, tienda_id, variante_id, descripcion, talla, color, cantidad, precio, total)
    values (v.id, t.id, x.id, x.nombre, x.talla, x.color, x.q, x.precio, x.precio * x.q);
    v_sub := v_sub + x.precio * x.q;
  end loop;

  if not percha_privado.reservar_pedido(v) then raise exception 'Alguien acaba de llevarse una de tus prendas. Revisa tu bolsa' using errcode = '22023', hint = 'stock'; end if;

  if nullif(trim(p_datos->>'cupon'), '') is not null then
    c := percha_privado.cupon_valido(t.id, p_datos->>'cupon', v_sub);
    update percha.pedido_items set descuento = round(total * c.porcentaje / 100, 2), total = total - round(total * c.porcentaje / 100, 2) where pedido_id = v.id;
    select sum(descuento) into v_desc from percha.pedido_items where pedido_id = v.id;
    update percha.cupones set usos = usos + 1 where id = c.id;
  end if;

  if v.entrega = 'envio' then
    select e into z from jsonb_array_elements(w.zonas_envio) e where e->>'nombre' = p_datos->>'zona' limit 1;
    if z is null then raise exception 'Elige la zona de envío' using errcode = '22023', hint = 'zona'; end if;
    if v.direccion is null or v.distrito is null then raise exception 'Escribe la dirección y el distrito' using errcode = '22023', hint = 'direccion'; end if;
    d := coalesce((z->>'costo')::numeric, 0);
    v_env := case when w.envio_gratis_desde is not null and v_sub - v_desc >= w.envio_gratis_desde then 0 else round(d, 2) end;
  elsif not w.recojo then raise exception 'La tienda solo hace envíos' using errcode = '22023', hint = 'zona'; end if;

  update percha.pedidos set subtotal = v_sub, descuento = v_desc, costo_envio = v_env, total = v_sub - v_desc + v_env, cupon = c.codigo, zona = z->>'nombre'
   where id = v.id returning * into v;
  return jsonb_build_object('token', v.token, 'numero', v.numero, 'total', v.total, 'reserva_hasta', v.reserva_hasta);
end $$;

create or replace function percha.pedido_publico(p_token text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v percha.pedidos; w percha.tienda_web; c percha.comprobantes; t percha.tiendas;
begin
  select * into v from percha.pedidos where token = p_token;
  if not found then return null; end if;
  select * into w from percha.tienda_web where tienda_id = v.tienda_id;
  select * into t from percha.tiendas where id = v.tienda_id;
  select * into c from percha.comprobantes where id = v.comprobante_id;
  return jsonb_build_object('numero', v.numero, 'estado', v.estado, 'nombre', split_part(v.nombre, ' ', 1), 'entrega', v.entrega, 'zona', v.zona, 'direccion', v.direccion,
    'distrito', v.distrito, 'metodo_pago', v.metodo_pago, 'operacion', v.operacion, 'subtotal', v.subtotal, 'descuento', v.descuento, 'cupon', v.cupon, 'costo_envio', v.costo_envio,
    'total', v.total, 'motivo_cancelacion', v.motivo_cancelacion, 'created_at', v.created_at, 'pagado', v.comprobante_id is not null, 'comprobante_token', c.token,
    'slug', t.slug, 'reserva_hasta', case when exists (select 1 from percha.reservas r where r.pedido_id = v.id) then v.reserva_hasta end,
    'reservado', exists (select 1 from percha.reservas r where r.pedido_id = v.id),
    'pago', case when v.comprobante_id is null and v.estado <> 'cancelado' then jsonb_build_object('titular', w.titular_pago,
        'destino', case v.metodo_pago when 'yape' then w.yape when 'plin' then w.plin when 'transferencia' then w.cuenta_bancaria end) end,
    'items', (select jsonb_agg(jsonb_build_object('descripcion', i.descripcion, 'talla', i.talla, 'color', i.color, 'cantidad', i.cantidad, 'total', i.total) order by i.descripcion, i.talla)
                from percha.pedido_items i where i.pedido_id = v.id));
end $$;

create or replace function percha.informar_pago_pedido(p_token text, p_operacion text) returns void language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos;
begin
  if length(trim(coalesce(p_operacion, ''))) not between 4 and 40 then raise exception 'Escribe el número de operación' using errcode = '22023'; end if;
  update percha.pedidos set operacion = trim(p_operacion), updated_at = now(), reserva_hasta = greatest(reserva_hasta, now() + interval '48 hours')
   where token = p_token and comprobante_id is null and estado <> 'cancelado' returning * into v;
  if not found then raise exception 'El pedido ya fue atendido' using errcode = '22023'; end if;
  -- Si la reserva ya había vencido, se vuelve a guardar lo que siga disponible.
  if not exists (select 1 from percha.reservas where pedido_id = v.id) then perform percha_privado.reservar_pedido(v); end if;
end $$;

create or replace function percha.cobrar_pedido(p_id uuid, p_datos jsonb, p_pagos jsonb) returns percha.comprobantes language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos; lineas jsonb; c percha.comprobantes;
begin
  select * into v from percha.pedidos where id = p_id for update;
  if not found then raise exception 'El pedido no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(v.tienda_id);
  if v.comprobante_id is not null then select * into c from percha.comprobantes where id = v.comprobante_id; return c; end if;
  if v.estado = 'cancelado' then raise exception 'El pedido está cancelado' using errcode = '22023'; end if;
  select jsonb_agg(jsonb_build_object('variante_id', va.id, 'prenda_id', va.prenda_id, 'codigo', va.sku, 'descripcion', i.descripcion || ' talla ' || i.talla || ' ' || lower(i.color),
      'talla', i.talla, 'color', i.color, 'cantidad', i.cantidad, 'precio', i.precio, 'descuento', i.descuento, 'costo', coalesce(p.costo, 0)) order by i.descripcion, i.talla)
    into lineas from percha.pedido_items i left join percha.variantes va on va.id = i.variante_id left join percha.prendas p on p.id = va.prenda_id where i.pedido_id = v.id;
  if v.costo_envio > 0 then
    lineas := lineas || jsonb_build_object('codigo', 'ENVIO', 'descripcion', 'Envío a domicilio' || coalesce(' ' || v.zona, ''), 'unidad', 'ZZ', 'cantidad', 1, 'precio', v.costo_envio); end if;
  delete from percha.reservas where pedido_id = v.id;            -- lo reservado pasa a vendido en la misma operación
  c := percha_privado.emitir(v.tienda_id, p_datos || jsonb_build_object('pedido_id', v.id, 'local_id', v.local_id), lineas, p_pagos);
  update percha.pedidos set comprobante_id = c.id, estado = case when estado = 'nuevo' then 'preparando' else estado end, updated_at = now() where id = v.id;
  return c;
end $$;

create or replace function percha.resumen_hoy(p_tienda uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare t percha.tiendas; v_admin boolean := percha_privado.es_admin(p_tienda);
begin
  if not percha_privado.es_miembro(p_tienda) then raise exception 'No tienes acceso a esta tienda' using errcode = '42501'; end if;
  select * into t from percha.tiendas where id = p_tienda;
  return (with docs as (select c.*, case when tipo = '07' then -1 else 1 end s from percha.comprobantes c where c.tienda_id = p_tienda and c.entorno = t.sunat_entorno
             and c.estado in ('emitido', 'aceptado', 'anulando', 'registrado') and c.fecha_emision >= percha_privado.hoy() - 13 and (v_admin or c.user_id = auth.uid()))
  select jsonb_build_object(
    'hoy', (select coalesce(sum(s * total), 0) from docs where fecha_emision = percha_privado.hoy()),
    'ventas_hoy', (select count(*) from docs where fecha_emision = percha_privado.hoy() and s = 1),
    'ayer', (select coalesce(sum(s * total), 0) from docs where fecha_emision = percha_privado.hoy() - 1),
    'dias', (select jsonb_agg(jsonb_build_object('dia', d::date, 'total', coalesce((select sum(s * total) from docs where fecha_emision = d::date), 0)) order by d)
               from generate_series((percha_privado.hoy() - 13)::timestamp, percha_privado.hoy()::timestamp, '1 day') d),
    'pedidos_nuevos', (select count(*) from percha.pedidos where tienda_id = p_tienda and estado = 'nuevo'),
    'pedidos_curso', (select count(*) from percha.pedidos where tienda_id = p_tienda and estado in ('preparando', 'listo', 'enviado')),
    'por_autorizar', (select count(*) from percha.prendas where tienda_id = p_tienda and activa and web_estado = 'pendiente'),
    'sunat', (select jsonb_build_object('por_enviar', count(*) filter (where estado = 'emitido'), 'rechazados', count(*) filter (where estado = 'rechazado' and reemplazado_por is null),
                'con_error', count(*) filter (where estado = 'emitido' and sunat_error is not null))
                from percha.comprobantes where tienda_id = p_tienda and entorno = t.sunat_entorno and tipo <> 'NV'),
    'separaciones_vencen', (select count(*) from percha.separaciones where tienda_id = p_tienda and estado = 'abierta' and vence <= percha_privado.hoy() + 2),
    'reclamos', (select count(*) from percha.reclamos where tienda_id = p_tienda and respondido_at is null),
    -- "Curva rota": la prenda se vende pero le faltan tallas
    'curvas_rotas', (select coalesce(jsonb_agg(z order by z.vendidas desc), '[]') from (
        select p.id, p.nombre, v.color, max(v.color_hex) color_hex, p.silueta,
               jsonb_agg(jsonb_build_object('talla', v.talla, 'stock', v.stock) order by v.talla_orden, v.talla) tallas,
               coalesce((select sum(i.cantidad) from percha.comprobante_items i join percha.comprobantes c on c.id = i.comprobante_id
                  where i.prenda_id = p.id and i.color = v.color and c.tipo <> '07' and c.fecha_emision > percha_privado.hoy() - 30), 0) vendidas
          from percha.variantes v join percha.prendas p on p.id = v.prenda_id
         where p.tienda_id = p_tienda and p.activa and v.activa group by p.id, p.nombre, v.color, p.silueta
        having bool_or(v.stock <= 0) and bool_or(v.stock > 0) order by vendidas desc, p.nombre limit 6) z)));
end $$;

-- ---------- Permisos ----------
-- Cierra las funciones recién creadas. Cada migración la llama al final con lo que puede usar la web pública y lo que solo usa el servidor.
create function percha_privado.cerrar_funciones(p_anon text[] default '{}', p_servidor text[] default '{}') returns void language plpgsql set search_path = '' as $$
declare f record;
begin
  for f in select p.oid::regprocedure firma, p.proname, n.nspname from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname in ('percha', 'percha_privado') and p.proacl is null loop
    execute format('revoke all on function %s from public, anon, authenticated', f.firma);
    if f.nspname = 'percha' then
      execute format('grant execute on function %s to service_role', f.firma);
      if f.proname = any (p_anon) then execute format('grant execute on function %s to anon, authenticated', f.firma);
      elsif not f.proname = any (p_servidor) then execute format('grant execute on function %s to authenticated', f.firma); end if;
    end if;
  end loop;
end $$;
select percha_privado.cerrar_funciones();
