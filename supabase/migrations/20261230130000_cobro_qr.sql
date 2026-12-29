-- =====================================================================
-- Percha · cobrar con QR de Yape y Plin, y confirmar el pago desde el celular de la tienda
-- La app Percha Cobros lee en el celular los avisos de pago y manda solo monto, quién pagó y código. Aquí se busca qué cobro es:
-- el monto tiene que ser exacto; el nombre NO es requisito, porque puede yapear otra persona. Solo sirve para desempatar.
-- =====================================================================
alter table percha.tienda_web add column yape_qr text check (length(yape_qr) <= 300), add column plin_qr text check (length(plin_qr) <= 300), add column aprueba_solo boolean not null default true;
grant update (yape_qr, plin_qr, aprueba_solo) on percha.tienda_web to authenticated;
alter table percha.pedidos add column paga text check (length(paga) <= 80),       -- quién dijo el cliente que va a yapear
  add column pago_at timestamptz, add column pago_de text, add column pago_aviso text;   -- pago confirmado por el celular, quién pagó y qué falta para el comprobante

create table percha.telefonos_pago (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  nombre text not null check (length(trim(nombre)) between 2 and 40),
  codigo_hash bytea, codigo_vence timestamptz,       -- para vincularlo una sola vez
  llave_hash bytea unique,                           -- la llave solo la tiene el celular
  modelo text, activo boolean not null default true,
  vinculado_at timestamptz, visto_at timestamptz,
  created_at timestamptz not null default now()
);
create table percha.pagos_recibidos (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  telefono_id uuid references percha.telefonos_pago (id) on delete set null,
  clave text not null,
  app text not null check (app in ('yape', 'plin')),
  monto numeric(12,2) not null check (monto > 0),
  nombre text not null default '', codigo text,
  recibido_at timestamptz not null,
  estado text not null default 'por_asignar' check (estado in ('por_asignar', 'asignado', 'descartado')),
  motivo text, sugerido_id uuid references percha.pedidos (id) on delete set null, varios boolean not null default false,
  pedido_id uuid references percha.pedidos (id) on delete set null,
  created_at timestamptz not null default now(),
  unique (telefono_id, clave)
);
create index pagos_recibidos_tienda on percha.pagos_recibidos (tienda_id, recibido_at desc);
-- Un cobro del mostrador esperando que llegue el dinero.
create table percha.cobros_espera (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  user_id uuid references auth.users (id) on delete cascade,
  monto numeric(12,2) not null check (monto > 0),
  estado text not null default 'esperando' check (estado in ('esperando', 'pagado', 'cancelado')),
  pago_id uuid references percha.pagos_recibidos (id) on delete set null,
  created_at timestamptz not null default now()
);
create index cobros_espera_vivos on percha.cobros_espera (tienda_id, monto) where estado = 'esperando';

do $$ declare t text; begin
  foreach t in array array['telefonos_pago', 'pagos_recibidos', 'cobros_espera'] loop
    execute format('alter table percha.%I enable row level security', t);
    execute format('revoke all on percha.%I from anon, authenticated', t);
    execute format('grant all on percha.%I to service_role', t);
    execute format('create policy leer on percha.%I for select to authenticated using (percha_privado.es_admin(tienda_id))', t);
  end loop;
end $$;
-- Al celular del dueño también le yapean sus amigos: esa lista la ve solo la administración, y las llaves nadie.
grant select (id, tienda_id, nombre, modelo, activo, vinculado_at, visto_at, codigo_vence, created_at) on percha.telefonos_pago to authenticated;
grant select on percha.pagos_recibidos to authenticated;

