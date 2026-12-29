-- =====================================================================
-- Percha · tiendas personales, con DNI y sin RUC
-- Una tienda es personal si tiene DNI y no tiene RUC. Solo da notas de venta (control interno, no van a SUNAT), y son ventas
-- de verdad: por eso trabaja en el entorno 'produccion', donde sin RUC no se admite ningún otro comprobante.
-- Al registrar su RUC pasa al entorno de pruebas para practicar con boletas y facturas. Sus notas de venta anteriores vuelven
-- a verse cuando pasa a producción.
-- El DNI lo pone solo la plataforma al crear la tienda. La web pública nunca lo recibe.
-- =====================================================================
alter table percha.tiendas add column dni text check (dni ~ '^\d{8}$');
alter table percha.tiendas add constraint tiendas_emite_con_ruc check (sunat_entorno = 'beta' or ruc is not null or dni is not null);

create or replace function percha.crear_tienda(p_user uuid, p_datos jsonb) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_slug text := lower(trim(p_datos->>'slug')); v_ruc text := nullif(trim(p_datos->>'ruc'), ''); v_dni text := nullif(trim(p_datos->>'dni'), '');
begin
  if v_ruc is not null and not percha_privado.ruc_valido(v_ruc) then raise exception 'El RUC no es válido' using errcode = '22023'; end if;
  if v_ruc is not null then v_dni := null; end if;          -- con RUC, el DNI no hace falta
  if v_dni !~ '^\d{8}$' then raise exception 'El DNI tiene 8 dígitos' using errcode = '22023'; end if;
  if coalesce(v_slug, '') !~ '^[a-z0-9][a-z0-9-]{1,38}[a-z0-9]$' then
    raise exception 'La dirección web usa solo letras minúsculas, números y guiones (3 a 40 caracteres)' using errcode = '22023'; end if;
  if v_slug in ('cpe', 'gestion', 'tienda', 'admin', 'www', 'api', 'app') then raise exception 'Esa dirección está reservada: elige otra' using errcode = '22023'; end if;
  if exists (select 1 from percha.tiendas where slug = v_slug) then
    raise exception 'Ya existe una tienda con la dirección "%"', v_slug using errcode = '23505'; end if;
  insert into percha.tiendas (slug, nombre, ruc, dni, sunat_entorno, afectacion_igv, razon_social, contacto, contrato_hasta)
  values (v_slug, trim(p_datos->>'nombre'), v_ruc, v_dni, case when v_dni is null then 'beta' else 'produccion' end, case when v_dni is null then '10' else '20' end, nullif(trim(p_datos->>'razon_social'), ''), nullif(trim(p_datos->>'contacto'), ''),
          (nullif(p_datos->>'contrato_hasta', ''))::date)
  returning id into v_id;
  insert into percha.miembros (tienda_id, user_id, rol, nombre, correo)
  values (v_id, p_user, 'dueno', coalesce(nullif(trim(p_datos->>'nombre_dueno'), ''), 'Dueño'), p_datos->>'correo');
  insert into percha.tienda_web (tienda_id) values (v_id);
  perform percha_privado.crear_series(v_id, 'beta');
  if v_dni is not null then perform percha_privado.crear_series(v_id, 'produccion'); end if;
  insert into percha.categorias (tienda_id, nombre, silueta, orden) values
    (v_id, 'Polos', 'polo', 1), (v_id, 'Camisas y blusas', 'camisa', 2), (v_id, 'Pantalones', 'pantalon', 3), (v_id, 'Vestidos', 'vestido', 4),
    (v_id, 'Faldas', 'falda', 5), (v_id, 'Casacas', 'casaca', 6), (v_id, 'Chompas y poleras', 'polera', 7), (v_id, 'Shorts', 'short', 8);
  if coalesce((p_datos->>'ejemplo')::boolean, false) then perform percha_privado.cargar_ejemplo(v_id); end if;
  return v_id;
end $$;

create or replace function percha.plataforma_tiendas() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not percha_privado.es_plataforma() then raise exception 'Solo para la administración de la plataforma' using errcode = '42501'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object(
    'id', t.id, 'nombre', t.nombre, 'slug', t.slug, 'ruc', t.ruc, 'dni', t.dni, 'activa', t.activa, 'contrato_hasta', t.contrato_hasta, 'contacto', t.contacto,
    'entorno', t.sunat_entorno, 'en_linea', w.en_linea, 'dominio', w.dominio, 'whatsapp', w.whatsapp, 'created_at', t.created_at,
    'prendas', (select count(*) from percha.prendas p where p.tienda_id = t.id and p.activa),
    'ventas_30d', (select count(*) from percha.comprobantes c where c.tienda_id = t.id and c.tipo <> '07' and c.fecha_emision > percha_privado.hoy() - 30),
    'marcha', percha_privado.marcha(t.id),
    'equipo', (select coalesce(jsonb_agg(jsonb_build_object('user_id', m.user_id, 'nombre', m.nombre, 'correo', m.correo, 'rol', m.rol, 'activo', m.activo) order by m.rol = 'dueno' desc, m.nombre), '[]')
                 from percha.miembros m where m.tienda_id = t.id)
  ) order by t.created_at desc), '[]') from percha.tiendas t join percha.tienda_web w on w.tienda_id = t.id);
end $$;

