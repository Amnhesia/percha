-- =====================================================================
-- Percha · envíos por Shalom, a la agencia que elija el comprador
-- Shalom no ofrece una API pública. Su web publica la lista de agencias en un archivo abierto (shalom.com.pe/data/agencias):
-- se copia una vez al día. El envío se registra en Shalom como siempre, y la tienda anota aquí el número de orden, el código
-- y la clave de recojo. El rastreo automático no se usa: Shalom lo protege con un captcha.
-- =====================================================================
create table percha.agencias (
  id int primary key,
  nombre text not null, direccion text not null, departamento text not null, provincia text not null, distrito text not null,
  ubigeo text, lat double precision, lng double precision, horario text,
  activa boolean not null default true, visto_at timestamptz not null default now()
);
alter table percha.agencias enable row level security;
revoke all on percha.agencias from anon, authenticated;
grant all on percha.agencias to service_role;

create table percha_privado.agencias_estado (uno boolean primary key default true check (uno), version text, leida_at timestamptz, intento_at timestamptz);
insert into percha_privado.agencias_estado default values;

alter table percha.tienda_web add column shalom boolean not null default false,
  add column shalom_costo numeric(10,2) check (shalom_costo between 0 and 999),          -- vacío: el comprador le paga el envío a Shalom al recoger
  add column shalom_plazo text check (length(shalom_plazo) <= 60);
grant update (shalom, shalom_costo, shalom_plazo) on percha.tienda_web to authenticated;

alter table percha.pedidos add column courier text check (courier = 'shalom'), add column agencia jsonb, add column flete_destino boolean not null default false,
  add column recibe_nombre text, add column recibe_doc text,
  add column envio_orden text, add column envio_codigo text, add column envio_clave text, add column envio_at timestamptz, add column envio_llego_at timestamptz,
  add constraint pedidos_courier check (courier is null or (entrega = 'envio' and agencia is not null and recibe_nombre is not null and recibe_doc is not null));

-- ---------- Agencias ----------
-- Lista compacta para buscar en el celular del comprador sin volver a consultar.
create function percha.agencias_envio() returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_array(id, nombre, direccion, distrito, provincia, departamento, lat, lng, horario) order by departamento, provincia, distrito, nombre), '[]') from percha.agencias where activa $$;

-- Una lectura al día. Mientras la lista esté vacía se puede insistir cada minuto.
create function percha.agencias_turno() returns jsonb language plpgsql security definer set search_path = '' as $$
declare v percha_privado.agencias_estado;
begin
  update percha_privado.agencias_estado set intento_at = now()
   where intento_at is null or intento_at < now() - (case when exists (select 1 from percha.agencias where activa) then interval '20 hours' else interval '1 minute' end) returning * into v;
  return jsonb_build_object('turno', v.uno is not null, 'version', v.version);
end $$;

-- Si Shalom cambia su archivo y llega incompleto, se conserva la lista anterior.
create function percha.agencias_guardar(p_version text, p_lista jsonb) returns int language plpgsql security definer set search_path = '' as $$
declare n int := coalesce(jsonb_array_length(p_lista), 0); v_antes int;
begin
  if p_lista is null then update percha_privado.agencias_estado set leida_at = now() where uno; return null; end if;          -- no cambió
  select count(*) into v_antes from percha.agencias where activa;
  if n < 100 or n < v_antes * 0.6 then raise exception 'La lista llegó incompleta: % agencias, antes %', n, v_antes using errcode = '22023'; end if;
  insert into percha.agencias as a (id, nombre, direccion, departamento, provincia, distrito, ubigeo, lat, lng, horario)
    select distinct on (x.id) x.id, left(x.nombre, 120), left(x.direccion, 300), left(x.departamento, 60), left(x.provincia, 60), left(x.distrito, 60), x.ubigeo, x.lat, x.lng, left(x.horario, 200)
      from jsonb_to_recordset(p_lista) x(id int, nombre text, direccion text, departamento text, provincia text, distrito text, ubigeo text, lat float8, lng float8, horario text)
  on conflict (id) do update set nombre = excluded.nombre, direccion = excluded.direccion, departamento = excluded.departamento, provincia = excluded.provincia, distrito = excluded.distrito,
    ubigeo = excluded.ubigeo, lat = excluded.lat, lng = excluded.lng, horario = excluded.horario, activa = true, visto_at = now();
  update percha.agencias set activa = false where activa and id not in (select (x->>'id')::int from jsonb_array_elements(p_lista) x);
  update percha_privado.agencias_estado set version = p_version, leida_at = now() where uno;
  return n;
