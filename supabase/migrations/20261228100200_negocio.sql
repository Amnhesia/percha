-- =====================================================================
-- Percha · lógica del negocio: tiendas, prendas, stock, caja, ventas y devoluciones
-- =====================================================================

-- Permiso mínimo para una operación; 'admin' o 'equipo'. Rechaza si el contrato está suspendido.
create or replace function percha_privado.exigir(p_tienda uuid, p_nivel text default 'equipo') returns text
language plpgsql stable security definer set search_path = '' as $$
declare v_rol text := percha_privado.rol(p_tienda); v_activa boolean;
begin
  if v_rol is null then raise exception 'No tienes acceso a esta tienda' using errcode = '42501'; end if;
  if p_nivel = 'admin' and v_rol = 'vendedor' then
    raise exception 'Esta acción es solo para el dueño o un administrador' using errcode = '42501'; end if;
  select activa into v_activa from percha.tiendas where id = p_tienda;
  if not v_activa then raise exception 'La tienda está suspendida: puedes consultar, pero no registrar' using errcode = '42501'; end if;
  return v_rol;
end $$;

-- ---------- Alta de una tienda (la hace la plataforma desde la función "equipo") ----------
create or replace function percha.crear_tienda(p_user uuid, p_datos jsonb) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_slug text := lower(trim(p_datos->>'slug')); v_ruc text := nullif(trim(p_datos->>'ruc'), '');
begin
  if v_ruc is not null and not percha_privado.ruc_valido(v_ruc) then raise exception 'El RUC no es válido' using errcode = '22023'; end if;
  if coalesce(v_slug, '') !~ '^[a-z0-9][a-z0-9-]{1,38}[a-z0-9]$' then
    raise exception 'La dirección web usa solo letras minúsculas, números y guiones (3 a 40 caracteres)' using errcode = '22023'; end if;
  if v_slug in ('cpe', 'gestion', 'tienda', 'admin', 'www', 'api', 'app') then raise exception 'Esa dirección está reservada: elige otra' using errcode = '22023'; end if;
  if exists (select 1 from percha.tiendas where slug = v_slug) then
    raise exception 'Ya existe una tienda con la dirección "%"', v_slug using errcode = '23505'; end if;
  insert into percha.tiendas (slug, nombre, ruc, razon_social, contacto, contrato_hasta)
  values (v_slug, trim(p_datos->>'nombre'), v_ruc, nullif(trim(p_datos->>'razon_social'), ''), nullif(trim(p_datos->>'contacto'), ''),
          (nullif(p_datos->>'contrato_hasta', ''))::date)
  returning id into v_id;
  insert into percha.miembros (tienda_id, user_id, rol, nombre, correo)
  values (v_id, p_user, 'dueno', coalesce(nullif(trim(p_datos->>'nombre_dueno'), ''), 'Dueño'), p_datos->>'correo');
  insert into percha.tienda_web (tienda_id) values (v_id);
  perform percha_privado.crear_series(v_id, 'beta');
  insert into percha.categorias (tienda_id, nombre, silueta, orden) values
    (v_id, 'Polos', 'polo', 1), (v_id, 'Camisas y blusas', 'camisa', 2), (v_id, 'Pantalones', 'pantalon', 3), (v_id, 'Vestidos', 'vestido', 4),
    (v_id, 'Faldas', 'falda', 5), (v_id, 'Casacas', 'casaca', 6), (v_id, 'Chompas y poleras', 'polera', 7), (v_id, 'Shorts', 'short', 8);
  if coalesce((p_datos->>'ejemplo')::boolean, false) then perform percha_privado.cargar_ejemplo(v_id); end if;
  return v_id;
end $$;

create or replace function percha_privado.crear_series(p_tienda uuid, p_entorno text) returns void
language sql security definer set search_path = '' as $$
  insert into percha.series (tienda_id, entorno, tipo, afecta, serie) values
    (p_tienda, p_entorno, '01', null, 'F001'), (p_tienda, p_entorno, '03', null, 'B001'),
    (p_tienda, p_entorno, '07', '01', 'FC01'), (p_tienda, p_entorno, '07', '03', 'BC01'), (p_tienda, p_entorno, 'NV', null, 'NV01')
  on conflict do nothing
$$;

create or replace function percha.fijar_serie(p_serie_id uuid, p_serie text, p_correlativo int) returns percha.series
language plpgsql security definer set search_path = '' as $$
declare v percha.series; v_max int;
begin
  select * into v from percha.series where id = p_serie_id for update;
  if not found then raise exception 'La serie no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(v.tienda_id, 'admin');
  p_serie := upper(trim(p_serie));
  select coalesce(max(numero), 0) into v_max from percha.comprobantes
    where tienda_id = v.tienda_id and entorno = v.entorno and tipo = v.tipo and serie = p_serie;
  if p_correlativo < v_max then
    raise exception 'La serie % ya llegó al número %: no puede retroceder', p_serie, v_max using errcode = '22023'; end if;
  update percha.series set serie = p_serie, correlativo = p_correlativo where id = v.id returning * into v;
  return v;
exception
  when check_violation then raise exception 'La serie debe tener 4 caracteres y empezar con % ', case when coalesce(v.afecta, v.tipo) = '01' then 'F' when coalesce(v.afecta, v.tipo) = '03' then 'B' else 'una letra' end using errcode = '22023';
  when unique_violation then raise exception 'Esa serie ya está en uso' using errcode = '23505';
end $$;

