-- =====================================================================
-- Percha · promociones, guía de medidas, avísame cuando llegue y visitas de la web
-- =====================================================================

-- ---------- Promociones ----------
create table percha.promociones (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  nombre text not null check (length(trim(nombre)) between 2 and 60),
  tipo text not null check (tipo in ('nxm', 'porcentaje')),       -- lleva N y paga M, o % de descuento desde N prendas
  lleva int not null check (lleva between 1 and 24),
  paga int check (paga between 1 and 23),
  porcentaje int check (porcentaje between 1 and 90),
  alcance text not null default 'todo' check (alcance in ('todo', 'categoria', 'prendas')),
  categoria_id uuid references percha.categorias (id) on delete cascade,
  prenda_ids uuid[] not null default '{}' check (cardinality(prenda_ids) <= 500),
  con_ofertas boolean not null default false,                     -- también vale para prendas que ya están en oferta
  canal text not null default 'todo' check (canal in ('todo', 'web', 'tienda')),
  desde date not null default percha_privado.hoy(), hasta date,
  activa boolean not null default true,
  created_at timestamptz not null default now(),
  check (hasta is null or hasta >= desde),
  check (case tipo when 'nxm' then paga is not null and paga < lleva else porcentaje is not null end),
  check (alcance <> 'categoria' or categoria_id is not null)
);
create index promociones_tienda on percha.promociones (tienda_id) where activa;
alter table percha.pedidos add column promocion text;

create function percha_privado.promos_vigentes(p_tienda uuid, p_canal text) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'nombre', nombre, 'tipo', tipo, 'lleva', lleva, 'paga', paga, 'porcentaje', porcentaje, 'alcance', alcance, 'categoria_id', categoria_id, 'prenda_ids', prenda_ids,
      'con_ofertas', con_ofertas, 'hasta', hasta) order by created_at, id), '[]')
    from percha.promociones where tienda_id = p_tienda and activa and canal in ('todo', p_canal) and percha_privado.hoy() between desde and coalesce(hasta, 'infinity') $$;

-- Pone en cada línea lo que descuentan las promociones: {..., promo, promo_nombre}. Lo que mande el cliente en esos campos se ignora.
-- Se elige la que más descuenta, se aplica y se sigue con las prendas que quedan: ninguna prenda entra en dos promociones.
-- En un "lleva N y paga M", lo que se regala se reparte entre las N prendas: ninguna sale en cero y una devolución devuelve lo justo.
-- Las cuentas van en céntimos enteros y son las mismas de paquetes/comun/lib/src/promos.dart.
create function percha_privado.con_promos(p_tienda uuid, p_canal text, p_items jsonb) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare n int := coalesce(jsonb_array_length(p_items), 0); x jsonb; res jsonb := '[]'; i int; g int; k jsonb; promos jsonb := percha_privado.promos_vigentes(p_tienda, p_canal); r record; vuelta int := 0;
  pre bigint[] := array_fill(0::bigint, array[greatest(n, 1)]); cat uuid[] := array_fill(null::uuid, array[greatest(n, 1)]); pid uuid[] := cat; ofe boolean[] := array_fill(false, array[greatest(n, 1)]); libres int[] := array_fill(0, array[greatest(n, 1)]);
  tot bigint[] := pre; nom text[] := array_fill(null::text, array[greatest(n, 1)]); desc_k bigint[]; usa_k int[]; suma_k bigint; mejor bigint; mejor_d bigint[]; mejor_u int[]; mejor_n text;
  uni int[]; lleva int; regalo bigint; base bigint; parte bigint; dado bigint; q int;