-- ---------- Qué cobro es ----------
-- Cuántas palabras del nombre coinciden. Yape abrevia los apellidos ("Lidia Cas*").
create function percha_privado.nombre_parecido(a text, b text) returns int language sql immutable security definer set search_path = '' as $$
  select count(*)::int from (select distinct x from regexp_split_to_table(regexp_replace(lower(extensions.unaccent(coalesce(a, ''))), '[^a-z ]', '', 'g'), ' +') x where length(x) >= 3) p
   where exists (select 1 from regexp_split_to_table(regexp_replace(lower(extensions.unaccent(coalesce(b, ''))), '[^a-z ]', '', 'g'), ' +') y where length(y) >= 3 and (starts_with(y, p.x) or starts_with(p.x, y))) $$;

create function percha_privado.cobrar_pedido(p_id uuid, p_datos jsonb, p_pagos jsonb) returns percha.comprobantes language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos; lineas jsonb; c percha.comprobantes;
begin
  select * into v from percha.pedidos where id = p_id for update;
  if not found then raise exception 'El pedido no existe' using errcode = 'P0002'; end if;
  if v.comprobante_id is not null then select * into c from percha.comprobantes where id = v.comprobante_id; return c; end if;
  if v.estado = 'cancelado' then raise exception 'El pedido está cancelado' using errcode = '22023'; end if;
  select jsonb_agg(jsonb_build_object('variante_id', va.id, 'prenda_id', va.prenda_id, 'codigo', va.sku, 'descripcion', i.descripcion || ' talla ' || i.talla || ' ' || lower(i.color),
      'talla', i.talla, 'color', i.color, 'cantidad', i.cantidad, 'precio', i.precio, 'descuento', i.descuento, 'costo', coalesce(p.costo, 0)) order by i.descripcion, i.talla)
    into lineas from percha.pedido_items i left join percha.variantes va on va.id = i.variante_id left join percha.prendas p on p.id = va.prenda_id where i.pedido_id = v.id;
  if v.costo_envio > 0 then
    lineas := lineas || jsonb_build_object('codigo', 'ENVIO', 'descripcion', 'Envío a domicilio' || coalesce(' ' || v.zona, ''), 'unidad', 'ZZ', 'cantidad', 1, 'precio', v.costo_envio); end if;
  delete from percha.reservas where pedido_id = v.id;            -- lo reservado pasa a vendido en la misma operación
  c := percha_privado.emitir(v.tienda_id, p_datos || jsonb_build_object('pedido_id', v.id, 'local_id', v.local_id), lineas, p_pagos);
  update percha.pedidos set pago_aviso = null, comprobante_id = c.id, estado = case when estado = 'nuevo' then 'preparando' else estado end, updated_at = now() where id = v.id;
  return c;
end $$;
create or replace function percha.cobrar_pedido(p_id uuid, p_datos jsonb, p_pagos jsonb) returns percha.comprobantes language plpgsql security definer set search_path = '' as $$
declare v_tienda uuid;
begin
  select tienda_id into v_tienda from percha.pedidos where id = p_id;
  if v_tienda is null then raise exception 'El pedido no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(v_tienda);
  return percha_privado.cobrar_pedido(p_id, p_datos, p_pagos);
end $$;