-- ---------- Panel de la plataforma ----------
create or replace function percha.plataforma_tiendas() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not percha_privado.es_plataforma() then raise exception 'Solo para la administración de la plataforma' using errcode = '42501'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object(
    'id', t.id, 'nombre', t.nombre, 'slug', t.slug, 'ruc', t.ruc, 'activa', t.activa, 'contrato_hasta', t.contrato_hasta, 'contacto', t.contacto,
    'entorno', t.sunat_entorno, 'en_linea', w.en_linea, 'dominio', w.dominio, 'whatsapp', w.whatsapp, 'created_at', t.created_at,
    'prendas', (select count(*) from percha.prendas p where p.tienda_id = t.id and p.activa),
    'ventas_30d', (select count(*) from percha.comprobantes c where c.tienda_id = t.id and c.tipo <> '07' and c.fecha_emision > percha_privado.hoy() - 30),
    'marcha', percha_privado.marcha(t.id),
    'equipo', (select coalesce(jsonb_agg(jsonb_build_object('user_id', m.user_id, 'nombre', m.nombre, 'correo', m.correo, 'rol', m.rol, 'activo', m.activo) order by m.rol = 'dueno' desc, m.nombre), '[]')
                 from percha.miembros m where m.tienda_id = t.id)
  ) order by t.created_at desc), '[]') from percha.tiendas t join percha.tienda_web w on w.tienda_id = t.id);
end $$;

create or replace function percha.plataforma_editar_tienda(p_tienda uuid, p_datos jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not percha_privado.es_plataforma() then raise exception 'Solo para la administración de la plataforma' using errcode = '42501'; end if;
  update percha.tiendas set
    activa = coalesce((p_datos->>'activa')::boolean, activa),
    contrato_hasta = case when p_datos ? 'contrato_hasta' then (nullif(p_datos->>'contrato_hasta', ''))::date else contrato_hasta end,
    contacto = case when p_datos ? 'contacto' then nullif(trim(p_datos->>'contacto'), '') else contacto end
  where id = p_tienda;
  if p_datos ? 'dominio' then
    update percha.tienda_web set dominio = nullif(lower(trim(p_datos->>'dominio')), '') where tienda_id = p_tienda; end if;
end $$;

-- ---------- Puesta en marcha: primero la gestión, después la web ----------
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
    jsonb_build_object('clave', 'entrega', 'hecho', (w.recojo or jsonb_array_length(w.zonas_envio) > 0)
        and (w.yape is not null or w.plin is not null or w.cuenta_bancaria is not null or w.contraentrega)));
  select bool_and((x->>'hecho')::boolean) into v_g from jsonb_array_elements(g) x;
  select bool_and((x->>'hecho')::boolean) into v_w from jsonb_array_elements(b) x;
  return jsonb_build_object('gestion', g, 'web', b, 'gestion_lista', v_g, 'web_lista', v_g and v_w,
    'en_linea', w.en_linea, 'publicada_at', w.publicada_at,
    'cambios_sin_publicar', w.borrador is not null and w.borrador is distinct from w.publicado,
    'opcional', jsonb_build_object('certificado', exists (select 1 from percha.sunat_credenciales where tienda_id = p_tienda),
      'produccion', t.sunat_entorno = 'produccion'));
end $$;