begin
  for i in 1 .. n loop
    x := p_items->(i - 1);
    if x->>'variante_id' is null then continue; end if;
    select p.id, p.categoria_id, p.precio_oferta is not null as oferta, coalesce(p.precio_oferta, p.precio) as precio into r from percha.variantes v join percha.prendas p on p.id = v.prenda_id where v.id = (x->>'variante_id')::uuid and v.tienda_id = p_tienda;
    if not found then continue; end if;
    pre[i] := round(r.precio * 100); cat[i] := r.categoria_id; pid[i] := r.id; ofe[i] := r.oferta;
    -- Con el precio cambiado a mano no hay promoción.
    if coalesce(round((x->>'precio')::numeric, 2), r.precio) = r.precio and coalesce((x->>'descuento')::numeric, 0) = 0 then libres[i] := greatest(least((x->>'cantidad')::int, 500), 0); end if;
  end loop;
  loop
    vuelta := vuelta + 1; mejor := 0;
    exit when vuelta > 20;
    for k in select * from jsonb_array_elements(promos) loop
      desc_k := array_fill(0::bigint, array[greatest(n, 1)]); usa_k := array_fill(0, array[greatest(n, 1)]); suma_k := 0; lleva := (k->>'lleva')::int; uni := '{}'; q := 0;
      for i in 1 .. n loop
        if libres[i] > 0 and ((k->>'con_ofertas')::boolean or not ofe[i]) and (k->>'alcance' = 'todo' or (k->>'alcance' = 'categoria' and cat[i] = (k->>'categoria_id')::uuid) or (k->>'alcance' = 'prendas' and k->'prenda_ids' ? pid[i]::text)) then
          q := q + libres[i];
          if k->>'tipo' = 'nxm' then uni := uni || array_fill(i, array[libres[i]]);
          else usa_k[i] := libres[i]; desc_k[i] := (pre[i] * libres[i] * (k->>'porcentaje')::int * 2 + 100) / 200; end if;
        end if;
      end loop;
      if k->>'tipo' = 'nxm' then
        select coalesce(array_agg(u order by pre[u] desc, u), '{}') into uni from unnest(uni) u;
        for g in 0 .. cardinality(uni) / lleva - 1 loop
          base := 0; regalo := 0; dado := 0;
          for i in 1 .. lleva loop base := base + pre[uni[g * lleva + i]]; if i > (k->>'paga')::int then regalo := regalo + pre[uni[g * lleva + i]]; end if; end loop;
          for i in 1 .. lleva loop
            parte := case when i = lleva then regalo - dado else (regalo * pre[uni[g * lleva + i]] * 2 + base) / (2 * base) end;
            dado := dado + parte; desc_k[uni[g * lleva + i]] := desc_k[uni[g * lleva + i]] + parte; usa_k[uni[g * lleva + i]] := usa_k[uni[g * lleva + i]] + 1;
          end loop;
        end loop;
      elsif q < lleva then continue; end if;
      select coalesce(sum(d), 0) into suma_k from unnest(desc_k) d;
      if suma_k > mejor then mejor := suma_k; mejor_d := desc_k; mejor_u := usa_k; mejor_n := k->>'nombre'; end if;
    end loop;
    exit when mejor = 0;
    for i in 1 .. n loop
      if mejor_u[i] > 0 then tot[i] := tot[i] + mejor_d[i]; libres[i] := libres[i] - mejor_u[i]; nom[i] := coalesce(nom[i], mejor_n); end if;
    end loop;
  end loop;
  for i in 1 .. n loop
    x := (p_items->(i - 1)) - 'promo' - 'promo_nombre';
    if tot[i] > 0 then x := x || jsonb_build_object('promo', tot[i] / 100.0, 'promo_nombre', nom[i]); end if;
    res := res || jsonb_build_array(x);
  end loop;
  return res;
end $$;

-- ---------- Guía de medidas ----------
create table percha.guias_medidas (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  nombre text not null check (length(trim(nombre)) between 2 and 60),
  columnas jsonb not null check (jsonb_typeof(columnas) = 'array' and jsonb_array_length(columnas) between 1 and 8),
  filas jsonb not null check (jsonb_typeof(filas) = 'array' and jsonb_array_length(filas) between 1 and 40 and length(filas::text) < 12000),   -- [{talla, valores: [...]}]
  nota text check (length(nota) <= 400),
  created_at timestamptz not null default now()
);
alter table percha.prendas add column guia_id uuid references percha.guias_medidas (id) on delete set null;
alter table percha.categorias add column guia_id uuid references percha.guias_medidas (id) on delete set null;
grant update (guia_id) on percha.prendas to authenticated;

