-- =====================================================================
-- Percha · vender sin internet
-- La gestión guarda la venta en el equipo y la manda al volver la conexión, con su fecha real y la misma clave:
-- si se manda dos veces, es la misma venta.
-- =====================================================================
drop function percha_privado.con_promos(uuid, text, jsonb);
drop function percha_privado.promos_vigentes(uuid, text);

create or replace function percha_privado.promos_vigentes(p_tienda uuid, p_canal text, p_dia date default null) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'nombre', nombre, 'tipo', tipo, 'lleva', lleva, 'paga', paga, 'porcentaje', porcentaje, 'alcance', alcance, 'categoria_id', categoria_id, 'prenda_ids', prenda_ids,
      'con_ofertas', con_ofertas, 'hasta', hasta) order by created_at, id), '[]')
    from percha.promociones where tienda_id = p_tienda and activa and canal in ('todo', p_canal) and coalesce(p_dia, percha_privado.hoy()) between desde and coalesce(hasta, 'infinity') $$;

create or replace function percha_privado.con_promos(p_tienda uuid, p_canal text, p_items jsonb, p_dia date default null) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare n int := coalesce(jsonb_array_length(p_items), 0); x jsonb; res jsonb := '[]'; i int; g int; k jsonb; promos jsonb := percha_privado.promos_vigentes(p_tienda, p_canal, p_dia); r record; vuelta int := 0;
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

create or replace function percha.vender(p_tienda uuid, p_datos jsonb, p_items jsonb, p_pagos jsonb) returns percha.comprobantes
language plpgsql security definer set search_path = '' as $$
declare v_rol text; t percha.tiendas; v percha.comprobantes; x jsonb; lineas jsonb := '[]'; r record; v_precio numeric; v_desc numeric; v_etiqueta numeric; q int; v_promo numeric; v_promos numeric := 0; v_nombres text[] := '{}'; v_fecha timestamptz; v_sin boolean := coalesce((p_datos->>'sin_conexion')::boolean, false);
begin
  v_rol := percha_privado.exigir(p_tienda);
  if p_datos->>'clave' is not null then
    select * into v from percha.comprobantes where tienda_id = p_tienda and clave = (p_datos->>'clave')::uuid;
    if found then return v; end if;
  end if;
  select * into t from percha.tiendas where id = p_tienda;
  if coalesce(jsonb_array_length(p_items), 0) = 0 then raise exception 'Agrega al menos una prenda' using errcode = '22023'; end if;
  if v_sin then
    v_fecha := (p_datos->>'fecha')::timestamptz;
    if v_fecha is null or v_fecha > now() + interval '10 minutes' or v_fecha < now() - interval '30 days' then raise exception 'Revisa la fecha de la venta: el reloj del equipo puede estar mal' using errcode = '22023'; end if;
  end if;
  p_items := percha_privado.con_promos(p_tienda, 'tienda', p_items, (v_fecha at time zone 'America/Lima')::date);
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
  if p_datos ? 'promo' and round((p_datos->>'promo')::numeric, 2) <> v_promos then raise exception '%', case when v_sin then 'La promoción de esa venta cambió después. Un administrador debe registrarla con el precio que se cobró' else 'Las promociones cambiaron. Revisa la cuenta y vuelve a cobrar' end using errcode = '22023', hint = 'promo'; end if;
  if v_promos > 0 then p_datos := p_datos || jsonb_build_object('nota', concat_ws('. ', nullif(trim(p_datos->>'nota'), ''), 'Promoción: ' || array_to_string(v_nombres, ', '))); end if;
  v := percha_privado.emitir(p_tienda, p_datos - 'pedido_id', lineas, p_pagos);
  if v_sin then
    for r in select e.variante_id, e.stock, p.nombre, va.talla, va.color from percha.comprobante_items i join percha.existencias e on e.variante_id = i.variante_id and e.local_id = v.local_id join percha.variantes va on va.id = e.variante_id join percha.prendas p on p.id = va.prenda_id where i.comprobante_id = v.id and e.stock - e.reservado < 0 loop
      perform percha_privado.anotar(p_tienda, 'stock', r.nombre || ', talla ' || r.talla || ' ' || lower(r.color), null, jsonb_build_object('stock', r.stock, 'motivo', 'Se vendió sin internet y ya no había. Venta ' || v.serie || '-' || v.numero));
    end loop;
  end if;
  return v;
