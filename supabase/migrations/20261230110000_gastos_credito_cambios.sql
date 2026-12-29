-- =====================================================================
-- Percha · gastos y ganancia real, ventas al crédito y registro de cambios
-- =====================================================================

-- ---------- Gastos ----------
create table percha.gastos (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  local_id uuid references percha.locales (id) on delete set null,             -- vacío = de toda la tienda
  fecha date not null,
  categoria text not null check (categoria in ('alquiler', 'sueldos', 'servicios', 'movilidad', 'publicidad', 'insumos', 'impuestos', 'otros')),
  concepto text not null check (length(trim(concepto)) between 3 and 200),
  monto numeric(12,2) not null check (monto > 0),
  medio text not null check (medio in ('efectivo', 'yape', 'plin', 'tarjeta', 'transferencia')),
  caja_id uuid references percha.cajas (id) on delete set null,                -- salió del efectivo de esta caja
  user_id uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create index gastos_fecha on percha.gastos (tienda_id, fecha);

create function percha.registrar_gasto(p_tienda uuid, p_datos jsonb) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_caja uuid; m numeric := round(nullif(p_datos->>'monto', '')::numeric, 2); f date := coalesce(nullif(p_datos->>'fecha', '')::date, percha_privado.hoy()); v_local uuid := nullif(p_datos->>'local_id', '')::uuid;
begin
  perform percha_privado.exigir(p_tienda, 'admin');
  if coalesce(m, 0) <= 0 then raise exception 'Escribe el monto del gasto' using errcode = '22023'; end if;
  if length(trim(coalesce(p_datos->>'concepto', ''))) < 3 then raise exception 'Escribe en qué se gastó' using errcode = '22023'; end if;
  if f > percha_privado.hoy() + 31 or f < percha_privado.hoy() - 800 then raise exception 'Revisa la fecha' using errcode = '22023'; end if;
  if v_local is not null and not exists (select 1 from percha.locales where id = v_local and tienda_id = p_tienda) then raise exception 'Ese local no está disponible' using errcode = '22023'; end if;
  if coalesce((p_datos->>'de_caja')::boolean, false) then
    if p_datos->>'medio' <> 'efectivo' then raise exception 'De la caja solo sale efectivo' using errcode = '22023'; end if;
    v_caja := percha_privado.caja_abierta(p_tienda);
    if v_caja is null then raise exception 'Abre tu caja primero' using errcode = '22023', hint = 'caja'; end if;
    if m > percha_privado.efectivo_en_caja(v_caja) then raise exception 'No hay tanto efectivo en la caja' using errcode = '22023'; end if;
    insert into percha.caja_movimientos (caja_id, tienda_id, tipo, medio, monto, concepto) values (v_caja, p_tienda, 'egreso', 'efectivo', -m, 'Gasto: ' || trim(p_datos->>'concepto'));
  end if;
  insert into percha.gastos (tienda_id, local_id, fecha, categoria, concepto, monto, medio, caja_id, user_id)
  values (p_tienda, v_local, f, coalesce(p_datos->>'categoria', 'otros'), trim(p_datos->>'concepto'), m, coalesce(p_datos->>'medio', 'efectivo'), v_caja, auth.uid()) returning id into v_id;
  return v_id;
exception when check_violation then raise exception 'Elige la categoría y cómo se pagó' using errcode = '22023';
end $$;

create function percha.borrar_gasto(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
declare g percha.gastos;
begin
  select * into g from percha.gastos where id = p_id for update;
  if not found then raise exception 'El gasto no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(g.tienda_id, 'admin');
  if g.caja_id is not null then
    if not exists (select 1 from percha.cajas where id = g.caja_id and cerrada_at is null) then raise exception 'Salió de una caja que ya se cerró: no se puede borrar' using errcode = '22023'; end if;
    insert into percha.caja_movimientos (caja_id, tienda_id, tipo, medio, monto, concepto) values (g.caja_id, g.tienda_id, 'ingreso', 'efectivo', g.monto, 'Gasto anulado: ' || g.concepto);
  end if;
  delete from percha.gastos where id = p_id;
end $$;

-- ---------- Ventas al crédito ----------
alter table percha.comprobante_pagos drop constraint comprobante_pagos_medio_check, add constraint comprobante_pagos_medio_check check (medio in ('efectivo', 'yape', 'plin', 'tarjeta', 'transferencia', 'vale', 'adelanto', 'credito'));
alter table percha.caja_movimientos drop constraint caja_movimientos_tipo_check, add constraint caja_movimientos_tipo_check check (tipo in ('venta', 'ingreso', 'egreso', 'devolucion', 'adelanto', 'cobranza'));
alter table percha.tiendas add column credito_vendedor boolean not null default false;
grant update (credito_vendedor) on percha.tiendas to authenticated;

create table percha.creditos (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  comprobante_id uuid not null unique references percha.comprobantes (id) on delete cascade,
  cliente_id uuid references percha.clientes (id) on delete set null,
  nombre text not null, telefono text,
  monto numeric(12,2) not null check (monto > 0),
  pagado numeric(12,2) not null default 0, descontado numeric(12,2) not null default 0,
  estado text not null default 'abierto' check (estado in ('abierto', 'pagado', 'anulado')),
  vale text,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  check (pagado + descontado <= monto)
);
create index creditos_abiertos on percha.creditos (tienda_id) where estado = 'abierto';
create table percha.credito_cuotas (
  credito_id uuid not null references percha.creditos (id) on delete cascade,
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  numero int not null, monto numeric(12,2) not null check (monto > 0), vence date not null,
  primary key (credito_id, numero)
);
create table percha.credito_abonos (
  id uuid primary key default gen_random_uuid(),
  credito_id uuid not null references percha.creditos (id) on delete cascade,
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  medio text not null check (medio in ('efectivo', 'yape', 'plin', 'tarjeta', 'transferencia', 'vale')),
  monto numeric(12,2) not null check (monto > 0), referencia text check (length(referencia) <= 60),
  user_id uuid references auth.users (id) on delete set null, created_at timestamptz not null default now()
);
create index credito_abonos_de on percha.credito_abonos (credito_id);

create function percha_privado.cerrar_si_pagado(p_id uuid) returns void language sql security definer set search_path = '' as $$
  update percha.creditos set estado = 'pagado', updated_at = now() where id = p_id and estado = 'abierto' and pagado + descontado >= monto $$;
-- Cuánto debía estar pagado a hoy y no lo está. Los pagos cubren primero la cuota más antigua.
create function percha_privado.vencido(k percha.creditos) returns numeric language sql stable security definer set search_path = '' as $$
  select greatest(coalesce((select sum(q.monto) from percha.credito_cuotas q where q.credito_id = k.id and q.vence < percha_privado.hoy()), 0) - k.pagado - k.descontado, 0) $$;

create function percha_privado.abrir_credito(v percha.comprobantes, p_monto numeric, p_cuotas jsonb, p_telefono text) returns void language plpgsql security definer set search_path = '' as $$
declare v_id uuid; x jsonb; n int := 0; suma numeric := 0; antes date := v.fecha_emision; f date;
begin
  if percha_privado.rol(v.tienda_id) = 'vendedor' and not (select credito_vendedor from percha.tiendas where id = v.tienda_id) then raise exception 'Solo un administrador vende al crédito' using errcode = '42501'; end if;
  if v.cliente_tipo_doc = '0' then raise exception 'Para vender al crédito registra el documento del cliente' using errcode = '22023', hint = 'cliente'; end if;
  if coalesce(jsonb_array_length(p_cuotas), 0) not between 1 and 36 then raise exception 'Indica las cuotas' using errcode = '22023'; end if;
  insert into percha.creditos (tienda_id, comprobante_id, cliente_id, nombre, telefono, monto) values (v.tienda_id, v.id, v.cliente_id, v.cliente_nombre,
    coalesce(nullif(trim(p_telefono), ''), (select telefono from percha.clientes where id = v.cliente_id)), p_monto) returning id into v_id;
  for x in select * from jsonb_array_elements(p_cuotas) loop
    n := n + 1; f := (x->>'vence')::date;
    if f is null or f <= antes or f > v.fecha_emision + 1100 then raise exception 'Cada cuota vence después de la anterior' using errcode = '22023'; end if;
    if round((x->>'monto')::numeric, 2) <= 0 then raise exception 'Revisa el monto de las cuotas' using errcode = '22023'; end if;
    insert into percha.credito_cuotas values (v_id, v.tienda_id, n, round((x->>'monto')::numeric, 2), f);
    suma := suma + round((x->>'monto')::numeric, 2); antes := f;
  end loop;
  if suma <> p_monto then raise exception 'Las cuotas suman S/ % y el crédito es S/ %', suma, p_monto using errcode = '22023'; end if;
end $$;

-- La venta se anuló: se borra la deuda. Lo que ya había pagado queda en un vale.
create function percha_privado.anular_credito(v percha.comprobantes) returns void language plpgsql security definer set search_path = '' as $$
declare k percha.creditos; v_vale text;
begin
  select * into k from percha.creditos where comprobante_id = v.id and estado <> 'anulado' for update;
  if not found then return; end if;
  if k.pagado > 0 then
    v_vale := 'V' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 7));
    insert into percha.vales (tienda_id, codigo, monto, saldo) values (k.tienda_id, v_vale, k.pagado, k.pagado);
  end if;
  update percha.creditos set estado = 'anulado', vale = v_vale, updated_at = now() where id = k.id;
