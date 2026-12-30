-- =====================================================================
-- Percha · rastreo propio y gratuito de los envíos por Shalom
-- Percha Cobros lee en el celular de la tienda los avisos que manda Shalom y los reenvía. Aquí se interpreta qué dicen y de qué pedido son:
-- si Shalom cambia sus textos se ajusta leer_shalom(), sin tocar la app. Lo que no se reconoce se le muestra a la tienda; nunca se adivina una entrega.
-- =====================================================================
alter table percha.telefonos_pago add column shalom_at timestamptz;          -- última vez que dijo que también lee los avisos de Shalom
grant select (shalom_at) on percha.telefonos_pago to authenticated;
alter table percha.pedidos add column envio_desde date, add column envio_hasta date,          -- cuándo debería llegar
  add column envio_avisado_at timestamptz,                                                    -- correo de «ya llegó»
  add column envio_alias text[] not null default '{}';                                        -- otros números con que Shalom nombra el paquete

create table percha.avisos_envio (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  telefono_id uuid references percha.telefonos_pago (id) on delete set null,
  clave text not null, fuente text not null check (fuente in ('app', 'sms', 'whatsapp')),
  texto text not null check (length(texto) between 1 and 400),
  recibido_at timestamptz not null,
  lectura text check (lectura in ('registrado', 'en_camino', 'llego', 'entregado', 'problema')),
  estado text not null default 'por_reconocer' check (estado in ('por_reconocer', 'aplicado', 'descartado')),
  pedido_id uuid references percha.pedidos (id) on delete set null,
  created_at timestamptz not null default now(),
  unique (tienda_id, clave)
);
create index avisos_envio_tienda on percha.avisos_envio (tienda_id, recibido_at desc);
alter table percha.avisos_envio enable row level security;
revoke all on percha.avisos_envio from anon, authenticated;
grant all on percha.avisos_envio to service_role;
grant select on percha.avisos_envio to authenticated;
create policy leer on percha.avisos_envio for select to authenticated using (percha_privado.es_miembro(tienda_id));
select cron.schedule('percha-avisos-envio', '47 8 * * *', $c$delete from percha.avisos_envio where created_at < now() - (case when estado = 'aplicado' then interval '60 days' else interval '7 days' end)$c$);

-- ---------- Qué dice un aviso de Shalom ----------
create function percha_privado.llano(p text) returns text language sql immutable set search_path = '' as $$
  select translate(lower(coalesce(p, '')), 'áéíóúüÁÉÍÓÚÜ', 'aeiouuaeiouu') $$;
create function percha_privado.leer_shalom(p_texto text) returns text language plpgsql immutable set search_path = '' as $$
declare f text; g text; r text; mejor text;
  c_orden constant text[] := array['registrado', 'en_camino', 'llego', 'entregado', 'problema'];
begin
  for f in select trim(x) from regexp_split_to_table(percha_privado.llano(p_texto), '[.,:;!¡¿?\n]+') x loop
    -- «te avisaremos cuando llegue» y «será entregado» hablan de algo que todavía no pasó.
    g := regexp_replace(regexp_replace(f, '\m(cuando|apenas|una vez|en cuanto|hasta que|para que)\M.*$', ''), '\m(sera|seran|va a ser|para ser|por ser|debe ser|puede ser|podra ser)\M\s+\w+', '', 'g');
    r := case
      when g ~ 'no (se )?(pudo|pudimos|fue posible)|observad|extravi|siniestr|retenid|devuelt|devolucion|incidencia|rechazad' then 'problema'
      when g ~ '\m(no|aun no|falta|sin)\M.{0,25}(lleg|entreg|recog|destino)' then null
      when f ~ '\m(list[oa]s?|disponibles?)\M.{0,60}(recog|recoj|retir|entrega)' then 'llego'
      when g ~ '(entregad[oa]s?|recogid[oa]s?)\M' and g ~ '\morigen\M|\ma shalom\M|\mnos\M|\mcourier\M' then 'registrado'
      when g ~ '(entregad[oa]s?|recogid[oa]s?)\M.{0,6}\m(en|a|al) (la |tu |su )?agencia' then 'llego'          -- puede ser «entregado a la agencia»: cerrar el pedido no tiene vuelta
      when g ~ '\m(entregad[oa]s?|recogid[oa]s?)\M|recojo (exitoso|realizado)|entrega (exitosa|realizada|completada)' then 'entregado'
      when g ~ '\m(llego|llegaron|llegado|arribo|arribado)\M' then case when g ~ 'origen|almacen|centro de|acopio' then 'en_camino' else 'llego' end
      when g ~ '\men (la |tu |su )?(agencia (de )?)?destino\M|^(agencia (de )?)?destino$|\m(recibid|recepcionad)[oa]s?\M.{0,30}\mdestino\M' and g !~ 'camino|hacia|rumbo|transito' then 'llego'
      when g ~ '\m(esta|estan|encuentra|encuentran)\M.{0,12}\men (la |tu |su )?agencia\M' and g !~ '\morigen\M' then 'llego'
      when g ~ '(horas|dias)\M.{0,40}(recog|recoj|retir)|\m(recoge|recogel[oa]|acercate|pasa a recoger|puedes recoger)' then 'llego'
      when g ~ 'transito|\mcamino\M|\mviaj|\msalio\M|\mpartio\M|despachad|embarcad|\mrumbo\M|trasladad|\m(fue|ha sido) enviad' then 'en_camino'
      when g ~ 'registrad|recibid|recepcionad|\morigen\M|generad|creado|creada|emitid' then 'registrado' end;
    if r is not null and coalesce(array_position(c_orden, r) > array_position(c_orden, mejor), true) then mejor := r; end if;
  end loop;
  return mejor;