end $$;

create function percha_privado.despertar_agencias() returns void language plpgsql security definer set search_path = '' as $$
declare v_url text;
begin
  select valor into v_url from percha_privado.ajustes where clave = 'url_funciones';
  if v_url is null or not exists (select 1 from percha.tienda_web where shalom) then return; end if;
  perform net.http_post(url := v_url || '/functions/v1/percha-agencias', body := '{}'::jsonb, timeout_milliseconds := 5000);
end $$;
select cron.schedule('percha-agencias', '13 9 * * *', 'select percha_privado.despertar_agencias()');

-- La agencia queda copiada en el pedido: si Shalom la muda después, se sabe a cuál se envió.
create function percha_privado.agencia_elegida(p_datos jsonb) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare a percha.agencias;
begin
  select * into a from percha.agencias where id = case when p_datos->>'agencia_id' ~ '^[0-9]{1,8}$' then (p_datos->>'agencia_id')::int end and activa;
  if found then return jsonb_build_object('id', a.id, 'nombre', a.nombre, 'direccion', a.direccion, 'distrito', a.distrito, 'provincia', a.provincia, 'departamento', a.departamento, 'ubigeo', a.ubigeo, 'lat', a.lat, 'lng', a.lng, 'horario', a.horario); end if;
  -- Sin la lista de Shalom, el comprador la escribe.
  if exists (select 1 from percha.agencias where activa) or length(trim(coalesce(p_datos->>'agencia', ''))) < 5 then raise exception 'Elige la agencia de Shalom donde recogerás' using errcode = '22023', hint = 'zona'; end if;
  return jsonb_build_object('nombre', left(trim(p_datos->>'agencia'), 150));
end $$;

-- ---------- Pedidos ----------
create or replace function percha.crear_pedido(p_clave text, p_datos jsonb, p_items jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare t percha.tiendas; w percha.tienda_web; v percha.pedidos; x record; z jsonb; c percha.cupones; v_sub numeric := 0; v_desc numeric := 0; v_env numeric := 0; d numeric;
  v_tel text := regexp_replace(coalesce(p_datos->>'telefono', ''), '\D', '', 'g'); v_tdoc text := coalesce(nullif(p_datos->>'tipo_doc', ''), '0');
  v_num int; v_metodo text := p_datos->>'metodo_pago'; v_local uuid; v_promo text;
  v_shalom boolean := p_datos->>'entrega' = 'envio' and p_datos->>'courier' = 'shalom'; v_recibe text := regexp_replace(trim(coalesce(p_datos->>'recibe_nombre', '')), '\s+', ' ', 'g'); v_rdoc text := upper(regexp_replace(coalesce(p_datos->>'recibe_doc', ''), '\s', '', 'g')); v_ag jsonb;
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
      when 'contraentrega' then w.contraentrega when 'en_linea' then exists (select 1 from percha.pasarelas g where g.tienda_id = t.id and g.activa) else false end) then raise exception 'Elige una forma de pago disponible' using errcode = '22023', hint = 'metodo_pago'; end if;

  if v_shalom then
    if not w.shalom then raise exception 'La tienda no envía por Shalom' using errcode = '22023', hint = 'zona'; end if;
    if v_metodo = 'contraentrega' then raise exception 'Los envíos por Shalom se pagan antes de salir. Elige otra forma de pago' using errcode = '22023', hint = 'metodo_pago'; end if;
    v_ag := percha_privado.agencia_elegida(p_datos);
    if length(v_recibe) not between 5 and 120 or v_recibe !~ ' ' then raise exception 'Escribe el nombre y los apellidos de quien recoge, como en su documento' using errcode = '22023', hint = 'recibe_nombre'; end if;
    if v_rdoc !~ '^([0-9]{8}|[A-Z0-9]{9,12})$' then raise exception 'Escribe el documento de quien recoge: Shalom lo pide para entregar' using errcode = '22023', hint = 'recibe_doc'; end if;
  end if;
  if v_metodo = 'en_linea' and nullif(trim(p_datos->>'correo'), '') is null then raise exception 'Escribe tu correo: ahí te llega la constancia del pago' using errcode = '22023', hint = 'correo'; end if;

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

  if v_shalom then
    z := jsonb_build_object('nombre', 'Shalom');
    v_env := case when w.shalom_costo is null or (w.envio_gratis_desde is not null and v_sub - v_desc >= w.envio_gratis_desde) then 0 else w.shalom_costo end;
    update percha.pedidos set courier = 'shalom', agencia = v_ag, recibe_nombre = v_recibe, recibe_doc = v_rdoc, flete_destino = w.shalom_costo is null, referencia = null,
        direccion = left('Agencia ' || (v_ag->>'nombre') || coalesce(', ' || (v_ag->>'direccion'), ''), 200), distrito = left(concat_ws(', ', v_ag->>'distrito', nullif(v_ag->>'provincia', v_ag->>'distrito'), nullif(v_ag->>'departamento', v_ag->>'provincia')), 80)
     where id = v.id;
  elsif v.entrega = 'envio' then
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