create or replace function percha_privado.emitir(p_tienda uuid, p_datos jsonb, p_lineas jsonb, p_pagos jsonb) returns percha.comprobantes
language plpgsql security definer set search_path = '' as $$
declare t percha.tiendas; v percha.comprobantes; c jsonb := coalesce(p_datos->'cliente', '{}'); v_tipo text := p_datos->>'tipo'; v_serie text; v_num int;
  x jsonb; i int := 0; v_pagado numeric := 0; v_caja uuid; v_var percha.variantes; v_vale percha.vales; v_ahora timestamp := now() at time zone 'America/Lima';
begin
  select * into t from percha.tiendas where id = p_tienda;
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
    if not t.vender_sin_stock and v_var.stock < (select sum((l->>'cantidad')::int) from jsonb_array_elements(p_lineas) l where (l->>'variante_id')::uuid = v_var.id) then
      raise exception 'No hay stock suficiente de % talla % color % (quedan %)', (select nombre from percha.prendas where id = v_var.prenda_id),
        v_var.talla, v_var.color, v_var.stock using errcode = '22023', hint = 'stock'; end if;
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
    if v_caja is not null then
      insert into percha.caja_movimientos (caja_id, tienda_id, tipo, medio, monto, concepto, comprobante_id)
      values (v_caja, p_tienda, 'venta', x->>'medio', round((x->>'monto')::numeric, 2), 'Venta ' || v_serie || '-' || v_num, v.id);
    end if;
  end loop;
  if v_pagado <> v.total then
    raise exception 'El cobro (S/ %) no coincide con el total (S/ %)', v_pagado, v.total using errcode = '22023', hint = 'pago'; end if;
  return v;
end $$;

create or replace function percha_privado.tiendas_proteger() returns trigger language plpgsql set search_path = ''
as $$
begin
  if old.ruc is null and new.ruc is not null and old.sunat_entorno = 'produccion' then
    -- La tienda personal sacó su RUC: practica con boletas y facturas antes de emitir de verdad.
    new.sunat_entorno := 'beta'; new.afectacion_igv := '10';
  elsif old.ruc is not null and new.ruc is null and new.dni is not null and old.sunat_entorno = 'beta' then
    new.sunat_entorno := 'produccion'; new.afectacion_igv := '20';     -- lo quitó antes de emitir: vuelve a ser personal
  elsif old.sunat_entorno = 'produccion' and new.sunat_entorno = 'produccion' and new.ruc is distinct from old.ruc then
    raise exception 'La tienda ya emite en producción: el RUC no se puede cambiar' using errcode = '22023';
  end if;
  return new;
end $$;

create or replace function percha.fijar_entorno(p_tienda uuid, p_entorno text) returns void language plpgsql security definer set search_path = '' as $$
declare t percha.tiendas; c percha.sunat_credenciales;
begin
  perform percha_privado.exigir(p_tienda, 'admin');
  if percha_privado.rol(p_tienda) <> 'dueno' and not percha_privado.es_plataforma() then raise exception 'Solo el dueño cambia el entorno de SUNAT' using errcode = '42501'; end if;
  if p_entorno not in ('beta', 'produccion') then raise exception 'Entorno no válido' using errcode = '22023'; end if;
  select * into t from percha.tiendas where id = p_tienda for update;
  if t.sunat_entorno = p_entorno then return; end if;
  if t.ruc is null and t.dni is not null then raise exception 'Primero registra el RUC en Datos de la tienda' using errcode = '22023'; end if;
  if p_entorno = 'produccion' then
    if t.ruc is null or t.razon_social is null or t.direccion is null or t.ubigeo is null then
      raise exception 'Completa RUC, razón social, dirección y distrito de la tienda' using errcode = '22023'; end if;
    select * into c from percha.sunat_credenciales where tienda_id = p_tienda;
    if not found then raise exception 'Primero carga el certificado digital y la clave SOL' using errcode = '22023'; end if;
    if c.cert_vence < percha_privado.hoy() then raise exception 'El certificado venció el %', to_char(c.cert_vence, 'DD/MM/YYYY') using errcode = '22023'; end if;
    if c.cert_ruc is not null and c.cert_ruc <> t.ruc then raise exception 'El certificado es de otro RUC (%)', c.cert_ruc using errcode = '22023'; end if;
    perform percha_privado.crear_series(p_tienda, 'produccion');
  end if;
  update percha.tiendas set sunat_entorno = p_entorno where id = p_tienda;
exception when unique_violation then raise exception 'Otra tienda ya emite en producción con ese RUC' using errcode = '23505';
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
       'tiktok', w.tiktok, 'horario', w.horario, 'mapa', w.mapa, 'recojo', w.recojo, 'zonas_envio', w.zonas_envio, 'envio_gratis_desde', w.envio_gratis_desde,
       'cambios', w.cambios, 'mostrar_precios', w.mostrar_precios,
       'pagos', (select coalesce(jsonb_agg(m), '[]') from unnest(array[case when w.yape is not null then 'yape' end, case when w.plin is not null then 'plin' end,
          case when w.cuenta_bancaria is not null then 'transferencia' end, case when w.contraentrega then 'contraentrega' end]) m where m is not null)),
    'diseno', w.publicado,
    'categorias', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'nombre', c.nombre, 'silueta', c.silueta) order by c.orden, c.nombre), '[]')
       from percha.categorias c where c.tienda_id = t.id and exists (select 1 from percha.prendas p where p.categoria_id = c.id and p.activa and p.web_estado = 'publicada')),
    'prendas', percha_privado.catalogo_web(t.id, w.mostrar_precios));
end $$;