end $$;

create function percha.abonar_credito(p_id uuid, p_pagos jsonb) returns percha.creditos language plpgsql security definer set search_path = '' as $$
declare k percha.creditos; c percha.comprobantes; x jsonb; m numeric; v_caja uuid; v_vale percha.vales; suma numeric := 0;
begin
  select * into k from percha.creditos where id = p_id for update;
  if not found then raise exception 'La deuda no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(k.tienda_id);
  if k.estado <> 'abierto' then raise exception 'Esta deuda ya está %', k.estado using errcode = '22023'; end if;
  select * into c from percha.comprobantes where id = k.comprobante_id;
  v_caja := percha_privado.caja_abierta(k.tienda_id);
  for x in select * from jsonb_array_elements(coalesce(p_pagos, '[]')) loop
    m := round((x->>'monto')::numeric, 2);
    if m <= 0 then continue; end if;
    if x->>'medio' not in ('efectivo', 'yape', 'plin', 'tarjeta', 'transferencia', 'vale') then raise exception 'Elige cómo paga' using errcode = '22023'; end if;
    if x->>'medio' = 'efectivo' and v_caja is null then raise exception 'Abre tu caja para cobrar en efectivo' using errcode = '22023', hint = 'caja'; end if;
    if x->>'medio' = 'vale' then
      select * into v_vale from percha.vales where tienda_id = k.tienda_id and codigo = upper(trim(x->>'referencia')) for update;
      if not found then raise exception 'El vale % no existe', x->>'referencia' using errcode = '22023'; end if;
      if v_vale.saldo < m then raise exception 'Al vale % le quedan S/ %', v_vale.codigo, v_vale.saldo using errcode = '22023'; end if;
      update percha.vales set saldo = saldo - m where id = v_vale.id;
    end if;
    insert into percha.credito_abonos (credito_id, tienda_id, medio, monto, referencia, user_id) values (k.id, k.tienda_id, x->>'medio', m, nullif(trim(x->>'referencia'), ''), auth.uid());
    if v_caja is not null then insert into percha.caja_movimientos (caja_id, tienda_id, tipo, medio, monto, concepto, comprobante_id) values (v_caja, k.tienda_id, 'cobranza', x->>'medio', m, 'Cobro de ' || c.serie || '-' || c.numero, null); end if;
    suma := suma + m;
  end loop;
  if suma <= 0 then raise exception 'Escribe cuánto paga' using errcode = '22023'; end if;
  if suma > k.monto - k.pagado - k.descontado then raise exception 'Solo debe S/ %', k.monto - k.pagado - k.descontado using errcode = '22023', hint = 'pago'; end if;
  update percha.creditos set pagado = pagado + suma, updated_at = now() where id = k.id;
  perform percha_privado.cerrar_si_pagado(k.id);
  select * into k from percha.creditos where id = p_id;
  return k;