create or replace function percha_privado.cobrar_pedido(p_id uuid, p_datos jsonb, p_pagos jsonb) returns percha.comprobantes language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos; lineas jsonb; c percha.comprobantes; v_partes jsonb;
begin
  select * into v from percha.pedidos where id = p_id for update;
  if not found then raise exception 'El pedido no existe' using errcode = 'P0002'; end if;
  if v.comprobante_id is not null then select * into c from percha.comprobantes where id = v.comprobante_id; return c; end if;
  if v.estado = 'cancelado' then raise exception 'El pedido está cancelado' using errcode = '22023'; end if;
  if v.pagado >= v.total then p_pagos := '[]'; end if;                 -- ya está todo recibido: no se cobra otra vez
  p_pagos := coalesce(p_pagos, '[]');
  if v.pagado > 0 and (select coalesce(sum(round((x->>'monto')::numeric, 2)), 0) from jsonb_array_elements(p_pagos) x) <> v.total - v.pagado then
    raise exception 'Ya se recibió % de este pedido: faltan %', percha_privado.en_soles(v.pagado), percha_privado.en_soles(v.total - v.pagado) using errcode = '22023', hint = 'pago'; end if;
  select jsonb_agg(jsonb_build_object('variante_id', va.id, 'prenda_id', va.prenda_id, 'codigo', va.sku, 'descripcion', i.descripcion || ' talla ' || i.talla || ' ' || lower(i.color),
      'talla', i.talla, 'color', i.color, 'cantidad', i.cantidad, 'precio', i.precio, 'descuento', i.descuento, 'costo', coalesce(p.costo, 0)) order by i.descripcion, i.talla)
    into lineas from percha.pedido_items i left join percha.variantes va on va.id = i.variante_id left join percha.prendas p on p.id = va.prenda_id where i.pedido_id = v.id;
  if v.costo_envio > 0 then
    lineas := lineas || jsonb_build_object('codigo', 'ENVIO', 'descripcion', case when v.courier = 'shalom' then 'Envío por Shalom' else 'Envío a domicilio' || coalesce(' ' || v.zona, '') end, 'unidad', 'ZZ', 'cantidad', 1, 'precio', v.costo_envio); end if;
  delete from percha.reservas where pedido_id = v.id;            -- lo reservado pasa a vendido en la misma operación
  -- Lo recibido antes entra como adelanto: ya está en la caja de quien lo recibió, o llegó al celular o a Culqi y no pasó por ninguna.
  -- Enseguida se anota con su medio de verdad.
  select coalesce(jsonb_agg(jsonb_build_object('medio', 'adelanto', 'monto', monto, 'referencia', '#' || id) order by cuando), '[]') into v_partes
    from percha.pedido_pagos where pedido_id = v.id and con_comprobante is null;
  c := percha_privado.emitir(v.tienda_id, p_datos || jsonb_build_object('pedido_id', v.id, 'local_id', v.local_id), lineas, v_partes || p_pagos);
  update percha.comprobante_pagos cp set medio = g.medio, referencia = g.referencia from percha.pedido_pagos g where cp.comprobante_id = c.id and g.pedido_id = v.id and cp.referencia = '#' || g.id;
  insert into percha.pedido_pagos (tienda_id, pedido_id, medio, monto, codigo, referencia, user_id, con_comprobante)
    select v.tienda_id, v.id, x->>'medio', round((x->>'monto')::numeric, 2), case when x->>'medio' not in ('vale', 'credito') then nullif(trim(x->>'referencia'), '') end, nullif(trim(x->>'referencia'), ''), auth.uid(), c.id
      from jsonb_array_elements(p_pagos) x where (x->>'monto')::numeric > 0;
  update percha.pedidos set pago_aviso = null, parte = null, parte_at = null, comprobante_id = c.id, estado = case when estado = 'nuevo' then 'preparando' else estado end, updated_at = now() where id = v.id;
  return c;
