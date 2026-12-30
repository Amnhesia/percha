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