end $$;

create or replace function percha_privado.emitir(p_tienda uuid, p_datos jsonb, p_lineas jsonb, p_pagos jsonb) returns percha.comprobantes
language plpgsql security definer set search_path = '' as $$
declare t percha.tiendas; v percha.comprobantes; c jsonb := coalesce(p_datos->'cliente', '{}'); v_tipo text := p_datos->>'tipo'; v_serie text; v_num int;
  x jsonb; i int := 0; v_pagado numeric := 0; v_caja uuid; v_var percha.variantes; v_vale percha.vales; v_local uuid; v_hay int; v_ahora timestamp := now() at time zone 'America/Lima';
begin
  select * into t from percha.tiendas where id = p_tienda;
  if coalesce((p_datos->>'sin_conexion')::boolean, false) then
    t.vender_sin_stock := true;         -- la prenda ya se entregó: se registra aunque el stock diga que no había
    -- SUNAT recibe hasta 3 días después. Pasado ese plazo sale con la fecha de hoy.
    if (p_datos->>'fecha')::timestamptz > now() - interval '2 days' then v_ahora := least((p_datos->>'fecha')::timestamptz, now()) at time zone 'America/Lima'; end if;
  end if;
  v_local := percha_privado.usar_local(p_tienda, nullif(p_datos->>'local_id', '')::uuid);
  perform percha_privado.liberar_vencidas(p_tienda);
  if v_tipo is null or v_tipo not in ('01', '03', 'NV') then raise exception 'Elige boleta, factura o nota de venta' using errcode = '22023'; end if;
  if t.ruc is null and t.sunat_entorno = 'produccion' and v_tipo <> 'NV' then
    raise exception 'Sin RUC solo se dan notas de venta. Cuando tengas tu RUC, regístralo en Ajustes' using errcode = '22023'; end if;
  if coalesce(c->>'tipo_doc', '0') <> '0' then
    if not percha_privado.documento_valido(c->>'tipo_doc', c->>'num_doc') then raise exception 'El documento del cliente no es válido' using errcode = '22023'; end if;
    if length(trim(coalesce(c->>'nombre', ''))) < 2 then raise exception 'Escribe el nombre del cliente' using errcode = '22023'; end if;
  end if;
  if v_tipo = '01' and coalesce(c->>'tipo_doc', '') <> '6' then raise exception 'La factura necesita el RUC del cliente' using errcode = '22023'; end if;
  if v_tipo = '03' and coalesce(c->>'tipo_doc', '') = '6' and left(c->>'num_doc', 2) = '20' then
    raise exception 'Para una empresa con RUC 20 emite factura' using errcode = '22023'; end if;

  -- Stock: se bloquean las variantes en orden para que dos ventas a la vez no vendan la misma prenda.
  for v_var in select * from percha.variantes where id in (select (l->>'variante_id')::uuid from jsonb_array_elements(p_lineas) l) order by id for update loop
    v_hay := percha_privado.disponible(v_var.id, v_local);
    if not t.vender_sin_stock and v_hay < (select sum((l->>'cantidad')::int) from jsonb_array_elements(p_lineas) l where (l->>'variante_id')::uuid = v_var.id) then
      raise exception 'No hay stock suficiente de % talla % color % (quedan %)', (select nombre from percha.prendas where id = v_var.prenda_id),
        v_var.talla, v_var.color, greatest(v_hay, 0) using errcode = '22023', hint = 'stock'; end if;
  end loop;

  select s.serie, s.numero into v_serie, v_num from percha_privado.siguiente_numero(p_tienda, t.sunat_entorno, v_tipo, null) s;
  insert into percha.comprobantes (tienda_id, entorno, tipo, serie, numero, fecha_emision, hora_emision, estado, cliente_id, cliente_tipo_doc, cliente_num_doc,
      cliente_nombre, cliente_direccion, total, pedido_id, user_id, nota, clave)
  values (p_tienda, t.sunat_entorno, v_tipo, v_serie, v_num, v_ahora::date, v_ahora::time, case when v_tipo = 'NV' then 'registrado' else 'emitido' end,
      percha_privado.registrar_cliente(p_tienda, c), coalesce(c->>'tipo_doc', '0'), case when coalesce(c->>'tipo_doc', '0') = '0' then '-' else upper(c->>'num_doc') end,
      coalesce(nullif(trim(c->>'nombre'), ''), 'Cliente varios'), nullif(trim(c->>'direccion'), ''), 1, (p_datos->>'pedido_id')::uuid, auth.uid(),
      nullif(trim(p_datos->>'nota'), ''), (p_datos->>'clave')::uuid)
  returning * into v;

  for x in select * from jsonb_array_elements(p_lineas) loop
    i := i + 1;
    perform percha_privado.agregar_linea(v, i, x, t.afectacion_igv);
    if x->>'variante_id' is not null then
      perform percha_privado.mover_stock((x->>'variante_id')::uuid, -(x->>'cantidad')::int, 'venta', v_serie || '-' || v_num, v.id); end if;
  end loop;
  perform percha_privado.totalizar(v.id);
  select * into v from percha.comprobantes where id = v.id;
  if v_tipo = '03' and v.total > 700 and v.cliente_tipo_doc = '0' then
    raise exception 'Una boleta de más de S/ 700 necesita el DNI del cliente' using errcode = '22023', hint = 'cliente'; end if;

  v_caja := percha_privado.caja_abierta(p_tienda);
  for x in select * from jsonb_array_elements(coalesce(p_pagos, '[]')) loop
    if (x->>'monto')::numeric <= 0 then continue; end if;
    v_pagado := v_pagado + round((x->>'monto')::numeric, 2);
    if x->>'medio' = 'efectivo' and v_caja is null then
      raise exception 'Abre tu caja para cobrar en efectivo' using errcode = '22023', hint = 'caja'; end if;
    if x->>'medio' = 'vale' then
      select * into v_vale from percha.vales where tienda_id = p_tienda and codigo = upper(trim(x->>'referencia')) for update;
      if not found then raise exception 'El vale % no existe', x->>'referencia' using errcode = '22023'; end if;
      if v_vale.saldo < (x->>'monto')::numeric then raise exception 'Al vale % le quedan S/ %', v_vale.codigo, v_vale.saldo using errcode = '22023'; end if;
      update percha.vales set saldo = saldo - round((x->>'monto')::numeric, 2) where id = v_vale.id;
    end if;
    if x->>'medio' = 'credito' then perform percha_privado.abrir_credito(v, round((x->>'monto')::numeric, 2), x->'cuotas', c->>'telefono'); end if;
    insert into percha.comprobante_pagos (comprobante_id, tienda_id, medio, monto, referencia)
    values (v.id, p_tienda, x->>'medio', round((x->>'monto')::numeric, 2), nullif(trim(x->>'referencia'), ''));
    -- Un adelanto ya entró a la caja el día que se recibió, y lo que va al crédito entrará cuando se cobre.
    if v_caja is not null and x->>'medio' not in ('adelanto', 'credito') then
      insert into percha.caja_movimientos (caja_id, tienda_id, tipo, medio, monto, concepto, comprobante_id)
      values (v_caja, p_tienda, 'venta', x->>'medio', round((x->>'monto')::numeric, 2), 'Venta ' || v_serie || '-' || v_num, v.id);
    end if;
  end loop;
  if v_pagado <> v.total then
    raise exception 'El cobro (S/ %) no coincide con el total (S/ %)', v_pagado, v.total using errcode = '22023', hint = 'pago'; end if;
  return v;
end $$;

select percha_privado.cerrar_funciones();
