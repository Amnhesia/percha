-- Percha Cobros 1.4 revisa cada envío en la página de Shalom, con la cuenta que la persona abre en su celular.
-- Aquí llega el título del estado y sus fechas. Nunca la cuenta, su sesión ni el nombre de quien recibe.
alter table percha.telefonos_pago add column shalom_cuenta_at timestamptz;
grant select (shalom_cuenta_at) on percha.telefonos_pago to authenticated;

-- Shalom escribe la fecha como 13/10/26 11:43, en hora del Perú. Lo que no se entienda se ignora.
create function percha_privado.fecha_shalom(p text) returns timestamptz language plpgsql stable set search_path = '' as $$
begin
  if coalesce(p, '') !~ '^\d{2}/\d{2}/\d{2} \d{2}:\d{2}$' then return null; end if;
  return to_timestamp(p, 'DD/MM/YY HH24:MI')::timestamp at time zone 'America/Lima';
exception when data_exception then return null;
end $$;

-- Lo que Shalom muestra de un paquete, buscado con su número y su código.
create function percha_privado.anotar_cuenta(p_tienda uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos; t text := percha_privado.llano(p->>'titulo'); v_l text; v_texto text; v_aviso text; v_desde timestamptz := percha_privado.fecha_shalom(p->>'desde'); v_cuando timestamptz := percha_privado.fecha_shalom(p->>'cuando'); v_ev jsonb; v_n text := ''; v_viejo boolean := false;
begin
  case t
    when 'envio no confirmado' then v_texto := 'Shalom todavía no recibe el paquete';
    when 'en origen' then v_l := 'registrado'; v_texto := 'Shalom recibió el paquete';
    when 'en transito' then v_l := 'en_camino'; v_texto := 'En camino';
    when 'en reparto' then v_l := 'en_camino'; v_texto := 'En reparto';
    when 'en destino' then v_l := 'llego'; v_texto := 'Llegó a la agencia';
    when 'entregado' then v_l := 'entregado'; v_texto := 'Entregado';
    when 'demora de envios' then v_l := 'problema'; v_aviso := 'Shalom informa una demora';
    when 'en destino (envio rechazado)' then v_l := 'problema'; v_aviso := 'Rechazaron el envío en la agencia';
    when 'cambio de destino' then v_l := 'problema'; v_aviso := 'El envío cambió de destino';
    when 'retorno al origen' then v_l := 'problema'; v_aviso := 'El envío volvió a la agencia de origen';
    else return jsonb_build_object('estado', 'desconocido', 'detalle', 'Shalom muestra un estado que Percha no conoce');
  end case;
  for v in select * from percha.pedidos where tienda_id = p_tienda and courier = 'shalom' and estado = 'enviado'
      and envio_orden = p->>'orden' and envio_codigo = p->>'codigo' order by numero for update loop
    v_n := v_n || case when v_n = '' then '' else ', ' end || v.numero;
    -- Un paquete despachado antes de que existiera el pedido es otro: el número está mal anotado.
    if v_desde < v.created_at - interval '1 day' then v_viejo := true; continue; end if;
    continue when v_l is null or v.envio_rastreo = 'entregado';
    v_ev := v.envio_eventos;
    if v_texto is not null and v_ev->0->>'texto' is distinct from v_texto and not (v_l in ('registrado', 'en_camino') and (v.envio_llego_at is not null or v.envio_rastreo is not distinct from 'llego')) then
      select jsonb_agg(e order by n) into v_ev from (select jsonb_build_object('cuando', least(coalesce(v_cuando, now()), now()), 'texto', v_texto, 'lugar', case when v_l = 'llego' then coalesce(v.agencia->>'nombre', '') else '' end) e, 0 n
        union all select e, n from jsonb_array_elements(v.envio_eventos) with ordinality z(e, n) where n < 8) q;
    end if;
    perform percha_privado.anotar_rastreo(v.id, v_l, v_ev, v_aviso, v_cuando);
  end loop;
  if v_n = '' then return jsonb_build_object('estado', 'ajeno', 'detalle', 'Ese envío ya no está en camino'); end if;
  if v_viejo then return jsonb_build_object('estado', 'revisar', 'pedidos', v_n, 'detalle', 'Ese envío es anterior al pedido. Revisa el número y el código'); end if;
  return jsonb_build_object('estado', 'aplicado', 'pedidos', v_n, 'detalle', coalesce(v_aviso, v_texto));
end $$;

-- El celular manda lo que vio y recibe qué paquetes siguen en camino. La tienda sale de su vinculación.
create function percha.telefono_envios(p_instalacion uuid, p_llave text, p_vistos jsonb default '[]') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare f percha.telefonos_pago; x jsonb; d jsonb; dichos jsonb := '[]';
begin
  select * into f from percha.telefonos_pago where instalacion = p_instalacion and activo and llave_hash = sha256(convert_to(p_llave, 'utf8')) for update;
  if not found then raise exception 'Este celular ya no está vinculado' using errcode = '42501', hint = 'vincular'; end if;
  if jsonb_typeof(p_vistos) is distinct from 'array' or jsonb_array_length(p_vistos) > 50 then raise exception 'Revisa los envíos' using errcode = '22023'; end if;
  for x in select * from jsonb_array_elements(p_vistos) loop
    d := percha_privado.anotar_cuenta(f.tienda_id, x);
    dichos := dichos || jsonb_build_array(d || jsonb_build_object('orden', x->>'orden', 'codigo', x->>'codigo'));
    if d->>'estado' = 'aplicado' then update percha.telefonos_pago set shalom_cuenta_at = now() where id = f.id; end if;
  end loop;
  return jsonb_build_object('dichos', dichos, 'lista', coalesce((select jsonb_agg(jsonb_build_object('orden', envio_orden, 'codigo', envio_codigo, 'pedidos', pedidos) order by salio) from (
    select envio_orden, envio_codigo, string_agg(numero::text, ', ' order by numero) pedidos, min(envio_at) salio from percha.pedidos
      where tienda_id = f.tienda_id and courier = 'shalom' and estado = 'enviado' and envio_orden is not null and envio_codigo is not null and envio_rastreo is distinct from 'entregado' and envio_at > now() - interval '45 days'
      group by envio_orden, envio_codigo order by min(envio_at) limit 40) q), '[]'));
end $$;

revoke all on function percha_privado.fecha_shalom(text), percha_privado.anotar_cuenta(uuid, jsonb), percha.telefono_envios(uuid, text, jsonb) from public, anon, authenticated;
grant execute on function percha.telefono_envios(uuid, text, jsonb) to anon, authenticated;