-- El dinero ya llegó: se marca pagado aunque el comprobante no se pueda emitir todavía (se dice qué falta).
create function percha_privado.confirmar_pago(p_pago uuid, p_pedido uuid) returns void language plpgsql security definer set search_path = '' as $$
declare g percha.pagos_recibidos; v percha.pedidos; t percha.tiendas; v_ref text;
begin
  select * into v from percha.pedidos where id = p_pedido for update;
  select * into g from percha.pagos_recibidos where id = p_pago;
  if v.comprobante_id is not null or v.pago_at is not null then raise exception 'Ese pedido ya está pagado' using errcode = '22023'; end if;
  if v.estado = 'cancelado' then raise exception 'Ese pedido está cancelado' using errcode = '22023'; end if;
  select * into t from percha.tiendas where id = v.tienda_id;
  v_ref := left(concat_ws(', ', nullif(g.nombre, ''), 'cód. ' || g.codigo), 60);
  update percha.pagos_recibidos set estado = 'asignado', pedido_id = v.id, sugerido_id = null, varios = false, motivo = null where id = g.id;
  update percha.pedidos set pago_at = g.recibido_at, pago_de = nullif(g.nombre, ''), operacion = coalesce(operacion, left(g.codigo, 40)), updated_at = now() where id = v.id;
  if v.tipo_doc = '6' then
    update percha.pedidos set pago_aviso = 'Pidió factura: revisa la razón social y emítela' where id = v.id;
    return;
  end if;
  begin
    if not exists (select 1 from percha.reservas where pedido_id = v.id) and not percha_privado.reservar_pedido(v) then raise exception 'Ya no hay stock de todas las prendas'; end if;
    perform percha_privado.cobrar_pedido(v.id, jsonb_build_object('tipo', case when t.ruc is null and t.dni is not null then 'NV' else '03' end,
      'cliente', case when v.tipo_doc = '0' then jsonb_build_object('tipo_doc', '0') else jsonb_build_object('tipo_doc', v.tipo_doc, 'num_doc', v.num_doc, 'nombre', v.nombre, 'telefono', v.telefono) end),
      jsonb_build_array(jsonb_build_object('medio', g.app, 'monto', v.total, 'referencia', v_ref)));
  exception when others then
    update percha.pedidos set pago_aviso = left(sqlerrm, 200) where id = v.id;
  end;
end $$;

create function percha_privado.emparejar(p_pago uuid) returns void language plpgsql security definer set search_path = '' as $$
declare g percha.pagos_recibidos; c record; a record; n int := 0; v_solo boolean;
begin
  select * into g from percha.pagos_recibidos where id = p_pago and estado = 'por_asignar' for update;
  if not found then return; end if;
  for c in
    select * from (
      select 'pedido' as tipo, p.id,
          case when g.codigo is not null and (regexp_replace(coalesce(p.operacion, ''), '\D', '', 'g') = g.codigo) then 100 else 0 end
          + case greatest(percha_privado.nombre_parecido(g.nombre, p.nombre), percha_privado.nombre_parecido(g.nombre, p.paga)) when 0 then 0 when 1 then 20 else 50 end
          + case when p.operacion is not null then 15 else 0 end + case when p.created_at > g.recibido_at - interval '1 hour' then 10 else 0 end as puntos
        from percha.pedidos p where p.tienda_id = g.tienda_id and p.comprobante_id is null and p.pago_at is null and p.estado <> 'cancelado' and p.metodo_pago in ('yape', 'plin')
         and p.total = g.monto and p.created_at between g.recibido_at - interval '3 days' and g.recibido_at + interval '10 minutes'
      union all
      select 'mostrador', e.id, 40 from percha.cobros_espera e where e.tienda_id = g.tienda_id and e.estado = 'esperando' and e.monto = g.monto and e.created_at between g.recibido_at - interval '15 minutes' and g.recibido_at + interval '3 minutes') z
     order by puntos desc, id
  loop
    n := n + 1;
    if n = 1 then a := c; elsif n = 2 and a.puntos - c.puntos < 20 then n := 99; exit; else exit; end if;
  end loop;
  if n = 0 then
    update percha.pagos_recibidos set motivo = 'Nadie tiene pendiente ese monto', sugerido_id = null, varios = false where id = g.id;
  elsif n = 99 then
    update percha.pagos_recibidos set motivo = 'Hay más de un cobro por ese monto: elige de quién es', sugerido_id = null, varios = true where id = g.id;
  elsif a.tipo = 'mostrador' then
    update percha.cobros_espera set estado = 'pagado', pago_id = g.id where id = a.id;
    update percha.pagos_recibidos set estado = 'asignado', motivo = 'Cobro en el mostrador', sugerido_id = null, varios = false where id = g.id;
  else
    select aprueba_solo into v_solo from percha.tienda_web where tienda_id = g.tienda_id;
    if v_solo then perform percha_privado.confirmar_pago(g.id, a.id);
    else update percha.pagos_recibidos set motivo = 'Confirma este pago', sugerido_id = a.id, varios = false where id = g.id; end if;
  end if;
