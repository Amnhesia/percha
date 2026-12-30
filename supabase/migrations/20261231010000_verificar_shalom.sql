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
