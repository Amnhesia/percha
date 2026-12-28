-- =====================================================================
-- Percha · tienda web pública, pedidos y libro de reclamaciones
-- El público (anon) no lee ninguna tabla: solo estas funciones, que devuelven lo publicado.
-- =====================================================================
create or replace function percha_privado.tienda_en_linea(p_clave text) returns percha.tiendas language sql stable security definer set search_path = '' as $$
  select t.* from percha.tiendas t join percha.tienda_web w on w.tienda_id = t.id
   where (t.slug = lower(trim(p_clave)) or w.dominio = lower(trim(p_clave))) and t.activa and w.en_linea and w.publicado is not null
$$;

create or replace function percha_privado.catalogo_web(p_tienda uuid, p_precios boolean) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', p.id, 'nombre', p.nombre, 'descripcion', p.descripcion, 'categoria_id', p.categoria_id, 'publico', p.publico, 'silueta', p.silueta, 'marca', p.marca,
      'material', p.material, 'cuidados', p.cuidados, 'precio', case when p_precios then p.precio end, 'precio_oferta', case when p_precios then p.precio_oferta end,
      'destacada', p.destacada, 'created_at', p.created_at,
      'fotos', (select coalesce(jsonb_agg(jsonb_build_object('path', f.path, 'color', f.color) order by f.orden, f.id), '[]') from percha.prenda_fotos f where f.prenda_id = p.id),
      'variantes', (select coalesce(jsonb_agg(jsonb_build_object('id', v.id, 'talla', v.talla, 'talla_orden', v.talla_orden, 'color', v.color, 'color_hex', v.color_hex, 'color_orden', v.color_orden,
                      'stock', greatest(least(v.stock, 10), 0)) order by v.color_orden, v.color, v.talla_orden, v.talla), '[]') from percha.variantes v where v.prenda_id = p.id and v.activa)
    ) order by p.created_at desc, p.codigo), '[]')
  from percha.prendas p where p.tienda_id = p_tienda and p.activa and p.web_estado = 'publicada'
$$;

create or replace function percha.tienda_publica(p_clave text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare t percha.tiendas; w percha.tienda_web; u percha.ubigeos;
begin
  select * into t from percha_privado.tienda_en_linea(p_clave);
  if t.id is null then return null; end if;
  select * into w from percha.tienda_web where tienda_id = t.id;
  select * into u from percha.ubigeos where codigo = t.ubigeo;
  return jsonb_build_object(
    'tienda', jsonb_build_object('id', t.id, 'slug', t.slug, 'nombre', t.nombre, 'ruc', t.ruc, 'razon_social', t.razon_social, 'direccion', t.direccion,
       'distrito', u.distrito, 'provincia', u.provincia, 'departamento', u.departamento, 'telefono', t.telefono, 'correo', t.correo),
    'web', jsonb_build_object('logo_path', w.logo_path, 'whatsapp', w.whatsapp, 'mensajes', w.mensajes, 'instagram', w.instagram, 'facebook', w.facebook,
       'tiktok', w.tiktok, 'horario', w.horario, 'mapa', w.mapa, 'recojo', w.recojo, 'zonas_envio', w.zonas_envio, 'envio_gratis_desde', w.envio_gratis_desde,
       'cambios', w.cambios, 'mostrar_precios', w.mostrar_precios,
       'pagos', (select coalesce(jsonb_agg(m), '[]') from unnest(array[case when w.yape is not null then 'yape' end, case when w.plin is not null then 'plin' end,
          case when w.cuenta_bancaria is not null then 'transferencia' end, case when w.contraentrega then 'contraentrega' end]) m where m is not null)),
    'diseno', w.publicado,
    'categorias', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'nombre', c.nombre, 'silueta', c.silueta) order by c.orden, c.nombre), '[]')
       from percha.categorias c where c.tienda_id = t.id and exists (select 1 from percha.prendas p where p.categoria_id = c.id and p.activa and p.web_estado = 'publicada')),
    'prendas', percha_privado.catalogo_web(t.id, w.mostrar_precios));
end $$;

