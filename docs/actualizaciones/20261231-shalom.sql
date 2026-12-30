-- Percha | Solo para ewcstjhcxzolmgvanybz. Ejecutar completo en SQL Editor.
-- Usa la misma verificación de cambios ajenos y el registro del instalador.
begin;
set local lock_timeout = '4s'; set local statement_timeout = '110s';
create temp table percha_huella on commit drop as select jsonb_build_object(
  'esquemas', (select md5(string_agg(concat_ws('~', nspname, nspacl::text), '|' order by nspname)) from pg_namespace where nspname not like 'percha%' and nspname not like 'pg\_%' and nspname <> 'information_schema'),
  'tablas', (select md5(string_agg(concat_ws('~', n.nspname, c.relname, c.relkind, c.relrowsecurity, c.relforcerowsecurity, c.relacl::text, c.reloptions::text, case when c.relkind in ('v', 'm') then md5(pg_get_viewdef(c.oid)) end), '|' order by c.oid)) from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname not like 'percha%' and n.nspname not like 'pg\_%' and n.nspname <> 'information_schema'),
  'columnas', (select md5(string_agg(concat_ws('~', a.attrelid, a.attname, a.atttypid, a.atttypmod, a.attnotnull, a.attisdropped, a.attacl::text, pg_get_expr(f.adbin, f.adrelid)), '|' order by a.attrelid, a.attnum)) from pg_attribute a join pg_class c on c.oid = a.attrelid join pg_namespace n on n.oid = c.relnamespace left join pg_attrdef f on f.adrelid = a.attrelid and f.adnum = a.attnum where a.attnum > 0 and n.nspname not like 'percha%' and n.nspname not like 'pg\_%' and n.nspname <> 'information_schema'),
  'funciones', (select md5(string_agg(concat_ws('~', p.oid, p.proname, md5(p.prosrc), p.prosecdef, p.provolatile, p.proowner, p.proacl::text, p.proconfig::text), '|' order by p.oid)) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname not like 'percha%' and n.nspname not like 'pg\_%' and n.nspname <> 'information_schema' and not exists (select 1 from pg_depend d join pg_extension e on e.oid = d.refobjid where d.deptype = 'e' and d.classid = 'pg_proc'::regclass and d.objid = p.oid and e.extname = 'unaccent')),
  'reglas', (select md5(string_agg(concat_ws('~', polrelid, polname, polcmd, polroles::text, pg_get_expr(polqual, polrelid), pg_get_expr(polwithcheck, polrelid)), '|' order by polrelid, polname)) from pg_policy p join pg_class c on c.oid = p.polrelid join pg_namespace n on n.oid = c.relnamespace where n.nspname not like 'percha%' and n.nspname not like 'pg\_%' and n.nspname <> 'information_schema' and p.polname not like 'percha%'),
  'disparadores', (select md5(string_agg(concat_ws('~', t.tgrelid, t.tgname, t.tgenabled, t.tgfoid, t.tgtype), '|' order by t.tgrelid, t.tgname)) from pg_trigger t join pg_class c on c.oid = t.tgrelid join pg_namespace n on n.oid = c.relnamespace where not t.tgisinternal and n.nspname not like 'percha%' and n.nspname not like 'pg\_%' and n.nspname <> 'information_schema'),
  'restricciones', (select md5(string_agg(concat_ws('~', c.oid, c.conname, pg_get_constraintdef(c.oid)), '|' order by c.oid)) from pg_constraint c join pg_namespace n on n.oid = c.connamespace where n.nspname not like 'percha%' and n.nspname not like 'pg\_%' and n.nspname <> 'information_schema'),
  'permisos por defecto', (select md5(coalesce(string_agg(concat_ws('~', d.oid, d.defaclacl::text), '|' order by d.oid), '')) from pg_default_acl d),
  'avisos en vivo', (select md5(coalesce(string_agg(concat_ws('~', p.pubname, r.prrelid), '|' order by r.oid), '')) from pg_publication_rel r join pg_publication p on p.oid = r.prpubid join pg_class c on c.oid = r.prrelid join pg_namespace n on n.oid = c.relnamespace where n.nspname not like 'percha%' and n.nspname not like 'pg\_%' and n.nspname <> 'information_schema'),
  'extensiones', (select md5(string_agg(concat_ws('~', extname, extversion, extnamespace), '|' order by extname)) from pg_extension where extname not in ('unaccent', 'pg_cron', 'pg_net')),
  'almacenes', (select md5(coalesce(string_agg(b::text, '|' order by b.id), '')) from storage.buckets b where b.id not like 'percha%'),
  'tareas', case when to_regclass('cron.job') is null then md5('') else (xpath('//h/text()', query_to_xml($c$select md5(coalesce(string_agg(concat_ws('~', jobid, jobname, schedule, command, active), '|' order by jobid), '')) h from cron.job where coalesce(jobname, '') not like 'percha%'$c$, false, true, '')))[1]::text end
) h;
create schema if not exists percha_privado; create table if not exists percha_privado.migraciones (nombre text primary key, instalada timestamptz not null default now());

do $control$
begin
  if not exists (select 1 from percha_privado.migraciones where nombre = '20261230210000_rastreo_propio.sql') then
    raise exception 'Falta la actualización previa de rastreo. Usa el instalador de Percha.';
  end if;
  if exists (select 1 from percha_privado.migraciones where nombre >= '20261231010000_verificar_shalom.sql') then
    raise exception 'Este servidor ya tiene la actualización de Percha Cobros o una posterior.';
  end if;
  if to_regprocedure('percha.comprobante_publico(text)') is null then
    raise exception 'No se encontró la función original de Percha.';
  end if;