end $$;

-- ---------- Registro de cambios ----------
create table percha.cambios (
  id bigint generated always as identity primary key,
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  user_id uuid references auth.users (id) on delete set null,
  quien text not null,
  sobre text not null check (sobre in ('prenda', 'stock', 'venta', 'separacion', 'gasto', 'tienda', 'web', 'equipo', 'caja')),
  titulo text not null,
  antes jsonb, despues jsonb,
  created_at timestamptz not null default now()
);
create index cambios_tienda on percha.cambios (tienda_id, id desc);

create function percha_privado.anotar(p_tienda uuid, p_sobre text, p_titulo text, p_antes jsonb default null, p_despues jsonb default null) returns void language sql security definer set search_path = '' as $$
  insert into percha.cambios (tienda_id, user_id, quien, sobre, titulo, antes, despues)
  select p_tienda, auth.uid(), coalesce((select nombre from percha.miembros where tienda_id = p_tienda and user_id = auth.uid()), case when auth.uid() is null then 'Sistema' else 'Plataforma' end), p_sobre, p_titulo, p_antes, p_despues
   where exists (select 1 from percha.tiendas where id = p_tienda) $$;

-- tg_argv: de qué trata, y las columnas que interesan. Solo guarda las que cambiaron.
create function percha_privado.vigilar() returns trigger language plpgsql security definer set search_path = '' as $$
declare a jsonb := '{}'; d jsonb := '{}'; vj jsonb := to_jsonb(old); nj jsonb := to_jsonb(new); k text; i int; v_tienda uuid; v_titulo text;
begin
  for i in 1 .. tg_nargs - 1 loop
    k := tg_argv[i];
    if vj->k is distinct from nj->k then a := a || jsonb_build_object(k, vj->k); d := d || jsonb_build_object(k, nj->k); end if;
  end loop;
  if d = '{}' then return null; end if;
  v_tienda := case when tg_table_name = 'tiendas' then (nj->>'id')::uuid else (nj->>'tienda_id')::uuid end;
  v_titulo := case tg_table_name when 'prendas' then nj->>'nombre' when 'tiendas' then 'Datos de la tienda' when 'tienda_web' then 'Página web' when 'miembros' then nj->>'nombre' when 'series' then 'Serie ' || (nj->>'serie') when 'locales' then nj->>'nombre' else tg_table_name end;
  perform percha_privado.anotar(v_tienda, tg_argv[0], v_titulo, a, d);
  return null;