create or replace function percha_privado.cupon_valido(p_tienda uuid, p_codigo text, p_subtotal numeric) returns percha.cupones
language plpgsql stable security definer set search_path = '' as $$
declare c percha.cupones;
begin
  select * into c from percha.cupones where tienda_id = p_tienda and codigo = upper(trim(p_codigo)) and activo;
  if not found then raise exception 'El cupón no existe o ya no está activo' using errcode = '22023', hint = 'cupon'; end if;
  if c.vence < percha_privado.hoy() then raise exception 'El cupón venció el %', to_char(c.vence, 'DD/MM/YYYY') using errcode = '22023', hint = 'cupon'; end if;
  if p_subtotal < c.minimo then raise exception 'El cupón vale para compras desde S/ %', c.minimo using errcode = '22023', hint = 'cupon'; end if;
  return c;
end $$;

create or replace function percha.probar_cupon(p_clave text, p_codigo text, p_subtotal numeric) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare t percha.tiendas; c percha.cupones;
begin
  select * into t from percha_privado.tienda_en_linea(p_clave);
  if t.id is null then raise exception 'La tienda no está disponible' using errcode = 'P0002'; end if;
  c := percha_privado.cupon_valido(t.id, p_codigo, p_subtotal);
  return jsonb_build_object('codigo', c.codigo, 'porcentaje', c.porcentaje);
end $$;

-- Pedido del público. El servidor pone precios, descuentos y envío; el navegador solo dice qué y cuánto.
create or replace function percha.crear_pedido(p_clave text, p_datos jsonb, p_items jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare t percha.tiendas; w percha.tienda_web; v percha.pedidos; x record; z jsonb; c percha.cupones; v_sub numeric := 0; v_desc numeric := 0; v_env numeric := 0; d numeric;
  v_tel text := regexp_replace(coalesce(p_datos->>'telefono', ''), '\D', '', 'g'); v_tdoc text := coalesce(nullif(p_datos->>'tipo_doc', ''), '0');
  v_num int; v_metodo text := p_datos->>'metodo_pago';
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

  perform pg_advisory_xact_lock(hashtext('pedido' || t.id::text));
  select coalesce(max(numero), 0) + 1 into v_num from percha.pedidos where tienda_id = t.id;
  insert into percha.pedidos (tienda_id, numero, nombre, telefono, correo, tipo_doc, num_doc, entrega, zona, direccion, distrito, referencia, metodo_pago, operacion, nota, subtotal, total)
  values (t.id, v_num, trim(p_datos->>'nombre'), v_tel, nullif(trim(p_datos->>'correo'), ''), v_tdoc, case when v_tdoc = '0' then '-' else upper(trim(p_datos->>'num_doc')) end,
    coalesce(p_datos->>'entrega', ''), null, nullif(left(trim(p_datos->>'direccion'), 200), ''), nullif(left(trim(p_datos->>'distrito'), 80), ''), nullif(left(trim(p_datos->>'referencia'), 200), ''),
    v_metodo, nullif(left(trim(p_datos->>'operacion'), 40), ''), nullif(left(trim(p_datos->>'nota'), 300), ''), 0, 0)
  returning * into v;

  for x in select va.id, va.talla, va.color, va.stock, p.nombre, coalesce(p.precio_oferta, p.precio) precio, p.activa and va.activa and p.web_estado = 'publicada' as vale, i.q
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
  return jsonb_build_object('token', v.token, 'numero', v.numero, 'total', v.total);
end $$;

-- Seguimiento con el enlace secreto. Los datos de pago solo se muestran aquí, a quien hizo el pedido.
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
    'slug', t.slug,
    'pago', case when v.comprobante_id is null and v.estado <> 'cancelado' then jsonb_build_object('titular', w.titular_pago,
        'destino', case v.metodo_pago when 'yape' then w.yape when 'plin' then w.plin when 'transferencia' then w.cuenta_bancaria end) end,
    'items', (select jsonb_agg(jsonb_build_object('descripcion', i.descripcion, 'talla', i.talla, 'color', i.color, 'cantidad', i.cantidad, 'total', i.total) order by i.descripcion, i.talla)
                from percha.pedido_items i where i.pedido_id = v.id));
end $$;

create or replace function percha.informar_pago_pedido(p_token text, p_operacion text) returns void language plpgsql security definer set search_path = '' as $$
begin
  if length(trim(coalesce(p_operacion, ''))) not between 4 and 40 then raise exception 'Escribe el número de operación' using errcode = '22023'; end if;
  update percha.pedidos set operacion = trim(p_operacion), updated_at = now() where token = p_token and comprobante_id is null and estado <> 'cancelado';
  if not found then raise exception 'El pedido ya fue atendido' using errcode = '22023'; end if;
