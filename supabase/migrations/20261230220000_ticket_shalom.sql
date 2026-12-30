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
