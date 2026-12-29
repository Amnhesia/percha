-- =====================================================================
-- Percha · guías de remisión electrónicas (remitente, tipo 09)
-- Dos casos de una tienda de ropa: llevar prendas entre sus locales (motivo 04) y entregar una venta (motivo 01).
-- SUNAT las recibe por otra puerta (API REST) y con otra credencial que la de boletas y facturas. No tiene servidor de
-- pruebas para guías: en el entorno de pruebas se arman y se firman, pero no se envían.
-- =====================================================================
alter table percha.series drop constraint series_tipo_check;
alter table percha.series add constraint series_tipo_check check (tipo in ('01', '03', '07', '09', 'NV'));
alter table percha.series add constraint series_guia_check check (tipo <> '09' or serie like 'T%');

create or replace function percha_privado.crear_series(p_tienda uuid, p_entorno text) returns void
language sql security definer set search_path = '' as $$
  insert into percha.series (tienda_id, entorno, tipo, afecta, serie) values
    (p_tienda, p_entorno, '01', null, 'F001'), (p_tienda, p_entorno, '03', null, 'B001'),
    (p_tienda, p_entorno, '07', '01', 'FC01'), (p_tienda, p_entorno, '07', '03', 'BC01'), (p_tienda, p_entorno, '09', null, 'T001'), (p_tienda, p_entorno, 'NV', null, 'NV01')
  on conflict do nothing
$$;
insert into percha.series (tienda_id, entorno, tipo, serie) select distinct tienda_id, entorno, '09', 'T001' from percha.series on conflict do nothing;

create table percha.guias (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  entorno text not null check (entorno in ('beta', 'produccion')),
  serie text not null, numero int not null,
  fecha_emision date not null, hora_emision time not null,
  motivo text not null check (motivo in ('01', '04')),
  comprobante_id uuid references percha.comprobantes (id),
  traslado_id uuid references percha.traslados (id),
  destinatario jsonb not null, partida jsonb not null, llegada jsonb not null,
  transporte text not null check (transporte in ('auto', 'camion', 'empresa')),
  placa text, conductor jsonb, transportista jsonb,
  fecha_traslado date not null,
  peso numeric(12, 3) not null check (peso > 0), bultos int not null default 1 check (bultos between 1 and 9999),
  items jsonb not null, unidades int not null,
  nota text check (length(nota) <= 250),
  clave uuid not null, token text not null unique default percha_privado.token(),
  -- prueba: no se envía. emitido: por enviar. enviado: SUNAT dio un ticket y falta su respuesta.
  estado text not null check (estado in ('prueba', 'emitido', 'enviado', 'aceptado', 'rechazado')),
  ticket text, hash text, xml_path text, cdr_path text, enlace_sunat text,
  sunat_codigo text, sunat_descripcion text, sunat_error text, sunat_intentos int not null default 0, sunat_proximo timestamptz, sunat_reclamado_at timestamptz,
  user_id uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  unique (tienda_id, entorno, serie, numero),
  unique (tienda_id, clave),
  check ((motivo = '01') = (comprobante_id is not null)), check ((motivo = '04') = (traslado_id is not null))
);
create index guias_tienda on percha.guias (tienda_id, created_at desc);
create index guias_comp on percha.guias (comprobante_id); create index guias_tras on percha.guias (traslado_id); create index guias_user on percha.guias (user_id);
create index guias_cola on percha.guias (created_at) where estado in ('emitido', 'enviado');
alter table percha.guias enable row level security;
revoke all on percha.guias from anon, authenticated;
grant select on percha.guias to authenticated;
grant all on percha.guias to service_role;
create policy guias_ver on percha.guias for select to authenticated using ((select percha_privado.es_miembro(tienda_id)));

-- El usuario de la API de guías se ve; su clave va cifrada junto al certificado.
alter table percha.sunat_credenciales add column gre_id text;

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
  if v.tipo = '09' then select coalesce(max(numero), 0) into v_max from percha.guias where tienda_id = v.tienda_id and entorno = v.entorno and serie = p_serie; end if;
  if p_correlativo < v_max then
    raise exception 'La serie % ya llegó al número %: no puede retroceder', p_serie, v_max using errcode = '22023'; end if;
  update percha.series set serie = p_serie, correlativo = p_correlativo where id = v.id returning * into v;
  return v;