-- ---------- Avísame cuando llegue ----------
create table percha.avisos (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  variante_id uuid not null references percha.variantes (id) on delete cascade,
  nombre text not null check (length(trim(nombre)) between 2 and 80),
  telefono text not null check (telefono ~ '^9\d{8}$'),
  created_at timestamptz not null default now(),
  avisado_at timestamptz
);
create unique index avisos_pendientes on percha.avisos (variante_id, telefono) where avisado_at is null;
create index avisos_tienda on percha.avisos (tienda_id) where avisado_at is null;

create function percha.avisame(p_clave text, p_variante uuid, p_nombre text, p_telefono text, p_acepta boolean) returns void language plpgsql security definer set search_path = '' as $$
declare t percha.tiendas; v_tel text := right(regexp_replace(coalesce(p_telefono, ''), '\D', '', 'g'), 9);
begin
  select * into t from percha_privado.tienda_en_linea(p_clave);
  if t.id is null then raise exception 'La tienda no está disponible' using errcode = 'P0002'; end if;
  if length(trim(coalesce(p_nombre, ''))) not between 2 and 80 then raise exception 'Escribe tu nombre' using errcode = '22023', hint = 'nombre'; end if;
  if v_tel !~ '^9\d{8}$' then raise exception 'Escribe un celular de 9 dígitos' using errcode = '22023', hint = 'telefono'; end if;
  if not coalesce(p_acepta, false) then raise exception 'Acepta que te escribamos por WhatsApp' using errcode = '22023', hint = 'acepta'; end if;
  if not exists (select 1 from percha.variantes v join percha.prendas p on p.id = v.prenda_id where v.id = p_variante and v.tienda_id = t.id and v.activa and p.activa and p.web_estado = 'publicada') then
    raise exception 'Esta prenda ya no está disponible' using errcode = '22023'; end if;
  if percha_privado.disponible(p_variante, percha_privado.local_web(t.id)) > 0 then raise exception 'Buena noticia: esa talla ya está disponible' using errcode = '22023', hint = 'stock'; end if;
  if (select count(*) from percha.avisos where tienda_id = t.id and telefono = v_tel and created_at > now() - interval '1 day') >= 15 or (select count(*) from percha.avisos where tienda_id = t.id and created_at > now() - interval '1 hour') >= 200 then
    raise exception 'Escríbenos por WhatsApp para ayudarte' using errcode = '22023'; end if;
  insert into percha.avisos (tienda_id, variante_id, nombre, telefono) values (t.id, p_variante, trim(p_nombre), v_tel) on conflict (variante_id, telefono) where avisado_at is null do nothing;
end $$;
create function percha.marcar_aviso(p_id uuid, p_borrar boolean default false) returns void language plpgsql security definer set search_path = '' as $$
declare v_tienda uuid;
begin
  select tienda_id into v_tienda from percha.avisos where id = p_id;
  if v_tienda is null then raise exception 'El aviso no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(v_tienda);
  if p_borrar then delete from percha.avisos where id = p_id; else update percha.avisos set avisado_at = now() where id = p_id and avisado_at is null; end if;
end $$;
-- El celular se guarda solo mientras hace falta.
select cron.schedule('percha-avisos', '23 8 * * *', $c$delete from percha.avisos where avisado_at < now() - interval '30 days' or created_at < now() - interval '180 days'$c$);

-- ---------- Visitas de la web ----------
-- Solo cuentas por día: no se guarda quién entró, ni su IP, ni su equipo.
create table percha.visitas (
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  dia date not null,
  tipo text not null check (tipo in ('visita', 'origen', 'vio', 'prenda', 'bolsa', 'whatsapp')),
  detalle text not null default '',
  cuantas int not null default 1,
  primary key (tienda_id, dia, tipo, detalle)
);
create function percha.contar_web(p_clave text, p_tipo text, p_detalle text default '') returns void language plpgsql security definer set search_path = '' as $$
declare v_tienda uuid; d text := coalesce(p_detalle, '');
begin
  select id into v_tienda from percha_privado.tienda_en_linea(p_clave);
  if v_tienda is null or p_tipo not in ('visita', 'origen', 'vio', 'prenda', 'bolsa', 'whatsapp') then return; end if;
  if p_tipo = 'origen' then if d not in ('directo', 'instagram', 'facebook', 'tiktok', 'google', 'whatsapp', 'otro') then return; end if;
  elsif p_tipo = 'prenda' then if not exists (select 1 from percha.prendas where id::text = d and tienda_id = v_tienda and web_estado = 'publicada') then return; end if;
  else d := ''; end if;
  insert into percha.visitas (tienda_id, dia, tipo, detalle) values (v_tienda, percha_privado.hoy(), p_tipo, d) on conflict (tienda_id, dia, tipo, detalle) do update set cuantas = percha.visitas.cuantas + 1;
