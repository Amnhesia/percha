-- =====================================================================
-- Percha · estructura
-- Varias tiendas en una sola base: cada fila lleva tienda_id y la RLS separa a unas de otras.
-- El stock, la caja, los correlativos y los comprobantes solo cambian por funciones (siguiente migración).
-- =====================================================================
-- Percha vive en sus propios esquemas porque comparte el proyecto de Supabase con ROM Systems. Regla para todo lo que siga:
-- nada de Percha se crea, cambia ni pierde permisos en public, private ni en lo que no lleve su nombre.
create schema if not exists percha;
grant usage on schema percha to anon, authenticated, service_role;
create schema if not exists percha_privado;
revoke all on schema percha_privado from public;
grant usage on schema percha_privado to authenticated, anon, service_role;

create extension if not exists unaccent with schema extensions;

-- ---------- Utilidades ----------
create or replace function percha_privado.hoy() returns date language sql stable set search_path = ''
as $$ select (now() at time zone 'America/Lima')::date $$;

create or replace function percha_privado.token() returns text language sql volatile set search_path = ''
as $$ select replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '') $$;

create or replace function percha_privado.ruc_valido(p text) returns boolean language plpgsql immutable set search_path = ''
as $$
declare pesos int[] := array[5,4,3,2,7,6,5,4,3,2]; s int := 0; d int;
begin
  if p is null or p !~ '^(10|15|16|17|20)[0-9]{9}$' then return false; end if;
  for i in 1..10 loop s := s + substr(p, i, 1)::int * pesos[i]; end loop;
  d := 11 - (s % 11);
  if d = 10 then d := 0; elsif d = 11 then d := 1; end if;
  return d = substr(p, 11, 1)::int;
end $$;

create or replace function percha_privado.documento_valido(p_tipo text, p_num text) returns boolean language sql immutable set search_path = ''
as $$
  select case p_tipo
    when '6' then percha_privado.ruc_valido(p_num)
    when '1' then coalesce(p_num, '') ~ '^[0-9]{8}$'
    when '4' then coalesce(p_num, '') ~ '^[A-Za-z0-9]{6,12}$'
    when '7' then coalesce(p_num, '') ~ '^[A-Za-z0-9]{6,12}$'
    when '0' then true else false end
$$;

-- ---------- Ubigeo ----------
create table percha.ubigeos (
  codigo text primary key check (codigo ~ '^[0-9]{6}$'),
  departamento text not null,
  provincia text not null,
  distrito text not null
);

-- ---------- Tiendas y equipo ----------
create table percha.tiendas (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{1,38}[a-z0-9]$'),
  nombre text not null check (length(trim(nombre)) between 2 and 80),
  ruc text check (ruc is null or percha_privado.ruc_valido(ruc)),
  razon_social text check (length(razon_social) <= 200),
  direccion text check (length(direccion) <= 200),
  ubigeo text references percha.ubigeos (codigo),
  telefono text check (length(telefono) <= 30),
  correo text check (length(correo) <= 120),
  sunat_entorno text not null default 'beta' check (sunat_entorno in ('beta', 'produccion')),
  sunat_envio_automatico boolean not null default true,
  -- 10 = gravado con IGV; 20 = exonerado (tiendas de la Amazonía, Ley 27037)
  afectacion_igv text not null default '10' check (afectacion_igv in ('10', '20')),
  precio_bolsa numeric(8,2) not null default 0.10 check (precio_bolsa > 0),
  alerta_stock int not null default 2 check (alerta_stock between 0 and 100),
  vender_sin_stock boolean not null default false,
  descuento_max_vendedor numeric(5,2) not null default 10 check (descuento_max_vendedor between 0 and 100),
  pie_comprobante text check (length(pie_comprobante) <= 300),
  -- Contrato: lo maneja solo el administrador de la plataforma
  activa boolean not null default true,
  contrato_hasta date,
  contacto text check (length(contacto) <= 200),
  created_at timestamptz not null default now()
);
-- En producción un RUC pertenece a una sola tienda (en pruebas puede repetirse).
create unique index tiendas_ruc_produccion on percha.tiendas (ruc) where sunat_entorno = 'produccion';

