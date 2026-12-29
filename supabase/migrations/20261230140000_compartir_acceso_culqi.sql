-- =====================================================================
-- Percha · enlaces para compartir, contraseña por correo y pago en línea con Culqi
-- =====================================================================

-- Las webs publicadas, para armar las páginas que leen WhatsApp y Google. Es lo mismo que ya ve cualquiera que entre a cada una.
create function percha.webs_en_linea() returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(t.slug order by t.slug), '[]') from percha.tiendas t join percha.tienda_web w on w.tienda_id = t.id where t.activa and w.en_linea and w.publicado is not null $$;

-- ---------- Contraseña por correo ----------
-- Solo cuentas creadas por Percha: las de ROM Systems, que comparten el servidor, nunca se tocan.
create table percha.recuperaciones (
  token_hash bytea primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  vence timestamptz not null, usado_at timestamptz, created_at timestamptz not null default now()
);
create index recuperaciones_cuenta on percha.recuperaciones (user_id, created_at);
alter table percha.recuperaciones enable row level security;
revoke all on percha.recuperaciones from anon, authenticated;
grant all on percha.recuperaciones to service_role;

create function percha.pedir_recuperacion(p_correo text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_nombre text; v_token text := percha_privado.token();
begin
  select u.id, (select m.nombre from percha.miembros m join percha.tiendas t on t.id = m.tienda_id where m.user_id = u.id and m.activo and t.activa order by m.created_at limit 1) into v_id, v_nombre
    from auth.users u where lower(u.email) = lower(trim(p_correo)) and u.raw_app_meta_data->>'origen' = 'percha';
  if v_id is null or v_nombre is null then return null; end if;
  if (select count(*) from percha.recuperaciones where user_id = v_id and created_at > now() - interval '1 hour') >= 3 then return null; end if;
  insert into percha.recuperaciones (token_hash, user_id, vence) values (sha256(convert_to(v_token, 'utf8')), v_id, now() + interval '30 minutes');
  return jsonb_build_object('token', v_token, 'nombre', v_nombre);
end $$;
create function percha.usar_recuperacion(p_token text) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  update percha.recuperaciones set usado_at = now() where token_hash = sha256(convert_to(coalesce(p_token, ''), 'utf8')) and usado_at is null and vence > now() returning user_id into v_id;
  if v_id is null then raise exception 'El enlace ya venció o ya se usó. Pide otro' using errcode = '22023'; end if;
  delete from percha.recuperaciones where user_id = v_id and usado_at is null;
  begin delete from auth.sessions where user_id = v_id; exception when others then null; end;      -- quien estuviera dentro con la clave anterior, sale
  return v_id;
end $$;
select cron.schedule('percha-recuperaciones', '37 8 * * *', $c$delete from percha.recuperaciones where created_at < now() - interval '7 days'$c$);

-- ---------- Pago en línea con Culqi ----------
-- Cada tienda usa su propia cuenta de Culqi: el dinero le llega directo. La llave secreta va cifrada en Vault y solo la usa la función percha-culqi.
create table percha.pasarelas (
  tienda_id uuid primary key references percha.tiendas (id) on delete cascade,
  llave_publica text not null check (llave_publica ~ '^pk_(test|live)_[A-Za-z0-9]+$'),
  secreto_id uuid not null,
  activa boolean not null default true,
  updated_at timestamptz not null default now()
);
alter table percha.pasarelas enable row level security;
revoke all on percha.pasarelas from anon, authenticated;
grant all on percha.pasarelas to service_role;
grant select (tienda_id, llave_publica, activa, updated_at) on percha.pasarelas to authenticated;
create policy leer on percha.pasarelas for select to authenticated using (percha_privado.es_admin(tienda_id));
create function percha_privado.pasarela_borrada() returns trigger language plpgsql security definer set search_path = '' as $$
begin delete from vault.secrets where id = old.secreto_id; return old; end $$;
create trigger pasarelas_secreto after delete on percha.pasarelas for each row execute function percha_privado.pasarela_borrada();

alter table percha.pedidos drop constraint pedidos_metodo_pago_check, add constraint pedidos_metodo_pago_check check (metodo_pago in ('yape', 'plin', 'transferencia', 'contraentrega', 'en_linea'));
alter table percha.pedidos add column cargo_id text unique, add column cobro_intento_at timestamptz;

create function percha_privado.emitir_pagado(p_pedido uuid, p_medio text, p_ref text) returns void language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos; t percha.tiendas;
begin
  select * into v from percha.pedidos where id = p_pedido for update;
  select * into t from percha.tiendas where id = v.tienda_id;
  if v.tipo_doc = '6' then
    update percha.pedidos set pago_aviso = 'Pidió factura: revisa la razón social y emítela' where id = v.id;
    return;
  end if;
  begin
    if not exists (select 1 from percha.reservas where pedido_id = v.id) and not percha_privado.reservar_pedido(v) then raise exception 'Ya no hay stock de todas las prendas'; end if;
    perform percha_privado.cobrar_pedido(v.id, jsonb_build_object('tipo', case when t.ruc is null and t.dni is not null then 'NV' else '03' end,
      'cliente', case when v.tipo_doc = '0' then jsonb_build_object('tipo_doc', '0') else jsonb_build_object('tipo_doc', v.tipo_doc, 'num_doc', v.num_doc, 'nombre', v.nombre, 'telefono', v.telefono) end),
      jsonb_build_array(jsonb_build_object('medio', p_medio, 'monto', v.total, 'referencia', p_ref)));
  exception when others then
    update percha.pedidos set pago_aviso = left(sqlerrm, 200) where id = v.id;
  end;
end $$;
create or replace function percha_privado.confirmar_pago(p_pago uuid, p_pedido uuid) returns void language plpgsql security definer set search_path = '' as $$
declare g percha.pagos_recibidos; v percha.pedidos; v_ref text;
begin
  select * into v from percha.pedidos where id = p_pedido for update;
  select * into g from percha.pagos_recibidos where id = p_pago;
  if v.comprobante_id is not null or v.pago_at is not null then raise exception 'Ese pedido ya está pagado' using errcode = '22023'; end if;
  if v.estado = 'cancelado' then raise exception 'Ese pedido está cancelado' using errcode = '22023'; end if;
  v_ref := left(concat_ws(', ', nullif(g.nombre, ''), 'cód. ' || g.codigo), 60);
  update percha.pagos_recibidos set estado = 'asignado', pedido_id = v.id, sugerido_id = null, varios = false, motivo = null where id = g.id;
  update percha.pedidos set pago_at = g.recibido_at, pago_de = nullif(g.nombre, ''), operacion = coalesce(operacion, left(g.codigo, 40)), updated_at = now() where id = v.id;
  perform percha_privado.emitir_pagado(v.id, g.app, v_ref);
end $$;

create function percha.culqi_guardar(p_tienda uuid, p_publica text, p_secreta text) returns void language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if left(p_publica, 7) <> replace(left(p_secreta, 7), 'sk', 'pk') then raise exception 'Una llave es de pruebas y la otra de producción' using errcode = '22023'; end if;
  select secreto_id into v_id from percha.pasarelas where tienda_id = p_tienda;
  if v_id is null then v_id := vault.create_secret(p_secreta, 'percha_culqi_' || p_tienda, 'Llave secreta de Culqi'); else perform vault.update_secret(v_id, p_secreta); end if;
  insert into percha.pasarelas (tienda_id, llave_publica, secreto_id) values (p_tienda, p_publica, v_id)
  on conflict (tienda_id) do update set llave_publica = p_publica, secreto_id = v_id, activa = true, updated_at = now();
end $$;
create function percha.culqi_quitar(p_tienda uuid) returns void language plpgsql security definer set search_path = '' as $$
begin perform percha_privado.exigir(p_tienda, 'admin'); delete from percha.pasarelas where tienda_id = p_tienda; end $$;

-- Antes de cobrar: que nadie más esté pagando el mismo pedido y que las prendas sigan ahí. Así no se cobra algo que no hay.
create function percha.culqi_reservar(p_token text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos; g percha.pasarelas;
begin
  select * into v from percha.pedidos where token = p_token for update;
  if not found then raise exception 'No encontramos tu pedido' using errcode = 'P0002'; end if;
  if v.comprobante_id is not null or v.pago_at is not null then return jsonb_build_object('ya_pagado', true); end if;
  if v.estado = 'cancelado' then raise exception 'Este pedido fue cancelado' using errcode = '22023'; end if;
  if v.cobro_intento_at > now() - interval '60 seconds' then raise exception 'Tu pago anterior se está procesando. Espera un minuto' using errcode = '55P03'; end if;
  select * into g from percha.pasarelas where tienda_id = v.tienda_id and activa;
  if not found then raise exception 'La tienda no recibe pagos en línea por ahora' using errcode = '22023'; end if;
  if not exists (select 1 from percha.reservas where pedido_id = v.id) and not percha_privado.reservar_pedido(v) then raise exception 'Una prenda de tu pedido se agotó. Escríbenos antes de pagar' using errcode = '22023', hint = 'stock'; end if;
  update percha.pedidos set cobro_intento_at = now(), reserva_hasta = greatest(reserva_hasta, now() + interval '1 hour') where id = v.id;
  return jsonb_build_object('pedido_id', v.id, 'tienda_id', v.tienda_id, 'numero', v.numero, 'centimos', round(v.total * 100)::int, 'nombre', v.nombre, 'telefono', v.telefono, 'correo', v.correo, 'direccion', v.direccion,
    'publica', g.llave_publica, 'secreta', (select decrypted_secret from vault.decrypted_secrets where id = g.secreto_id));
end $$;
create function percha.culqi_soltar(p_pedido uuid) returns void language sql security definer set search_path = '' as $$ update percha.pedidos set cobro_intento_at = null where id = p_pedido $$;
create function percha.culqi_secreta(p_pedido uuid) returns text language sql stable security definer set search_path = '' as $$
  select s.decrypted_secret from percha.pedidos p join percha.pasarelas g on g.tienda_id = p.tienda_id join vault.decrypted_secrets s on s.id = g.secreto_id where p.id = p_pedido $$;
-- Se puede repetir: el aviso de Culqi y la respuesta del cobro llegan por separado.
create function percha.culqi_confirmar(p_pedido uuid, p_cargo text, p_centimos int, p_medio text, p_detalle text default '') returns jsonb language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos;
begin
  select * into v from percha.pedidos where id = p_pedido for update;
  if not found then return jsonb_build_object('ignorado', true); end if;
  if v.cargo_id = p_cargo then return jsonb_build_object('repetido', true); end if;
  if v.pago_at is not null or v.comprobante_id is not null then
    update percha.pedidos set pago_aviso = left('Pagó dos veces: devuelve el cargo ' || p_cargo || ' en Culqi', 200) where id = v.id;
    return jsonb_build_object('revisar', true);
  end if;
  update percha.pedidos set cargo_id = p_cargo, pago_at = now(), pago_de = null, cobro_intento_at = null, operacion = left(p_cargo, 40), updated_at = now() where id = v.id;
  if round(v.total * 100)::int <> p_centimos then
    update percha.pedidos set pago_aviso = 'Culqi cobró S/ ' || trim(to_char(p_centimos / 100.0, '999990.00')) || ' y el pedido es de S/ ' || v.total where id = v.id;
    return jsonb_build_object('revisar', true);
  end if;
  perform percha_privado.emitir_pagado(v.id, case when p_medio = 'yape' then 'yape' else 'tarjeta' end, left('Culqi ' || concat_ws(' ', p_cargo, nullif(p_detalle, '')), 60));
  return jsonb_build_object('comprobante', (select comprobante_id is not null from percha.pedidos where id = v.id));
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
      when 'contraentrega' then w.contraentrega when 'en_linea' then exists (select 1 from percha.pasarelas g where g.tienda_id = t.id and g.activa) else false end) then raise exception 'Elige una forma de pago disponible' using errcode = '22023', hint = 'metodo_pago'; end if;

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
    'pago', case when v.comprobante_id is null and v.pago_at is null and v.estado <> 'cancelado' then jsonb_build_object('titular', w.titular_pago, 'culqi', case when v.metodo_pago = 'en_linea' then (select jsonb_build_object('llave', g.llave_publica, 'correo', v.correo, 'pruebas', g.llave_publica like 'pk\_test%') from percha.pasarelas g where g.tienda_id = v.tienda_id and g.activa) end, 'qr', case v.metodo_pago when 'yape' then w.yape_qr when 'plin' then w.plin_qr end,
        'destino', case v.metodo_pago when 'yape' then w.yape when 'plin' then w.plin when 'transferencia' then w.cuenta_bancaria end) end,
    'items', (select jsonb_agg(jsonb_build_object('descripcion', i.descripcion, 'talla', i.talla, 'color', i.color, 'cantidad', i.cantidad, 'total', i.total) order by i.descripcion, i.talla)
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

select percha_privado.cerrar_funciones(array['webs_en_linea'], array['pedir_recuperacion', 'usar_recuperacion', 'culqi_guardar', 'culqi_reservar', 'culqi_soltar', 'culqi_secreta', 'culqi_confirmar']);