create or replace function percha.puesta_en_marcha(p_tienda uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not percha_privado.es_miembro(p_tienda) then raise exception 'No tienes acceso a esta tienda' using errcode = '42501'; end if;
  return percha_privado.marcha(p_tienda);
end $$;

create or replace function percha.publicar_web(p_tienda uuid, p_en_linea boolean default true) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare m jsonb;
begin
  perform percha_privado.exigir(p_tienda, 'admin');
  if not p_en_linea then
    update percha.tienda_web set en_linea = false where tienda_id = p_tienda;
    return percha_privado.marcha(p_tienda);
  end if;
  m := percha_privado.marcha(p_tienda);
  if not (m->>'gestion_lista')::boolean then
    raise exception 'Primero completa la gestión: datos de la tienda, prendas y stock' using errcode = '22023', hint = 'gestion'; end if;
  if not (m->>'web_lista')::boolean then
    raise exception 'Falta completar la web: plantilla, prendas autorizadas, WhatsApp y formas de entrega y pago' using errcode = '22023', hint = 'web'; end if;
  update percha.tienda_web set publicado = borrador, publicada_at = now(), en_linea = true where tienda_id = p_tienda;
  return percha_privado.marcha(p_tienda);
end $$;

-- ---------- Equipo ----------
create or replace function percha.agregar_miembro(p_tienda uuid, p_user uuid, p_nombre text, p_correo text, p_rol text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_rol not in ('administrador', 'vendedor') then raise exception 'Rol no válido' using errcode = '22023'; end if;
  insert into percha.miembros (tienda_id, user_id, rol, nombre, correo) values (p_tienda, p_user, p_rol, trim(p_nombre), p_correo)
  on conflict (tienda_id, user_id) do update set rol = case when percha.miembros.rol = 'dueno' then 'dueno' else excluded.rol end,
    nombre = excluded.nombre, activo = true;
end $$;

create or replace function percha.editar_miembro(p_tienda uuid, p_user uuid, p_nombre text, p_rol text, p_activo boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare v percha.miembros;
begin
  perform percha_privado.exigir(p_tienda, 'admin');
  select * into v from percha.miembros where tienda_id = p_tienda and user_id = p_user for update;
  if not found then raise exception 'La persona no está en el equipo' using errcode = 'P0002'; end if;
  if v.rol = 'dueno' and (p_rol <> 'dueno' or not p_activo) then
    raise exception 'El dueño no se puede quitar ni cambiar de rol' using errcode = '22023'; end if;
  if v.rol <> 'dueno' and p_rol not in ('administrador', 'vendedor') then raise exception 'Rol no válido' using errcode = '22023'; end if;
  update percha.miembros set nombre = trim(p_nombre), rol = p_rol, activo = p_activo where tienda_id = p_tienda and user_id = p_user;
end $$;

-- ---------- Prendas ----------
create or replace function percha_privado.mover_stock(p_variante uuid, p_cantidad int, p_tipo text, p_detalle text, p_ref uuid) returns int
language plpgsql security definer set search_path = '' as $$
declare v_saldo int; v_tienda uuid;
begin
  if p_cantidad = 0 then return null; end if;
  update percha.variantes set stock = stock + p_cantidad where id = p_variante returning stock, tienda_id into v_saldo, v_tienda;
  if not found then return null; end if;
  insert into percha.movimientos_stock (tienda_id, variante_id, tipo, cantidad, saldo, detalle, referencia_id, user_id)
  values (v_tienda, p_variante, p_tipo, p_cantidad, v_saldo, p_detalle, p_ref, auth.uid());
  return v_saldo;
end $$;

create or replace function percha_privado.sku(p_tienda uuid, p_codigo text, p_color text, p_talla text) returns text
language plpgsql stable security definer set search_path = '' as $$
declare v_base text; v text; i int := 1;
begin
  v_base := upper(p_codigo) || '-' || upper(left(regexp_replace(extensions.unaccent(p_color), '[^A-Za-z0-9]', '', 'g'), 3)) || '-'
         || upper(regexp_replace(extensions.unaccent(p_talla), '[^A-Za-z0-9]', '', 'g'));
  v := v_base;
  while exists (select 1 from percha.variantes where tienda_id = p_tienda and sku = v) loop i := i + 1; v := v_base || i; end loop;
  return v;
end $$;

-- Crea o edita una prenda con sus tallas y colores en una sola operación.
-- p_variantes: [{id?, talla, talla_orden, color, color_orden, color_hex, codigo_barras?, sku?, stock?}]; el stock solo vale al crear la variante.
create or replace function percha.guardar_prenda(p_tienda uuid, p_prenda jsonb, p_variantes jsonb) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_id uuid := nullif(p_prenda->>'id', '')::uuid; v_codigo text := upper(trim(p_prenda->>'codigo')); x jsonb; v_var uuid; v_vistas uuid[] := '{}';
  v_cat uuid := nullif(p_prenda->>'categoria_id', '')::uuid; n int;
begin
  perform percha_privado.exigir(p_tienda, 'admin');
  if v_cat is not null and not exists (select 1 from percha.categorias where id = v_cat and tienda_id = p_tienda) then
    raise exception 'La categoría no es de esta tienda' using errcode = '22023'; end if;
  if coalesce(jsonb_array_length(p_variantes), 0) = 0 then
    raise exception 'Agrega al menos una talla y un color' using errcode = '22023'; end if;
  if coalesce(v_codigo, '') = '' then
    select count(*) + 1 into n from percha.prendas where tienda_id = p_tienda;
    loop
      v_codigo := 'P' || lpad(n::text, 4, '0');
      exit when not exists (select 1 from percha.prendas where tienda_id = p_tienda and codigo = v_codigo);
      n := n + 1;
    end loop;
  end if;
  if v_id is null then
    insert into percha.prendas (tienda_id, categoria_id, codigo, nombre, descripcion, publico, silueta, marca, material, cuidados,
        precio, precio_oferta, costo, web_estado, destacada)
    values (p_tienda, v_cat, v_codigo, trim(p_prenda->>'nombre'), nullif(trim(p_prenda->>'descripcion'), ''), coalesce(p_prenda->>'publico', 'unisex'),
        coalesce(p_prenda->>'silueta', 'polo'), nullif(trim(p_prenda->>'marca'), ''), nullif(trim(p_prenda->>'material'), ''), nullif(trim(p_prenda->>'cuidados'), ''),
        (p_prenda->>'precio')::numeric, nullif(p_prenda->>'precio_oferta', '')::numeric, coalesce(nullif(p_prenda->>'costo', '')::numeric, 0),
        coalesce(p_prenda->>'web_estado', 'pendiente'), coalesce((p_prenda->>'destacada')::boolean, false))
    returning id into v_id;
  else
    update percha.prendas set categoria_id = v_cat, codigo = v_codigo, nombre = trim(p_prenda->>'nombre'), descripcion = nullif(trim(p_prenda->>'descripcion'), ''),
        publico = coalesce(p_prenda->>'publico', publico), silueta = coalesce(p_prenda->>'silueta', silueta), marca = nullif(trim(p_prenda->>'marca'), ''),
        material = nullif(trim(p_prenda->>'material'), ''), cuidados = nullif(trim(p_prenda->>'cuidados'), ''), precio = (p_prenda->>'precio')::numeric,
        precio_oferta = nullif(p_prenda->>'precio_oferta', '')::numeric, costo = coalesce(nullif(p_prenda->>'costo', '')::numeric, 0),
        web_estado = coalesce(p_prenda->>'web_estado', web_estado), destacada = coalesce((p_prenda->>'destacada')::boolean, destacada), updated_at = now()
     where id = v_id and tienda_id = p_tienda;
    if not found then raise exception 'La prenda no existe' using errcode = 'P0002'; end if;
  end if;

  for x in select * from jsonb_array_elements(p_variantes) loop
    v_var := nullif(x->>'id', '')::uuid;
    if v_var is null then
      select id into v_var from percha.variantes where prenda_id = v_id and talla = trim(x->>'talla') and color = trim(x->>'color');
    end if;
    if v_var is null then
      insert into percha.variantes (tienda_id, prenda_id, talla, talla_orden, color, color_orden, color_hex, sku, codigo_barras)
      values (p_tienda, v_id, trim(x->>'talla'), coalesce((x->>'talla_orden')::int, 0), trim(x->>'color'), coalesce((x->>'color_orden')::int, 0), coalesce(x->>'color_hex', '#808080'),
              coalesce(nullif(upper(trim(x->>'sku')), ''), percha_privado.sku(p_tienda, v_codigo, x->>'color', x->>'talla')), nullif(trim(x->>'codigo_barras'), ''))
      returning id into v_var;
      if coalesce((x->>'stock')::int, 0) < 0 then raise exception 'El stock inicial no puede ser negativo' using errcode = '22023'; end if;
      perform percha_privado.mover_stock(v_var, coalesce((x->>'stock')::int, 0), 'inicial', 'Stock inicial', null);
    else
      update percha.variantes set talla = trim(x->>'talla'), talla_orden = coalesce((x->>'talla_orden')::int, talla_orden), color = trim(x->>'color'), color_orden = coalesce((x->>'color_orden')::int, color_orden),
        color_hex = coalesce(x->>'color_hex', color_hex), codigo_barras = nullif(trim(x->>'codigo_barras'), ''),
        sku = coalesce(nullif(upper(trim(x->>'sku')), ''), sku), activa = true
       where id = v_var and prenda_id = v_id;
      if not found then raise exception 'Una de las tallas no es de esta prenda' using errcode = '22023'; end if;
    end if;
    v_vistas := v_vistas || v_var;
  end loop;
  -- Las que se quitaron: si tienen stock no se pierden sin avisar.
  if exists (select 1 from percha.variantes where prenda_id = v_id and activa and stock > 0 and not id = any (v_vistas)) then
    raise exception 'No puedes quitar una talla que todavía tiene stock: ajústala a cero primero' using errcode = '22023'; end if;
  delete from percha.variantes v where v.prenda_id = v_id and not v.id = any (v_vistas)
    and not exists (select 1 from percha.movimientos_stock m where m.variante_id = v.id)
    and not exists (select 1 from percha.pedido_items i where i.variante_id = v.id);
  update percha.variantes set activa = false where prenda_id = v_id and not id = any (v_vistas);
  return v_id;
exception when unique_violation then
  if sqlerrm like '%prendas_tienda_id_codigo%' then raise exception 'Ya existe una prenda con el código %', v_codigo using errcode = '23505'; end if;
  if sqlerrm like '%barras%' then raise exception 'Ese código de barras ya lo usa otra prenda' using errcode = '23505'; end if;
  raise exception 'Hay una talla y color repetidos, o un código que ya existe' using errcode = '23505';
end $$;

create or replace function percha.quitar_ejemplo(p_tienda uuid) returns int language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  perform percha_privado.exigir(p_tienda, 'admin');
  delete from percha.prendas p where p.tienda_id = p_tienda and p.ejemplo
    and not exists (select 1 from percha.comprobante_items i where i.prenda_id = p.id);
  get diagnostics n = row_count;
  update percha.prendas set activa = false, web_estado = 'oculta' where tienda_id = p_tienda and ejemplo;
  return n;
end $$;

create or replace function percha.ajustar_stock(p_tienda uuid, p_ajustes jsonb, p_motivo text) returns int
language plpgsql security definer set search_path = '' as $$
declare x jsonb; v percha.variantes; n int := 0;
begin
  perform percha_privado.exigir(p_tienda, 'admin');
  if length(trim(coalesce(p_motivo, ''))) < 3 then raise exception 'Escribe el motivo del ajuste' using errcode = '22023'; end if;
  for x in select * from jsonb_array_elements(p_ajustes) loop
    select * into v from percha.variantes where id = (x->>'variante_id')::uuid and tienda_id = p_tienda for update;
    if not found then raise exception 'Una de las tallas no es de esta tienda' using errcode = '22023'; end if;
    if (x->>'stock')::int < 0 then raise exception 'El stock no puede quedar negativo' using errcode = '22023'; end if;
    if (x->>'stock')::int <> v.stock then
      perform percha_privado.mover_stock(v.id, (x->>'stock')::int - v.stock, 'ajuste', trim(p_motivo), null); n := n + 1;
    end if;
  end loop;
  return n;
end $$;

-- Ingreso de mercadería: suma stock y actualiza el costo de la prenda (último costo).
create or replace function percha.ingresar_mercaderia(p_tienda uuid, p_datos jsonb, p_items jsonb) returns uuid
language plpgsql security definer set search_path = '' as $$
declare x jsonb; v percha.variantes; v_id uuid; v_uni int := 0; v_total numeric := 0; q int; c numeric;
begin
  perform percha_privado.exigir(p_tienda, 'admin');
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

-- ---------- Caja ----------
create or replace function percha.abrir_caja(p_tienda uuid, p_monto numeric) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  perform percha_privado.exigir(p_tienda);
  if p_monto is null or p_monto < 0 then raise exception 'El monto inicial no puede ser negativo' using errcode = '22023'; end if;
  insert into percha.cajas (tienda_id, user_id, monto_inicial) values (p_tienda, auth.uid(), p_monto) returning id into v_id;
  return v_id;
exception when unique_violation then raise exception 'Ya tienes una caja abierta' using errcode = '23505';
end $$;

create or replace function percha_privado.caja_abierta(p_tienda uuid) returns uuid language sql stable security definer set search_path = ''
as $$ select id from percha.cajas where tienda_id = p_tienda and user_id = auth.uid() and cerrada_at is null $$;

create or replace function percha_privado.efectivo_en_caja(p_caja uuid) returns numeric language sql stable security definer set search_path = ''
as $$ select c.monto_inicial + coalesce((select sum(m.monto) from percha.caja_movimientos m where m.caja_id = c.id and m.medio = 'efectivo'), 0)
        from percha.cajas c where c.id = p_caja $$;

create or replace function percha.mover_caja(p_tienda uuid, p_tipo text, p_monto numeric, p_concepto text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_caja uuid;
begin
  perform percha_privado.exigir(p_tienda);
  v_caja := percha_privado.caja_abierta(p_tienda);
  if v_caja is null then raise exception 'Abre tu caja primero' using errcode = '22023', hint = 'caja'; end if;
  if p_tipo not in ('ingreso', 'egreso') or coalesce(p_monto, 0) <= 0 or length(trim(coalesce(p_concepto, ''))) < 3 then
    raise exception 'Indica el monto y el concepto' using errcode = '22023'; end if;
  if p_tipo = 'egreso' and p_monto > percha_privado.efectivo_en_caja(v_caja) then
    raise exception 'No hay tanto efectivo en la caja' using errcode = '22023'; end if;
  insert into percha.caja_movimientos (caja_id, tienda_id, tipo, medio, monto, concepto)
  values (v_caja, p_tienda, p_tipo, 'efectivo', case when p_tipo = 'egreso' then -p_monto else p_monto end, trim(p_concepto));
end $$;

create or replace function percha.cerrar_caja(p_caja uuid, p_contado numeric, p_nota text default null) returns percha.cajas
language plpgsql security definer set search_path = '' as $$
declare v percha.cajas;
begin
  select * into v from percha.cajas where id = p_caja for update;
  if not found then raise exception 'La caja no existe' using errcode = 'P0002'; end if;
  if v.user_id <> auth.uid() then perform percha_privado.exigir(v.tienda_id, 'admin'); else perform percha_privado.exigir(v.tienda_id); end if;
  if v.cerrada_at is not null then raise exception 'La caja ya está cerrada' using errcode = '22023'; end if;
  if p_contado is null or p_contado < 0 then raise exception 'Escribe el efectivo contado' using errcode = '22023'; end if;
  update percha.cajas set cerrada_at = now(), esperado = percha_privado.efectivo_en_caja(p_caja), contado = p_contado, nota = nullif(trim(p_nota), '')
   where id = p_caja returning * into v;
  return v;
end $$;

-- ---------- Emisión ----------
create or replace function percha_privado.siguiente_numero(p_tienda uuid, p_entorno text, p_tipo text, p_afecta text, out serie text, out numero int)
language plpgsql security definer set search_path = '' as $$
begin
  update percha.series s set correlativo = s.correlativo + 1
   where s.tienda_id = p_tienda and s.entorno = p_entorno and s.tipo = p_tipo and s.afecta is not distinct from p_afecta
  returning s.serie, s.correlativo into serie, numero;
  if serie is null then raise exception 'La tienda no tiene serie para este comprobante' using errcode = '22023'; end if;
end $$;

-- Inserta una línea calculada. Los precios de ropa incluyen IGV: el total manda y la base sale de él.
create or replace function percha_privado.agregar_linea(p_comp percha.comprobantes, p_orden int, p_l jsonb, p_afectacion text) returns void
language plpgsql security definer set search_path = '' as $$
declare q int := (p_l->>'cantidad')::int; p numeric := round((p_l->>'precio')::numeric, 2); d numeric := round(coalesce((p_l->>'descuento')::numeric, 0), 2);
  t numeric := coalesce((p_l->>'importe')::numeric, round(q * p, 2) - d); base numeric; icb numeric := round(coalesce((p_l->>'icbper')::numeric, 0), 2);
begin
  if t < 0 then raise exception 'El descuento de "%" supera su precio', p_l->>'descripcion' using errcode = '22023'; end if;
  if t = 0 then raise exception '"%" no puede quedar en cero', p_l->>'descripcion' using errcode = '22023'; end if;
  base := case when p_afectacion = '10' then round(t / 1.18, 2) else t end;
  insert into percha.comprobante_items (comprobante_id, tienda_id, orden, variante_id, prenda_id, codigo, descripcion, talla, color, unidad, cantidad,
    precio, descuento, afectacion, valor_unitario, precio_unitario, valor_venta, igv, icbper_cantidad, icbper, total, costo_unitario, item_ref)
  values (p_comp.id, p_comp.tienda_id, p_orden, (p_l->>'variante_id')::uuid, (p_l->>'prenda_id')::uuid, p_l->>'codigo', left(p_l->>'descripcion', 250),
    p_l->>'talla', p_l->>'color', coalesce(p_l->>'unidad', 'NIU'), q, p, d, p_afectacion, round(base / q, 10), round(t / q, 10), base, t - base,
    coalesce((p_l->>'icbper_cantidad')::int, 0), icb, t + icb, coalesce((p_l->>'costo')::numeric, 0), (p_l->>'item_ref')::uuid);
end $$;

create or replace function percha_privado.totalizar(p_id uuid) returns void language sql security definer set search_path = '' as $$
  update percha.comprobantes c set
    total_gravado = x.g, total_exonerado = x.e, total_igv = x.i, total_icbper = x.b, total_descuentos = x.d, total = x.t
  from (select coalesce(sum(valor_venta) filter (where afectacion = '10'), 0) g, coalesce(sum(valor_venta) filter (where afectacion = '20'), 0) e,
               sum(igv) i, sum(icbper) b, sum(descuento) d, sum(total) t from percha.comprobante_items where comprobante_id = p_id) x
  where c.id = p_id
$$;

create or replace function percha_privado.registrar_cliente(p_tienda uuid, c jsonb) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if coalesce(c->>'tipo_doc', '0') = '0' or not percha_privado.documento_valido(c->>'tipo_doc', c->>'num_doc') then return null; end if;
  insert into percha.clientes (tienda_id, tipo_doc, num_doc, nombre, direccion, telefono, correo)
  values (p_tienda, c->>'tipo_doc', upper(c->>'num_doc'), trim(c->>'nombre'), nullif(trim(c->>'direccion'), ''), nullif(trim(c->>'telefono'), ''), nullif(trim(c->>'correo'), ''))
  on conflict (tienda_id, tipo_doc, num_doc) do update set
    direccion = coalesce(excluded.direccion, percha.clientes.direccion), telefono = coalesce(excluded.telefono, percha.clientes.telefono),
    correo = coalesce(excluded.correo, percha.clientes.correo)
  returning id into v_id;
  return v_id;
end $$;

-- Núcleo común de la venta en tienda y del cobro de un pedido web. p_lineas ya viene armado y validado.
create or replace function percha_privado.emitir(p_tienda uuid, p_datos jsonb, p_lineas jsonb, p_pagos jsonb) returns percha.comprobantes
language plpgsql security definer set search_path = '' as $$
declare t percha.tiendas; v percha.comprobantes; c jsonb := coalesce(p_datos->'cliente', '{}'); v_tipo text := p_datos->>'tipo'; v_serie text; v_num int;
  x jsonb; i int := 0; v_pagado numeric := 0; v_caja uuid; v_var percha.variantes; v_vale percha.vales; v_ahora timestamp := now() at time zone 'America/Lima';
begin
  select * into t from percha.tiendas where id = p_tienda;
  if v_tipo is null or v_tipo not in ('01', '03', 'NV') then raise exception 'Elige boleta, factura o nota de venta' using errcode = '22023'; end if;
  if t.ruc is null and t.sunat_entorno = 'produccion' then raise exception 'Falta el RUC de la tienda' using errcode = '22023'; end if;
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

-- Venta en tienda. p_items: {variante_id, cantidad, precio?, descuento?} o {bolsas: n}
create or replace function percha.vender(p_tienda uuid, p_datos jsonb, p_items jsonb, p_pagos jsonb) returns percha.comprobantes
language plpgsql security definer set search_path = '' as $$
declare v_rol text; t percha.tiendas; v percha.comprobantes; x jsonb; lineas jsonb := '[]'; r record; v_precio numeric; v_desc numeric; v_etiqueta numeric; q int;
begin
  v_rol := percha_privado.exigir(p_tienda);
  if p_datos->>'clave' is not null then
    select * into v from percha.comprobantes where tienda_id = p_tienda and clave = (p_datos->>'clave')::uuid;
    if found then return v; end if;
  end if;
  select * into t from percha.tiendas where id = p_tienda;
  if coalesce(jsonb_array_length(p_items), 0) = 0 then raise exception 'Agrega al menos una prenda' using errcode = '22023'; end if;
  for x in select * from jsonb_array_elements(p_items) loop
    if x ? 'bolsas' then
      q := (x->>'bolsas')::int;
      if q > 0 then
        -- ICBPER: S/ 0.50 por bolsa plástica (Ley 30884, tasa vigente desde 2023)
        lineas := lineas || jsonb_build_object('codigo', 'BOLSA', 'descripcion', 'Bolsa plástica', 'cantidad', q, 'precio', t.precio_bolsa,
          'icbper_cantidad', q, 'icbper', q * 0.50);
      end if;
      continue;
    end if;
    q := (x->>'cantidad')::int;
    if coalesce(q, 0) <= 0 then raise exception 'Revisa las cantidades' using errcode = '22023'; end if;
    select va.*, p.nombre, p.codigo as p_codigo, p.costo, coalesce(p.precio_oferta, p.precio) as precio into r
      from percha.variantes va join percha.prendas p on p.id = va.prenda_id
     where va.id = (x->>'variante_id')::uuid and va.tienda_id = p_tienda and va.activa and p.activa;
    if not found then raise exception 'Una de las prendas ya no está disponible' using errcode = '22023'; end if;
    v_etiqueta := r.precio;
    v_precio := coalesce(round((x->>'precio')::numeric, 2), v_etiqueta);
    v_desc := coalesce(round((x->>'descuento')::numeric, 2), 0);
    if v_precio <= 0 or v_desc < 0 then raise exception 'Revisa el precio y el descuento' using errcode = '22023'; end if;
    if v_rol = 'vendedor' and v_precio * q - v_desc < round(v_etiqueta * q * (1 - t.descuento_max_vendedor / 100), 2) then
      raise exception 'Como vendedor puedes descontar hasta % %%', trim_scale(t.descuento_max_vendedor) using errcode = '42501', hint = 'descuento'; end if;
    lineas := lineas || jsonb_build_object('variante_id', r.id, 'prenda_id', r.prenda_id, 'codigo', r.sku, 'descripcion',
      r.nombre || ' talla ' || r.talla || ' ' || lower(r.color), 'talla', r.talla, 'color', r.color, 'cantidad', q, 'precio', v_precio, 'descuento', v_desc, 'costo', r.costo);
  end loop;
  if jsonb_array_length(lineas) = 0 then raise exception 'Agrega al menos una prenda' using errcode = '22023'; end if;
  return percha_privado.emitir(p_tienda, p_datos - 'pedido_id', lineas, p_pagos);
end $$;

-- ---------- Devoluciones y cambios: nota de crédito ----------
-- p_items null = todo lo que queda; si no, [{item_id, cantidad}]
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
  if p_reembolso not in ('efectivo', 'yape', 'plin', 'tarjeta', 'transferencia', 'vale') then raise exception 'Elige cómo se devuelve el dinero' using errcode = '22023'; end if;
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

  if p_reembolso = 'vale' then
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

-- Deshace stock y dinero de una venta anulada (nota de venta, o baja aceptada por SUNAT).
create or replace function percha_privado.deshacer_venta(v percha.comprobantes) returns void language plpgsql security definer set search_path = '' as $$
declare it record; p record; v_caja uuid;
begin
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

create or replace function percha.anular_nota_venta(p_id uuid, p_motivo text) returns void language plpgsql security definer set search_path = '' as $$
declare v percha.comprobantes;
begin
  select * into v from percha.comprobantes where id = p_id for update;
  if not found then raise exception 'La nota de venta no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(v.tienda_id, 'admin');
  if v.tipo <> 'NV' or v.estado <> 'registrado' then raise exception 'Solo se anula así una nota de venta vigente' using errcode = '22023'; end if;
  if length(trim(coalesce(p_motivo, ''))) < 3 then raise exception 'Escribe el motivo' using errcode = '22023'; end if;
  update percha.comprobantes set estado = 'anulado', motivo = trim(p_motivo) where id = p_id;
  perform percha_privado.deshacer_venta(v);
end $$;

-- Un comprobante rechazado no vale: se vuelve a emitir con otro número y los datos corregidos, sin mover stock ni caja.
create or replace function percha.reemitir_rechazado(p_id uuid, p_cliente jsonb) returns percha.comprobantes
language plpgsql security definer set search_path = '' as $$
declare o percha.comprobantes; v percha.comprobantes; v_serie text; v_num int; v_ahora timestamp := now() at time zone 'America/Lima'; c jsonb := coalesce(p_cliente, '{}');
begin
  select * into o from percha.comprobantes where id = p_id for update;
  if not found then raise exception 'El comprobante no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(o.tienda_id);
  if o.estado <> 'rechazado' or o.reemplazado_por is not null then raise exception 'Solo se vuelve a emitir un comprobante rechazado' using errcode = '22023'; end if;
  if c ? 'tipo_doc' and not percha_privado.documento_valido(c->>'tipo_doc', c->>'num_doc') then raise exception 'El documento del cliente no es válido' using errcode = '22023'; end if;
  if (o.tipo = '01' or o.ref_tipo = '01') and coalesce(c->>'tipo_doc', o.cliente_tipo_doc) <> '6' then
    raise exception 'La factura necesita el RUC del cliente' using errcode = '22023'; end if;
  select s.serie, s.numero into v_serie, v_num from percha_privado.siguiente_numero(o.tienda_id, o.entorno, o.tipo, case when o.tipo = '07' then o.ref_tipo end) s;
  insert into percha.comprobantes (tienda_id, entorno, tipo, serie, numero, fecha_emision, hora_emision, estado, cliente_id, cliente_tipo_doc, cliente_num_doc, cliente_nombre,
     cliente_direccion, total_gravado, total_exonerado, total_igv, total_icbper, total_descuentos, total, ref_id, ref_tipo, ref_serie, ref_numero, motivo_codigo, motivo, pedido_id, user_id, nota)
  values (o.tienda_id, o.entorno, o.tipo, v_serie, v_num, v_ahora::date, v_ahora::time, 'emitido', coalesce(percha_privado.registrar_cliente(o.tienda_id, c), o.cliente_id),
     coalesce(c->>'tipo_doc', o.cliente_tipo_doc), coalesce(upper(c->>'num_doc'), o.cliente_num_doc), coalesce(nullif(trim(c->>'nombre'), ''), o.cliente_nombre),
     coalesce(nullif(trim(c->>'direccion'), ''), o.cliente_direccion), o.total_gravado, o.total_exonerado, o.total_igv, o.total_icbper, o.total_descuentos, o.total,
     o.ref_id, o.ref_tipo, o.ref_serie, o.ref_numero, o.motivo_codigo, o.motivo, o.pedido_id, auth.uid(), o.nota)
  returning * into v;
  insert into percha.comprobante_items (comprobante_id, tienda_id, orden, variante_id, prenda_id, codigo, descripcion, talla, color, unidad, cantidad, precio, descuento, afectacion,
     valor_unitario, precio_unitario, valor_venta, igv, icbper_cantidad, icbper, total, costo_unitario, item_ref)
  select v.id, tienda_id, orden, variante_id, prenda_id, codigo, descripcion, talla, color, unidad, cantidad, precio, descuento, afectacion,
     valor_unitario, precio_unitario, valor_venta, igv, icbper_cantidad, icbper, total, costo_unitario, item_ref from percha.comprobante_items where comprobante_id = o.id;
  insert into percha.comprobante_pagos (comprobante_id, tienda_id, medio, monto, referencia)
  select v.id, tienda_id, medio, monto, referencia from percha.comprobante_pagos where comprobante_id = o.id;
  update percha.comprobantes set reemplazado_por = v.id where id = o.id;
  update percha.pedidos set comprobante_id = v.id where comprobante_id = o.id;
  return v;
end $$;

-- ---------- Reportes ----------
-- Venta neta = boletas, facturas y notas de venta vigentes menos notas de crédito. Solo del entorno actual de la tienda.
create or replace function percha.reporte(p_tienda uuid, p_desde date, p_hasta date) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_ent text; r jsonb; v_dias int := p_hasta - p_desde + 1;
begin
  if not percha_privado.es_admin(p_tienda) then raise exception 'Los reportes son para el dueño o un administrador' using errcode = '42501'; end if;
  if p_hasta < p_desde or v_dias > 800 then raise exception 'Revisa las fechas' using errcode = '22023'; end if;
  select sunat_entorno into v_ent from percha.tiendas where id = p_tienda;
  with docs as (
    select c.*, case when c.tipo = '07' then -1 else 1 end as s from percha.comprobantes c
     where c.tienda_id = p_tienda and c.entorno = v_ent and c.estado in ('emitido', 'aceptado', 'anulando', 'registrado')
       and c.fecha_emision between p_desde - v_dias and p_hasta),
  act as (select * from docs where fecha_emision >= p_desde),
  its as (select i.*, a.s, a.user_id as vendedor from percha.comprobante_items i join act a on a.id = i.comprobante_id)
  select jsonb_build_object(
    'ventas', (select coalesce(sum(s * total), 0) from act),
    'ventas_antes', (select coalesce(sum(s * total), 0) from docs where fecha_emision < p_desde),
    'comprobantes', (select count(*) from act where s = 1),
    'comprobantes_antes', (select count(*) from docs where fecha_emision < p_desde and s = 1),
    'igv', (select coalesce(sum(s * total_igv), 0) from act),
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

-- Lo que hay que atender hoy (pantalla de inicio)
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

-- ---------- Prendas de ejemplo ----------
create or replace function percha_privado.cargar_ejemplo(p_tienda uuid) returns void language plpgsql security definer set search_path = '' as $$
declare r record; v_id uuid; c text; h text; tl text; i int; j int; n int := 0; k int := 0; colores text[]; tallas text[]; v_var uuid;
begin
  for r in select * from (values
    ('Jean recto índigo', 'Pantalones', 'jean', 'mujer', 129.90, null, 62, 'Denim rígido de 12 onzas con pierna recta y tiro alto.', '98 % algodón, 2 % elastano', 'Índigo:#2F4A73,Negro:#23262B', '26,28,30,32,34', true),
    ('Jean slim gris', 'Pantalones', 'jean', 'hombre', 139.90, 109.90, 66, 'Corte slim con elasticidad cómoda para todo el día.', '97 % algodón, 3 % elastano', 'Gris:#6B7280,Índigo:#2F4A73', '28,30,32,34,36', true),
    ('Polo pima cuello redondo', 'Polos', 'polo', 'unisex', 49.90, null, 19, 'Algodón pima peinado, suave desde el primer uso.', '100 % algodón pima', 'Blanco:#F4F4F0,Negro:#23262B,Verde:#3E6B52,Mostaza:#D9A62E', 'S,M,L,XL', true),
    ('Polo oversize estampado', 'Polos', 'polo', 'hombre', 59.90, 44.90, 22, 'Caída amplia y hombro bajo.', '100 % algodón jersey 24/1', 'Cochinilla:#A3154C,Arena:#D8C9AE', 'S,M,L,XL', false),
    ('Vestido midi de lino', 'Vestidos', 'vestido', 'mujer', 169.90, null, 78, 'Lino lavado con falda en A y bolsillos laterales.', '55 % lino, 45 % viscosa', 'Terracota:#B5583A,Oliva:#73783F', 'S,M,L', true),
    ('Vestido camisero', 'Vestidos', 'vestido', 'mujer', 149.90, 119.90, 70, 'Botones de nácar y lazo para ajustar la cintura.', '100 % algodón popelina', 'Celeste:#9DBBD6,Blanco:#F4F4F0', 'S,M,L,XL', false),
    ('Camisa Oxford', 'Camisas y blusas', 'camisa', 'hombre', 99.90, null, 42, 'La camisa que sirve para la oficina y para el sábado.', '100 % algodón Oxford', 'Blanco:#F4F4F0,Celeste:#9DBBD6', 'S,M,L,XL', false),
    ('Blusa con lazada', 'Camisas y blusas', 'camisa', 'mujer', 79.90, null, 33, 'Cuello con lazada y puños abotonados.', '100 % viscosa', 'Rosa palo:#DDA9A7,Negro:#23262B', 'S,M,L', false),
    ('Casaca denim', 'Casacas', 'casaca', 'unisex', 189.90, null, 88, 'Clásica, con bolsillos de pecho y costura contraste.', '100 % algodón', 'Índigo:#2F4A73,Negro:#23262B', 'S,M,L,XL', true),
    ('Polera con capucha', 'Chompas y poleras', 'polera', 'unisex', 119.90, null, 52, 'Franela perchada por dentro, capucha doble.', '80 % algodón, 20 % poliéster', 'Verde:#3E6B52,Melange:#A9ACB0,Cochinilla:#A3154C', 'S,M,L,XL', true),
    ('Falda plisada', 'Faldas', 'falda', 'mujer', 89.90, 69.90, 37, 'Plisado permanente que no pide plancha.', '100 % poliéster', 'Mostaza:#D9A62E,Negro:#23262B', 'S,M,L', false),
    ('Short cargo', 'Shorts', 'short', 'ninos', 59.90, null, 24, 'Cintura elástica y bolsillos que aguantan de todo.', '100 % algodón drill', 'Arena:#D8C9AE,Oliva:#73783F', '4,6,8,10,12', false)
  ) as e(nombre, cat, silueta, publico, precio, oferta, costo, descripcion, material, colores, tallas, destacada) loop
    n := n + 1;
    insert into percha.prendas (tienda_id, categoria_id, codigo, nombre, descripcion, publico, silueta, material, cuidados, precio, precio_oferta, costo, web_estado, destacada, ejemplo)
    values (p_tienda, (select id from percha.categorias where tienda_id = p_tienda and nombre = r.cat), 'E' || lpad(n::text, 3, '0'), r.nombre, r.descripcion, r.publico, r.silueta,
      r.material, 'Lavar a máquina con agua fría. Secar a la sombra.', r.precio, r.oferta, r.costo, case when n <= 10 then 'publicada' else 'pendiente' end, r.destacada, true)
    returning id into v_id;
    colores := string_to_array(r.colores, ','); tallas := string_to_array(r.tallas, ','); j := 0;
    foreach c in array colores loop
      h := split_part(c, ':', 2); i := 0; j := j + 1;
      foreach tl in array tallas loop
        i := i + 1; k := k + 1;
        insert into percha.variantes (tienda_id, prenda_id, talla, talla_orden, color, color_orden, color_hex, sku)
        values (p_tienda, v_id, tl, i, split_part(c, ':', 1), j, h, percha_privado.sku(p_tienda, 'E' || lpad(n::text, 3, '0'), split_part(c, ':', 1), tl)) returning id into v_var;
        perform percha_privado.mover_stock(v_var, (array[4, 7, 6, 3, 0, 5, 8, 2, 5, 1])[1 + k % 10], 'inicial', 'Prenda de ejemplo', null);
      end loop;
    end loop;
  end loop;
end $$;