end $$;

-- La tienda dejó el paquete en Shalom y anota lo que dice su ticket. Se puede corregir hasta la entrega.
create function percha.registrar_envio(p_id uuid, p_orden text, p_codigo text, p_clave text default null) returns void language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos; v_o text := regexp_replace(coalesce(p_orden, ''), '\D', '', 'g'); v_c text := upper(regexp_replace(coalesce(p_codigo, ''), '[^A-Za-z0-9]', '', 'g')); v_k text := nullif(regexp_replace(coalesce(p_clave, ''), '\D', '', 'g'), '');
begin
  select * into v from percha.pedidos where id = p_id for update;
  if not found then raise exception 'El pedido no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(v.tienda_id);
  if v.courier is null then raise exception 'Este pedido no va por Shalom' using errcode = '22023'; end if;
  if v.estado not in ('nuevo', 'preparando', 'enviado') then raise exception 'El pedido ya está %', v.estado using errcode = '22023'; end if;
  if length(v_o) not between 5 and 12 then raise exception 'Revisa el número de orden: está en el ticket de Shalom' using errcode = '22023', hint = 'orden'; end if;
  if length(v_c) not between 3 and 8 then raise exception 'Revisa el código de orden: son letras y números' using errcode = '22023', hint = 'codigo'; end if;
  if v_k is not null and length(v_k) <> 4 then raise exception 'La clave de recojo tiene 4 dígitos' using errcode = '22023', hint = 'clave'; end if;
  update percha.pedidos set envio_orden = v_o, envio_codigo = v_c, envio_clave = v_k, envio_at = coalesce(envio_at, now()), estado = 'enviado', updated_at = now() where id = p_id;
end $$;