end $$;

-- ---------- El celular ----------
create function percha.vincular_telefono(p_tienda uuid, p_nombre text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_cod text := ''; b bytea := sha256(convert_to(percha_privado.token(), 'utf8')); i int; v_vence timestamptz := now() + interval '15 minutes';
begin
  perform percha_privado.exigir(p_tienda, 'admin');
  if length(trim(coalesce(p_nombre, ''))) not between 2 and 40 then raise exception 'Ponle un nombre al celular' using errcode = '22023'; end if;
  if (select count(*) from percha.telefonos_pago where tienda_id = p_tienda and activo) >= 10 then raise exception 'Llegaste al máximo de celulares: quita uno' using errcode = '22023'; end if;
  delete from percha.telefonos_pago where tienda_id = p_tienda and vinculado_at is null;
  for i in 0 .. 7 loop v_cod := v_cod || substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', 1 + get_byte(b, i) % 32, 1); end loop;
  insert into percha.telefonos_pago (tienda_id, nombre, codigo_hash, codigo_vence) values (p_tienda, trim(p_nombre), sha256(convert_to(v_cod, 'utf8')), v_vence) returning id into v_id;
  return jsonb_build_object('id', v_id, 'codigo', v_cod, 'vence', v_vence);
end $$;
create function percha.quitar_telefono(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
declare v_tienda uuid;
begin
  select tienda_id into v_tienda from percha.telefonos_pago where id = p_id;
  if v_tienda is null then raise exception 'El celular no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(v_tienda, 'admin');
  delete from percha.telefonos_pago where id = p_id;
end $$;
-- Las dos que llama la app. Sin la llave correcta no hacen nada.
create function percha.telefono_vincular(p_codigo text, p_modelo text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare f percha.telefonos_pago; v_llave text := percha_privado.token();
begin
  select * into f from percha.telefonos_pago where codigo_hash = sha256(convert_to(upper(regexp_replace(coalesce(p_codigo, ''), '[^A-Za-z0-9]', '', 'g')), 'utf8')) and codigo_vence > now() and vinculado_at is null for update;
  if not found then perform pg_sleep(1); raise exception 'El código no existe o ya venció. Pide otro en Percha' using errcode = '22023'; end if;
  update percha.telefonos_pago set llave_hash = sha256(convert_to(v_llave, 'utf8')), codigo_hash = null, codigo_vence = null, vinculado_at = now(), visto_at = now(), modelo = left(p_modelo, 60) where id = f.id;
  return jsonb_build_object('llave', v_llave, 'tienda', (select nombre from percha.tiendas where id = f.tienda_id), 'nombre', f.nombre);
end $$;
-- p_pagos: [{clave, app, monto, nombre, codigo, fecha}]. Vacío = solo avisa que sigue encendido.
create function percha.telefono_pagos(p_llave text, p_pagos jsonb default '[]') returns jsonb language plpgsql security definer set search_path = '' as $$
declare f percha.telefonos_pago; x jsonb; v_id uuid; v_fecha timestamptz; res jsonb := '[]'; g percha.pagos_recibidos;
begin
  select * into f from percha.telefonos_pago where llave_hash = sha256(convert_to(coalesce(p_llave, ''), 'utf8')) and activo;
  if not found then raise exception 'Este celular ya no está vinculado' using errcode = '42501', hint = 'vincular'; end if;
  update percha.telefonos_pago set visto_at = now() where id = f.id;
  if coalesce(jsonb_array_length(p_pagos), 0) > 50 then raise exception 'Demasiados pagos juntos' using errcode = '22023'; end if;
  for x in select * from jsonb_array_elements(coalesce(p_pagos, '[]')) loop
    v_fecha := coalesce((x->>'fecha')::timestamptz, now());
    if v_fecha > now() or v_fecha < now() - interval '7 days' then v_fecha := now(); end if;      -- el reloj del celular puede estar mal
    if (x->>'monto')::numeric is null or (x->>'monto')::numeric not between 0.01 and 50000 or x->>'app' not in ('yape', 'plin') or coalesce(x->>'clave', '') = '' then continue; end if;
    v_id := null;
    -- El mismo aviso puede llegar dos veces: misma billetera, monto, nombre y código en un día es el mismo pago.
    select * into g from percha.pagos_recibidos where tienda_id = f.tienda_id and ((telefono_id = f.id and clave = left(x->>'clave', 80))
       or (nullif(x->>'codigo', '') is not null and codigo = x->>'codigo' and app = x->>'app' and monto = round((x->>'monto')::numeric, 2) and nombre = left(coalesce(trim(x->>'nombre'), ''), 80) and recibido_at > v_fecha - interval '1 day')) limit 1;
    if not found then
      insert into percha.pagos_recibidos (tienda_id, telefono_id, clave, app, monto, nombre, codigo, recibido_at)
      values (f.tienda_id, f.id, left(x->>'clave', 80), x->>'app', round((x->>'monto')::numeric, 2), left(coalesce(trim(x->>'nombre'), ''), 80), nullif(left(regexp_replace(coalesce(x->>'codigo', ''), '\D', '', 'g'), 12), ''), v_fecha) returning id into v_id;
      perform percha_privado.emparejar(v_id);
      select * into g from percha.pagos_recibidos where id = v_id;
    end if;
    res := res || jsonb_build_object('clave', x->>'clave', 'estado', g.estado, 'detalle', coalesce(g.motivo, (select 'Pedido ' || numero from percha.pedidos where id = g.pedido_id)));
  end loop;
  return res;
end $$;

-- ---------- La tienda ----------
create function percha.asignar_pago(p_id uuid, p_pedido uuid) returns void language plpgsql security definer set search_path = '' as $$
declare g percha.pagos_recibidos;
begin
  select * into g from percha.pagos_recibidos where id = p_id for update;
  if not found then raise exception 'El pago no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(g.tienda_id, 'admin');
  if g.estado = 'asignado' then raise exception 'Ese pago ya se usó' using errcode = '22023'; end if;
  if not exists (select 1 from percha.pedidos where id = p_pedido and tienda_id = g.tienda_id) then raise exception 'El pedido no existe' using errcode = 'P0002'; end if;
  if (select total from percha.pedidos where id = p_pedido) <> g.monto then raise exception 'El pago es de S/ % y el pedido de S/ %', g.monto, (select total from percha.pedidos where id = p_pedido) using errcode = '22023'; end if;
  perform percha_privado.confirmar_pago(p_id, p_pedido);
end $$;
create function percha.descartar_pago(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
declare v_tienda uuid;
begin
  select tienda_id into v_tienda from percha.pagos_recibidos where id = p_id and estado = 'por_asignar';
  if v_tienda is null then raise exception 'Ese pago ya se usó' using errcode = '22023'; end if;
  perform percha_privado.exigir(v_tienda, 'admin');
  update percha.pagos_recibidos set estado = 'descartado', motivo = 'No era de la tienda', sugerido_id = null, varios = false where id = p_id;
end $$;
create function percha.esperar_pago(p_tienda uuid, p_monto numeric) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid; r record;
begin
  perform percha_privado.exigir(p_tienda);
  if coalesce(p_monto, 0) <= 0 then raise exception 'Escribe el monto' using errcode = '22023'; end if;
  update percha.cobros_espera set estado = 'cancelado' where tienda_id = p_tienda and estado = 'esperando' and (user_id = auth.uid() or created_at < now() - interval '15 minutes');
  insert into percha.cobros_espera (tienda_id, user_id, monto) values (p_tienda, auth.uid(), round(p_monto, 2)) returning id into v_id;
  -- Quizá el cliente yapeó antes de que se abriera el QR.
  for r in select id from percha.pagos_recibidos where tienda_id = p_tienda and estado = 'por_asignar' and monto = round(p_monto, 2) and recibido_at > now() - interval '3 minutes' order by recibido_at loop perform percha_privado.emparejar(r.id); end loop;
  return v_id;
end $$;
create function percha.ver_espera(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare e percha.cobros_espera; g percha.pagos_recibidos;
begin
  select * into e from percha.cobros_espera where id = p_id;
  if not found or not percha_privado.es_miembro(e.tienda_id) then return null; end if;
  select * into g from percha.pagos_recibidos where id = e.pago_id;
  return jsonb_build_object('estado', e.estado, 'app', g.app, 'nombre', g.nombre, 'codigo', g.codigo);
end $$;
create function percha.cancelar_espera(p_id uuid) returns void language sql security definer set search_path = '' as $$
  update percha.cobros_espera set estado = 'cancelado' where id = p_id and estado = 'esperando' and percha_privado.es_miembro(tienda_id) $$;
-- Para el mostrador: si hay un celular escuchando.
create function percha.hay_telefono(p_tienda uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select percha_privado.es_miembro(p_tienda) and exists (select 1 from percha.telefonos_pago where tienda_id = p_tienda and activo and visto_at > now() - interval '2 hours') $$;

-- El cliente dice quién pagó o el código, y se vuelve a buscar su pago.
drop function percha.informar_pago_pedido(text, text);
create function percha.informar_pago_pedido(p_token text, p_operacion text, p_paga text default null) returns void language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos; r record;
begin
  if length(trim(coalesce(p_operacion, ''))) not between 3 and 40 then raise exception 'Escribe el número de operación o el código de seguridad' using errcode = '22023'; end if;
  update percha.pedidos set operacion = trim(p_operacion), paga = coalesce(nullif(left(trim(p_paga), 80), ''), paga), updated_at = now(), reserva_hasta = greatest(reserva_hasta, now() + interval '48 hours')
   where token = p_token and comprobante_id is null and estado <> 'cancelado' returning * into v;
  if not found then raise exception 'El pedido ya fue atendido' using errcode = '22023'; end if;
  -- Si la reserva ya había vencido, se vuelve a guardar lo que siga disponible.
  if not exists (select 1 from percha.reservas where pedido_id = v.id) then perform percha_privado.reservar_pedido(v); end if;
  for r in select id from percha.pagos_recibidos where tienda_id = v.tienda_id and estado = 'por_asignar' and monto = v.total and recibido_at > now() - interval '1 day' order by recibido_at loop perform percha_privado.emparejar(r.id); end loop;
end $$;
-- Lo que no era de la tienda no se guarda más de una semana.
select cron.schedule('percha-pagos', '41 * * * *', $c$delete from percha.pagos_recibidos where estado <> 'asignado' and created_at < now() - interval '7 days'; delete from percha.cobros_espera where created_at < now() - interval '1 day'$c$);

create or replace function percha_privado.liberar_vencidas(p_tienda uuid default null) returns int language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  delete from percha.reservas r using percha.pedidos p where p.id = r.pedido_id and p.estado = 'nuevo' and p.pago_at is null and p.reserva_hasta < now() and (p_tienda is null or p.tienda_id = p_tienda);
  get diagnostics n = row_count; return n;
end $$;

create or replace function percha.crear_pedido(p_clave text, p_datos jsonb, p_items jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare t percha.tiendas; w percha.tienda_web; v percha.pedidos; x record; z jsonb; c percha.cupones; v_sub numeric := 0; v_desc numeric := 0; v_env numeric := 0; d numeric;
  v_tel text := regexp_replace(coalesce(p_datos->>'telefono', ''), '\D', '', 'g'); v_tdoc text := coalesce(nullif(p_datos->>'tipo_doc', ''), '0');
  v_num int; v_metodo text := p_datos->>'metodo_pago'; v_local uuid; v_promo text;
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

  -- Promociones, con las mismas cuentas que vio el cliente en su bolsa.
  for x in select (j->>'variante_id')::uuid vid, (j->>'promo')::numeric promo, j->>'promo_nombre' nombre from jsonb_array_elements(percha_privado.con_promos(t.id, 'web',
      (select jsonb_agg(jsonb_build_object('variante_id', variante_id, 'cantidad', cantidad)) from percha.pedido_items where pedido_id = v.id))) j where j ? 'promo' loop
    update percha.pedido_items set descuento = x.promo, total = total - x.promo where pedido_id = v.id and variante_id = x.vid;
    v_promo := concat_ws(', ', v_promo, case when position(x.nombre in coalesce(v_promo, '')) = 0 then x.nombre end);
  end loop;
  select coalesce(sum(descuento), 0) into v_desc from percha.pedido_items where pedido_id = v.id;

  if nullif(trim(p_datos->>'cupon'), '') is not null then
    c := percha_privado.cupon_valido(t.id, p_datos->>'cupon', v_sub);
    update percha.pedido_items set descuento = round(total * c.porcentaje / 100, 2), total = total - round(total * c.porcentaje / 100, 2) where pedido_id = v.id and descuento = 0;   -- el cupón no se suma a una promoción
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

  update percha.pedidos set subtotal = v_sub, descuento = v_desc, costo_envio = v_env, total = v_sub - v_desc + v_env, cupon = c.codigo, promocion = nullif(v_promo, ''), paga = nullif(left(trim(p_datos->>'paga'), 80), ''), zona = z->>'nombre'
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
    'distrito', v.distrito, 'metodo_pago', v.metodo_pago, 'operacion', v.operacion, 'subtotal', v.subtotal, 'descuento', v.descuento, 'cupon', v.cupon, 'promocion', v.promocion, 'costo_envio', v.costo_envio,
    'total', v.total, 'motivo_cancelacion', v.motivo_cancelacion, 'created_at', v.created_at, 'pagado', v.comprobante_id is not null or v.pago_at is not null, 'paga', v.paga,
    'automatico', v.metodo_pago in ('yape', 'plin') and w.aprueba_solo and exists (select 1 from percha.telefonos_pago f where f.tienda_id = v.tienda_id and f.activo and f.visto_at > now() - interval '2 hours'), 'comprobante_token', c.token,
    'slug', t.slug, 'reserva_hasta', case when exists (select 1 from percha.reservas r where r.pedido_id = v.id) then v.reserva_hasta end,
    'reservado', exists (select 1 from percha.reservas r where r.pedido_id = v.id),
    'pago', case when v.comprobante_id is null and v.pago_at is null and v.estado <> 'cancelado' then jsonb_build_object('titular', w.titular_pago, 'qr', case v.metodo_pago when 'yape' then w.yape_qr when 'plin' then w.plin_qr end,
        'destino', case v.metodo_pago when 'yape' then w.yape when 'plin' then w.plin when 'transferencia' then w.cuenta_bancaria end) end,
    'items', (select jsonb_agg(jsonb_build_object('descripcion', i.descripcion, 'talla', i.talla, 'color', i.color, 'cantidad', i.cantidad, 'total', i.total) order by i.descripcion, i.talla)
                from percha.pedido_items i where i.pedido_id = v.id));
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
    'pagos_por_asignar', (select count(*) from percha.pagos_recibidos where v_admin and tienda_id = p_tienda and estado = 'por_asignar' and (sugerido_id is not null or varios)),
    'facturas_por_emitir', (select count(*) from percha.pedidos where tienda_id = p_tienda and pago_at is not null and comprobante_id is null and estado <> 'cancelado'),
    'telefonos_caidos', (select count(*) from percha.telefonos_pago where v_admin and tienda_id = p_tienda and activo and visto_at < now() - interval '2 hours'),
    'avisos_listos', (select count(*) from percha.avisos a join percha.variantes va on va.id = a.variante_id where a.tienda_id = p_tienda and a.avisado_at is null and va.stock - va.reservado > 0),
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

select percha_privado.cerrar_funciones(array['informar_pago_pedido', 'telefono_vincular', 'telefono_pagos']);