end $$;

-- ---------- Mover el pedido ----------
-- El único sitio que mueve un pedido por el rastreo, venga del celular, de 17TRACK o del comprador.
create function percha_privado.anotar_rastreo(p_id uuid, p_rastreo text, p_eventos jsonb, p_aviso text, p_cuando timestamptz) returns void language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos; v_r text; v_llego timestamptz; v_ev jsonb;
begin
  select * into v from percha.pedidos where id = p_id and courier is not null and estado = 'enviado' for update;
  if not found then return; end if;
  -- Lo que ya llegó no vuelve a estar en camino, lo diga Shalom o lo haya marcado la tienda.
  v_r := case when v.envio_rastreo = 'entregado' and p_rastreo <> 'problema' then 'entregado' when (v.envio_rastreo = 'llego' or v.envio_llego_at is not null) and p_rastreo not in ('entregado', 'problema') then 'llego' else p_rastreo end;
  v_llego := coalesce(v.envio_llego_at, case when v_r in ('llego', 'entregado') then greatest(least(coalesce(p_cuando, now()), now()), v.envio_at) end);
  v_ev := coalesce(p_eventos, v.envio_eventos);
  if v_r is not distinct from v.envio_rastreo and v_ev = v.envio_eventos and left(p_aviso, 300) is not distinct from v.envio_aviso and v_llego is not distinct from v.envio_llego_at then return; end if;
  update percha.pedidos set envio_rastreo = v_r, envio_eventos = v_ev, envio_aviso = left(p_aviso, 300), envio_llego_at = v_llego,
      estado = case when v_r = 'entregado' and comprobante_id is not null then 'entregado' else estado end, updated_at = now() where id = p_id;
  if v.envio_llego_at is null and v_r = 'llego' and v.correo is not null then begin perform percha_privado.despertar_rastreo(); exception when others then null; end; end if;          -- el correo sale en el momento
end $$;
-- Si Shalom lo entregó antes de cobrarse, se cierra al salir el comprobante.
create function percha_privado.cerrar_entregado() returns trigger language plpgsql security definer set search_path = '' as $$
begin update percha.pedidos set estado = 'entregado', updated_at = now() where id = new.id and estado = 'enviado'; return null; end $$;
create trigger pedidos_cierra after update of comprobante_id on percha.pedidos for each row
  when (old.comprobante_id is null and new.comprobante_id is not null and new.estado = 'enviado' and new.envio_rastreo = 'entregado') execute function percha_privado.cerrar_entregado();