end $$;
create trigger prendas_vigilar after update on percha.prendas for each row execute function percha_privado.vigilar('prenda', 'nombre', 'precio', 'precio_oferta', 'costo', 'activa', 'web_estado');
create trigger tiendas_vigilar after update on percha.tiendas for each row execute function percha_privado.vigilar('tienda', 'nombre', 'slug', 'ruc', 'razon_social', 'direccion', 'sunat_entorno', 'afectacion_igv', 'vender_sin_stock', 'descuento_max_vendedor', 'credito_vendedor', 'activa');
create trigger web_vigilar after update on percha.tienda_web for each row execute function percha_privado.vigilar('web', 'en_linea', 'yape', 'plin', 'titular_pago', 'cuenta_bancaria', 'whatsapp', 'contraentrega', 'mostrar_precios', 'horas_reserva');
create trigger miembros_vigilar after update on percha.miembros for each row execute function percha_privado.vigilar('equipo', 'nombre', 'rol', 'activo');
create trigger locales_vigilar after update on percha.locales for each row execute function percha_privado.vigilar('tienda', 'nombre', 'direccion', 'codigo_sunat', 'activo');

create function percha_privado.vigilar_hechos() returns trigger language plpgsql security definer set search_path = '' as $$
declare p record;
begin
  if tg_table_name = 'movimientos_stock' then
    if new.tipo not in ('ajuste', 'traslado') then return null; end if;
    select pr.nombre, v.talla, v.color into p from percha.variantes v join percha.prendas pr on pr.id = v.prenda_id where v.id = new.variante_id;
    perform percha_privado.anotar(new.tienda_id, 'stock', p.nombre || ', talla ' || p.talla || ' ' || lower(p.color), jsonb_build_object('stock', new.saldo - new.cantidad), jsonb_build_object('stock', new.saldo, 'motivo', case new.tipo when 'traslado' then 'Traslado. ' else '' end || coalesce(new.detalle, '')));
  elsif tg_table_name = 'comprobantes' then
    if tg_op = 'INSERT' then
      if new.tipo = '07' then perform percha_privado.anotar(new.tienda_id, 'venta', 'Nota de crédito ' || new.serie || '-' || new.numero || ' por S/ ' || new.total, null, jsonb_build_object('motivo', new.motivo, 'de', new.ref_serie || '-' || new.ref_numero)); end if;
    elsif new.estado in ('anulado', 'anulando') and old.estado not in ('anulado', 'anulando') then
      perform percha_privado.anotar(new.tienda_id, 'venta', 'Anulación de ' || new.serie || '-' || new.numero || ' por S/ ' || new.total, jsonb_build_object('estado', old.estado), jsonb_build_object('estado', new.estado, 'motivo', new.motivo));
    end if;
  elsif tg_table_name = 'separaciones' then
    if new.estado = 'cancelada' and old.estado <> 'cancelada' then perform percha_privado.anotar(new.tienda_id, 'separacion', 'Separación ' || new.numero || ' cancelada', null, jsonb_build_object('motivo', new.motivo, 'adelanto', new.pagado)); end if;
  elsif tg_table_name = 'gastos' then
    perform percha_privado.anotar(old.tienda_id, 'gasto', 'Gasto borrado: ' || old.concepto, jsonb_build_object('monto', old.monto, 'fecha', old.fecha), null);
  elsif tg_table_name = 'miembros' then
    perform percha_privado.anotar(new.tienda_id, 'equipo', new.nombre, null, jsonb_build_object('rol', new.rol, 'correo', new.correo));
  elsif tg_table_name = 'cajas' then
    if new.cerrada_at is not null and old.cerrada_at is null and new.contado is distinct from new.esperado then
      perform percha_privado.anotar(new.tienda_id, 'caja', 'Caja cerrada con diferencia', jsonb_build_object('esperado', new.esperado), jsonb_build_object('contado', new.contado, 'nota', new.nota)); end if;
  end if;
  return null;
end $$;
create trigger movimientos_vigilar after insert on percha.movimientos_stock for each row execute function percha_privado.vigilar_hechos();
create trigger comprobantes_vigilar after insert or update of estado on percha.comprobantes for each row execute function percha_privado.vigilar_hechos();
create trigger separaciones_vigilar after update of estado on percha.separaciones for each row execute function percha_privado.vigilar_hechos();
create trigger gastos_vigilar after delete on percha.gastos for each row execute function percha_privado.vigilar_hechos();
create trigger miembros_altas after insert on percha.miembros for each row execute function percha_privado.vigilar_hechos();
create trigger cajas_vigilar after update of cerrada_at on percha.cajas for each row execute function percha_privado.vigilar_hechos();
-- Se conserva un año.
select cron.schedule('percha-cambios', '17 8 * * 0', $c$delete from percha.cambios where created_at < now() - interval '1 year'$c$);

