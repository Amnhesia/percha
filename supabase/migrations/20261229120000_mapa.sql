-- =====================================================================
-- Percha · mapa de la tienda
-- El punto exacto se ve en la web solo si la tienda lo permite. Mientras no, la web pública no lo recibe.
-- =====================================================================
alter table percha.tienda_web add column mostrar_mapa boolean not null default false;
grant update (mostrar_mapa) on percha.tienda_web to authenticated;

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
       'pagos', (select coalesce(jsonb_agg(m), '[]') from unnest(array[case when w.yape is not null then 'yape' end, case when w.plin is not null then 'plin' end,
          case when w.cuenta_bancaria is not null then 'transferencia' end, case when w.contraentrega then 'contraentrega' end]) m where m is not null)),
    'diseno', w.publicado,
    'categorias', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'nombre', c.nombre, 'silueta', c.silueta) order by c.orden, c.nombre), '[]')
       from percha.categorias c where c.tienda_id = t.id and exists (select 1 from percha.prendas p where p.categoria_id = c.id and p.activa and p.web_estado = 'publicada')),
    'prendas', percha_privado.catalogo_web(t.id, w.mostrar_precios));
end $$;