end $$;
create function percha.estadisticas_web(p_tienda uuid, p_desde date, p_hasta date) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not percha_privado.es_admin(p_tienda) then raise exception 'Las estadísticas son para el dueño o un administrador' using errcode = '42501'; end if;
  if p_hasta < p_desde or p_hasta - p_desde > 800 then raise exception 'Revisa las fechas' using errcode = '22023'; end if;
  return (with v as (select * from percha.visitas where tienda_id = p_tienda and dia between p_desde and p_hasta),
      p as (select * from percha.pedidos where tienda_id = p_tienda and (created_at at time zone 'America/Lima')::date between p_desde and p_hasta)
    select jsonb_build_object(
      'visitas', (select coalesce(sum(cuantas), 0) from v where tipo = 'visita'), 'vieron', (select coalesce(sum(cuantas), 0) from v where tipo = 'vio'), 'bolsa', (select coalesce(sum(cuantas), 0) from v where tipo = 'bolsa'),
      'whatsapp', (select coalesce(sum(cuantas), 0) from v where tipo = 'whatsapp'), 'pedidos', (select count(*) from p), 'pagados', (select count(*) from p where comprobante_id is not null), 'vendido', (select coalesce(sum(total), 0) from p where comprobante_id is not null),
      'por_dia', (select coalesce(jsonb_agg(jsonb_build_object('dia', d::date, 'total', coalesce((select cuantas from v where tipo = 'visita' and dia = d::date), 0)) order by d), '[]') from generate_series(p_desde::timestamp, p_hasta::timestamp, '1 day') d),
      'origenes', (select coalesce(jsonb_agg(jsonb_build_object('nombre', detalle, 'total', t) order by t desc), '[]') from (select detalle, sum(cuantas) t from v where tipo = 'origen' group by 1) z),
      'prendas', (select coalesce(jsonb_agg(jsonb_build_object('nombre', nombre, 'vistas', t, 'pedidas', q) order by t desc), '[]') from (select r.nombre, sum(v.cuantas) t,
          coalesce((select sum(i.cantidad) from percha.pedido_items i join p on p.id = i.pedido_id join percha.variantes x on x.id = i.variante_id where x.prenda_id = r.id), 0) q
          from v join percha.prendas r on r.id::text = v.detalle where v.tipo = 'prenda' group by r.id, r.nombre order by 2 desc limit 30) z)));
end $$;
select cron.schedule('percha-visitas', '29 8 * * 0', $c$delete from percha.visitas where dia < current_date - 800$c$);

do $$ declare t text; begin
  foreach t in array array['promociones', 'guias_medidas', 'avisos', 'visitas'] loop
    execute format('alter table percha.%I enable row level security', t);
    execute format('revoke all on percha.%I from anon, authenticated', t);
    execute format('grant select on percha.%I to authenticated', t);
    execute format('grant all on percha.%I to service_role', t);
    execute format('create policy leer on percha.%I for select to authenticated using (percha_privado.%s(tienda_id))', t, case when t = 'visitas' then 'es_admin' else 'es_miembro' end);
  end loop;
  foreach t in array array['promociones', 'guias_medidas'] loop
    execute format('grant insert, update, delete on percha.%I to authenticated', t);
    execute format('create policy escribir on percha.%I for all to authenticated using (percha_privado.edita(tienda_id)) with check (percha_privado.edita(tienda_id))', t);
  end loop;
end $$;