end $$;

-- ---------- El equipo atiende los pedidos ----------
create or replace function percha.mover_pedido(p_id uuid, p_estado text, p_motivo text default null) returns void language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos;
begin
  select * into v from percha.pedidos where id = p_id for update;
  if not found then raise exception 'El pedido no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(v.tienda_id);
  if v.estado in ('entregado', 'cancelado') then raise exception 'El pedido ya está %', v.estado using errcode = '22023'; end if;
  if p_estado = 'cancelado' then
    if v.comprobante_id is not null then raise exception 'El pedido ya tiene comprobante: haz primero la devolución o la baja' using errcode = '22023'; end if;
    if length(trim(coalesce(p_motivo, ''))) < 3 then raise exception 'Escribe el motivo: el cliente lo verá' using errcode = '22023'; end if;
    if v.cupon is not null then update percha.cupones set usos = greatest(usos - 1, 0) where tienda_id = v.tienda_id and codigo = v.cupon; end if;
  elsif p_estado = 'entregado' and v.comprobante_id is null then
    raise exception 'Cobra el pedido y emite su comprobante antes de entregarlo' using errcode = '22023';
  elsif not (case p_estado when 'preparando' then v.estado = 'nuevo' when 'listo' then v.entrega = 'recojo' and v.estado in ('nuevo', 'preparando')
      when 'enviado' then v.entrega = 'envio' and v.estado in ('nuevo', 'preparando') when 'entregado' then true else false end) then
    raise exception 'El pedido no puede pasar de % a %', v.estado, p_estado using errcode = '22023';
  end if;
  update percha.pedidos set estado = p_estado, motivo_cancelacion = case when p_estado = 'cancelado' then trim(p_motivo) end, updated_at = now() where id = p_id;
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
  c := percha_privado.emitir(v.tienda_id, p_datos || jsonb_build_object('pedido_id', v.id), lineas, p_pagos);
  update percha.pedidos set comprobante_id = c.id, estado = case when estado = 'nuevo' then 'preparando' else estado end, updated_at = now() where id = v.id;
  return c;
end $$;

-- ---------- Comprobantes para el cliente ----------
create or replace function percha_privado.comprobante_json(v percha.comprobantes) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'comprobante', to_jsonb(v) - array['clave', 'user_id', 'sunat_reclamado_at', 'sunat_intentos', 'sunat_proximo', 'sunat_error', 'cliente_id', 'pedido_id'],
    'items', (select jsonb_agg(to_jsonb(i) - array['costo_unitario'] order by i.orden) from percha.comprobante_items i where i.comprobante_id = v.id),
    'pagos', (select coalesce(jsonb_agg(jsonb_build_object('medio', p.medio, 'monto', p.monto, 'referencia', p.referencia)), '[]') from percha.comprobante_pagos p where p.comprobante_id = v.id),
    'emisor', (select jsonb_build_object('nombre', t.nombre, 'ruc', coalesce(t.ruc, case when v.entorno = 'beta' then '20000000001' end), 'razon_social', coalesce(t.razon_social, t.nombre),
        'direccion', t.direccion, 'distrito', u.distrito, 'provincia', u.provincia, 'departamento', u.departamento, 'telefono', t.telefono, 'correo', t.correo,
        'pie', t.pie_comprobante, 'logo_path', w.logo_path, 'slug', t.slug, 'whatsapp', w.whatsapp)
       from percha.tiendas t join percha.tienda_web w on w.tienda_id = t.id left join percha.ubigeos u on u.codigo = t.ubigeo where t.id = v.tienda_id))
$$;

