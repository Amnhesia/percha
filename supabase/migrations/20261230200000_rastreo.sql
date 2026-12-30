-- =====================================================================
-- Percha · los envíos por Shalom se actualizan solos
-- Shalom no ofrece una API. 17TRACK sí, oficial y documentada (api.17track.net), y lista a Shalom entre sus couriers (101235).
-- Cada tienda conecta su propia cuenta. A 17TRACK solo se le manda el número de orden: ningún dato del comprador.
-- =====================================================================
create table percha.rastreos (
  tienda_id uuid primary key references percha.tiendas (id) on delete cascade,
  secreto_id uuid not null,
  restantes int,                         -- envíos que le quedan en 17TRACK
  error text,                            -- por qué no se pudo leer la última vez
  leido_at timestamptz, intento_at timestamptz,
  created_at timestamptz not null default now()
);
alter table percha.rastreos enable row level security;
revoke all on percha.rastreos from anon, authenticated;
grant all on percha.rastreos to service_role;
grant select (tienda_id, restantes, error, leido_at) on percha.rastreos to authenticated;
create policy leer on percha.rastreos for select to authenticated using (percha_privado.es_admin(tienda_id));
create trigger rastreos_secreto after delete on percha.rastreos for each row execute function percha_privado.pasarela_borrada();

alter table percha.pedidos add column envio_rastreo text check (envio_rastreo in ('registrado', 'en_camino', 'llego', 'entregado', 'problema')),
  add column envio_eventos jsonb not null default '[]', add column envio_aviso text;

-- ---------- Conectar ----------
create function percha.rastreo_conectar(p_tienda uuid, p_llave text, p_restantes int) returns void language plpgsql security definer set search_path = '' as $$
declare v uuid;
begin
  select secreto_id into v from percha.rastreos where tienda_id = p_tienda for update;
  if found then perform vault.update_secret(v, p_llave); update percha.rastreos set restantes = p_restantes, error = null, intento_at = null where tienda_id = p_tienda;
  else insert into percha.rastreos (tienda_id, secreto_id, restantes) values (p_tienda, vault.create_secret(p_llave, 'percha_rastreo_' || p_tienda, 'Llave de 17TRACK'), p_restantes); end if;
end $$;
create function percha.rastreo_desconectar(p_tienda uuid) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not percha_privado.es_admin(p_tienda) then raise exception 'Solo el dueño o un administrador cambia el rastreo' using errcode = '42501'; end if;
  delete from percha.rastreos where tienda_id = p_tienda;
end $$;