-- ---------- Funciones que ahora saben de promociones, medidas y avisos ----------
create or replace function percha.vender(p_tienda uuid, p_datos jsonb, p_items jsonb, p_pagos jsonb) returns percha.comprobantes
language plpgsql security definer set search_path = '' as $$
declare v_rol text; t percha.tiendas; v percha.comprobantes; x jsonb; lineas jsonb := '[]'; r record; v_precio numeric; v_desc numeric; v_etiqueta numeric; q int; v_promo numeric; v_promos numeric := 0; v_nombres text[] := '{}';
begin
  v_rol := percha_privado.exigir(p_tienda);
  if p_datos->>'clave' is not null then
    select * into v from percha.comprobantes where tienda_id = p_tienda and clave = (p_datos->>'clave')::uuid;
    if found then return v; end if;
  end if;
  select * into t from percha.tiendas where id = p_tienda;
  if coalesce(jsonb_array_length(p_items), 0) = 0 then raise exception 'Agrega al menos una prenda' using errcode = '22023'; end if;
  p_items := percha_privado.con_promos(p_tienda, 'tienda', p_items);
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
    v_desc := coalesce(round((x->>'descuento')::numeric, 2), 0); v_promo := coalesce((x->>'promo')::numeric, 0);
    if v_promo > 0 then v_promos := v_promos + v_promo; if not x->>'promo_nombre' = any (v_nombres) then v_nombres := v_nombres || (x->>'promo_nombre'); end if; end if;
    if v_precio <= 0 or v_desc < 0 then raise exception 'Revisa el precio y el descuento' using errcode = '22023'; end if;
    if v_rol = 'vendedor' and v_precio * q - v_desc < round(v_etiqueta * q * (1 - t.descuento_max_vendedor / 100), 2) then
      raise exception 'Como vendedor puedes descontar hasta % %%', trim_scale(t.descuento_max_vendedor) using errcode = '42501', hint = 'descuento'; end if;
    lineas := lineas || jsonb_build_object('variante_id', r.id, 'prenda_id', r.prenda_id, 'codigo', r.sku, 'descripcion',
      r.nombre || ' talla ' || r.talla || ' ' || lower(r.color), 'talla', r.talla, 'color', r.color, 'cantidad', q, 'precio', v_precio, 'descuento', v_desc + v_promo, 'costo', r.costo);
  end loop;
  if jsonb_array_length(lineas) = 0 then raise exception 'Agrega al menos una prenda' using errcode = '22023'; end if;
  if p_datos ? 'promo' and round((p_datos->>'promo')::numeric, 2) <> v_promos then raise exception 'Las promociones cambiaron. Revisa la cuenta y vuelve a cobrar' using errcode = '22023', hint = 'promo'; end if;
  if v_promos > 0 then p_datos := p_datos || jsonb_build_object('nota', concat_ws('. ', nullif(trim(p_datos->>'nota'), ''), 'Promoción: ' || array_to_string(v_nombres, ', '))); end if;
  return percha_privado.emitir(p_tienda, p_datos - 'pedido_id', lineas, p_pagos);
end $$;