end $control$;
-- El comprobante se puede buscar con los datos impresos. Solo comparte hitos,
-- nunca el enlace del pedido, claves, guía, destinatario ni avisos del celular.
create or replace function percha.comprobante_publico(p_token text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v percha.comprobantes; resumen jsonb;
begin
  select * into v from percha.comprobantes where token = p_token;
  if not found then return null; end if;
  if v.pedido_id is not null and v.estado not in ('anulando', 'anulado', 'rechazado') then
    select jsonb_build_object(
      'estado', p.estado, 'rastreo', p.envio_rastreo,
      'preparando', p.pasos->'preparando', 'enviado', p.envio_at,
      'llego_at', p.envio_llego_at, 'entregado', p.pasos->'entregado',
      'estimado', case when p.envio_hasta is not null and p.envio_llego_at is null and p.estado = 'enviado'
                       then jsonb_build_array(p.envio_desde, p.envio_hasta) end
    ) into resumen
    from percha.pedidos p
    where p.id = v.pedido_id and p.tienda_id = v.tienda_id and p.comprobante_id = v.id
      and p.courier = 'shalom' and p.estado <> 'cancelado';
  end if;
  return percha_privado.comprobante_json(v) ||
    case when resumen is null then '{}'::jsonb else jsonb_build_object('shalom', resumen) end;
end $$;

do $prueba$
begin
  if percha.comprobante_publico(null::text) is not null or not has_function_privilege('anon','percha.comprobante_publico(text)','EXECUTE') then
    raise exception 'La comprobación del acceso a los tickets falló.';
  end if;
end $prueba$;

insert into percha_privado.migraciones (nombre) values ('20261230220000_ticket_shalom.sql') on conflict (nombre) do nothing;
do $avisos$ begin
if not exists (select 1 from percha_privado.migraciones where nombre='20261230230000_avisos_shalom.sql') then
execute $paso$
-- Los avisos del celular no dependen de un proveedor con cupos.
-- Buscar en los envíos abiertos de la tienda, incluso con muchos pedidos históricos.
alter table percha.avisos_envio add column revisar_fecha boolean not null default false;
create index if not exists pedidos_shalom_abiertos on percha.pedidos (tienda_id, envio_at)
  where courier = 'shalom' and estado = 'enviado';
create index if not exists avisos_envio_pendientes on percha.avisos_envio (tienda_id, recibido_at desc, id)
  where estado = 'por_reconocer';

create or replace function percha_privado.aplicar_aviso(p_aviso uuid, p_pedidos uuid[], p_lectura text) returns void language plpgsql security definer set search_path = '' as $$
declare a percha.avisos_envio; v percha.pedidos; v_ev jsonb; v_texto text;
begin
  select * into a from percha.avisos_envio where id = p_aviso;
  v_texto := case p_lectura when 'registrado' then 'Shalom recibió el paquete' when 'en_camino' then 'En camino' when 'llego' then 'Llegó a la agencia' when 'entregado' then 'Entregado' end;
  for v in select * from percha.pedidos where id = any (p_pedidos) and tienda_id = a.tienda_id
      and courier = 'shalom' and estado = 'enviado' order by id for update loop
    continue when v.envio_rastreo = 'entregado';
    continue when p_lectura = 'registrado' and v.envio_rastreo is not null;
    continue when p_lectura = 'problema' and v.envio_llego_at > a.recibido_at;
    -- Un aviso atrasado no se cuenta como lo último que pasó.
    continue when p_lectura in ('registrado', 'en_camino') and (v.envio_llego_at is not null or v.envio_rastreo in ('llego', 'entregado'));
    v_ev := case when v_texto is null or v.envio_eventos->0->>'texto' = v_texto then v.envio_eventos
      else (select jsonb_agg(e order by n) from (select jsonb_build_object('cuando', a.recibido_at, 'texto', v_texto, 'lugar', case when p_lectura = 'llego' then coalesce(v.agencia->>'nombre', '') else '' end) e, 0 n union all select e, n from jsonb_array_elements(v.envio_eventos) with ordinality z(e, n) where n < 8) q) end;
    perform percha_privado.anotar_rastreo(v.id, p_lectura, v_ev, case when p_lectura = 'problema' then 'Shalom avisó: ' || rtrim(a.texto, '. ') end, a.recibido_at);
  end loop;
  update percha.avisos_envio set estado = 'aplicado', lectura = p_lectura, pedido_id = p_pedidos[1] where id = p_aviso;
end $$;

create or replace function percha_privado.emparejar_aviso(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
declare a percha.avisos_envio; v_ids uuid[]; v_l text; t text; paquetes int; numeros text[];
begin
  select * into a from percha.avisos_envio where id = p_id and estado = 'por_reconocer' for update;
  if not found or a.revisar_fecha then return; end if;
  t := percha_privado.llano(a.texto); v_l := percha_privado.leer_shalom(a.texto);
  update percha.avisos_envio set lectura = v_l where id = p_id;
  -- Extraer números una vez. No aplicar un aviso colectivo a todos los pedidos.
  select array_agg(distinct ltrim(m[1], '0')) into numeros from regexp_matches(a.texto, '([0-9]{5,})', 'g') m;
  if (select count(distinct n) from unnest(numeros) n) > 1 then return; end if;
  if numeros is not null then
    select array_agg(id order by envio_at, id), count(distinct (envio_orden, envio_codigo)) into v_ids, paquetes
      from percha.pedidos p where tienda_id = a.tienda_id and courier = 'shalom' and estado = 'enviado'
       and envio_at <= a.recibido_at + interval '3 days'
       and (ltrim(envio_orden, '0') = any(numeros) or envio_alias && numeros)
       -- Una orden antigua puede reutilizarse. Exigir además su código.
       and (envio_at >= a.recibido_at - interval '45 days' or
            (a.fuente = 'app' and length(envio_codigo) >= 4 and upper(a.texto) ~ ('(^|[^A-Z0-9])' || envio_codigo || '([^A-Z0-9]|$)')));
    if paquetes > 1 then return; end if;
  end if;
  -- Solo usar el código como alternativa si no hay otra orden en el texto.
  if numeros is null and a.fuente = 'app' then
    select array_agg(id order by envio_at, id), count(distinct (envio_orden, envio_codigo)) into v_ids, paquetes
      from percha.pedidos where tienda_id = a.tienda_id and courier = 'shalom' and estado = 'enviado'
       and envio_at between a.recibido_at - interval '45 days' and a.recibido_at + interval '3 days'
       and length(envio_codigo) >= 4 and envio_codigo ~ '\d' and envio_codigo ~ '[A-Z]'
       and upper(a.texto) ~ ('(^|[^A-Z0-9])' || envio_codigo || '([^A-Z0-9]|$)');
    if paquetes > 1 then return; end if;
  end if;
  -- No trae ningún número: solo si no hay duda de cuál es, y nunca para dar por entregado.
  if v_ids is null and a.fuente = 'app' and v_l in ('en_camino', 'llego') and a.texto !~ '\d{5,}' then
    with c as (select id, envio_orden, envio_codigo, envio_at, exists (select 1 from unnest(array[agencia->>'nombre', agencia->>'distrito', agencia->>'provincia']) l where length(l) >= 4 and position(percha_privado.llano(l) in t) > 0) lugar
      from percha.pedidos where tienda_id = a.tienda_id and courier = 'shalom' and estado = 'enviado' and envio_llego_at is null and envio_at between a.recibido_at - interval '15 days' and a.recibido_at - (case when v_l = 'llego' then interval '3 hours' else interval '0' end))
    select array_agg(id order by envio_at) into v_ids from c where lugar or not exists (select 1 from c where lugar) having count(distinct (envio_orden, envio_codigo)) = 1;
  end if;
  if v_ids is not null and v_l is not null then perform percha_privado.aplicar_aviso(p_id, v_ids, v_l);
  elsif v_ids is null and numeros is null and (v_l = 'registrado' or v_l is null) then update percha.avisos_envio set estado = 'descartado' where id = p_id;          -- publicidad y recordatorios
  elsif v_ids is not null then update percha.avisos_envio set pedido_id = v_ids[1] where id = p_id; end if;          -- se sabe de quién es, no qué dice
end $$;

-- p_avisos: [{clave, fuente, texto, fecha}]. Vacío = solo avisa si está leyendo los de Shalom.
create or replace function percha.telefono_avisos(p_llave text, p_lee boolean default false, p_avisos jsonb default '[]') returns jsonb language plpgsql security definer set search_path = '' as $$
declare f percha.telefonos_pago; x jsonb; v_id uuid; v_fecha timestamptz; v_texto text; revisar boolean; a percha.avisos_envio; res jsonb := '[]';
begin
  select * into f from percha.telefonos_pago where llave_hash = sha256(convert_to(coalesce(p_llave, ''), 'utf8')) and activo;
  if not found then raise exception 'Este celular ya no está vinculado' using errcode = '42501', hint = 'vincular'; end if;
  update percha.telefonos_pago set shalom_at = case when p_lee then now() end where id = f.id;
  if coalesce(jsonb_array_length(p_avisos), 0) > 50 then raise exception 'Demasiados avisos juntos' using errcode = '22023'; end if;
  for x in select * from jsonb_array_elements(coalesce(p_avisos, '[]')) loop
    -- Una fecha ilegible o muy antigua no paraliza el lote ni se toma por una entrega de hoy.
    begin
      v_fecha := coalesce((x->>'fecha')::timestamptz, now());
    exception when data_exception then v_fecha := null;
    end;
    revisar := v_fecha is null or not isfinite(v_fecha) or v_fecha < now() - interval '7 days' or v_fecha > now() + interval '10 minutes';
    if revisar then v_fecha := now(); else v_fecha := least(v_fecha, now()); end if;
    v_texto := left(trim(coalesce(x->>'texto', '')), 400); v_id := null;
    if v_texto = '' or coalesce(x->>'fuente','') not in ('app', 'sms', 'whatsapp') or coalesce(x->>'clave', '') = '' or percha_privado.llano(v_texto) ~ 'verificacion|contrasena|\motp\M|token|iniciar sesion|inicio de sesion' then continue; end if;
    -- Con dos celulares en la tienda, el mismo aviso llega por los dos.
    if not exists (select 1 from percha.avisos_envio where tienda_id = f.tienda_id and texto = v_texto and telefono_id <> f.id and abs(extract(epoch from recibido_at - v_fecha)) < 600) then
      insert into percha.avisos_envio (tienda_id, telefono_id, clave, fuente, texto, recibido_at, revisar_fecha) values (f.tienda_id, f.id, left(x->>'clave', 80), x->>'fuente', v_texto, v_fecha, revisar) on conflict (tienda_id, clave) do nothing returning id into v_id;
    end if;
    if v_id is not null and not revisar then perform percha_privado.emparejar_aviso(v_id); end if;
    select * into a from percha.avisos_envio where tienda_id = f.tienda_id and (clave = left(x->>'clave', 80) or texto = v_texto and abs(extract(epoch from recibido_at - v_fecha)) < 600) order by clave = left(x->>'clave', 80) desc limit 1;
    res := res || jsonb_build_object('clave', x->>'clave', 'estado', a.estado, 'detalle', case a.estado
      when 'aplicado' then (select 'Pedido ' || numero from percha.pedidos where id = a.pedido_id) || case a.lectura when 'registrado' then ': recibido por Shalom' when 'en_camino' then ': en camino' when 'llego' then ': llegó a la agencia' when 'entregado' then ': entregado' else ': con un problema' end
      when 'por_reconocer' then 'Sin reconocer: elígelo en Percha' else 'No era de un pedido' end);
  end loop;
  return jsonb_build_object('usa', coalesce((select shalom from percha.tienda_web where tienda_id = f.tienda_id), false), 'avisos', res);
end $$;

-- La tienda dice de qué pedido era. Sin pedido, se descarta.
create or replace function percha.resolver_aviso(p_id uuid, p_pedido uuid default null, p_lectura text default null) returns void language plpgsql security definer set search_path = '' as $$
declare a percha.avisos_envio; v percha.pedidos;
begin
  select * into a from percha.avisos_envio where id = p_id for update;
  if not found then raise exception 'El aviso ya no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(a.tienda_id);
  if a.estado <> 'por_reconocer' then raise exception 'Ese aviso ya se usó' using errcode = '22023'; end if;
  if p_pedido is null then update percha.avisos_envio set estado = 'descartado', pedido_id = null where id = p_id; return; end if;
  select * into v from percha.pedidos where id = p_pedido and tienda_id = a.tienda_id and courier = 'shalom' and estado = 'enviado';
  if not found then raise exception 'Ese pedido no está en camino por Shalom' using errcode = '22023'; end if;
  if coalesce(p_lectura, '') not in ('en_camino', 'llego', 'entregado', 'problema') then raise exception 'Di qué avisó Shalom' using errcode = '22023'; end if;
  -- Si Shalom lo nombra con otro número, el próximo aviso se reconoce solo.
  -- Si hay varios números en el aviso no aprenderlos como si fueran la misma orden.
  if (select count(distinct m[1]) from regexp_matches(a.texto, '(\d{5,})', 'g') m) = 1 then
    update percha.pedidos set envio_alias = (select array(select distinct n from unnest(envio_alias || array(select ltrim(m[1], '0') from regexp_matches(a.texto, '(\d{6,15})', 'g') m)) n where n <> envio_orden and length(n) >= 5 limit 6)) where id = v.id;
  end if;
  perform percha_privado.aplicar_aviso(p_id, array(select id from percha.pedidos where tienda_id = a.tienda_id and estado = 'enviado' and envio_orden = v.envio_orden and envio_codigo = v.envio_codigo order by id = v.id desc), p_lectura);
end $$;

$paso$;
insert into percha_privado.migraciones (nombre) values ('20261230230000_avisos_shalom.sql');
end if;
end $avisos$;
do $celular$ begin
if not exists (select 1 from percha_privado.migraciones where nombre='20261231000000_celular_tienda.sql') then
execute $paso$
-- La opción pertenece a la tienda. El pago se registra incluso si la emisión queda pendiente.
alter table percha.tienda_web add column emision_automatica boolean not null default true;
grant update (emision_automatica) on percha.tienda_web to authenticated;

create or replace function percha_privado.emitir_pagado(p_pedido uuid) returns void language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos; t percha.tiendas;
begin
  select * into v from percha.pedidos where id = p_pedido for update;
  select * into t from percha.tiendas where id = v.tienda_id;
  begin
    if (select not emision_automatica from percha.tienda_web where tienda_id = v.tienda_id) then
      if not exists (select 1 from percha.reservas where pedido_id = v.id) and not percha_privado.reservar_pedido(v) then
        raise exception 'Pago completo. Revisa el stock antes de emitir el comprobante';
      end if;
      update percha.pedidos set pago_aviso = 'Pago completo. Falta emitir el comprobante',
        estado = case when estado = 'nuevo' then 'preparando' else estado end, updated_at = now()
        where id = v.id and pago_at is not null and comprobante_id is null;
      return;
    end if;
    if v.tipo_doc = '6' and v.ruc_existe is false then raise exception 'El RUC % no figura en SUNAT: pide el correcto y emite la factura', v.num_doc; end if;
    if not exists (select 1 from percha.reservas where pedido_id = v.id) and not percha_privado.reservar_pedido(v) then raise exception 'Ya no hay stock de todas las prendas'; end if;
    perform percha_privado.cobrar_pedido(v.id, jsonb_build_object('tipo', case when t.ruc is null and t.dni is not null then 'NV' when v.tipo_doc = '6' then '01' else '03' end,
      'cliente', case when v.tipo_doc = '0' then jsonb_build_object('tipo_doc', '0')
        else jsonb_build_object('tipo_doc', v.tipo_doc, 'num_doc', v.num_doc, 'nombre', coalesce(v.razon_social, v.nombre), 'direccion', v.direccion_fiscal, 'telefono', v.telefono, 'correo', v.correo) end), '[]');
  exception when others then
    update percha.pedidos set pago_aviso = left(sqlerrm, 200) where id = v.id;
    return;
  end;
  begin perform percha_privado.despertar_cola(); exception when others then null; end;          -- a SUNAT en el momento; si no se puede, lo envía la tarea de cada 2 minutos
end $$;

-- Percha Cobros 1.3. Identificador aleatorio local de la instalación, sin acceso a hardware.
-- El QR se consume en la misma transacción que reserva la instalación para esa tienda.
alter table percha.telefonos_pago add column instalacion uuid unique;

create function percha.telefono_activar(p_instalacion uuid, p_codigo text default null, p_modelo text default null, p_llave text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare f percha.telefonos_pago; anterior percha.telefonos_pago; r jsonb; llave text;
begin
  if p_instalacion is null or num_nonnulls(p_codigo, p_llave) <> 1 then raise exception 'Revisa la vinculación' using errcode = '22023'; end if;
  if p_codigo is not null then
    r := percha.telefono_vincular(p_codigo, p_modelo);
    llave := r->>'llave';
  else
    -- Actualización de un celular que ya tenía la versión 1.2.
    llave := p_llave;
  end if;
  select * into f from percha.telefonos_pago where llave_hash = sha256(convert_to(llave, 'utf8')) and activo for update;
  if not found or (f.instalacion is not null and f.instalacion <> p_instalacion) then
    raise exception 'Este celular ya no está vinculado' using errcode = '42501', hint = 'vincular';
  end if;
  select * into anterior from percha.telefonos_pago where instalacion = p_instalacion for update;
  if found and anterior.id <> f.id then
    if anterior.tienda_id <> f.tienda_id then
      raise exception 'Este celular pertenece a otra tienda. Su administración debe quitarlo primero en Yape y Plin' using errcode = '42501';
    end if;
    delete from percha.telefonos_pago where id = anterior.id;
  end if;
  update percha.telefonos_pago set instalacion = p_instalacion where id = f.id;
  return jsonb_build_object('llave', llave, 'tienda', (select nombre from percha.tiendas where id = f.tienda_id),
    'tienda_id', f.tienda_id, 'nombre', f.nombre, 'desde', floor(extract(epoch from f.vinculado_at) * 1000)::bigint);
end $$;

-- Las instalaciones anteriores pueden seguir funcionando hasta que actualicen.
-- Una vez registrada la instalación, su llave sola ya no acepta avisos.
alter function percha.telefono_pagos(text,jsonb) set schema percha_privado;
alter function percha.telefono_avisos(text,boolean,jsonb) set schema percha_privado;
revoke all on function percha_privado.telefono_pagos(text,jsonb), percha_privado.telefono_avisos(text,boolean,jsonb) from public, anon, authenticated;

create function percha.telefono_pagos(p_llave text, p_pagos jsonb default '[]') returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  perform 1 from percha.telefonos_pago where llave_hash = sha256(convert_to(p_llave,'utf8')) and activo and instalacion is null for update;
  if not found then raise exception 'Este celular ya no está vinculado' using errcode = '42501', hint = 'vincular'; end if;
  return percha_privado.telefono_pagos(p_llave, p_pagos);
end $$;
create function percha.telefono_avisos(p_llave text, p_lee boolean default false, p_avisos jsonb default '[]') returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  perform 1 from percha.telefonos_pago where llave_hash = sha256(convert_to(p_llave,'utf8')) and activo and instalacion is null for update;
  if not found then raise exception 'Este celular ya no está vinculado' using errcode = '42501', hint = 'vincular'; end if;
  return percha_privado.telefono_avisos(p_llave, p_lee, p_avisos);
end $$;
revoke all on function percha.telefono_pagos(text,jsonb), percha.telefono_avisos(text,boolean,jsonb) from public;
grant execute on function percha.telefono_pagos(text,jsonb), percha.telefono_avisos(text,boolean,jsonb) to anon, authenticated;

-- La tienda se obtiene de la vinculación. La app no puede elegir destino al sincronizar.
create function percha.telefono_sincronizar(p_instalacion uuid, p_llave text, p_pagos jsonb default null, p_avisos jsonb default null, p_lee boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare f percha.telefonos_pago; datos jsonb := '[]'; x jsonb; fecha timestamptz;
begin
  select * into f from percha.telefonos_pago where instalacion = p_instalacion and activo and
    llave_hash = sha256(convert_to(p_llave, 'utf8')) for update;
  if not found then raise exception 'Este celular ya no está vinculado' using errcode = '42501', hint = 'vincular'; end if;
  if num_nonnulls(p_pagos, p_avisos) <> 1 or jsonb_array_length(coalesce(p_pagos, p_avisos)) > 50 then
    raise exception 'Revisa el lote de avisos' using errcode = '22023';
  end if;
  for x in select * from jsonb_array_elements(coalesce(p_pagos, p_avisos)) loop
    begin fecha := (x->>'fecha')::timestamptz;
    exception when data_exception then continue; end;
    if fecha >= date_trunc('milliseconds', f.vinculado_at) and fecha <= now() + interval '10 minutes' then
      datos := datos || jsonb_build_array(x);
    end if;
  end loop;
  if p_pagos is not null then return percha_privado.telefono_pagos(p_llave, datos); end if;
  return percha_privado.telefono_avisos(p_llave, p_lee, datos);
end $$;

revoke all on function percha.telefono_activar(uuid,text,text,text), percha.telefono_sincronizar(uuid,text,jsonb,jsonb,boolean) from public;
grant execute on function percha.telefono_activar(uuid,text,text,text), percha.telefono_sincronizar(uuid,text,jsonb,jsonb,boolean) to anon, authenticated;

create or replace function percha_privado.emparejar_aviso(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
declare a percha.avisos_envio; v_ids uuid[]; v_l text; t text; paquetes int; numeros text[];
begin
  select * into a from percha.avisos_envio where id = p_id and estado = 'por_reconocer' for update;
  if not found or a.revisar_fecha then return; end if;
  t := percha_privado.llano(a.texto); v_l := percha_privado.leer_shalom(a.texto);
  update percha.avisos_envio set lectura = v_l where id = p_id;
  -- Extraer números una vez. No aplicar un aviso colectivo a todos los pedidos.
  select array_agg(distinct ltrim(m[1], '0')) into numeros from regexp_matches(a.texto, '([0-9]{5,})', 'g') m;
  if (select count(distinct n) from unnest(numeros) n) > 1 then return; end if;
  if numeros is not null then
    select array_agg(id order by envio_at, id), count(distinct (envio_orden, envio_codigo)) into v_ids, paquetes
      from percha.pedidos p where tienda_id = a.tienda_id and courier = 'shalom' and estado = 'enviado'
       and envio_at <= a.recibido_at + interval '3 days'
       and (ltrim(envio_orden, '0') = any(numeros) or envio_alias && numeros)
       -- Una orden antigua puede reutilizarse. Exigir además su código.
       and (envio_at >= a.recibido_at - interval '45 days' or
            (a.fuente = 'app' and length(envio_codigo) >= 4 and upper(a.texto) ~ ('(^|[^A-Z0-9])' || envio_codigo || '([^A-Z0-9]|$)')));
    if paquetes > 1 then return; end if;
  end if;
  -- Solo usar el código como alternativa si no hay otra orden en el texto.
  if numeros is null and a.fuente = 'app' then
    select array_agg(id order by envio_at, id), count(distinct (envio_orden, envio_codigo)) into v_ids, paquetes
      from percha.pedidos where tienda_id = a.tienda_id and courier = 'shalom' and estado = 'enviado'
       and envio_at between a.recibido_at - interval '45 days' and a.recibido_at + interval '3 days'
       and length(envio_codigo) >= 4 and envio_codigo ~ '\d' and envio_codigo ~ '[A-Z]'
       and upper(a.texto) ~ ('(^|[^A-Z0-9])' || envio_codigo || '([^A-Z0-9]|$)');
    if paquetes > 1 then return; end if;
  end if;
  -- Las instalaciones exclusivas solo avanzan con una orden o código de esa tienda.
  if v_ids is null and exists (select 1 from percha.telefonos_pago where id = a.telefono_id and instalacion is not null) then return; end if;
  -- No trae ningún número: solo si no hay duda de cuál es, y nunca para dar por entregado.
  if v_ids is null and a.fuente = 'app' and v_l in ('en_camino', 'llego') and a.texto !~ '\d{5,}' then
    with c as (select id, envio_orden, envio_codigo, envio_at, exists (select 1 from unnest(array[agencia->>'nombre', agencia->>'distrito', agencia->>'provincia']) l where length(l) >= 4 and position(percha_privado.llano(l) in t) > 0) lugar
      from percha.pedidos where tienda_id = a.tienda_id and courier = 'shalom' and estado = 'enviado' and envio_llego_at is null and envio_at between a.recibido_at - interval '15 days' and a.recibido_at - (case when v_l = 'llego' then interval '3 hours' else interval '0' end))
    select array_agg(id order by envio_at) into v_ids from c where lugar or not exists (select 1 from c where lugar) having count(distinct (envio_orden, envio_codigo)) = 1;
  end if;
  if v_ids is not null and v_l is not null then perform percha_privado.aplicar_aviso(p_id, v_ids, v_l);
  elsif v_ids is null and numeros is null and (v_l = 'registrado' or v_l is null) then update percha.avisos_envio set estado = 'descartado' where id = p_id;          -- publicidad y recordatorios
  elsif v_ids is not null then update percha.avisos_envio set pedido_id = v_ids[1] where id = p_id; end if;          -- se sabe de quién es, no qué dice
end $$;

$paso$;
insert into percha_privado.migraciones (nombre) values ('20261231000000_celular_tienda.sql');
end if;
end $celular$;
-- La misma regla para todas las versiones de Percha Cobros. No adivinar por descarte.
create or replace function percha_privado.emparejar_aviso(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
declare a percha.avisos_envio; v_ids uuid[]; v_l text; t text; paquetes int; numeros text[];
begin
  select * into a from percha.avisos_envio where id = p_id and estado = 'por_reconocer' for update;
  if not found or a.revisar_fecha then return; end if;
  t := percha_privado.llano(a.texto); v_l := percha_privado.leer_shalom(a.texto);
  update percha.avisos_envio set lectura = v_l where id = p_id;
  -- Un nombre visible en WhatsApp o SMS no autentica al remitente.
  -- Las preguntas, negaciones y condicionales tampoco confirman un hecho.
  if a.fuente <> 'app' or (v_l is distinct from 'problema' and
     (t ~ '[¿?]' or t ~ '\m(si|quizas|posible|pendiente|pendientes|podria|podrian|proximamente|manana|todavia no)\M'
      or t ~ '\m(no|sin|falta|antes de|aun no|por|sera|seran)\M.{0,42}\m(entreg\w*|recog\w*|lleg\w*|disponible\w*|list[oa]s?)\M')) then
    update percha.avisos_envio set lectura = null where id = p_id;
    return;
  end if;
  -- Extraer números una vez. No aplicar un aviso colectivo a todos los pedidos.
  select array_agg(distinct ltrim(m[1], '0')) into numeros from regexp_matches(a.texto, '([0-9]{5,})', 'g') m;
  if (select count(distinct n) from unnest(numeros) n) > 1 then return; end if;
  if numeros is not null then
    select array_agg(id order by envio_at, id), count(distinct (envio_orden, envio_codigo)) into v_ids, paquetes
      from percha.pedidos p where tienda_id = a.tienda_id and courier = 'shalom' and estado = 'enviado'
       and envio_at <= a.recibido_at + interval '3 days'
       and (ltrim(envio_orden, '0') = any(numeros) or envio_alias && numeros)
       -- Una orden antigua puede reutilizarse. Exigir además su código.
       and (envio_at >= a.recibido_at - interval '45 days' or
            (length(envio_codigo) >= 4 and upper(a.texto) ~ ('(^|[^A-Z0-9])' || envio_codigo || '([^A-Z0-9]|$)')));
    if paquetes > 1 then return; end if;
  end if;
  -- Solo usar el código como alternativa si no hay otra orden en el texto.
  if numeros is null then
    select array_agg(id order by envio_at, id), count(distinct (envio_orden, envio_codigo)) into v_ids, paquetes
      from percha.pedidos where tienda_id = a.tienda_id and courier = 'shalom' and estado = 'enviado'
       and envio_at between a.recibido_at - interval '45 days' and a.recibido_at + interval '3 days'
       and length(envio_codigo) >= 4 and envio_codigo ~ '\d' and envio_codigo ~ '[A-Z]'
       and upper(a.texto) ~ ('(^|[^A-Z0-9])' || envio_codigo || '([^A-Z0-9]|$)');
    if paquetes > 1 then return; end if;
  end if;
  -- Una entrega automática requiere la orden. El código solo permite reconocer el pedido.
  if v_l = 'entregado' and numeros is null then
    update percha.avisos_envio set pedido_id = v_ids[1], lectura = null where id = p_id;
    return;
  end if;
  if v_ids is not null and v_l is not null then perform percha_privado.aplicar_aviso(p_id, v_ids, v_l);
  elsif v_ids is null and numeros is null and (v_l = 'registrado' or v_l is null) then update percha.avisos_envio set estado = 'descartado' where id = p_id;          -- publicidad y recordatorios
  elsif v_ids is not null then update percha.avisos_envio set pedido_id = v_ids[1] where id = p_id; end if;          -- se sabe de quién es, no qué dice
end $$;

-- No alterar pedidos ni su fecha de modificación al repartir el trabajo.
create table percha_privado.turnos_shalom (
  pedido_id uuid primary key references percha.pedidos(id) on delete cascade,
  intento_at timestamptz not null
);
revoke all on percha_privado.turnos_shalom from public, anon, authenticated;

-- El cron de Supabase y el respaldo de GitHub comparten este bloqueo por tienda.
-- Solo tiendas con proveedor conectado y paquetes activos. Priorizar los que llevan más sin consulta.
create or replace function percha.rastreo_turno(p_tienda uuid default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v jsonb;
begin
  with toca as (
    update percha.rastreos r set intento_at = now()
    where (p_tienda is null or r.tienda_id = p_tienda)
      and (r.intento_at is null or r.intento_at < now() - case when p_tienda is null then interval '25 minutes' else interval '20 seconds' end)
      and exists (select 1 from percha.tiendas t where t.id = r.tienda_id and t.activa)
      and exists (select 1 from percha.pedidos p where p.tienda_id = r.tienda_id and p.courier = 'shalom'
        and p.estado = 'enviado' and p.envio_orden is not null and p.envio_at > now() - interval '30 days'
        and p.envio_rastreo is distinct from 'entregado')
    returning r.tienda_id, r.secreto_id
  ), lote as (
    select t.tienda_id, q.* from toca t cross join lateral (
      select p.id, p.envio_orden, p.envio_at, p.envio_rastreo
      from percha.pedidos p left join percha_privado.turnos_shalom h on h.pedido_id = p.id
      where p.tienda_id = t.tienda_id and p.courier = 'shalom' and p.estado = 'enviado'
        and p.envio_orden is not null and p.envio_at > now() - interval '30 days'
        and p.envio_rastreo is distinct from 'entregado'
      order by h.intento_at nulls first, p.envio_at desc, p.id limit 200
    ) q
  ), marcar as (
    insert into percha_privado.turnos_shalom (pedido_id, intento_at)
    select id, now() from lote
    on conflict (pedido_id) do update set intento_at = excluded.intento_at
  )
  select jsonb_agg(jsonb_build_object('tienda', t.tienda_id, 'llave', s.decrypted_secret, 'pedidos', (
    select jsonb_agg(jsonb_build_object('id', q.id, 'orden', q.envio_orden, 'desde', q.envio_at, 'registrado', q.envio_rastreo is not null))
    from lote q where q.tienda_id = t.tienda_id)))
    into v from toca t join vault.decrypted_secrets s on s.id = t.secreto_id;
  return coalesce(v, '[]');
end $$;

insert into percha_privado.migraciones (nombre) values ('20261231010000_verificar_shalom.sql');
notify pgrst, 'reload schema';
do $verificar$
begin
  if not has_function_privilege('anon','percha.telefono_avisos(text,boolean,jsonb)','EXECUTE')
    or not has_function_privilege('anon','percha.telefono_sincronizar(uuid,text,jsonb,jsonb,boolean)','EXECUTE')
    or has_function_privilege('anon','percha_privado.telefono_pagos(text,jsonb)','EXECUTE')
    or has_function_privilege('anon','percha.rastreo_turno(uuid)','EXECUTE')
    or has_function_privilege('anon','percha.resolver_aviso(uuid,uuid,text)','EXECUTE') then
    raise exception 'No coinciden los permisos de gestión de avisos.';
  end if;
end $verificar$;
do $percha_revisar$ declare v_antes jsonb; v_ahora jsonb; v_cambios text; begin
  select h into v_antes from percha_huella; select jsonb_build_object(
  'esquemas', (select md5(string_agg(concat_ws('~', nspname, nspacl::text), '|' order by nspname)) from pg_namespace where nspname not like 'percha%' and nspname not like 'pg\_%' and nspname <> 'information_schema'),
  'tablas', (select md5(string_agg(concat_ws('~', n.nspname, c.relname, c.relkind, c.relrowsecurity, c.relforcerowsecurity, c.relacl::text, c.reloptions::text, case when c.relkind in ('v', 'm') then md5(pg_get_viewdef(c.oid)) end), '|' order by c.oid)) from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname not like 'percha%' and n.nspname not like 'pg\_%' and n.nspname <> 'information_schema'),
  'columnas', (select md5(string_agg(concat_ws('~', a.attrelid, a.attname, a.atttypid, a.atttypmod, a.attnotnull, a.attisdropped, a.attacl::text, pg_get_expr(f.adbin, f.adrelid)), '|' order by a.attrelid, a.attnum)) from pg_attribute a join pg_class c on c.oid = a.attrelid join pg_namespace n on n.oid = c.relnamespace left join pg_attrdef f on f.adrelid = a.attrelid and f.adnum = a.attnum where a.attnum > 0 and n.nspname not like 'percha%' and n.nspname not like 'pg\_%' and n.nspname <> 'information_schema'),
  'funciones', (select md5(string_agg(concat_ws('~', p.oid, p.proname, md5(p.prosrc), p.prosecdef, p.provolatile, p.proowner, p.proacl::text, p.proconfig::text), '|' order by p.oid)) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname not like 'percha%' and n.nspname not like 'pg\_%' and n.nspname <> 'information_schema' and not exists (select 1 from pg_depend d join pg_extension e on e.oid = d.refobjid where d.deptype = 'e' and d.classid = 'pg_proc'::regclass and d.objid = p.oid and e.extname = 'unaccent')),
  'reglas', (select md5(string_agg(concat_ws('~', polrelid, polname, polcmd, polroles::text, pg_get_expr(polqual, polrelid), pg_get_expr(polwithcheck, polrelid)), '|' order by polrelid, polname)) from pg_policy p join pg_class c on c.oid = p.polrelid join pg_namespace n on n.oid = c.relnamespace where n.nspname not like 'percha%' and n.nspname not like 'pg\_%' and n.nspname <> 'information_schema' and p.polname not like 'percha%'),
  'disparadores', (select md5(string_agg(concat_ws('~', t.tgrelid, t.tgname, t.tgenabled, t.tgfoid, t.tgtype), '|' order by t.tgrelid, t.tgname)) from pg_trigger t join pg_class c on c.oid = t.tgrelid join pg_namespace n on n.oid = c.relnamespace where not t.tgisinternal and n.nspname not like 'percha%' and n.nspname not like 'pg\_%' and n.nspname <> 'information_schema'),
  'restricciones', (select md5(string_agg(concat_ws('~', c.oid, c.conname, pg_get_constraintdef(c.oid)), '|' order by c.oid)) from pg_constraint c join pg_namespace n on n.oid = c.connamespace where n.nspname not like 'percha%' and n.nspname not like 'pg\_%' and n.nspname <> 'information_schema'),
  'permisos por defecto', (select md5(coalesce(string_agg(concat_ws('~', d.oid, d.defaclacl::text), '|' order by d.oid), '')) from pg_default_acl d),
  'avisos en vivo', (select md5(coalesce(string_agg(concat_ws('~', p.pubname, r.prrelid), '|' order by r.oid), '')) from pg_publication_rel r join pg_publication p on p.oid = r.prpubid join pg_class c on c.oid = r.prrelid join pg_namespace n on n.oid = c.relnamespace where n.nspname not like 'percha%' and n.nspname not like 'pg\_%' and n.nspname <> 'information_schema'),
  'extensiones', (select md5(string_agg(concat_ws('~', extname, extversion, extnamespace), '|' order by extname)) from pg_extension where extname not in ('unaccent', 'pg_cron', 'pg_net')),
  'almacenes', (select md5(coalesce(string_agg(b::text, '|' order by b.id), '')) from storage.buckets b where b.id not like 'percha%'),
  'tareas', case when to_regclass('cron.job') is null then md5('') else (xpath('//h/text()', query_to_xml($c$select md5(coalesce(string_agg(concat_ws('~', jobid, jobname, schedule, command, active), '|' order by jobid), '')) h from cron.job where coalesce(jobname, '') not like 'percha%'$c$, false, true, '')))[1]::text end
) into v_ahora;
  select string_agg(k, ', ') into v_cambios from jsonb_object_keys(v_antes) k where v_antes->k is distinct from v_ahora->k;
  if v_cambios is not null then raise exception 'Se deshizo: cambiaría algo ajeno a Percha (%)', v_cambios; end if;
end $percha_revisar$;
commit;