do $$ declare t text; begin
  foreach t in array array['gastos', 'creditos', 'credito_cuotas', 'credito_abonos', 'cambios'] loop
    execute format('alter table percha.%I enable row level security', t);
    execute format('revoke all on percha.%I from anon, authenticated', t);
    execute format('grant select on percha.%I to authenticated', t);
    execute format('grant all on percha.%I to service_role', t);
    execute format('create policy leer on percha.%I for select to authenticated using (percha_privado.%s(tienda_id))', t, case when t in ('gastos', 'cambios') then 'es_admin' else 'es_miembro' end);
  end loop;
end $$;

-- ---------- Funciones que ahora saben de crédito, gastos y locales ----------
drop function percha.reporte(uuid, date, date);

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
    if x->>'medio' = 'credito' then perform percha_privado.abrir_credito(v, round((x->>'monto')::numeric, 2), x->'cuotas', c->>'telefono'); end if;
    insert into percha.comprobante_pagos (comprobante_id, tienda_id, medio, monto, referencia)
    values (v.id, p_tienda, x->>'medio', round((x->>'monto')::numeric, 2), nullif(trim(x->>'referencia'), ''));
    -- Un adelanto ya entró a la caja el día que se recibió, y lo que va al crédito entrará cuando se cobre.
    if v_caja is not null and x->>'medio' not in ('adelanto', 'credito') then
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
  perform percha_privado.anular_credito(v);
  update percha.pedidos set comprobante_id = null, updated_at = now() where comprobante_id = v.id;
end $$;

create or replace function percha.emitir_nota_credito(p_comprobante uuid, p_motivo_codigo text, p_motivo text, p_items jsonb, p_reembolso text, p_devolver_stock boolean default true)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare o percha.comprobantes; v percha.comprobantes; it percha.comprobante_items; v_serie text; v_num int; n int := 0; q int; v_imp numeric; v_icb numeric; v_caja uuid;
  v_ahora timestamp := now() at time zone 'America/Lima'; v_vale text; v_quita jsonb := '{}';
begin
  select * into o from percha.comprobantes where id = p_comprobante for update;
  if not found then raise exception 'El comprobante no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(o.tienda_id);
  if o.tipo not in ('01', '03') then raise exception 'Solo se devuelve sobre boletas y facturas' using errcode = '22023'; end if;
  if o.estado not in ('emitido', 'aceptado') then raise exception 'El comprobante está %: no admite nota de crédito', o.estado using errcode = '22023'; end if;
  if o.entorno <> (select sunat_entorno from percha.tiendas where id = o.tienda_id) then
    raise exception 'El comprobante es del entorno de pruebas' using errcode = '22023'; end if;
  if p_motivo_codigo not in ('01', '06', '07') then raise exception 'Motivo no válido' using errcode = '22023'; end if;
  if length(trim(coalesce(p_motivo, ''))) < 3 then raise exception 'Escribe el motivo' using errcode = '22023'; end if;
  if p_reembolso not in ('efectivo', 'yape', 'plin', 'tarjeta', 'transferencia', 'vale', 'credito') then raise exception 'Elige cómo se devuelve el dinero' using errcode = '22023'; end if;
  v_caja := percha_privado.caja_abierta(o.tienda_id);
  if p_reembolso = 'efectivo' and v_caja is null then raise exception 'Abre tu caja para devolver efectivo' using errcode = '22023', hint = 'caja'; end if;

  select s.serie, s.numero into v_serie, v_num from percha_privado.siguiente_numero(o.tienda_id, o.entorno, '07', o.tipo) s;
  insert into percha.comprobantes (tienda_id, entorno, tipo, serie, numero, fecha_emision, hora_emision, estado, cliente_id, cliente_tipo_doc, cliente_num_doc,
      cliente_nombre, cliente_direccion, total, ref_id, ref_tipo, ref_serie, ref_numero, motivo_codigo, motivo, user_id)
  values (o.tienda_id, o.entorno, '07', v_serie, v_num, v_ahora::date, v_ahora::time, 'emitido', o.cliente_id, o.cliente_tipo_doc, o.cliente_num_doc,
      o.cliente_nombre, o.cliente_direccion, 1, o.id, o.tipo, o.serie, o.numero, p_motivo_codigo, trim(p_motivo), auth.uid())
  returning * into v;

  for it in select * from percha.comprobante_items where comprobante_id = o.id order by orden for update loop
    if p_items is null then q := it.cantidad - it.devuelto;
    else select sum((x->>'cantidad')::int) into q from jsonb_array_elements(p_items) x where (x->>'item_id')::uuid = it.id; end if;
    if coalesce(q, 0) <= 0 then continue; end if;
    if q > it.cantidad - it.devuelto then
      raise exception 'De "%" solo quedan % por devolver', it.descripcion, it.cantidad - it.devuelto using errcode = '22023'; end if;
    v_icb := case when it.icbper_cantidad > 0 then round(it.icbper * q / it.cantidad, 2) else 0 end;
    -- La última unidad se lleva el redondeo: la suma de las notas nunca supera la venta.
    v_imp := case when q = it.cantidad - it.devuelto then it.total - it.devuelto_monto - v_icb else round((it.total - it.icbper) * q / it.cantidad, 2) end;
    n := n + 1;
    perform percha_privado.agregar_linea(v, n, jsonb_build_object('variante_id', it.variante_id, 'prenda_id', it.prenda_id, 'codigo', it.codigo, 'descripcion', it.descripcion,
      'talla', it.talla, 'color', it.color, 'unidad', it.unidad, 'cantidad', q, 'precio', it.precio, 'importe', v_imp,
      'icbper_cantidad', case when it.icbper_cantidad > 0 then q else 0 end, 'icbper', v_icb, 'costo', it.costo_unitario, 'item_ref', it.id), it.afectacion);
    update percha.comprobante_items set devuelto = devuelto + q, devuelto_monto = devuelto_monto + v_imp + v_icb where id = it.id;
    if p_devolver_stock and it.variante_id is not null then
      perform percha_privado.mover_stock(it.variante_id, q, 'devolucion', v_serie || '-' || v_num, v.id); end if;
  end loop;
  if n = 0 then raise exception 'No queda nada por devolver en este comprobante' using errcode = '22023'; end if;
  perform percha_privado.totalizar(v.id);
  select * into v from percha.comprobantes where id = v.id;
  update percha.comprobantes set acreditado = acreditado + v.total where id = o.id;

  if p_reembolso = 'credito' then       -- se descuenta de lo que todavía debe
    update percha.creditos set descontado = descontado + v.total, updated_at = now() where comprobante_id = o.id and estado = 'abierto' and monto - pagado - descontado >= v.total;
    if not found then raise exception 'El cliente debe menos que eso: devuelve con otro medio o en partes' using errcode = '22023'; end if;
    perform percha_privado.cerrar_si_pagado(id) from percha.creditos where comprobante_id = o.id;
  elsif p_reembolso = 'vale' then
    loop
      v_vale := 'V' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 7));
      exit when not exists (select 1 from percha.vales where tienda_id = o.tienda_id and codigo = v_vale);
    end loop;
    insert into percha.vales (tienda_id, codigo, monto, saldo, comprobante_id) values (o.tienda_id, v_vale, v.total, v.total, v.id);
  else
    if p_reembolso = 'efectivo' and v.total > percha_privado.efectivo_en_caja(v_caja) then
      raise exception 'No hay tanto efectivo en la caja: devuelve con un vale u otro medio' using errcode = '22023'; end if;
    if v_caja is not null then
      insert into percha.caja_movimientos (caja_id, tienda_id, tipo, medio, monto, concepto, comprobante_id)
      values (v_caja, o.tienda_id, 'devolucion', p_reembolso, -v.total, 'Devolución ' || v_serie || '-' || v_num, v.id); end if;
  end if;
  insert into percha.comprobante_pagos (comprobante_id, tienda_id, medio, monto, referencia) values (v.id, o.tienda_id, p_reembolso, v.total, v_vale);
  return jsonb_build_object('comprobante', to_jsonb(v), 'vale', v_vale);