create or replace function percha.separar(p_tienda uuid, p_datos jsonb, p_items jsonb, p_pagos jsonb) returns percha.separaciones language plpgsql security definer set search_path = '' as $$
declare v_rol text; t percha.tiendas; s percha.separaciones; x jsonb; r record; v_local uuid; v_precio numeric; v_desc numeric; q int; v_total numeric := 0; v_num int; v_abono numeric; v_doc text := coalesce(nullif(p_datos->>'tipo_doc', ''), '0'); v_vence date;
begin
  v_rol := percha_privado.exigir(p_tienda);
  if p_datos->>'clave' is not null then
    select * into s from percha.separaciones where tienda_id = p_tienda and clave = (p_datos->>'clave')::uuid;
    if found then return s; end if;
  end if;
  select * into t from percha.tiendas where id = p_tienda;
  if length(trim(coalesce(p_datos->>'nombre', ''))) < 2 then raise exception 'Escribe el nombre del cliente' using errcode = '22023'; end if;
  if regexp_replace(coalesce(p_datos->>'telefono', ''), '\D', '', 'g') !~ '^(51)?9\d{8}$' then raise exception 'Escribe el celular del cliente: tiene 9 dígitos' using errcode = '22023'; end if;
  if v_doc <> '0' and not percha_privado.documento_valido(v_doc, p_datos->>'num_doc') then raise exception 'El documento del cliente no es válido' using errcode = '22023'; end if;
  v_vence := coalesce(nullif(p_datos->>'vence', '')::date, percha_privado.hoy() + t.separa_dias);
  if v_vence < percha_privado.hoy() or v_vence > percha_privado.hoy() + 365 then raise exception 'Revisa la fecha límite' using errcode = '22023'; end if;
  if coalesce(jsonb_array_length(p_items), 0) = 0 then raise exception 'Agrega al menos una prenda' using errcode = '22023'; end if;
  v_local := percha_privado.usar_local(p_tienda, nullif(p_datos->>'local_id', '')::uuid);
  perform percha_privado.liberar_vencidas(p_tienda);
  perform pg_advisory_xact_lock(hashtext('separacion' || p_tienda::text));
  select coalesce(max(numero), 0) + 1 into v_num from percha.separaciones where tienda_id = p_tienda;
  insert into percha.separaciones (tienda_id, local_id, numero, clave, nombre, telefono, tipo_doc, num_doc, total, vence, nota, user_id)
  values (p_tienda, v_local, v_num, (p_datos->>'clave')::uuid, trim(p_datos->>'nombre'), right(regexp_replace(p_datos->>'telefono', '\D', '', 'g'), 9), v_doc, case when v_doc = '0' then '-' else upper(trim(p_datos->>'num_doc')) end, 0, v_vence, nullif(trim(p_datos->>'nota'), ''), auth.uid())
  returning * into s;
  p_items := percha_privado.con_promos(p_tienda, 'tienda', p_items);
  for x in select * from jsonb_array_elements(p_items) loop
    q := (x->>'cantidad')::int;
    if coalesce(q, 0) <= 0 then raise exception 'Revisa las cantidades' using errcode = '22023'; end if;
    select va.*, p.nombre, coalesce(p.precio_oferta, p.precio) as etiqueta into r from percha.variantes va join percha.prendas p on p.id = va.prenda_id where va.id = (x->>'variante_id')::uuid and va.tienda_id = p_tienda and va.activa and p.activa;
    if not found then raise exception 'Una de las prendas ya no está disponible' using errcode = '22023'; end if;
    v_precio := coalesce(round((x->>'precio')::numeric, 2), r.etiqueta); v_desc := coalesce(round((x->>'descuento')::numeric, 2), 0);
    if v_precio <= 0 or v_desc < 0 or v_precio * q - v_desc <= 0 then raise exception 'Revisa el precio y el descuento' using errcode = '22023'; end if;
    if v_rol = 'vendedor' and v_precio * q - v_desc < round(r.etiqueta * q * (1 - t.descuento_max_vendedor / 100), 2) then
      raise exception 'Como vendedor puedes descontar hasta % %%', trim_scale(t.descuento_max_vendedor) using errcode = '42501', hint = 'descuento'; end if;
    v_desc := v_desc + coalesce((x->>'promo')::numeric, 0);
    insert into percha.separacion_items (separacion_id, tienda_id, variante_id, descripcion, talla, color, cantidad, precio, descuento, total) values (s.id, p_tienda, r.id, r.nombre, r.talla, r.color, q, v_precio, v_desc, v_precio * q - v_desc);
    v_total := v_total + v_precio * q - v_desc;
  end loop;
  if not percha_privado.reservar(p_tienda, v_local, null, s.id, p_items) then raise exception 'No hay stock suficiente de una de las prendas' using errcode = '22023', hint = 'stock'; end if;
  update percha.separaciones set total = v_total where id = s.id;
  v_abono := percha_privado.abonar(s.id, p_pagos);
  if v_abono < round(v_total * t.separa_minimo / 100, 2) then raise exception 'El adelanto mínimo es % %%: S/ %', t.separa_minimo, round(v_total * t.separa_minimo / 100, 2) using errcode = '22023', hint = 'pago'; end if;
  if v_abono >= v_total then raise exception 'Con ese pago ya está cancelado: haz la venta normal' using errcode = '22023', hint = 'pago'; end if;
  select * into s from percha.separaciones where id = s.id;
  return s;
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
      when 'contraentrega' then w.contraentrega else false end) then raise exception 'Elige una forma de pago disponible' using errcode = '22023', hint = 'metodo_pago'; end if;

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

  update percha.pedidos set subtotal = v_sub, descuento = v_desc, costo_envio = v_env, total = v_sub - v_desc + v_env, cupon = c.codigo, promocion = nullif(v_promo, ''), zona = z->>'nombre'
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
    'total', v.total, 'motivo_cancelacion', v.motivo_cancelacion, 'created_at', v.created_at, 'pagado', v.comprobante_id is not null, 'comprobante_token', c.token,
    'slug', t.slug, 'reserva_hasta', case when exists (select 1 from percha.reservas r where r.pedido_id = v.id) then v.reserva_hasta end,
    'reservado', exists (select 1 from percha.reservas r where r.pedido_id = v.id),
    'pago', case when v.comprobante_id is null and v.estado <> 'cancelado' then jsonb_build_object('titular', w.titular_pago,
        'destino', case v.metodo_pago when 'yape' then w.yape when 'plin' then w.plin when 'transferencia' then w.cuenta_bancaria end) end,
    'items', (select jsonb_agg(jsonb_build_object('descripcion', i.descripcion, 'talla', i.talla, 'color', i.color, 'cantidad', i.cantidad, 'total', i.total) order by i.descripcion, i.talla)
                from percha.pedido_items i where i.pedido_id = v.id));