-- ---------- Leer ----------
-- Qué hay que consultar, tomando el turno: cada tienda se lee como mucho cada 25 minutos, o cada 20 segundos si lo pide su equipo.
create function percha.rastreo_turno(p_tienda uuid default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v jsonb;
begin
  update percha.pedidos set estado = 'entregado', updated_at = now() where estado = 'enviado' and envio_rastreo = 'entregado' and comprobante_id is not null;          -- se cobró después de que Shalom lo entregó
  with toca as (
    update percha.rastreos r set intento_at = now()
     where (p_tienda is null or r.tienda_id = p_tienda) and (r.intento_at is null or r.intento_at < now() - (case when p_tienda is null then interval '25 minutes' else interval '20 seconds' end))
       and exists (select 1 from percha.pedidos p where p.tienda_id = r.tienda_id and p.courier = 'shalom' and p.estado = 'enviado' and p.envio_at > now() - interval '30 days' and p.envio_rastreo is distinct from 'entregado')
    returning r.tienda_id, r.secreto_id)
  select jsonb_agg(jsonb_build_object('tienda', t.tienda_id, 'llave', s.decrypted_secret, 'pedidos', (
      select jsonb_agg(jsonb_build_object('id', q.id, 'orden', q.envio_orden, 'desde', q.envio_at, 'registrado', q.envio_rastreo is not null)) from (
        select id, envio_orden, envio_at, envio_rastreo from percha.pedidos p where p.tienda_id = t.tienda_id and p.courier = 'shalom' and p.estado = 'enviado' and p.envio_at > now() - interval '30 days' and p.envio_rastreo is distinct from 'entregado'
         order by envio_at desc limit 200) q))) into v
    from toca t join vault.decrypted_secrets s on s.id = t.secreto_id;
  return coalesce(v, '[]');
end $$;

-- Anota lo leído. Devuelve los que acaban de llegar a su agencia, para avisar al comprador.
create function percha.rastreo_anotar(p_tienda uuid, p_lista jsonb, p_restantes int default null, p_error text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare x record; v percha.pedidos; v_r text; v_llego timestamptz; v_nuevos jsonb := '[]';
begin
  update percha.rastreos set restantes = coalesce(p_restantes, restantes), error = left(p_error, 300), leido_at = case when p_error is null then now() else leido_at end where tienda_id = p_tienda;
  for x in select * from jsonb_to_recordset(coalesce(p_lista, '[]')) j(id uuid, orden text, rastreo text, eventos jsonb, aviso text, cuando timestamptz) loop
    select * into v from percha.pedidos where id = x.id and tienda_id = p_tienda and envio_orden = x.orden and estado = 'enviado' for update;
    continue when not found;
    -- Lo que ya llegó no vuelve a estar en camino.
    v_r := case when v.envio_rastreo in ('llego', 'entregado') and x.rastreo not in ('entregado', 'problema') then v.envio_rastreo else x.rastreo end;
    v_llego := coalesce(v.envio_llego_at, case when v_r in ('llego', 'entregado') then greatest(least(coalesce(x.cuando, now()), now()), v.envio_at) end);
    continue when v_r is not distinct from v.envio_rastreo and coalesce(x.eventos, v.envio_eventos) = v.envio_eventos and left(x.aviso, 300) is not distinct from v.envio_aviso and v_llego is not distinct from v.envio_llego_at;
    update percha.pedidos set envio_rastreo = v_r, envio_eventos = coalesce(x.eventos, envio_eventos), envio_aviso = left(x.aviso, 300), envio_llego_at = v_llego,
        estado = case when v_r = 'entregado' and comprobante_id is not null then 'entregado' else estado end, updated_at = now() where id = v.id;
    if v.envio_llego_at is null and v_r = 'llego' then
      v_nuevos := v_nuevos || (select jsonb_build_object('token', v.token, 'numero', v.numero, 'nombre', split_part(v.nombre, ' ', 1), 'correo', v.correo, 'tienda', t.nombre, 'slug', t.slug, 'agencia', v.agencia->>'nombre', 'direccion', v.agencia->>'direccion', 'pagado', v.comprobante_id is not null or v.pago_at is not null)
        from percha.tiendas t where t.id = p_tienda);
    end if;
  end loop;
  return v_nuevos;
end $$;

create function percha_privado.despertar_rastreo() returns void language plpgsql security definer set search_path = '' as $$
declare v_url text;
begin
  select valor into v_url from percha_privado.ajustes where clave = 'url_funciones';
  if v_url is null or not exists (select 1 from percha.rastreos r join percha.pedidos p on p.tienda_id = r.tienda_id where p.courier = 'shalom' and p.estado = 'enviado' and p.envio_at > now() - interval '30 days') then return; end if;
  perform net.http_post(url := v_url || '/functions/v1/percha-rastreo', body := '{"accion":"cola"}'::jsonb, timeout_milliseconds := 5000);
end $$;
select cron.schedule('percha-rastreo', '9,39 * * * *', 'select percha_privado.despertar_rastreo()');

-- ---------- Pedidos ----------
create or replace function percha.registrar_envio(p_id uuid, p_orden text, p_codigo text, p_clave text default null) returns void language plpgsql security definer set search_path = '' as $$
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
  update percha.pedidos set envio_orden = v_o, envio_codigo = v_c, envio_clave = v_k, envio_at = coalesce(envio_at, now()), estado = 'enviado', updated_at = now(),
      -- Con otro número de orden, lo rastreado antes era de otro paquete.
      envio_rastreo = case when envio_orden is not distinct from v_o then envio_rastreo end, envio_eventos = case when envio_orden is not distinct from v_o then envio_eventos else '[]' end,
      envio_aviso = case when envio_orden is not distinct from v_o then envio_aviso end, envio_llego_at = case when envio_orden is null or envio_orden = v_o then envio_llego_at end
    where id = p_id;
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
    'envio', case when v.envio_at is not null then jsonb_build_object('orden', v.envio_orden, 'codigo', v.envio_codigo, 'llego_at', v.envio_llego_at, 'con_clave', v.envio_clave is not null, 'rastreo', v.envio_rastreo, 'eventos', v.envio_eventos,
        'clave', case when v.comprobante_id is not null or v.pago_at is not null then v.envio_clave end) end,
    'slug', t.slug, 'reserva_hasta', case when exists (select 1 from percha.reservas r where r.pedido_id = v.id) then v.reserva_hasta end,
    'reservado', exists (select 1 from percha.reservas r where r.pedido_id = v.id),
    'pago', case when v.comprobante_id is null and v.pago_at is null and v.estado <> 'cancelado' then jsonb_build_object('titular', w.titular_pago, 'culqi', case when v.metodo_pago = 'en_linea' then (select jsonb_build_object('llave', g.llave_publica, 'correo', v.correo, 'pruebas', g.llave_publica like 'pk\_test%') from percha.pasarelas g where g.tienda_id = v.tienda_id and g.activa) end, 'qr', case v.metodo_pago when 'yape' then w.yape_qr when 'plin' then w.plin_qr end,
        'destino', case v.metodo_pago when 'yape' then w.yape when 'plin' then w.plin when 'transferencia' then w.cuenta_bancaria end) end,
    'items', (select jsonb_agg(jsonb_build_object('descripcion', i.descripcion, 'talla', i.talla, 'color', i.color, 'cantidad', i.cantidad, 'total', i.total, 'variante_id', i.variante_id) order by i.descripcion, i.talla)
                from percha.pedido_items i where i.pedido_id = v.id));
end $$;

select percha_privado.cerrar_funciones(array[]::text[], array['rastreo_conectar', 'rastreo_turno', 'rastreo_anotar']);