create or replace function percha.comprobante_publico(p_token text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v percha.comprobantes;
begin
  select * into v from percha.comprobantes where token = p_token;
  if not found then return null; end if;
  return percha_privado.comprobante_json(v);
end $$;

-- Consulta del comprobante con los datos impresos (exigencia de SUNAT para el emisor).
create or replace function percha.buscar_comprobante(p_clave text, p_tipo text, p_serie text, p_numero int, p_fecha date, p_total numeric) returns text
language sql stable security definer set search_path = '' as $$
  select c.token from percha.comprobantes c join percha.tiendas t on t.id = c.tienda_id
   where t.slug = lower(trim(p_clave)) and c.tipo = p_tipo and c.serie = upper(trim(p_serie)) and c.numero = p_numero and c.fecha_emision = p_fecha and c.total = p_total
   order by c.entorno = t.sunat_entorno desc limit 1
$$;

-- ---------- Libro de reclamaciones (Ley 29571, plazo de 15 días hábiles) ----------
create or replace function percha_privado.dias_habiles(p_desde date, p_dias int) returns date language plpgsql immutable set search_path = '' as $$
declare d date := p_desde; n int := 0;
begin
  while n < p_dias loop d := d + 1; if extract(isodow from d) < 6 then n := n + 1; end if; end loop;
  return d;
end $$;

create or replace function percha.registrar_reclamo(p_clave text, p_datos jsonb) returns text language plpgsql security definer set search_path = '' as $$
declare t percha.tiendas; v_token text; v_anio int := extract(year from percha_privado.hoy()); v_num int; k text;
begin
  select * into t from percha_privado.tienda_en_linea(p_clave);
  if t.id is null then raise exception 'La tienda no está disponible' using errcode = 'P0002'; end if;
  foreach k in array array['nombre', 'num_doc', 'direccion', 'telefono', 'correo', 'bien_detalle', 'detalle', 'pedido'] loop
    if length(trim(coalesce(p_datos->>k, ''))) < 3 then raise exception 'Completa todos los datos obligatorios' using errcode = '22023', hint = k; end if;
    if length(p_datos->>k) > 2000 then raise exception 'Un texto es demasiado largo' using errcode = '22023', hint = k; end if;
  end loop;
  if not percha_privado.documento_valido(coalesce(p_datos->>'tipo_doc', ''), p_datos->>'num_doc') then raise exception 'Revisa el número de documento' using errcode = '22023', hint = 'num_doc'; end if;
  if p_datos->>'correo' !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Revisa el correo' using errcode = '22023', hint = 'correo'; end if;
  if (select count(*) from percha.reclamos where tienda_id = t.id and created_at > now() - interval '1 hour') >= 30 then
    raise exception 'Intenta de nuevo en unos minutos' using errcode = '22023'; end if;
  perform pg_advisory_xact_lock(hashtext('reclamo' || t.id::text));
  select coalesce(max(numero), 0) + 1 into v_num from percha.reclamos where tienda_id = t.id and anio = v_anio;
  insert into percha.reclamos (tienda_id, numero, anio, tipo, nombre, tipo_doc, num_doc, direccion, telefono, correo, apoderado, bien, bien_detalle, monto, detalle, pedido, vence)
  values (t.id, v_num, v_anio, p_datos->>'tipo', trim(p_datos->>'nombre'), p_datos->>'tipo_doc', trim(p_datos->>'num_doc'), trim(p_datos->>'direccion'), trim(p_datos->>'telefono'),
    trim(p_datos->>'correo'), nullif(trim(p_datos->>'apoderado'), ''), p_datos->>'bien', trim(p_datos->>'bien_detalle'), nullif(p_datos->>'monto', '')::numeric,
    trim(p_datos->>'detalle'), trim(p_datos->>'pedido'), percha_privado.dias_habiles(percha_privado.hoy(), 15))
  returning token into v_token;
  return v_token;
end $$;

create or replace function percha.reclamo_publico(p_token text) returns jsonb language sql stable security definer set search_path = '' as $$
  select to_jsonb(r) - array['id', 'tienda_id'] || jsonb_build_object('emisor', jsonb_build_object('nombre', t.nombre, 'razon_social', coalesce(t.razon_social, t.nombre), 'ruc', t.ruc,
     'direccion', t.direccion, 'slug', t.slug)) from percha.reclamos r join percha.tiendas t on t.id = r.tienda_id where r.token = p_token
$$;

create or replace function percha.responder_reclamo(p_id uuid, p_respuesta text) returns void language plpgsql security definer set search_path = '' as $$
declare v percha.reclamos;
begin
  select * into v from percha.reclamos where id = p_id for update;
  if not found then raise exception 'El reclamo no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(v.tienda_id, 'admin');
  if v.respondido_at is not null then raise exception 'El reclamo ya fue respondido' using errcode = '22023'; end if;
  if length(trim(coalesce(p_respuesta, ''))) < 10 then raise exception 'Escribe la respuesta para el cliente' using errcode = '22023'; end if;
  update percha.reclamos set respuesta = trim(p_respuesta), respondido_at = now() where id = p_id;
end $$;
