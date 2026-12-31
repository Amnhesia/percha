-- Percha: videos cortos en la web de cada tienda, comprobantes con diseño propio.

-- ---------- Videos ----------
-- Aparte de las fotos, para no subirles el límite de peso a ellas.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('percha-videos', 'percha-videos', true, 8388608, array['video/mp4', 'video/webm'])
on conflict (id) do nothing;

-- Tres videos por tienda: el espacio y la descarga son compartidos.
create function percha_privado.cabe_video(p_nombre text) returns boolean language plpgsql security definer set search_path = '' as $$
declare v_t text := split_part(p_nombre, '/', 1);
begin
  if p_nombre !~ '^[0-9a-f-]{36}/web/[0-9a-z-]{8,80}\.(mp4|webm)$' or not percha_privado.admin_de_carpeta(p_nombre) then return false; end if;
  -- Dos subidas a la vez no deben pasarse del límite.
  perform pg_advisory_xact_lock(hashtextextended('percha-videos/' || v_t, 0));
  return (select count(*) from storage.objects o where o.bucket_id = 'percha-videos' and o.name like v_t || '/%') < 3;
end $$;
revoke all on function percha_privado.cabe_video(text) from public, anon;
grant execute on function percha_privado.cabe_video(text) to authenticated;
create policy percha_videos_subir on storage.objects for insert to authenticated with check (bucket_id = 'percha-videos' and percha_privado.cabe_video(name));
create policy percha_videos_leer on storage.objects for select to authenticated using (bucket_id = 'percha-videos' and percha_privado.admin_de_carpeta(name));
create policy percha_videos_borrar on storage.objects for delete to authenticated using (bucket_id = 'percha-videos' and percha_privado.admin_de_carpeta(name));

-- ---------- Comprobantes con diseño propio ----------
-- Solo el aspecto: colores, letras, logo, textos y tamaños. Lo que exige SUNAT lo pone siempre el programa que arma el PDF.
alter table percha.tiendas add column impresion jsonb not null default '{}'
  check (jsonb_typeof(impresion) = 'object' and length(impresion::text) <= 6000);
grant update (impresion) on percha.tiendas to authenticated;

create or replace function percha_privado.comprobante_json(v percha.comprobantes) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'comprobante', to_jsonb(v) - array['clave', 'user_id', 'sunat_reclamado_at', 'sunat_intentos', 'sunat_proximo', 'sunat_error', 'cliente_id', 'pedido_id'],
    'items', (select jsonb_agg(to_jsonb(i) - array['costo_unitario'] order by i.orden) from percha.comprobante_items i where i.comprobante_id = v.id),
    'pagos', (select coalesce(jsonb_agg(jsonb_build_object('medio', p.medio, 'monto', p.monto, 'referencia', p.referencia)), '[]') from percha.comprobante_pagos p where p.comprobante_id = v.id),
    'credito', (select jsonb_build_object('monto', k.monto, 'cuotas', (select jsonb_agg(jsonb_build_object('monto', q.monto, 'vence', q.vence) order by q.numero) from percha.credito_cuotas q where q.credito_id = k.id)) from percha.creditos k where k.comprobante_id = v.id),
    'emisor', (select jsonb_build_object('nombre', t.nombre, 'ruc', coalesce(t.ruc, case when v.entorno = 'beta' then '20000000001' end), 'razon_social', coalesce(t.razon_social, t.nombre),
        'direccion', t.direccion, 'distrito', u.distrito, 'provincia', u.provincia, 'departamento', u.departamento, 'telefono', t.telefono, 'correo', t.correo,
        'pie', t.pie_comprobante, 'logo_path', w.logo_path, 'slug', t.slug, 'whatsapp', w.whatsapp,
        'impresion', t.impresion, 'dominio', w.dominio, 'instagram', w.instagram, 'facebook', w.facebook, 'tiktok', w.tiktok)
       from percha.tiendas t join percha.tienda_web w on w.tienda_id = t.id left join percha.ubigeos u on u.codigo = t.ubigeo where t.id = v.tienda_id))
$$;

select percha_privado.cerrar_funciones();