create function percha.envio_llego(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos;
begin
  select * into v from percha.pedidos where id = p_id for update;
  if not found then raise exception 'El pedido no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(v.tienda_id);
  if v.courier is null or v.envio_at is null or v.estado <> 'enviado' then raise exception 'Primero anota el envío de Shalom' using errcode = '22023'; end if;
  update percha.pedidos set envio_llego_at = coalesce(envio_llego_at, now()), updated_at = now() where id = p_id;
end $$;

create or replace function percha.pedido_publico(p_token text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v percha.pedidos; w percha.tienda_web; c percha.comprobantes; t percha.tiendas;
begin
  select * into v from percha.pedidos where token = p_token;
  if not found then return null; end if;
  select * into w from percha.tienda_web where tienda_id = v.tienda_id;
  select * into t from percha.tiendas where id = v.tienda_id;
  select * into c from percha.comprobantes where id = v.comprobante_id;
  return jsonb_build_object('numero', v.numero, 'estado', v.estado, 'nombre', case when v.tipo_doc = '6' then coalesce(v.razon_social, v.nombre) else split_part(v.nombre, ' ', 1) end, 'entrega', v.entrega, 'zona', v.zona, 'direccion', v.direccion,
    'distrito', v.distrito, 'metodo_pago', v.metodo_pago, 'operacion', v.operacion, 'subtotal', v.subtotal, 'descuento', v.descuento, 'cupon', v.cupon, 'promocion', v.promocion, 'costo_envio', v.costo_envio,
    'total', v.total, 'motivo_cancelacion', v.motivo_cancelacion, 'created_at', v.created_at, 'pagado', v.comprobante_id is not null or v.pago_at is not null, 'paga', v.paga,
    'abonado', v.pagado, 'falta', v.total - v.pagado, 'parte', v.parte, 'por_partes', w.pago_partes and v.metodo_pago <> 'contraentrega',
    'abonos', (select coalesce(jsonb_agg(jsonb_build_object('medio', g.medio, 'monto', g.monto, 'nombre', g.nombre, 'codigo', g.codigo, 'cuando', g.cuando) order by g.cuando, g.creado_at), '[]') from percha.pedido_pagos g
        where g.pedido_id = v.id and (g.con_comprobante is null or g.con_comprobante = v.comprobante_id or exists (select 1 from percha.comprobantes o where o.id = g.con_comprobante and o.reemplazado_por = v.comprobante_id))),
    'pasos', v.pasos, 'pago_at', coalesce(v.pago_at, c.created_at), 'tipo_doc', v.tipo_doc, 'documento', case v.tipo_doc when '6' then v.num_doc when '0' then null else '•••••' || right(v.num_doc, 3) end,
    'ruc_existe', v.ruc_existe, 'comprobante_espera', v.pago_aviso is not null and v.comprobante_id is null,
    'comprobante', case when c.id is not null then jsonb_build_object('tipo', c.tipo, 'serie', c.serie, 'numero', c.numero, 'estado', c.estado, 'prueba', c.entorno = 'beta', 'cuando', c.created_at) end,
    'automatico', v.metodo_pago in ('yape', 'plin') and w.aprueba_solo and exists (select 1 from percha.telefonos_pago f where f.tienda_id = v.tienda_id and f.activo and f.visto_at > now() - interval '2 hours'), 'comprobante_token', c.token,
    'courier', v.courier, 'agencia', v.agencia, 'flete_destino', v.flete_destino,
    'recibe', case when v.courier is not null then jsonb_build_object('nombre', split_part(v.recibe_nombre, ' ', 1), 'documento', repeat('•', greatest(length(v.recibe_doc) - 3, 0)) || right(v.recibe_doc, 3)) end,
    -- La clave abre el paquete en la agencia: se muestra solo con el pago completo.
    'envio', case when v.envio_at is not null then jsonb_build_object('orden', v.envio_orden, 'codigo', v.envio_codigo, 'llego_at', v.envio_llego_at, 'con_clave', v.envio_clave is not null,
        'clave', case when v.comprobante_id is not null or v.pago_at is not null then v.envio_clave end) end,
    'slug', t.slug, 'reserva_hasta', case when exists (select 1 from percha.reservas r where r.pedido_id = v.id) then v.reserva_hasta end,
    'reservado', exists (select 1 from percha.reservas r where r.pedido_id = v.id),
    'pago', case when v.comprobante_id is null and v.pago_at is null and v.estado <> 'cancelado' then jsonb_build_object('titular', w.titular_pago, 'culqi', case when v.metodo_pago = 'en_linea' then (select jsonb_build_object('llave', g.llave_publica, 'correo', v.correo, 'pruebas', g.llave_publica like 'pk\_test%') from percha.pasarelas g where g.tienda_id = v.tienda_id and g.activa) end, 'qr', case v.metodo_pago when 'yape' then w.yape_qr when 'plin' then w.plin_qr end,
        'destino', case v.metodo_pago when 'yape' then w.yape when 'plin' then w.plin when 'transferencia' then w.cuenta_bancaria end) end,
    'items', (select jsonb_agg(jsonb_build_object('descripcion', i.descripcion, 'talla', i.talla, 'color', i.color, 'cantidad', i.cantidad, 'total', i.total, 'variante_id', i.variante_id) order by i.descripcion, i.talla)
                from percha.pedido_items i where i.pedido_id = v.id));
end $$;

create or replace function percha.tienda_publica(p_clave text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare t percha.tiendas; w percha.tienda_web; u percha.ubigeos;
begin
  select * into t from percha_privado.tienda_en_linea(p_clave);
  if t.id is null then return null; end if;
  select * into w from percha.tienda_web where tienda_id = t.id;
  select * into u from percha.ubigeos where codigo = t.ubigeo;
  return jsonb_build_object(
    'tienda', jsonb_build_object('id', t.id, 'slug', t.slug, 'nombre', t.nombre, 'ruc', t.ruc, 'personal', t.ruc is null and t.dni is not null, 'razon_social', t.razon_social, 'direccion', t.direccion,
       'distrito', u.distrito, 'provincia', u.provincia, 'departamento', u.departamento, 'telefono', t.telefono, 'correo', t.correo),
    'web', jsonb_build_object('logo_path', w.logo_path, 'whatsapp', w.whatsapp, 'mensajes', w.mensajes, 'instagram', w.instagram, 'facebook', w.facebook,
       'tiktok', w.tiktok, 'horario', w.horario, 'mostrar_mapa', w.mostrar_mapa, 'mapa', case when w.mostrar_mapa then w.mapa end, 'recojo', w.recojo, 'zonas_envio', w.zonas_envio, 'envio_gratis_desde', w.envio_gratis_desde,
       'shalom', case when w.shalom then jsonb_build_object('costo', w.shalom_costo, 'plazo', w.shalom_plazo) end,
       'cambios', w.cambios, 'mostrar_precios', w.mostrar_precios,
       'promociones', case when w.mostrar_precios then percha_privado.promos_vigentes(t.id, 'web') else '[]' end,
       'guias', (select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'nombre', g.nombre, 'columnas', g.columnas, 'filas', g.filas, 'nota', g.nota)), '[]') from percha.guias_medidas g where g.tienda_id = t.id),
       'pagos', (select coalesce(jsonb_agg(m), '[]') from unnest(array[case when w.yape is not null then 'yape' end, case when w.plin is not null then 'plin' end,
          case when w.cuenta_bancaria is not null then 'transferencia' end, case when w.contraentrega then 'contraentrega' end, case when exists (select 1 from percha.pasarelas g where g.tienda_id = t.id and g.activa) then 'en_linea' end]) m where m is not null)),
    'diseno', w.publicado,
    'categorias', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'nombre', c.nombre, 'silueta', c.silueta) order by c.orden, c.nombre), '[]')
       from percha.categorias c where c.tienda_id = t.id and exists (select 1 from percha.prendas p where p.categoria_id = c.id and p.activa and p.web_estado = 'publicada')),
    'prendas', percha_privado.catalogo_web(t.id, w.mostrar_precios));