end $$;

create or replace function percha_privado.payload_sunat(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v percha.comprobantes; t percha.tiendas; u percha.ubigeos; r percha.comprobantes; k percha.creditos;
begin
  select * into v from percha.comprobantes where id = p_id;
  if not found then raise exception 'El comprobante no existe' using errcode = 'P0002'; end if;
  if v.tipo = 'NV' then raise exception 'La nota de venta es interna: no se envía a SUNAT' using errcode = '22023'; end if;
  if v.estado <> 'emitido' then raise exception 'El comprobante ya está %', v.estado using errcode = '22023'; end if;
  if v.tipo = '07' then
    select * into r from percha.comprobantes where id = v.ref_id;
    if r.estado = 'emitido' then raise exception 'Primero SUNAT debe aceptar %-%', r.serie, r.numero using errcode = '22023'; end if;
    if r.estado = 'rechazado' then raise exception 'SUNAT rechazó %-%: su nota de crédito no se puede enviar', r.serie, r.numero using errcode = '22023'; end if;
  end if;
  select * into t from percha.tiendas where id = v.tienda_id;
  select * into u from percha.ubigeos where codigo = t.ubigeo;
  if v.tipo = '01' then select * into k from percha.creditos where comprobante_id = v.id; end if;
  return jsonb_build_object('entorno', v.entorno, 'tienda_id', v.tienda_id,
    'emisor', jsonb_build_object('ruc', t.ruc, 'razon_social', coalesce(t.razon_social, t.nombre), 'nombre_comercial', t.nombre, 'direccion', coalesce(t.direccion, '-'), 'cod_local', coalesce((select l.codigo_sunat from percha.locales l where l.id = v.local_id), '0000'),
      'ubigeo', coalesce(t.ubigeo, '150101'), 'departamento', coalesce(u.departamento, 'LIMA'), 'provincia', coalesce(u.provincia, 'LIMA'), 'distrito', coalesce(u.distrito, 'LIMA')),
    'comprobante', jsonb_build_object('tipo', v.tipo, 'serie', v.serie, 'numero', v.numero, 'fecha_emision', v.fecha_emision::text || 'T' || v.hora_emision::text || '-05:00',
      'moneda', 'PEN', 'forma_pago', case when k.id is null then 'contado' else 'credito' end, 'tipo_operacion', '0101',
      'cliente', jsonb_build_object('tipo_doc', v.cliente_tipo_doc, 'num_doc', v.cliente_num_doc, 'razon_social', upper(v.cliente_nombre), 'direccion', v.cliente_direccion),
      'ref', case when v.ref_id is not null then jsonb_build_object('tipo', v.ref_tipo, 'serie', v.ref_serie, 'numero', v.ref_numero) end,
      'motivo_codigo', v.motivo_codigo, 'motivo_descripcion', v.motivo, 'cuotas', (select coalesce(jsonb_agg(jsonb_build_object('monto', q.monto, 'fecha_vencimiento', q.vence::text || 'T12:00:00-05:00') order by q.numero), '[]') from percha.credito_cuotas q where q.credito_id = k.id),
      'items', (select jsonb_agg(jsonb_build_object('codigo', i.codigo, 'descripcion', i.descripcion, 'unidad', i.unidad, 'cantidad', i.cantidad, 'valor_unitario', i.valor_unitario,
          'precio_unitario', i.precio_unitario, 'valor_venta', i.valor_venta, 'igv', i.igv, 'afectacion_igv', i.afectacion, 'icbper_cantidad', i.icbper_cantidad, 'icbper', i.icbper,
          'total_impuestos', i.igv + i.icbper) order by i.orden) from percha.comprobante_items i where i.comprobante_id = v.id),
      'totales', jsonb_build_object('total_gravado', v.total_gravado, 'total_exonerado', v.total_exonerado, 'total_inafecto', 0, 'total_gratuito', 0, 'total_exportacion', 0,
          'total_igv', v.total_igv, 'total_igv_gratuito', 0, 'total_isc', 0, 'total_icbper', v.total_icbper, 'total', v.total, 'total_pagar', coalesce(k.monto, v.total))));
end $$;

create or replace function percha.reporte(p_tienda uuid, p_desde date, p_hasta date, p_local uuid default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_ent text; r jsonb; v_dias int := p_hasta - p_desde + 1;
begin
  if not percha_privado.es_admin(p_tienda) then raise exception 'Los reportes son para el dueño o un administrador' using errcode = '42501'; end if;
  if p_hasta < p_desde or v_dias > 800 then raise exception 'Revisa las fechas' using errcode = '22023'; end if;
  select sunat_entorno into v_ent from percha.tiendas where id = p_tienda;
  with docs as (
    select c.*, case when c.tipo = '07' then -1 else 1 end as s from percha.comprobantes c
     where c.tienda_id = p_tienda and c.entorno = v_ent and c.estado in ('emitido', 'aceptado', 'anulando', 'registrado')
       and (p_local is null or c.local_id = p_local) and c.fecha_emision between p_desde - v_dias and p_hasta),
  act as (select * from docs where fecha_emision >= p_desde),
  gas as (select * from percha.gastos where tienda_id = p_tienda and fecha between p_desde and p_hasta and (p_local is null or local_id = p_local)),
  its as (select i.*, a.s, a.user_id as vendedor from percha.comprobante_items i join act a on a.id = i.comprobante_id)
  select jsonb_build_object(
    'ventas', (select coalesce(sum(s * total), 0) from act),
    'ventas_antes', (select coalesce(sum(s * total), 0) from docs where fecha_emision < p_desde),
    'comprobantes', (select count(*) from act where s = 1),
    'comprobantes_antes', (select count(*) from docs where fecha_emision < p_desde and s = 1),
    'igv', (select coalesce(sum(s * total_igv), 0) from act),
    'gastos', (select coalesce(sum(monto), 0) from gas),
    'por_gasto', (select coalesce(jsonb_agg(jsonb_build_object('nombre', categoria, 'total', t) order by t desc), '[]') from (select categoria, sum(monto) t from gas group by 1) z),
    'por_cobrar', (select coalesce(sum(k.monto - k.pagado - k.descontado), 0) from percha.creditos k where k.tienda_id = p_tienda and k.estado = 'abierto'),
    'por_local', (select coalesce(jsonb_agg(jsonb_build_object('nombre', n, 'total', t) order by t desc), '[]') from (select coalesce(l.nombre, 'Sin local') n, sum(a.s * a.total) t from act a left join percha.locales l on l.id = a.local_id group by 1) z),
    'devoluciones', (select coalesce(sum(total), 0) from act where s = -1),
    'unidades', (select coalesce(sum(s * cantidad), 0) from its where variante_id is not null),
    'costo', (select coalesce(sum(s * cantidad * costo_unitario), 0) from its),
    'sin_igv', (select coalesce(sum(s * valor_venta), 0) from its),
    'por_dia', (select coalesce(jsonb_agg(jsonb_build_object('dia', d::date, 'total', coalesce((select sum(s * total) from act where fecha_emision = d::date), 0)) order by d), '[]')
                  from generate_series(p_desde::timestamp, p_hasta::timestamp, '1 day') d),
    'por_medio', (select coalesce(jsonb_agg(jsonb_build_object('nombre', medio, 'total', t) order by t desc), '[]')
                    from (select p.medio, sum(a.s * p.monto) t from percha.comprobante_pagos p join act a on a.id = p.comprobante_id group by 1) z),
    'por_prenda', (select coalesce(jsonb_agg(jsonb_build_object('nombre', nombre, 'unidades', u, 'total', t, 'costo', c) order by u desc, t desc), '[]')
                     from (select p.nombre, sum(i.s * i.cantidad) u, sum(i.s * i.total) t, sum(i.s * i.cantidad * i.costo_unitario) c
                             from its i join percha.prendas p on p.id = i.prenda_id group by p.id, p.nombre order by 2 desc limit 30) z),
    'por_talla', (select coalesce(jsonb_agg(jsonb_build_object('nombre', talla, 'unidades', u) order by u desc), '[]')
                    from (select talla, sum(s * cantidad) u from its where talla is not null group by 1 order by 2 desc limit 14) z),
    'por_color', (select coalesce(jsonb_agg(jsonb_build_object('nombre', color, 'unidades', u) order by u desc), '[]')
                    from (select color, sum(s * cantidad) u from its where color is not null group by 1 order by 2 desc limit 12) z),
    'por_categoria', (select coalesce(jsonb_agg(jsonb_build_object('nombre', n, 'total', t) order by t desc), '[]')
                    from (select coalesce(k.nombre, 'Sin categoría') n, sum(i.s * i.total) t from its i join percha.prendas p on p.id = i.prenda_id
                            left join percha.categorias k on k.id = p.categoria_id group by 1) z),
    'por_vendedor', (select coalesce(jsonb_agg(jsonb_build_object('nombre', n, 'total', t, 'ventas', q) order by t desc), '[]')
                    from (select coalesce(m.nombre, 'Sin asignar') n, sum(a.s * a.total) t, count(*) filter (where a.s = 1) q from act a
                            left join percha.miembros m on m.user_id = a.user_id and m.tienda_id = p_tienda group by 1) z)
  ) into r;
  return r;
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
    'cuotas_vencidas', (select count(*) from percha.creditos k where k.tienda_id = p_tienda and k.estado = 'abierto' and percha_privado.vencido(k) > 0),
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

create or replace function percha_privado.comprobante_json(v percha.comprobantes) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'comprobante', to_jsonb(v) - array['clave', 'user_id', 'sunat_reclamado_at', 'sunat_intentos', 'sunat_proximo', 'sunat_error', 'cliente_id', 'pedido_id'],
    'items', (select jsonb_agg(to_jsonb(i) - array['costo_unitario'] order by i.orden) from percha.comprobante_items i where i.comprobante_id = v.id),
    'pagos', (select coalesce(jsonb_agg(jsonb_build_object('medio', p.medio, 'monto', p.monto, 'referencia', p.referencia)), '[]') from percha.comprobante_pagos p where p.comprobante_id = v.id),
    'credito', (select jsonb_build_object('monto', k.monto, 'cuotas', (select jsonb_agg(jsonb_build_object('monto', q.monto, 'vence', q.vence) order by q.numero) from percha.credito_cuotas q where q.credito_id = k.id)) from percha.creditos k where k.comprobante_id = v.id),
    'emisor', (select jsonb_build_object('nombre', t.nombre, 'ruc', coalesce(t.ruc, case when v.entorno = 'beta' then '20000000001' end), 'razon_social', coalesce(t.razon_social, t.nombre),
        'direccion', t.direccion, 'distrito', u.distrito, 'provincia', u.provincia, 'departamento', u.departamento, 'telefono', t.telefono, 'correo', t.correo,
        'pie', t.pie_comprobante, 'logo_path', w.logo_path, 'slug', t.slug, 'whatsapp', w.whatsapp)
       from percha.tiendas t join percha.tienda_web w on w.tienda_id = t.id left join percha.ubigeos u on u.codigo = t.ubigeo where t.id = v.tienda_id))
$$;

-- Si SUNAT lo rechaza y se vuelve a emitir, la deuda sigue al comprobante nuevo.
create function percha_privado.credito_sigue() returns trigger language plpgsql security definer set search_path = '' as $$
begin update percha.creditos set comprobante_id = new.reemplazado_por, updated_at = now() where comprobante_id = new.id; return null; end $$;
create trigger comprobantes_credito after update of reemplazado_por on percha.comprobantes for each row when (new.reemplazado_por is not null) execute function percha_privado.credito_sigue();

select percha_privado.cerrar_funciones();
