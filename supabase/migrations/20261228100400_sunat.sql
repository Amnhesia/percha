-- =====================================================================
-- Percha · envío a SUNAT (la firma y el envío ocurren en la Edge Function "sunat")
-- =====================================================================
create extension if not exists pg_net;
create extension if not exists pg_cron;

create table percha_privado.ajustes (clave text primary key, valor text not null);
create table percha_privado.cola_turno (id boolean primary key default true check (id), ultimo timestamptz not null default 'epoch');
insert into percha_privado.cola_turno default values;

-- ---------- Datos que firma la función ----------
create or replace function percha_privado.payload_sunat(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v percha.comprobantes; t percha.tiendas; u percha.ubigeos; r percha.comprobantes;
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
  return jsonb_build_object('entorno', v.entorno, 'tienda_id', v.tienda_id,
    'emisor', jsonb_build_object('ruc', t.ruc, 'razon_social', coalesce(t.razon_social, t.nombre), 'nombre_comercial', t.nombre, 'direccion', coalesce(t.direccion, '-'), 'cod_local', '0000',
      'ubigeo', coalesce(t.ubigeo, '150101'), 'departamento', coalesce(u.departamento, 'LIMA'), 'provincia', coalesce(u.provincia, 'LIMA'), 'distrito', coalesce(u.distrito, 'LIMA')),
    'comprobante', jsonb_build_object('tipo', v.tipo, 'serie', v.serie, 'numero', v.numero, 'fecha_emision', v.fecha_emision::text || 'T' || v.hora_emision::text || '-05:00',
      'moneda', 'PEN', 'forma_pago', 'contado', 'tipo_operacion', '0101',
      'cliente', jsonb_build_object('tipo_doc', v.cliente_tipo_doc, 'num_doc', v.cliente_num_doc, 'razon_social', upper(v.cliente_nombre), 'direccion', v.cliente_direccion),
      'ref', case when v.ref_id is not null then jsonb_build_object('tipo', v.ref_tipo, 'serie', v.ref_serie, 'numero', v.ref_numero) end,
      'motivo_codigo', v.motivo_codigo, 'motivo_descripcion', v.motivo, 'cuotas', '[]'::jsonb,
      'items', (select jsonb_agg(jsonb_build_object('codigo', i.codigo, 'descripcion', i.descripcion, 'unidad', i.unidad, 'cantidad', i.cantidad, 'valor_unitario', i.valor_unitario,
          'precio_unitario', i.precio_unitario, 'valor_venta', i.valor_venta, 'igv', i.igv, 'afectacion_igv', i.afectacion, 'icbper_cantidad', i.icbper_cantidad, 'icbper', i.icbper,
          'total_impuestos', i.igv + i.icbper) order by i.orden) from percha.comprobante_items i where i.comprobante_id = v.id),
      'totales', jsonb_build_object('total_gravado', v.total_gravado, 'total_exonerado', v.total_exonerado, 'total_inafecto', 0, 'total_gratuito', 0, 'total_exportacion', 0,
          'total_igv', v.total_igv, 'total_igv_gratuito', 0, 'total_isc', 0, 'total_icbper', v.total_icbper, 'total', v.total, 'total_pagar', v.total)));
end $$;

-- Puerta del equipo de la tienda
create or replace function percha.sunat_preparar(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_tienda uuid;
begin
  select tienda_id into v_tienda from percha.comprobantes where id = p_id;
  if v_tienda is null or not percha_privado.es_miembro(v_tienda) then raise exception 'El comprobante no existe' using errcode = '42501'; end if;
  return percha_privado.payload_sunat(p_id);
end $$;

-- Puerta del envío automático. Se envía aunque la tienda quede suspendida: la obligación ya nació.
create or replace function percha.sunat_preparar_servicio(p_id uuid) returns jsonb language sql stable security definer set search_path = '' as $$ select percha_privado.payload_sunat(p_id) $$;

create or replace function percha.sunat_reclamar(p_id uuid) returns boolean language plpgsql security definer set search_path = '' as $$
begin
  update percha.comprobantes set sunat_reclamado_at = now() where id = p_id and estado = 'emitido'
    and (sunat_reclamado_at is null or sunat_reclamado_at < now() - interval '2 minutes');
  return found;
end $$;

-- Falla de conexión o de credenciales: espera creciente (2, 5, 15, 30, 60 min y luego cada 3 h)
create or replace function percha.sunat_falla(p_id uuid, p_mensaje text) returns void language sql security definer set search_path = '' as $$
  update percha.comprobantes set sunat_intentos = sunat_intentos + 1, sunat_error = left(p_mensaje, 600), sunat_reclamado_at = null,
    sunat_proximo = now() + (coalesce((array[2, 5, 15, 30, 60])[sunat_intentos + 1], 180) || ' minutes')::interval
   where id = p_id and estado = 'emitido'
$$;

create or replace function percha.sunat_resultado(p_id uuid, r jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare v percha.comprobantes;
begin
  if r->>'estado' not in ('aceptado', 'rechazado') then raise exception 'Resultado no válido'; end if;
  update percha.comprobantes set estado = r->>'estado', sunat_codigo = r->>'codigo', sunat_descripcion = r->>'descripcion', sunat_observaciones = r->>'observaciones',
    hash = r->>'hash', xml_path = coalesce(r->>'xml_path', xml_path), cdr_path = coalesce(r->>'cdr_path', cdr_path), sunat_error = null, sunat_reclamado_at = null, sunat_proximo = null
   where id = p_id and estado = 'emitido' returning * into v;
  -- Una nota de crédito rechazada deja libre lo que acreditaba, para poder emitirla de nuevo.
  -- El stock y el dinero devueltos no cambian: la devolución física ya ocurrió (se vuelve a emitir con otro número).
end $$;

-- ---------- Bajas ----------
create or replace function percha.sunat_preparar_baja(p_comprobante uuid, p_motivo text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v percha.comprobantes; t percha.tiendas; l percha.sunat_lotes; v_tipo text; v_corr int; v_datos jsonb;
begin
  select * into v from percha.comprobantes where id = p_comprobante for update;
  if not found then raise exception 'El comprobante no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(v.tienda_id, 'admin');
  if v.tipo not in ('01', '03') then raise exception 'Solo se dan de baja facturas y boletas' using errcode = '22023'; end if;
  if v.estado <> 'aceptado' then raise exception 'Solo se da de baja un comprobante aceptado por SUNAT' using errcode = '22023'; end if;
  if v.acreditado > 0 then raise exception 'El comprobante tiene una nota de crédito: ya no se puede dar de baja' using errcode = '22023'; end if;
  if percha_privado.hoy() - v.fecha_emision > 7 then raise exception 'Pasaron más de 7 días: usa una nota de crédito' using errcode = '22023'; end if;
  if length(trim(coalesce(p_motivo, ''))) < 3 then raise exception 'Escribe el motivo' using errcode = '22023'; end if;
  v_tipo := case when v.tipo = '01' then 'RA' else 'RC' end;
  select * into t from percha.tiendas where id = v.tienda_id for update;
  select coalesce(max(correlativo), 0) + 1 into v_corr from percha.sunat_lotes where tienda_id = v.tienda_id and entorno = v.entorno and tipo = v_tipo and fecha = percha_privado.hoy();
  insert into percha.sunat_lotes (tienda_id, entorno, tipo, fecha, correlativo, comprobante_id, motivo)
  values (v.tienda_id, v.entorno, v_tipo, percha_privado.hoy(), v_corr, v.id, trim(p_motivo)) returning * into l;
  v_datos := jsonb_build_object('fecha_generacion', v.fecha_emision, 'fecha_comunicacion', l.fecha, 'correlativo', v_corr);
  return jsonb_build_object('lote_id', l.id, 'tipo', v_tipo, 'entorno', v.entorno, 'tienda_id', v.tienda_id,
    'emisor', jsonb_build_object('ruc', t.ruc, 'razon_social', coalesce(t.razon_social, t.nombre)),
    'baja', v_datos || jsonb_build_object('documentos', jsonb_build_array(jsonb_build_object('tipo', v.tipo, 'serie', v.serie, 'numero', v.numero, 'motivo', trim(p_motivo)))),
    'resumen', v_datos || jsonb_build_object('boletas', jsonb_build_array(jsonb_build_object('tipo', v.tipo, 'serie', v.serie, 'numero', v.numero, 'estado', '3',
        'cliente_tipo_doc', v.cliente_tipo_doc, 'cliente_num_doc', v.cliente_num_doc, 'total', v.total, 'gravado', v.total_gravado, 'exonerado', v.total_exonerado, 'inafecto', 0,
        'igv', v.total_igv, 'icbper', v.total_icbper))));
end $$;

create or replace function percha.sunat_lote_ticket(p_lote uuid, p_ticket text, p_xml_path text, p_error text) returns void language plpgsql security definer set search_path = '' as $$
declare l percha.sunat_lotes;
begin
  update percha.sunat_lotes set estado = case when p_ticket is null then 'error' else 'enviado' end, ticket = p_ticket, xml_path = p_xml_path, sunat_descripcion = p_error
   where id = p_lote returning * into l;
  if p_ticket is not null then update percha.comprobantes set estado = 'anulando', motivo = l.motivo where id = l.comprobante_id and estado = 'aceptado'; end if;
end $$;

create or replace function percha.sunat_lote_datos(p_lote uuid) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('lote_id', l.id, 'ticket', l.ticket, 'entorno', l.entorno, 'tienda_id', l.tienda_id, 'emisor', jsonb_build_object('ruc', t.ruc))
    from percha.sunat_lotes l join percha.tiendas t on t.id = l.tienda_id where l.id = p_lote and l.estado = 'enviado'
$$;

create or replace function percha.sunat_lote_resultado(p_lote uuid, r jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare l percha.sunat_lotes; v percha.comprobantes;
begin
  update percha.sunat_lotes set consultado_at = now() where id = p_lote;
  if r->>'estado' not in ('aceptado', 'rechazado') then return; end if;
  update percha.sunat_lotes set estado = r->>'estado', sunat_codigo = r->>'codigo', sunat_descripcion = r->>'descripcion', cdr_path = r->>'cdr_path'
   where id = p_lote and estado = 'enviado' returning * into l;
  if not found then return; end if;
  if r->>'estado' = 'aceptado' then
    update percha.comprobantes set estado = 'anulado' where id = l.comprobante_id and estado = 'anulando' returning * into v;
    if found then perform percha_privado.deshacer_venta(v); end if;
  else
    update percha.comprobantes set estado = 'aceptado', motivo = null where id = l.comprobante_id and estado = 'anulando';
  end if;
end $$;

-- ---------- Cola automática ----------
create or replace function percha.sunat_turno(p_url text default null) returns boolean language plpgsql security definer set search_path = '' as $$
begin
  -- La función se registra sola para que la tarea programada sepa a dónde llamar.
  if p_url is not null then insert into percha_privado.ajustes values ('url_funciones', p_url) on conflict (clave) do update set valor = excluded.valor where percha_privado.ajustes.valor <> excluded.valor; end if;
  update percha_privado.cola_turno set ultimo = now() where ultimo < now() - interval '50 seconds';
  return found;
end $$;

create or replace function percha.sunat_registrar_url(p_url text) returns void language sql security definer set search_path = '' as $$
  insert into percha_privado.ajustes values ('url_funciones', p_url) on conflict (clave) do update set valor = excluded.valor
$$;

create or replace function percha.sunat_pendientes() returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'comprobantes', (select coalesce(jsonb_agg(id), '[]') from (select c.id from percha.comprobantes c join percha.tiendas t on t.id = c.tienda_id
        where c.estado = 'emitido' and c.tipo <> 'NV' and t.sunat_envio_automatico and c.created_at < now() - interval '1 minute' and (c.sunat_proximo is null or c.sunat_proximo <= now())
        order by c.tipo = '07', c.created_at limit 25) x),
    'lotes', (select coalesce(jsonb_agg(id), '[]') from (select id from percha.sunat_lotes where estado = 'enviado'
        and (consultado_at is null or consultado_at < now() - interval '5 minutes') order by consultado_at nulls first limit 5) y))
$$;

create or replace function percha_privado.despertar_cola() returns void language plpgsql security definer set search_path = '' as $$
declare v_url text; p jsonb;
begin
  select valor into v_url from percha_privado.ajustes where clave = 'url_funciones';
  if v_url is null then return; end if;
  p := percha.sunat_pendientes();
  if jsonb_array_length(p->'comprobantes') + jsonb_array_length(p->'lotes') = 0 then return; end if;
  perform net.http_post(url := v_url || '/functions/v1/percha-sunat', body := '{"accion":"cola"}'::jsonb, timeout_milliseconds := 5000);
end $$;
select cron.schedule('percha-sunat', '*/2 * * * *', 'select percha_privado.despertar_cola()');

-- ---------- Credenciales ----------
create or replace function percha_privado.borrar_secreto() returns trigger language plpgsql security definer set search_path = '' as $$
begin delete from vault.secrets where id = old.secreto_id; return old; end $$;
create trigger sunat_credenciales_secreto after delete on percha.sunat_credenciales for each row execute function percha_privado.borrar_secreto();

create or replace function percha.puedo_configurar_sunat(p_tienda uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select percha_privado.edita(p_tienda) and exists (select 1 from percha.tiendas where id = p_tienda and ruc is not null) $$;

create or replace function percha.sunat_guardar_credenciales(p_tienda uuid, p_pem text, p_usuario text, p_clave text, p_meta jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare v percha.sunat_credenciales; antes jsonb; nuevo jsonb; v_id uuid;
begin
  select * into v from percha.sunat_credenciales where tienda_id = p_tienda for update;
  if found then select decrypted_secret::jsonb into antes from vault.decrypted_secrets where id = v.secreto_id; end if;
  nuevo := jsonb_build_object('pem', coalesce(p_pem, antes->>'pem'), 'usuario', upper(p_usuario), 'clave', coalesce(p_clave, antes->>'clave'));
  if nuevo->>'pem' is null or nuevo->>'clave' is null then raise exception 'Faltan el certificado o la clave SOL' using errcode = '22023'; end if;
  if v.tienda_id is null then
    v_id := vault.create_secret(nuevo::text, 'percha_sunat_' || p_tienda, 'Certificado y clave SOL');
    insert into percha.sunat_credenciales (tienda_id, secreto_id, sol_usuario) values (p_tienda, v_id, upper(p_usuario));
  else perform vault.update_secret(v.secreto_id, nuevo::text); end if;
  update percha.sunat_credenciales set sol_usuario = upper(p_usuario), updated_at = now(),
    cert_titular = case when p_pem is null then cert_titular else p_meta->>'titular' end, cert_ruc = case when p_pem is null then cert_ruc else p_meta->>'ruc' end,
    cert_emisor = case when p_pem is null then cert_emisor else p_meta->>'emisor' end, cert_desde = case when p_pem is null then cert_desde else (p_meta->>'desde')::date end,
    cert_vence = case when p_pem is null then cert_vence else (p_meta->>'vence')::date end where tienda_id = p_tienda;
end $$;

create or replace function percha.sunat_leer_credenciales(p_tienda uuid) returns jsonb language sql stable security definer set search_path = '' as $$
  select s.decrypted_secret::jsonb from percha.sunat_credenciales c join vault.decrypted_secrets s on s.id = c.secreto_id where c.tienda_id = p_tienda
$$;

create or replace function percha.fijar_entorno(p_tienda uuid, p_entorno text) returns void language plpgsql security definer set search_path = '' as $$
declare t percha.tiendas; c percha.sunat_credenciales;
begin
  perform percha_privado.exigir(p_tienda, 'admin');
  if percha_privado.rol(p_tienda) <> 'dueno' and not percha_privado.es_plataforma() then raise exception 'Solo el dueño cambia el entorno de SUNAT' using errcode = '42501'; end if;
  if p_entorno not in ('beta', 'produccion') then raise exception 'Entorno no válido' using errcode = '22023'; end if;
  select * into t from percha.tiendas where id = p_tienda for update;
  if t.sunat_entorno = p_entorno then return; end if;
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

create or replace function percha.archivo_comprobante(p_token text) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('xml', xml_path, 'cdr', cdr_path) from percha.comprobantes where token = p_token $$;

-- ---------- Quién puede llamar a qué ----------
do $$ declare f record; begin
  for f in select p.oid::regprocedure as firma, p.proname, n.nspname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname in ('percha', 'percha_privado') and p.proowner = current_user::regrole loop
    execute format('revoke all on function %s from public, anon, authenticated', f.firma);
    if f.nspname = 'percha_privado' and f.proname in ('es_plataforma', 'rol', 'es_miembro', 'es_admin', 'edita', 'atiende', 'admin_de_carpeta', 'ruc_valido', 'documento_valido', 'token', 'hoy') then
      execute format('grant execute on function %s to authenticated, service_role', f.firma);
    elsif f.nspname = 'percha' then
      execute format('grant execute on function %s to service_role', f.firma);
      if f.proname in ('tienda_publica', 'probar_cupon', 'crear_pedido', 'pedido_publico', 'informar_pago_pedido', 'comprobante_publico', 'buscar_comprobante', 'registrar_reclamo', 'reclamo_publico') then
        execute format('grant execute on function %s to anon, authenticated', f.firma);
      elsif f.proname not in ('crear_tienda', 'agregar_miembro', 'sunat_preparar_servicio', 'sunat_reclamar', 'sunat_falla', 'sunat_resultado', 'sunat_lote_ticket', 'sunat_lote_datos',
          'sunat_lote_resultado', 'sunat_turno', 'sunat_registrar_url', 'sunat_pendientes', 'sunat_guardar_credenciales', 'sunat_leer_credenciales', 'archivo_comprobante') then
        execute format('grant execute on function %s to authenticated', f.firma);
      end if;
    end if;
  end loop;
end $$;
-- Las funciones nuevas nacen abiertas a todos: cada migración debe cerrar las suyas (pruebas/flujo.mjs lo comprueba).