exception
  when check_violation then raise exception 'La serie debe tener 4 caracteres y empezar con % ', case when coalesce(v.afecta, v.tipo) = '01' then 'F' when coalesce(v.afecta, v.tipo) = '03' then 'B' when v.tipo = '09' then 'T' else 'una letra' end using errcode = '22023';
  when unique_violation then raise exception 'Esa serie ya está en uso' using errcode = '23505';
end $$;

create or replace function percha.sunat_guardar_credenciales(p_tienda uuid, p_pem text, p_usuario text, p_clave text, p_meta jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare v percha.sunat_credenciales; antes jsonb; nuevo jsonb; v_id uuid;
begin
  select * into v from percha.sunat_credenciales where tienda_id = p_tienda for update;
  if found then select decrypted_secret::jsonb into antes from vault.decrypted_secrets where id = v.secreto_id; end if;
  nuevo := coalesce(antes, '{}') || jsonb_build_object('pem', coalesce(p_pem, antes->>'pem'), 'usuario', upper(p_usuario), 'clave', coalesce(p_clave, antes->>'clave'));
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

create function percha.gre_guardar(p_tienda uuid, p_id text, p_clave text) returns void language plpgsql security definer set search_path = '' as $$
declare v percha.sunat_credenciales; antes jsonb;
begin
  select * into v from percha.sunat_credenciales where tienda_id = p_tienda for update;
  if not found then raise exception 'Primero carga el certificado digital y la clave SOL' using errcode = '22023'; end if;
  select decrypted_secret::jsonb into antes from vault.decrypted_secrets where id = v.secreto_id;
  perform vault.update_secret(v.secreto_id, (antes || jsonb_build_object('gre_id', p_id, 'gre_clave', p_clave))::text);
  update percha.sunat_credenciales set gre_id = p_id, updated_at = now() where tienda_id = p_tienda;
end $$;

-- ---------- Emitir ----------
create function percha.emitir_guia(p_tienda uuid, p_datos jsonb) returns percha.guias language plpgsql security definer set search_path = '' as $$
declare t percha.tiendas; c percha.comprobantes; x percha.traslados; d percha.locales; h percha.locales; v percha.guias; v_items jsonb; v_uni int; v_dest jsonb; v_de jsonb; v_a jsonb; v_serie text; v_num int; v_mot text;
  v_modo text := p_datos->>'transporte'; v_placa text := nullif(regexp_replace(upper(coalesce(p_datos->>'placa', '')), '[^A-Z0-9]', '', 'g'), ''); v_cond jsonb; v_emp jsonb; v_hoy date := percha_privado.hoy(); v_dia date;
begin
  perform percha_privado.exigir(p_tienda);
  select * into v from percha.guias where tienda_id = p_tienda and clave = (p_datos->>'clave')::uuid;
  if found then return v; end if;                                        -- se envió dos veces: es la misma guía
  select * into t from percha.tiendas where id = p_tienda;
  if t.ruc is null then raise exception 'Para emitir guías la tienda necesita RUC' using errcode = '22023'; end if;
  if t.sunat_entorno = 'produccion' and not exists (select 1 from percha.sunat_credenciales where tienda_id = p_tienda and gre_id is not null) then
    raise exception 'Para emitir guías falta la credencial de guías de SUNAT. Cárgala en Ajustes, Facturación SUNAT' using errcode = '22023', hint = 'gre';
  end if;
  if p_datos->>'comprobante_id' is not null then
    v_mot := '01';
    select * into c from percha.comprobantes where id = (p_datos->>'comprobante_id')::uuid and tienda_id = p_tienda for update;
    if not found or c.tipo not in ('01', '03') then raise exception 'La guía se hace de una factura o una boleta' using errcode = '22023'; end if;
    if c.estado not in ('emitido', 'aceptado') then raise exception 'El comprobante está %: no se puede trasladar', c.estado using errcode = '22023'; end if;
    if c.entorno <> t.sunat_entorno then raise exception 'Ese comprobante es del otro entorno de SUNAT' using errcode = '22023'; end if;
    if c.cliente_tipo_doc not in ('1', '4', '6', '7') then raise exception 'La guía necesita el documento del cliente. Emite el comprobante con su DNI o RUC' using errcode = '22023', hint = 'cliente'; end if;
    if c.cliente_num_doc = t.ruc then raise exception 'El cliente no puede ser la misma tienda' using errcode = '22023'; end if;
    v_dest := jsonb_build_object('tipo_doc', c.cliente_tipo_doc, 'num_doc', c.cliente_num_doc, 'nombre', upper(c.cliente_nombre));
    select * into d from percha.locales where id = coalesce(c.local_id, (select id from percha.locales where tienda_id = p_tienda and principal));
    select jsonb_agg(jsonb_build_object('codigo', codigo, 'descripcion', descripcion, 'cantidad', cantidad - devuelto) order by orden), sum(cantidad - devuelto)::int into v_items, v_uni
      from percha.comprobante_items where comprobante_id = c.id and variante_id is not null and cantidad > devuelto;
    v_a := jsonb_build_object('direccion', nullif(trim(p_datos->>'direccion'), ''), 'ubigeo', nullif(p_datos->>'ubigeo', ''));
    if v_a->>'direccion' is null or length(v_a->>'direccion') > 200 then raise exception 'Escribe la dirección donde llegan las prendas' using errcode = '22023'; end if;
  else
    v_mot := '04';
    perform percha_privado.exigir(p_tienda, 'admin');
    select * into x from percha.traslados where id = (p_datos->>'traslado_id')::uuid and tienda_id = p_tienda for update;
    if not found then raise exception 'El traslado no existe' using errcode = 'P0002'; end if;
    select * into d from percha.locales where id = x.desde_id; select * into h from percha.locales where id = x.hacia_id;
    if d.id is null or h.id is null then raise exception 'Uno de los locales ya no existe' using errcode = '22023'; end if;
    if d.codigo_sunat = h.codigo_sunat then raise exception 'Pon en cada local su código de SUNAT (Ajustes, Locales). Está en tu ficha RUC, como establecimiento anexo' using errcode = '22023', hint = 'locales'; end if;
    v_dest := jsonb_build_object('tipo_doc', '6', 'num_doc', t.ruc, 'nombre', upper(coalesce(t.razon_social, t.nombre)));
    v_a := jsonb_build_object('direccion', coalesce(h.direccion, case when h.principal then t.direccion end), 'ubigeo', coalesce(h.ubigeo, case when h.principal then t.ubigeo end), 'codigo', h.codigo_sunat, 'local', h.nombre);
    select jsonb_agg(jsonb_build_object('codigo', p.codigo, 'descripcion', p.nombre || ' talla ' || va.talla || ' ' || lower(va.color), 'cantidad', m.cantidad) order by m.id), sum(m.cantidad)::int into v_items, v_uni
      from percha.movimientos_stock m join percha.variantes va on va.id = m.variante_id join percha.prendas p on p.id = va.prenda_id where m.referencia_id = x.id and m.local_id = x.hacia_id and m.cantidad > 0;
    if v_a->>'direccion' is null or v_a->>'ubigeo' is null then raise exception 'Al local % le falta la dirección o el distrito (Ajustes, Locales)', h.nombre using errcode = '22023', hint = 'locales'; end if;
  end if;
  v_de := jsonb_build_object('direccion', coalesce(d.direccion, case when d.principal then t.direccion end), 'ubigeo', coalesce(d.ubigeo, case when d.principal then t.ubigeo end), 'codigo', d.codigo_sunat, 'local', d.nombre);
  if v_de->>'direccion' is null or v_de->>'ubigeo' is null then raise exception 'Al local % le falta la dirección o el distrito (Ajustes, Locales)', d.nombre using errcode = '22023', hint = 'locales'; end if;
  if not exists (select 1 from percha.ubigeos where codigo = v_a->>'ubigeo') then raise exception 'Elige el distrito donde llegan las prendas' using errcode = '22023'; end if;
  if v_uni is null then raise exception 'No quedan prendas para trasladar' using errcode = '22023'; end if;
  if exists (select 1 from percha.guias g where g.estado <> 'rechazado' and g.entorno = t.sunat_entorno and (g.comprobante_id = c.id or g.traslado_id = x.id)) then raise exception 'Ya hay una guía de este traslado' using errcode = '22023'; end if;

  -- Con auto o moto basta la guía. Con camioneta de carga o camión van la placa y el conductor. Con una empresa, su RUC.
  if v_modo = 'auto' then null;
  elsif v_modo = 'camion' then
    if v_placa is null then raise exception 'Escribe la placa' using errcode = '22023'; end if;
    v_cond := jsonb_build_object('tipo_doc', coalesce(p_datos#>>'{conductor,tipo_doc}', '1'), 'num_doc', trim(p_datos#>>'{conductor,num_doc}'), 'nombres', upper(trim(p_datos#>>'{conductor,nombres}')), 'apellidos', upper(trim(p_datos#>>'{conductor,apellidos}')),
      'licencia', regexp_replace(upper(coalesce(p_datos#>>'{conductor,licencia}', '')), '[^A-Z0-9]', '', 'g'));
    if v_cond->>'tipo_doc' not in ('1', '4', '7') or coalesce(v_cond->>'num_doc', '') !~ (case when v_cond->>'tipo_doc' = '1' then '^\d{8}$' else '^[A-Za-z0-9]{5,15}$' end) then raise exception 'Revisa el documento del conductor' using errcode = '22023'; end if;
    if coalesce(v_cond->>'nombres', '') = '' or coalesce(v_cond->>'apellidos', '') = '' then raise exception 'Escribe los nombres y los apellidos del conductor' using errcode = '22023'; end if;
    if v_cond->>'licencia' !~ '^[A-Z0-9]{9,10}$' then raise exception 'La licencia de conducir tiene 9 o 10 letras y números' using errcode = '22023'; end if;
  elsif v_modo = 'empresa' then
    v_placa := null;
    v_emp := jsonb_build_object('ruc', trim(p_datos#>>'{transportista,ruc}'), 'nombre', upper(trim(p_datos#>>'{transportista,nombre}')), 'mtc', nullif(regexp_replace(upper(coalesce(p_datos#>>'{transportista,mtc}', '')), '[^A-Z0-9]', '', 'g'), ''));
    if coalesce(v_emp->>'ruc', '') !~ '^(10|15|16|17|20)\d{9}$' or coalesce(v_emp->>'nombre', '') = '' then raise exception 'Escribe el RUC y el nombre de la empresa de transporte' using errcode = '22023'; end if;
    if v_emp->>'ruc' = t.ruc then raise exception 'La empresa de transporte no puede ser la misma tienda' using errcode = '22023'; end if;
  else raise exception 'Elige cómo se llevan las prendas' using errcode = '22023'; end if;
  if v_placa is not null and (v_placa !~ '^[A-Z0-9]{6,8}$' or v_placa ~ '^0+$') then raise exception 'La placa tiene de 6 a 8 letras y números' using errcode = '22023'; end if;
  v_dia := coalesce(nullif(p_datos->>'fecha', '')::date, v_hoy);
  if v_dia < v_hoy or v_dia > v_hoy + 30 then raise exception 'La fecha del traslado va de hoy en adelante' using errcode = '22023'; end if;
  if coalesce((p_datos->>'peso')::numeric, 0) <= 0 or (p_datos->>'peso')::numeric > 99999 then raise exception 'Escribe el peso total en kilos' using errcode = '22023'; end if;

  select s.serie, s.numero into v_serie, v_num from percha_privado.siguiente_numero(p_tienda, t.sunat_entorno, '09', null) s;
  insert into percha.guias (tienda_id, entorno, serie, numero, fecha_emision, hora_emision, motivo, comprobante_id, traslado_id, destinatario, partida, llegada, transporte, placa, conductor, transportista, fecha_traslado, peso, bultos, items, unidades, nota, clave, estado, user_id)
  values (p_tienda, t.sunat_entorno, v_serie, v_num, v_hoy, (now() at time zone 'America/Lima')::time(0), v_mot, c.id, x.id, v_dest, v_de, v_a, v_modo, v_placa, v_cond, v_emp, v_dia, round((p_datos->>'peso')::numeric, 3),
    coalesce((p_datos->>'bultos')::int, 1), v_items, v_uni, nullif(trim(regexp_replace(coalesce(p_datos->>'nota', ''), '\s+', ' ', 'g')), ''), (p_datos->>'clave')::uuid, case when t.sunat_entorno = 'beta' then 'prueba' else 'emitido' end, auth.uid())
  returning * into v;
  return v;
end $$;

-- ---------- Envío ----------
create function percha.guia_datos(p_id uuid) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('entorno', g.entorno, 'tienda_id', g.tienda_id, 'estado', g.estado, 'ticket', g.ticket, 'emisor', jsonb_build_object('ruc', t.ruc, 'razon_social', coalesce(t.razon_social, t.nombre)),
    'guia', to_jsonb(g) - 'token' - 'clave' || jsonb_build_object('fecha', g.fecha_emision::text || 'T' || g.hora_emision::text || '-05:00'),
    'comprobante', (select jsonb_build_object('tipo', c.tipo, 'serie', c.serie, 'numero', c.numero) from percha.comprobantes c where c.id = g.comprobante_id))
  from percha.guias g join percha.tiendas t on t.id = g.tienda_id where g.id = p_id
$$;
-- Quien envía la toma: así la tarea programada y el botón no la mandan dos veces.
create function percha.guia_reclamar(p_id uuid) returns boolean language plpgsql security definer set search_path = '' as $$
begin
  update percha.guias set sunat_reclamado_at = now() where id = p_id and estado in ('prueba', 'emitido', 'enviado') and (sunat_reclamado_at is null or sunat_reclamado_at < now() - interval '2 minutes');
  return found;
end $$;
create function percha.guia_anotar(p_id uuid, r jsonb) returns void language plpgsql security definer set search_path = '' as $$
begin
  if r->>'estado' not in ('prueba', 'emitido', 'enviado', 'aceptado', 'rechazado') then raise exception 'Estado no válido'; end if;
  update percha.guias set estado = r->>'estado', ticket = coalesce(r->>'ticket', ticket), hash = coalesce(r->>'hash', hash), xml_path = coalesce(r->>'xml_path', xml_path), cdr_path = coalesce(r->>'cdr_path', cdr_path), enlace_sunat = coalesce(r->>'enlace', enlace_sunat),
    sunat_codigo = r->>'codigo', sunat_descripcion = left(r->>'descripcion', 600), sunat_error = left(r->>'error', 600), sunat_reclamado_at = null,
    sunat_intentos = case when r->>'error' is null then 0 else sunat_intentos + 1 end,
    sunat_proximo = case when r->>'estado' in ('emitido', 'enviado') then now() + (case when r->>'error' is null then 1 else coalesce((array[2, 5, 15, 30, 60])[sunat_intentos + 1], 180) end || ' minutes')::interval end
   where id = p_id and estado in ('prueba', 'emitido', 'enviado');
end $$;

create or replace function percha.sunat_pendientes() returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'comprobantes', (select coalesce(jsonb_agg(id), '[]') from (select c.id from percha.comprobantes c join percha.tiendas t on t.id = c.tienda_id
        where c.estado = 'emitido' and c.tipo <> 'NV' and t.sunat_envio_automatico and c.created_at < now() - interval '1 minute' and (c.sunat_proximo is null or c.sunat_proximo <= now())
        order by c.tipo = '07', c.created_at limit 25) x),
    'lotes', (select coalesce(jsonb_agg(id), '[]') from (select id from percha.sunat_lotes where estado = 'enviado'
        and (consultado_at is null or consultado_at < now() - interval '5 minutes') order by consultado_at nulls first limit 5) y),
    'guias', (select coalesce(jsonb_agg(id), '[]') from (select g.id from percha.guias g where g.estado in ('emitido', 'enviado') and g.created_at < now() - interval '1 minute'
        and (g.sunat_proximo is null or g.sunat_proximo <= now()) order by g.created_at limit 10) z))
$$;

create or replace function percha_privado.despertar_cola() returns void language plpgsql security definer set search_path = '' as $$
declare v_url text; p jsonb;
begin
  select valor into v_url from percha_privado.ajustes where clave = 'url_funciones';
  if v_url is null then return; end if;
  p := percha.sunat_pendientes();
  if jsonb_array_length(p->'comprobantes') + jsonb_array_length(p->'lotes') + jsonb_array_length(p->'guias') = 0 then return; end if;
  perform net.http_post(url := v_url || '/functions/v1/percha-sunat', body := '{"accion":"cola"}'::jsonb, timeout_milliseconds := 5000);
end $$;

-- El mismo enlace secreto sirve para bajar el XML y la constancia de una guía.
create or replace function percha.archivo_comprobante(p_token text) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('xml', xml_path, 'cdr', cdr_path) from percha.comprobantes where token = p_token
  union all select jsonb_build_object('xml', xml_path, 'cdr', cdr_path) from percha.guias where token = p_token limit 1 $$;

select percha_privado.cerrar_funciones(array[]::text[], array['gre_guardar', 'guia_datos', 'guia_reclamar', 'guia_anotar']);