create or replace function percha.rastreo_anotar(p_tienda uuid, p_lista jsonb, p_restantes int default null, p_error text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare x record; v_id uuid;
begin
  update percha.rastreos set restantes = coalesce(p_restantes, restantes), error = left(p_error, 300), leido_at = case when p_error is null then now() else leido_at end where tienda_id = p_tienda;
  for x in select * from jsonb_to_recordset(coalesce(p_lista, '[]')) j(id uuid, orden text, rastreo text, eventos jsonb, aviso text, cuando timestamptz) loop
    select id into v_id from percha.pedidos where id = x.id and tienda_id = p_tienda and envio_orden = x.orden;
    -- Que 17TRACK todavía no sepa nada no borra lo que ya dijo el celular.
    if found then perform percha_privado.anotar_rastreo(v_id, x.rastreo, nullif(x.eventos, '[]'), x.aviso, x.cuando) from percha.pedidos p where p.id = v_id and not (x.rastreo = 'registrado' and p.envio_eventos <> '[]'); end if;
  end loop;
  return '[]';
end $$;
create or replace function percha.rastreo_turno(p_tienda uuid default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v jsonb;
begin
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
-- Quién espera el correo de «ya llegó». Cada uno sale una sola vez.
create function percha.llegadas_por_avisar() returns jsonb language sql security definer set search_path = '' as $$
  with v as (update percha.pedidos set envio_avisado_at = now() where estado = 'enviado' and envio_avisado_at is null and envio_llego_at > now() - interval '2 days' and nullif(trim(correo), '') is not null returning *)
  select coalesce(jsonb_agg(jsonb_build_object('token', v.token, 'numero', v.numero, 'nombre', split_part(v.nombre, ' ', 1), 'correo', v.correo, 'tienda', t.nombre, 'slug', t.slug, 'agencia', v.agencia->>'nombre', 'direccion', v.agencia->>'direccion', 'pagado', v.comprobante_id is not null or v.pago_at is not null)), '[]')
    from v join percha.tiendas t on t.id = v.tienda_id $$;
create or replace function percha_privado.despertar_rastreo() returns void language plpgsql security definer set search_path = '' as $$
declare v_url text;
begin
  select valor into v_url from percha_privado.ajustes where clave = 'url_funciones';
  if v_url is null or not (exists (select 1 from percha.rastreos r join percha.pedidos p on p.tienda_id = r.tienda_id where p.courier = 'shalom' and p.estado = 'enviado' and p.envio_at > now() - interval '30 days')
    or exists (select 1 from percha.pedidos where estado = 'enviado' and envio_avisado_at is null and envio_llego_at > now() - interval '2 days' and nullif(trim(correo), '') is not null)) then return; end if;
  perform net.http_post(url := v_url || '/functions/v1/percha-rastreo', body := '{"accion":"cola"}'::jsonb, timeout_milliseconds := 5000);
end $$;

-- ---------- Los avisos del celular ----------
create function percha_privado.aplicar_aviso(p_aviso uuid, p_pedidos uuid[], p_lectura text) returns void language plpgsql security definer set search_path = '' as $$
declare a percha.avisos_envio; v percha.pedidos; v_ev jsonb; v_texto text;
begin
  select * into a from percha.avisos_envio where id = p_aviso;
  v_texto := case p_lectura when 'registrado' then 'Shalom recibió el paquete' when 'en_camino' then 'En camino' when 'llego' then 'Llegó a la agencia' when 'entregado' then 'Entregado' end;
  for v in select * from percha.pedidos where id = any (p_pedidos) loop
    -- Un aviso atrasado no se cuenta como lo último que pasó.
    continue when p_lectura in ('registrado', 'en_camino') and (v.envio_llego_at is not null or v.envio_rastreo in ('llego', 'entregado'));
    v_ev := case when v_texto is null or v.envio_eventos->0->>'texto' = v_texto then v.envio_eventos
      else (select jsonb_agg(e order by n) from (select jsonb_build_object('cuando', a.recibido_at, 'texto', v_texto, 'lugar', case when p_lectura = 'llego' then coalesce(v.agencia->>'nombre', '') else '' end) e, 0 n union all select e, n from jsonb_array_elements(v.envio_eventos) with ordinality z(e, n) where n < 8) q) end;
    perform percha_privado.anotar_rastreo(v.id, case when p_lectura = 'registrado' and v.envio_rastreo is not null then v.envio_rastreo else p_lectura end, v_ev, case when p_lectura = 'problema' then 'Shalom avisó: ' || rtrim(a.texto, '. ') end, a.recibido_at);
  end loop;
  update percha.avisos_envio set estado = 'aplicado', lectura = p_lectura, pedido_id = p_pedidos[1] where id = p_aviso;
end $$;

create function percha_privado.emparejar_aviso(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
declare a percha.avisos_envio; v_ids uuid[]; v_l text; t text;
begin
  select * into a from percha.avisos_envio where id = p_id and estado = 'por_reconocer' for update;
  if not found then return; end if;
  t := percha_privado.llano(a.texto); v_l := percha_privado.leer_shalom(a.texto);
  update percha.avisos_envio set lectura = v_l where id = p_id;
  -- 1. Trae el número de orden. Dos pedidos pueden ir en el mismo paquete.
  select array_agg(id order by envio_at) into v_ids from percha.pedidos p where tienda_id = a.tienda_id and courier = 'shalom' and estado = 'enviado' and envio_at between a.recibido_at - interval '45 days' and a.recibido_at + interval '3 days'
     and exists (select 1 from unnest(p.envio_alias || p.envio_orden) n where a.texto ~ ('(^|\D)0*' || n || '(\D|$)'));
  -- 2. Trae el código de orden.
  if v_ids is null and a.fuente = 'app' then
    select array_agg(id order by envio_at) into v_ids from percha.pedidos where tienda_id = a.tienda_id and courier = 'shalom' and estado = 'enviado' and envio_at between a.recibido_at - interval '45 days' and a.recibido_at + interval '3 days'
       and length(envio_codigo) >= 4 and envio_codigo ~ '\d' and envio_codigo ~ '[A-Z]' and upper(a.texto) ~ ('(^|[^A-Z0-9])' || envio_codigo || '([^A-Z0-9]|$)') having count(distinct envio_orden) = 1;
  end if;
  -- 3. No trae ningún número: solo si no hay duda de cuál es, y nunca para dar por entregado.
  if v_ids is null and a.fuente = 'app' and v_l in ('en_camino', 'llego') and a.texto !~ '\d{5,}' then
    with c as (select id, envio_orden, envio_at, exists (select 1 from unnest(array[agencia->>'nombre', agencia->>'distrito', agencia->>'provincia']) l where length(l) >= 4 and position(percha_privado.llano(l) in t) > 0) lugar
      from percha.pedidos where tienda_id = a.tienda_id and courier = 'shalom' and estado = 'enviado' and envio_llego_at is null and envio_at between a.recibido_at - interval '15 days' and a.recibido_at - (case when v_l = 'llego' then interval '3 hours' else interval '0' end))
    select array_agg(id order by envio_at) into v_ids from c where lugar or not exists (select 1 from c where lugar) having count(distinct envio_orden) = 1;
  end if;
  if v_ids is not null and v_l is not null then perform percha_privado.aplicar_aviso(p_id, v_ids, v_l);
  elsif v_ids is null and (v_l = 'registrado' or v_l is null and a.texto !~ '\d{5,}') then update percha.avisos_envio set estado = 'descartado' where id = p_id;          -- publicidad y recordatorios
  elsif v_ids is not null then update percha.avisos_envio set pedido_id = v_ids[1] where id = p_id; end if;          -- se sabe de quién es, no qué dice
end $$;

-- p_avisos: [{clave, fuente, texto, fecha}]. Vacío = solo avisa si está leyendo los de Shalom.
create function percha.telefono_avisos(p_llave text, p_lee boolean default false, p_avisos jsonb default '[]') returns jsonb language plpgsql security definer set search_path = '' as $$
declare f percha.telefonos_pago; x jsonb; v_id uuid; v_fecha timestamptz; v_texto text; a percha.avisos_envio; res jsonb := '[]';
begin
  select * into f from percha.telefonos_pago where llave_hash = sha256(convert_to(coalesce(p_llave, ''), 'utf8')) and activo;
  if not found then raise exception 'Este celular ya no está vinculado' using errcode = '42501', hint = 'vincular'; end if;
  update percha.telefonos_pago set shalom_at = case when p_lee then now() end where id = f.id;
  if coalesce(jsonb_array_length(p_avisos), 0) > 50 then raise exception 'Demasiados avisos juntos' using errcode = '22023'; end if;
  for x in select * from jsonb_array_elements(coalesce(p_avisos, '[]')) loop
    v_fecha := coalesce((x->>'fecha')::timestamptz, now());
    if v_fecha > now() or v_fecha < now() - interval '7 days' then v_fecha := now(); end if;
    v_texto := left(trim(coalesce(x->>'texto', '')), 400); v_id := null;
    if v_texto = '' or x->>'fuente' not in ('app', 'sms', 'whatsapp') or coalesce(x->>'clave', '') = '' or percha_privado.llano(v_texto) ~ 'verificacion|contrasena|\motp\M|token|iniciar sesion|inicio de sesion' then continue; end if;
    -- Con dos celulares en la tienda, el mismo aviso llega por los dos.
    if not exists (select 1 from percha.avisos_envio where tienda_id = f.tienda_id and texto = v_texto and telefono_id <> f.id and abs(extract(epoch from recibido_at - v_fecha)) < 600) then
      insert into percha.avisos_envio (tienda_id, telefono_id, clave, fuente, texto, recibido_at) values (f.tienda_id, f.id, left(x->>'clave', 80), x->>'fuente', v_texto, v_fecha) on conflict (tienda_id, clave) do nothing returning id into v_id;
    end if;
    if v_id is not null then perform percha_privado.emparejar_aviso(v_id); end if;
    select * into a from percha.avisos_envio where tienda_id = f.tienda_id and (clave = left(x->>'clave', 80) or texto = v_texto and abs(extract(epoch from recibido_at - v_fecha)) < 600) order by clave = left(x->>'clave', 80) desc limit 1;
    res := res || jsonb_build_object('clave', x->>'clave', 'estado', a.estado, 'detalle', case a.estado
      when 'aplicado' then (select 'Pedido ' || numero from percha.pedidos where id = a.pedido_id) || case a.lectura when 'registrado' then ': recibido por Shalom' when 'en_camino' then ': en camino' when 'llego' then ': llegó a la agencia' when 'entregado' then ': entregado' else ': con un problema' end
      when 'por_reconocer' then 'Sin reconocer: elígelo en Percha' else 'No era de un pedido' end);
  end loop;
  return jsonb_build_object('usa', coalesce((select shalom from percha.tienda_web where tienda_id = f.tienda_id), false), 'avisos', res);
end $$;

-- La tienda dice de qué pedido era. Sin pedido, se descarta.
create function percha.resolver_aviso(p_id uuid, p_pedido uuid default null, p_lectura text default null) returns void language plpgsql security definer set search_path = '' as $$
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
  update percha.pedidos set envio_alias = (select array(select distinct n from unnest(envio_alias || array(select ltrim(m[1], '0') from regexp_matches(a.texto, '(\d{6,15})', 'g') m)) n where n <> envio_orden and length(n) >= 5 limit 6)) where id = v.id;
  perform percha_privado.aplicar_aviso(p_id, array(select id from percha.pedidos where tienda_id = a.tienda_id and estado = 'enviado' and envio_orden = v.envio_orden order by id = v.id desc), p_lectura);
end $$;

-- ---------- El comprador ----------
create function percha.pedido_recogido(p_token text) returns void language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos;
begin
  select * into v from percha.pedidos where token = p_token for update;
  if not found then raise exception 'No encontramos ese pedido' using errcode = 'P0002'; end if;
  if v.estado = 'entregado' then return; end if;
  if v.courier is distinct from 'shalom' or v.estado <> 'enviado' or v.comprobante_id is null then raise exception 'Este pedido todavía no se puede cerrar' using errcode = '22023'; end if;
  perform percha_privado.anotar_rastreo(v.id, 'entregado', jsonb_build_array(jsonb_build_object('cuando', now(), 'texto', 'Confirmaste que lo recogiste', 'lugar', '')) || v.envio_eventos, null, now());
end $$;

-- ---------- Cuándo debería llegar ----------
-- Lo que de verdad demoraron los envíos a ese departamento; si todavía hay pocos, la demora que escribió la tienda. Sin datos no se inventa una fecha.
create function percha_privado.llegada_estimada(p_tienda uuid, p_departamento text, p_desde timestamptz) returns date[] language plpgsql stable security definer set search_path = '' as $$
declare n int; a numeric; b numeric; m text[]; hoy date := (p_desde at time zone 'America/Lima')::date;
begin
  select count(*), percentile_cont(0.2) within group (order by d), percentile_cont(0.85) within group (order by d) into n, a, b from (
    select extract(epoch from envio_llego_at - envio_at) / 86400 d from percha.pedidos where courier = 'shalom' and agencia->>'departamento' = p_departamento and envio_at > now() - interval '180 days' and envio_llego_at > envio_at + interval '3 hours') q;
  if n < 5 then
    m := regexp_match(percha_privado.llano((select shalom_plazo from percha.tienda_web where tienda_id = p_tienda)), '(\d{1,3})(?:\s*(?:a|-|–|y|o)\s*(\d{1,3}))?\s*(hora|dia)');
    if m is null then return null; end if;
    a := m[1]::numeric / case when m[3] = 'hora' then 24 else 1 end; b := coalesce(m[2], m[1])::numeric / case when m[3] = 'hora' then 24 else 1 end;
  end if;
  if b > 30 or b < a then return null; end if;
  return array[hoy + greatest(ceil(a)::int, 1), hoy + greatest(ceil(b)::int, 1)];
end $$;

-- ---------- Pedidos ----------
create or replace function percha.registrar_envio(p_id uuid, p_orden text, p_codigo text, p_clave text default null) returns void language plpgsql security definer set search_path = '' as $$
declare r record; v_est date[]; v percha.pedidos; v_o text := regexp_replace(coalesce(p_orden, ''), '\D', '', 'g'); v_c text := upper(regexp_replace(coalesce(p_codigo, ''), '[^A-Za-z0-9]', '', 'g')); v_k text := nullif(regexp_replace(coalesce(p_clave, ''), '\D', '', 'g'), '');
begin
  select * into v from percha.pedidos where id = p_id for update;
  if not found then raise exception 'El pedido no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(v.tienda_id);
  if v.courier is null then raise exception 'Este pedido no va por Shalom' using errcode = '22023'; end if;
  if v.estado not in ('nuevo', 'preparando', 'enviado') then raise exception 'El pedido ya está %', v.estado using errcode = '22023'; end if;
  if length(v_o) not between 5 and 12 then raise exception 'Revisa el número de orden: está en el ticket de Shalom' using errcode = '22023', hint = 'orden'; end if;
  if length(v_c) not between 3 and 8 then raise exception 'Revisa el código de orden: son letras y números' using errcode = '22023', hint = 'codigo'; end if;
  if v_k is not null and length(v_k) <> 4 then raise exception 'La clave de recojo tiene 4 dígitos' using errcode = '22023', hint = 'clave'; end if;
  v_est := percha_privado.llegada_estimada(v.tienda_id, v.agencia->>'departamento', coalesce(v.envio_at, now()));
  update percha.pedidos set envio_desde = v_est[1], envio_hasta = v_est[2], envio_orden = v_o, envio_codigo = v_c, envio_clave = v_k, envio_at = coalesce(envio_at, now()), estado = 'enviado', updated_at = now(),
      -- Con otro número de orden, lo rastreado antes era de otro paquete.
      envio_rastreo = case when envio_orden is not distinct from v_o then envio_rastreo end, envio_eventos = case when envio_orden is not distinct from v_o then envio_eventos else '[]' end,
      envio_aviso = case when envio_orden is not distinct from v_o then envio_aviso end, envio_llego_at = case when envio_orden is null or envio_orden = v_o then envio_llego_at end,
      envio_avisado_at = case when envio_orden is null or envio_orden = v_o then envio_avisado_at end, envio_alias = case when envio_orden is null or envio_orden = v_o then envio_alias else '{}' end
    where id = p_id;
  -- Shalom pudo avisar antes de que se anotara el número.
  for r in select id from percha.avisos_envio where tienda_id = v.tienda_id and estado = 'por_reconocer' and recibido_at > now() - interval '3 days' order by recibido_at loop perform percha_privado.emparejar_aviso(r.id); end loop;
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
      'estimado', case when v.envio_hasta is not null and v.envio_llego_at is null then jsonb_build_array(v.envio_desde, v.envio_hasta) end,
        'clave', case when v.comprobante_id is not null or v.pago_at is not null then v.envio_clave end) end,
    'slug', t.slug, 'reserva_hasta', case when exists (select 1 from percha.reservas r where r.pedido_id = v.id) then v.reserva_hasta end,
    'reservado', exists (select 1 from percha.reservas r where r.pedido_id = v.id),
    'pago', case when v.comprobante_id is null and v.pago_at is null and v.estado <> 'cancelado' then jsonb_build_object('titular', w.titular_pago, 'culqi', case when v.metodo_pago = 'en_linea' then (select jsonb_build_object('llave', g.llave_publica, 'correo', v.correo, 'pruebas', g.llave_publica like 'pk\_test%') from percha.pasarelas g where g.tienda_id = v.tienda_id and g.activa) end, 'qr', case v.metodo_pago when 'yape' then w.yape_qr when 'plin' then w.plin_qr end,
        'destino', case v.metodo_pago when 'yape' then w.yape when 'plin' then w.plin when 'transferencia' then w.cuenta_bancaria end) end,
    'items', (select jsonb_agg(jsonb_build_object('descripcion', i.descripcion, 'talla', i.talla, 'color', i.color, 'cantidad', i.cantidad, 'total', i.total, 'variante_id', i.variante_id) order by i.descripcion, i.talla)
                from percha.pedido_items i where i.pedido_id = v.id));
end $$;

select percha_privado.cerrar_funciones(array['telefono_avisos', 'pedido_recogido'], array['llegadas_por_avisar']);