end $$;

create or replace function percha_privado.marcha(p_tienda uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare t percha.tiendas; w percha.tienda_web; g jsonb; b jsonb; v_g boolean; v_w boolean;
begin
  select * into t from percha.tiendas where id = p_tienda;
  select * into w from percha.tienda_web where tienda_id = p_tienda;
  g := jsonb_build_array(
    jsonb_build_object('clave', 'datos', 'hecho', t.direccion is not null and t.telefono is not null and t.ubigeo is not null),
    jsonb_build_object('clave', 'prendas', 'hecho', exists (select 1 from percha.prendas where tienda_id = p_tienda and activa)),
    jsonb_build_object('clave', 'stock', 'hecho', exists (select 1 from percha.variantes v join percha.prendas p on p.id = v.prenda_id
        where v.tienda_id = p_tienda and v.activa and p.activa and v.stock > 0)));
  b := jsonb_build_array(
    jsonb_build_object('clave', 'plantilla', 'hecho', w.borrador is not null),
    jsonb_build_object('clave', 'autorizar', 'hecho', exists (select 1 from percha.prendas where tienda_id = p_tienda and activa and web_estado = 'publicada')),
    jsonb_build_object('clave', 'whatsapp', 'hecho', w.whatsapp is not null),
    jsonb_build_object('clave', 'entrega', 'hecho', (w.recojo or w.shalom or jsonb_array_length(w.zonas_envio) > 0)
        and (w.yape is not null or w.plin is not null or w.cuenta_bancaria is not null or w.contraentrega)));
  select bool_and((x->>'hecho')::boolean) into v_g from jsonb_array_elements(g) x;
  select bool_and((x->>'hecho')::boolean) into v_w from jsonb_array_elements(b) x;
  return jsonb_build_object('gestion', g, 'web', b, 'gestion_lista', v_g, 'web_lista', v_g and v_w,
    'en_linea', w.en_linea, 'publicada_at', w.publicada_at,
    'cambios_sin_publicar', w.borrador is not null and w.borrador is distinct from w.publicado,
    'opcional', jsonb_build_object('certificado', exists (select 1 from percha.sunat_credenciales where tienda_id = p_tienda),
      'produccion', t.sunat_entorno = 'produccion'));
end $$;

select percha_privado.cerrar_funciones(array['agencias_envio'], array['agencias_turno', 'agencias_guardar']);
