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