-- Dueño de la plataforma: crea las tiendas, sus accesos y puede entrar a ayudar.
create table percha.plataforma_admins (
  user_id uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

create table percha.miembros (
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  rol text not null check (rol in ('dueno', 'administrador', 'vendedor')),
  nombre text not null,
  correo text,
  activo boolean not null default true,
  created_at timestamptz not null default now(),
  primary key (tienda_id, user_id)
);
create index miembros_user on percha.miembros (user_id);

create or replace function percha_privado.es_plataforma() returns boolean language sql stable security definer set search_path = ''
as $$ select exists (select 1 from percha.plataforma_admins where user_id = (select auth.uid())) $$;
create or replace function percha_privado.rol(p_tienda uuid) returns text language sql stable security definer set search_path = ''
as $$ select coalesce(
  (select rol from percha.miembros where tienda_id = p_tienda and user_id = (select auth.uid()) and activo),
  case when percha_privado.es_plataforma() then 'administrador' end) $$;
create or replace function percha_privado.es_miembro(p_tienda uuid) returns boolean language sql stable security definer set search_path = ''
as $$ select percha_privado.rol(p_tienda) is not null $$;
create or replace function percha_privado.es_admin(p_tienda uuid) returns boolean language sql stable security definer set search_path = ''
as $$ select coalesce(percha_privado.rol(p_tienda) in ('dueno', 'administrador'), false) $$;
-- Con el contrato suspendido se puede entrar y consultar, pero no vender, emitir ni editar.
create or replace function percha_privado.edita(p_tienda uuid) returns boolean language sql stable security definer set search_path = ''
as $$ select percha_privado.es_admin(p_tienda) and exists (select 1 from percha.tiendas where id = p_tienda and activa) $$;
create or replace function percha_privado.atiende(p_tienda uuid) returns boolean language sql stable security definer set search_path = ''
as $$ select percha_privado.es_miembro(p_tienda) and exists (select 1 from percha.tiendas where id = p_tienda and activa) $$;
grant execute on function percha_privado.es_plataforma(), percha_privado.rol(uuid), percha_privado.es_miembro(uuid), percha_privado.es_admin(uuid), percha_privado.edita(uuid), percha_privado.atiende(uuid)
  to authenticated, service_role;

-- Con la tienda en producción el RUC queda fijo: los comprobantes ya salieron con él.
create or replace function percha_privado.tiendas_proteger() returns trigger language plpgsql set search_path = ''
as $$
begin
  if old.sunat_entorno = 'produccion' and new.sunat_entorno = 'produccion' and new.ruc is distinct from old.ruc then
    raise exception 'La tienda ya emite en producción: el RUC no se puede cambiar' using errcode = '22023';
  end if;
  return new;
end $$;
create trigger tiendas_proteger before update on percha.tiendas for each row execute function percha_privado.tiendas_proteger();

-- ---------- Página web de la tienda ----------
create table percha.tienda_web (
  tienda_id uuid primary key references percha.tiendas (id) on delete cascade,
  -- La página se arma en el borrador; el público solo ve lo publicado.
  borrador jsonb check (borrador is null or (jsonb_typeof(borrador) = 'object' and length(borrador::text) <= 400000)),
  publicado jsonb,
  publicada_at timestamptz,
  en_linea boolean not null default false,
  dominio text unique check (dominio ~ '^[a-z0-9.-]{4,100}$'),
  logo_path text,
  whatsapp text check (whatsapp is null or whatsapp ~ '^9[0-9]{8}$'),
  mensajes jsonb not null default '{}'::jsonb check (jsonb_typeof(mensajes) = 'object' and length(mensajes::text) <= 20000),
  instagram text check (length(instagram) <= 60),
  facebook text check (length(facebook) <= 60),
  tiktok text check (length(tiktok) <= 60),
  horario text check (length(horario) <= 200),
  mapa text check (length(mapa) <= 200),
  yape text check (yape is null or yape ~ '^9[0-9]{8}$'),
  plin text check (plin is null or plin ~ '^9[0-9]{8}$'),
  titular_pago text check (length(titular_pago) <= 120),
  cuenta_bancaria text check (length(cuenta_bancaria) <= 200),
  contraentrega boolean not null default false,
  recojo boolean not null default true,
  -- [{"nombre": "Lima Metropolitana", "costo": 10, "plazo": "24 a 48 horas"}]
  zonas_envio jsonb not null default '[]'::jsonb check (jsonb_typeof(zonas_envio) = 'array'),
  envio_gratis_desde numeric(10,2) check (envio_gratis_desde > 0),
  cambios text check (length(cambios) <= 1500),
  mostrar_precios boolean not null default true
);

-- ---------- Catálogo ----------
create table percha.categorias (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  nombre text not null check (length(trim(nombre)) between 2 and 40),
  silueta text not null default 'polo',
  orden int not null default 0,
  unique (tienda_id, nombre)
);

create table percha.prendas (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  categoria_id uuid references percha.categorias (id) on delete set null,
  codigo text not null check (length(trim(codigo)) between 1 and 30),
  nombre text not null check (length(trim(nombre)) between 2 and 100),
  descripcion text check (length(descripcion) <= 1500),
  publico text not null default 'unisex' check (publico in ('mujer', 'hombre', 'ninos', 'bebe', 'unisex')),
  silueta text not null default 'polo',
  marca text check (length(marca) <= 60),
  material text check (length(material) <= 120),
  cuidados text check (length(cuidados) <= 300),
  precio numeric(10,2) not null check (precio > 0),
  precio_oferta numeric(10,2) check (precio_oferta > 0),
  costo numeric(10,2) not null default 0 check (costo >= 0),
  -- Toda prenda nueva espera autorización: solo 'publicada' se ve en la web.
  web_estado text not null default 'pendiente' check (web_estado in ('pendiente', 'publicada', 'oculta')),
  destacada boolean not null default false,
  activa boolean not null default true,
  ejemplo boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (tienda_id, codigo),
  check (precio_oferta is null or precio_oferta < precio)
);
create index prendas_categoria on percha.prendas (categoria_id);

create table percha.variantes (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  prenda_id uuid not null references percha.prendas (id) on delete cascade,
  talla text not null check (length(trim(talla)) between 1 and 12),
  talla_orden int not null default 0,
  color text not null check (length(trim(color)) between 1 and 40),
  color_orden int not null default 0,
  color_hex text not null default '#808080' check (color_hex ~ '^#[0-9A-Fa-f]{6}$'),
  sku text not null,
  codigo_barras text check (length(codigo_barras) <= 40),
  stock int not null default 0,
  activa boolean not null default true,
  unique (prenda_id, talla, color),
  unique (tienda_id, sku)
);
create unique index variantes_barras on percha.variantes (tienda_id, codigo_barras) where codigo_barras is not null;
create index variantes_prenda on percha.variantes (prenda_id);

create table percha.prenda_fotos (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  prenda_id uuid not null references percha.prendas (id) on delete cascade,
  path text not null,
  color text,
  orden int not null default 0
);
create index prenda_fotos_prenda on percha.prenda_fotos (prenda_id);

create table percha.ingresos (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  proveedor text check (length(proveedor) <= 120),
  documento text check (length(documento) <= 40),
  nota text check (length(nota) <= 300),
  unidades int not null default 0,
  total numeric(12,2) not null default 0,
  user_id uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create index ingresos_tienda on percha.ingresos (tienda_id, created_at desc);

create table percha.movimientos_stock (
  id bigint generated always as identity primary key,
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  variante_id uuid not null references percha.variantes (id) on delete cascade,
  tipo text not null check (tipo in ('inicial', 'ingreso', 'venta', 'devolucion', 'ajuste')),
  cantidad int not null check (cantidad <> 0),
  saldo int not null,
  detalle text,
  referencia_id uuid,
  user_id uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create index movimientos_variante on percha.movimientos_stock (variante_id, id desc);
create index movimientos_tienda on percha.movimientos_stock (tienda_id, id desc);

-- ---------- Clientes ----------
create table percha.clientes (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  tipo_doc text not null default '1' check (tipo_doc in ('1', '4', '6', '7')),
  num_doc text not null,
  nombre text not null check (length(trim(nombre)) between 2 and 200),
  direccion text check (length(direccion) <= 200),
  telefono text check (length(telefono) <= 30),
  correo text check (length(correo) <= 120),
  tallas text check (length(tallas) <= 120),
  nota text check (length(nota) <= 300),
  created_at timestamptz not null default now(),
  unique (tienda_id, tipo_doc, num_doc),
  check (percha_privado.documento_valido(tipo_doc, num_doc))
);

-- ---------- Caja ----------
create table percha.cajas (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  abierta_at timestamptz not null default now(),
  monto_inicial numeric(10,2) not null check (monto_inicial >= 0),
  cerrada_at timestamptz,
  esperado numeric(10,2),
  contado numeric(10,2),
  nota text check (length(nota) <= 300)
);
create unique index cajas_una_abierta on percha.cajas (tienda_id, user_id) where cerrada_at is null;
create index cajas_tienda on percha.cajas (tienda_id, abierta_at desc);

-- ---------- Series y comprobantes ----------
-- Cada entorno tiene su propia numeración: lo emitido en pruebas no gasta los números reales.
create table percha.series (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  entorno text not null check (entorno in ('beta', 'produccion')),
  tipo text not null check (tipo in ('01', '03', '07', 'NV')),
  afecta text check (afecta in ('01', '03')),
  serie text not null check (serie ~ '^[A-Z][A-Z0-9]{3}$'),
  correlativo int not null default 0 check (correlativo >= 0),
  unique (tienda_id, entorno, serie),
  check ((tipo = '07') = (afecta is not null)),
  check (case when tipo = '01' or afecta = '01' then serie like 'F%' when tipo = '03' or afecta = '03' then serie like 'B%' else true end)
);
create unique index series_por_tipo on percha.series (tienda_id, entorno, tipo, coalesce(afecta, ''));

create table percha.comprobantes (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  entorno text not null check (entorno in ('beta', 'produccion')),
  tipo text not null check (tipo in ('01', '03', '07', 'NV')),
  serie text not null,
  numero int not null check (numero > 0),
  fecha_emision date not null,
  hora_emision time(0) not null,
  -- emitido = por enviar; registrado = nota de venta interna; anulando = baja enviada, falta la respuesta
  estado text not null check (estado in ('emitido', 'aceptado', 'rechazado', 'anulando', 'anulado', 'registrado')),
  cliente_id uuid references percha.clientes (id) on delete set null,
  cliente_tipo_doc text not null default '0',
  cliente_num_doc text not null default '-',
  cliente_nombre text not null default 'Cliente varios',
  cliente_direccion text,
  total_gravado numeric(12,2) not null default 0,
  total_exonerado numeric(12,2) not null default 0,
  total_igv numeric(12,2) not null default 0,
  total_icbper numeric(12,2) not null default 0,
  total_descuentos numeric(12,2) not null default 0,
  total numeric(12,2) not null check (total > 0),
  ref_id uuid references percha.comprobantes (id) on delete set null,
  ref_tipo text, ref_serie text, ref_numero int,
  motivo_codigo text, motivo text,
  acreditado numeric(12,2) not null default 0,       -- suma de notas de crédito vigentes
  reemplazado_por uuid references percha.comprobantes (id) on delete set null,
  pedido_id uuid,
  user_id uuid references auth.users (id) on delete set null,
  nota text check (length(nota) <= 300),
  clave uuid,                                         -- evita emitir dos veces la misma venta
  token text not null unique default percha_privado.token(),
  hash text, xml_path text, cdr_path text,
  sunat_codigo text, sunat_descripcion text, sunat_observaciones text,
  sunat_intentos int not null default 0, sunat_proximo timestamptz, sunat_error text, sunat_reclamado_at timestamptz,
  created_at timestamptz not null default now(),
  unique (tienda_id, entorno, tipo, serie, numero),
  unique (tienda_id, clave)
);
create index comprobantes_fecha on percha.comprobantes (tienda_id, entorno, fecha_emision desc);
create index comprobantes_cola on percha.comprobantes (sunat_proximo) where estado = 'emitido';
create index comprobantes_ref on percha.comprobantes (ref_id);

create table percha.comprobante_items (
  id uuid primary key default gen_random_uuid(),
  comprobante_id uuid not null references percha.comprobantes (id) on delete cascade,
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  orden int not null,
  variante_id uuid references percha.variantes (id) on delete set null,
  prenda_id uuid references percha.prendas (id) on delete set null,
  codigo text,
  descripcion text not null,
  talla text, color text,
  unidad text not null default 'NIU',
  cantidad int not null check (cantidad > 0),
  precio numeric(10,2) not null check (precio >= 0),        -- precio de etiqueta, con IGV
  descuento numeric(10,2) not null default 0 check (descuento >= 0),
  afectacion text not null,
  valor_unitario numeric(18,10) not null,
  precio_unitario numeric(18,10) not null,
  valor_venta numeric(12,2) not null,
  igv numeric(12,2) not null,
  icbper_cantidad int not null default 0,
  icbper numeric(10,2) not null default 0,
  total numeric(12,2) not null,                              -- valor_venta + igv + icbper
  costo_unitario numeric(10,2) not null default 0,
  item_ref uuid references percha.comprobante_items (id) on delete set null,
  devuelto int not null default 0,
  devuelto_monto numeric(12,2) not null default 0
);
create index comprobante_items_comp on percha.comprobante_items (comprobante_id);
create index comprobante_items_variante on percha.comprobante_items (variante_id);

create table percha.comprobante_pagos (
  id uuid primary key default gen_random_uuid(),
  comprobante_id uuid not null references percha.comprobantes (id) on delete cascade,
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  medio text not null check (medio in ('efectivo', 'yape', 'plin', 'tarjeta', 'transferencia', 'vale')),
  monto numeric(12,2) not null check (monto > 0),
  referencia text check (length(referencia) <= 60)
);
create index comprobante_pagos_comp on percha.comprobante_pagos (comprobante_id);

create table percha.caja_movimientos (
  id bigint generated always as identity primary key,
  caja_id uuid not null references percha.cajas (id) on delete cascade,
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  tipo text not null check (tipo in ('venta', 'ingreso', 'egreso', 'devolucion')),
  medio text not null,
  monto numeric(12,2) not null check (monto <> 0),           -- negativo = sale de la caja
  concepto text not null,
  comprobante_id uuid references percha.comprobantes (id) on delete set null,
  created_at timestamptz not null default now()
);
create index caja_movimientos_caja on percha.caja_movimientos (caja_id);

-- Vale: saldo a favor del cliente por una devolución o un cambio de prenda.
create table percha.vales (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  codigo text not null,
  monto numeric(12,2) not null check (monto > 0),
  saldo numeric(12,2) not null check (saldo >= 0),
  comprobante_id uuid references percha.comprobantes (id) on delete set null,
  created_at timestamptz not null default now(),
  unique (tienda_id, codigo),
  check (saldo <= monto)
);

-- Bajas: facturas por comunicación de baja (RA), boletas por resumen diario con estado 3 (RC).
create table percha.sunat_lotes (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  entorno text not null,
  tipo text not null check (tipo in ('RA', 'RC')),
  fecha date not null,
  correlativo int not null,
  comprobante_id uuid not null references percha.comprobantes (id) on delete cascade,
  motivo text not null,
  estado text not null default 'preparado' check (estado in ('preparado', 'enviado', 'aceptado', 'rechazado', 'error')),
  ticket text, xml_path text, cdr_path text, sunat_codigo text, sunat_descripcion text,
  consultado_at timestamptz,
  created_at timestamptz not null default now(),
  unique (tienda_id, entorno, tipo, fecha, correlativo)
);
create index sunat_lotes_comp on percha.sunat_lotes (comprobante_id);

-- Datos públicos del certificado; la clave privada y la clave SOL van cifradas en Vault.
create table percha.sunat_credenciales (
  tienda_id uuid primary key references percha.tiendas (id) on delete cascade,
  secreto_id uuid not null,
  sol_usuario text not null,
  cert_titular text, cert_ruc text, cert_emisor text, cert_desde date, cert_vence date,
  updated_at timestamptz not null default now()
);

-- ---------- Pedidos de la web, cupones y libro de reclamaciones ----------
create table percha.cupones (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  codigo text not null check (codigo ~ '^[A-Z0-9]{3,20}$'),
  porcentaje numeric(5,2) not null check (porcentaje > 0 and porcentaje <= 90),
  minimo numeric(10,2) not null default 0 check (minimo >= 0),
  vence date,
  activo boolean not null default true,
  usos int not null default 0,
  created_at timestamptz not null default now(),
  unique (tienda_id, codigo)
);

create table percha.pedidos (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  numero int not null,
  token text not null unique default percha_privado.token(),
  estado text not null default 'nuevo' check (estado in ('nuevo', 'preparando', 'listo', 'enviado', 'entregado', 'cancelado')),
  nombre text not null, telefono text not null, correo text,
  tipo_doc text not null default '0', num_doc text not null default '-',
  entrega text not null check (entrega in ('recojo', 'envio')),
  zona text, direccion text, distrito text, referencia text,
  metodo_pago text not null check (metodo_pago in ('yape', 'plin', 'transferencia', 'contraentrega')),
  operacion text, nota text,
  cupon text,
  subtotal numeric(12,2) not null, descuento numeric(12,2) not null default 0,
  costo_envio numeric(10,2) not null default 0, total numeric(12,2) not null,
  motivo_cancelacion text,
  comprobante_id uuid references percha.comprobantes (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (tienda_id, numero)
);
create index pedidos_tienda on percha.pedidos (tienda_id, created_at desc);

create table percha.pedido_items (
  id uuid primary key default gen_random_uuid(),
  pedido_id uuid not null references percha.pedidos (id) on delete cascade,
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  variante_id uuid references percha.variantes (id) on delete set null,
  descripcion text not null, talla text not null, color text not null,
  cantidad int not null check (cantidad > 0),
  precio numeric(10,2) not null, descuento numeric(10,2) not null default 0,
  total numeric(12,2) not null
);
create index pedido_items_pedido on percha.pedido_items (pedido_id);
alter table percha.comprobantes add constraint comprobantes_pedido foreign key (pedido_id) references percha.pedidos (id) on delete set null;

create table percha.reclamos (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  numero int not null, anio int not null,
  token text not null unique default percha_privado.token(),
  tipo text not null check (tipo in ('reclamo', 'queja')),
  nombre text not null, tipo_doc text not null, num_doc text not null,
  direccion text not null, telefono text not null, correo text not null,
  apoderado text,
  bien text not null check (bien in ('producto', 'servicio')),
  bien_detalle text not null, monto numeric(12,2),
  detalle text not null, pedido text not null,
  vence date not null,
  respuesta text, respondido_at timestamptz,
  created_at timestamptz not null default now(),
  unique (tienda_id, anio, numero)
);

-- =====================================================================
-- Seguridad por filas
-- =====================================================================
do $$
declare t text;
begin
  foreach t in array array['ubigeos','plataforma_admins','tiendas','miembros','tienda_web','categorias','prendas','variantes','prenda_fotos','ingresos',
    'movimientos_stock','clientes','cajas','series','comprobantes','comprobante_items','comprobante_pagos','caja_movimientos','vales',
    'sunat_lotes','sunat_credenciales','cupones','pedidos','pedido_items','reclamos'] loop
    execute format('alter table percha.%I enable row level security', t);
    -- Nada para anónimos: la web pública entra solo por funciones.
    execute format('revoke all on percha.%I from anon, authenticated', t);
    execute format('grant select on percha.%I to authenticated', t);
    execute format('grant all on percha.%I to service_role', t);
  end loop;
  -- Todo el equipo lee
  foreach t in array array['tienda_web','categorias','prendas','variantes','prenda_fotos','movimientos_stock','clientes','series','comprobantes',
    'comprobante_items','comprobante_pagos','vales','sunat_lotes','cupones','pedidos','pedido_items','miembros'] loop
    execute format('create policy leer on percha.%I for select to authenticated using (percha_privado.es_miembro(tienda_id))', t);
  end loop;
  -- Solo administración lee
  foreach t in array array['ingresos','sunat_credenciales','reclamos'] loop
    execute format('create policy leer on percha.%I for select to authenticated using (percha_privado.es_admin(tienda_id))', t);
  end loop;
  -- Administración escribe directamente (lo que no toca dinero, stock ni numeración)
  foreach t in array array['categorias','prenda_fotos','cupones'] loop
    execute format('grant insert, update, delete on percha.%I to authenticated', t);
    execute format('create policy escribir on percha.%I for all to authenticated using (percha_privado.edita(tienda_id)) with check (percha_privado.edita(tienda_id))', t);
  end loop;
end $$;

create policy leer on percha.ubigeos for select to authenticated using (true);
create policy leer on percha.tiendas for select to authenticated using (percha_privado.es_miembro(id));
grant update (nombre, ruc, razon_social, direccion, ubigeo, telefono, correo, sunat_envio_automatico, afectacion_igv, precio_bolsa,
  alerta_stock, vender_sin_stock, descuento_max_vendedor, pie_comprobante, slug) on percha.tiendas to authenticated;
create policy editar on percha.tiendas for update to authenticated using (percha_privado.edita(id)) with check (percha_privado.edita(id));
create policy leer on percha.plataforma_admins for select to authenticated using (user_id = (select auth.uid()));

-- publicado, en_linea y dominio solo cambian por publicar_web() / la plataforma
grant update (borrador, logo_path, whatsapp, mensajes, instagram, facebook, tiktok, horario, mapa, yape, plin, titular_pago, cuenta_bancaria,
  contraentrega, recojo, zonas_envio, envio_gratis_desde, cambios, mostrar_precios) on percha.tienda_web to authenticated;
create policy editar on percha.tienda_web for update to authenticated using (percha_privado.edita(tienda_id)) with check (percha_privado.edita(tienda_id));

grant update (web_estado, destacada, activa) on percha.prendas to authenticated;
create policy editar on percha.prendas for update to authenticated using (percha_privado.edita(tienda_id)) with check (percha_privado.edita(tienda_id));

grant insert, update on percha.clientes to authenticated;
create policy crear on percha.clientes for insert to authenticated with check (percha_privado.atiende(tienda_id));
create policy editar on percha.clientes for update to authenticated using (percha_privado.atiende(tienda_id)) with check (percha_privado.atiende(tienda_id));

-- Numeración: solo se puede fijar mientras la serie no ha emitido (para continuar la de otro sistema).
create policy leer_caja on percha.cajas for select to authenticated
  using (percha_privado.es_admin(tienda_id) or (user_id = (select auth.uid()) and percha_privado.es_miembro(tienda_id)));
create policy leer_mov on percha.caja_movimientos for select to authenticated
  using (exists (select 1 from percha.cajas c where c.id = caja_id));

-- La categoría y la foto deben ser de la misma tienda que la prenda.
create or replace function percha_privado.misma_tienda() returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if not exists (select 1 from percha.prendas p where p.id = new.prenda_id and p.tienda_id = new.tienda_id) then
    raise exception 'La prenda no es de esta tienda' using errcode = '42501';
  end if;
  return new;
end $$;
create trigger prenda_fotos_misma_tienda before insert or update on percha.prenda_fotos for each row execute function percha_privado.misma_tienda();

-- ---------- Archivos ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('percha-tiendas', 'percha-tiendas', true, 3145728, array['image/jpeg', 'image/png', 'image/webp']),
  ('percha-comprobantes', 'percha-comprobantes', false, 1048576, array['application/xml', 'application/zip'])
on conflict (id) do nothing;

create or replace function percha_privado.admin_de_carpeta(p_nombre text) returns boolean language sql stable security definer set search_path = ''
as $$ select case when split_part(p_nombre, '/', 1) ~ '^[0-9a-f-]{36}$' then percha_privado.edita(split_part(p_nombre, '/', 1)::uuid) else false end $$;
grant execute on function percha_privado.admin_de_carpeta(text) to authenticated;
create policy percha_fotos_subir on storage.objects for insert to authenticated with check (bucket_id = 'percha-tiendas' and percha_privado.admin_de_carpeta(name));
create policy percha_fotos_leer on storage.objects for select to authenticated using (bucket_id = 'percha-tiendas' and percha_privado.admin_de_carpeta(name));
create policy percha_fotos_borrar on storage.objects for delete to authenticated using (bucket_id = 'percha-tiendas' and percha_privado.admin_de_carpeta(name));

-- ---------- Cuentas ----------
-- Las cuentas (auth.users) son las mismas para Percha y ROM Systems, y ROM Systems guarda un perfil de cada cuenta nueva.
-- Una cuenta creada en Percha no debe quedar allá: quien administra una empresa podría sumarla a su equipo y luego cambiarle
-- la contraseña. Solo se retira el perfil de una cuenta creada por Percha que no trabaja en ninguna empresa.
create or replace function percha_privado.separar_cuenta() returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if to_regclass('public.perfiles') is not null and to_regclass('public.empresa_usuarios') is not null and to_regclass('public.admins_plataforma') is not null then
    execute $q$ delete from public.perfiles p where p.id = $1
      and exists (select 1 from auth.users u where u.id = p.id and u.raw_app_meta_data->>'origen' = 'percha')
      and not exists (select 1 from public.empresa_usuarios e where e.usuario_id = p.id)
      and not exists (select 1 from public.admins_plataforma a where a.usuario_id = p.id) $q$ using new.user_id;
  end if;
  return new;
end $$;
create trigger miembros_separar_cuenta after insert on percha.miembros for each row execute function percha_privado.separar_cuenta();
create trigger plataforma_separar_cuenta after insert on percha.plataforma_admins for each row execute function percha_privado.separar_cuenta();

-- Aviso en vivo de pedidos nuevos (la RLS decide quién lo recibe)
do $$ begin
  alter publication supabase_realtime add table percha.pedidos;
exception when undefined_object then null; end $$;