end $$;

create or replace function percha_privado.catalogo_web(p_tienda uuid, p_precios boolean) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', p.id, 'nombre', p.nombre, 'descripcion', p.descripcion, 'categoria_id', p.categoria_id, 'publico', p.publico, 'silueta', p.silueta, 'marca', p.marca,
      'material', p.material, 'cuidados', p.cuidados, 'precio', case when p_precios then p.precio end, 'precio_oferta', case when p_precios then p.precio_oferta end,
      'destacada', p.destacada, 'guia_id', coalesce(p.guia_id, (select k.guia_id from percha.categorias k where k.id = p.categoria_id)), 'created_at', p.created_at,
      'fotos', (select coalesce(jsonb_agg(jsonb_build_object('path', f.path, 'color', f.color) order by f.orden, f.id), '[]') from percha.prenda_fotos f where f.prenda_id = p.id),
      'variantes', (select coalesce(jsonb_agg(jsonb_build_object('id', v.id, 'talla', v.talla, 'talla_orden', v.talla_orden, 'color', v.color, 'color_hex', v.color_hex, 'color_orden', v.color_orden,
                      'stock', greatest(least(percha_privado.disponible(v.id, percha_privado.local_web(p_tienda)), 10), 0)) order by v.color_orden, v.color, v.talla_orden, v.talla), '[]') from percha.variantes v where v.prenda_id = p.id and v.activa)
    ) order by p.created_at desc, p.codigo), '[]')
  from percha.prendas p where p.tienda_id = p_tienda and p.activa and p.web_estado = 'publicada'
$$;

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
          case when w.cuenta_bancaria is not null then 'transferencia' end, case when w.contraentrega then 'contraentrega' end]) m where m is not null)),
    'diseno', w.publicado,
    'categorias', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'nombre', c.nombre, 'silueta', c.silueta) order by c.orden, c.nombre), '[]')
       from percha.categorias c where c.tienda_id = t.id and exists (select 1 from percha.prendas p where p.categoria_id = c.id and p.activa and p.web_estado = 'publicada')),
    'prendas', percha_privado.catalogo_web(t.id, w.mostrar_precios));
end $$;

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
    'avisos_listos', (select count(*) from percha.avisos a join percha.variantes va on va.id = a.variante_id where a.tienda_id = p_tienda and a.avisado_at is null and va.stock - va.reservado > 0),
    'cuotas_vencidas', (select count(*) from percha.creditos k where k.tienda_id = p_tienda and k.estado = 'abierto' and percha_privado.vencido(k) > 0),
    'separaciones_vencen', (select count(*) from percha.separaciones where tienda_id = p_tienda and estado = 'abierta' and vence <= percha_privado.hoy() + 2),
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

select percha_privado.cerrar_funciones(array['avisame', 'contar_web']);
