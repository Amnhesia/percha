-- =====================================================================
-- Percha · pagos por partes y pedidos que avanzan solos
-- Cada pago queda anotado con su monto, quién lo hizo y su código. Mientras falte dinero no hay comprobante;
-- cuando se completa el total exacto, sale solo: boleta, factura o nota de venta.
-- =====================================================================
alter table percha.pedidos
  add column pagado numeric(12,2) not null default 0,     -- lo recibido hasta ahora
  add column parte numeric(12,2) check (parte > 0), add column parte_at timestamptz,     -- cuánto dijo el comprador que paga ahora
  add column intentos int not null default 0,              -- códigos escritos sin acertar
  add column pasos jsonb not null default '{}',           -- {"preparando": cuándo, "listo": cuándo...}
  add column razon_social text check (length(razon_social) <= 200), add column direccion_fiscal text check (length(direccion_fiscal) <= 250),   -- las del padrón de SUNAT, para la factura
  add column ruc_existe boolean,                           -- null = todavía no se consultó
  add constraint pedidos_pagado check (pagado between 0 and total);
alter table percha.tienda_web add column pago_partes boolean not null default true;
grant update (pago_partes) on percha.tienda_web to authenticated;

create table percha.pedido_pagos (
  id uuid primary key default gen_random_uuid(),
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  pedido_id uuid not null references percha.pedidos (id) on delete cascade,
  medio text not null check (medio in ('efectivo', 'yape', 'plin', 'tarjeta', 'transferencia', 'vale', 'credito')),
  monto numeric(12,2) not null check (monto > 0),
  nombre text, codigo text,                                -- quién pagó y el código de seguridad de la notificación
  referencia text check (length(referencia) <= 60),        -- lo que se imprime en el comprobante
  cuando timestamptz not null default now(), creado_at timestamptz not null default clock_timestamp(),
  pago_id uuid unique references percha.pagos_recibidos (id) on delete set null,      -- vino del celular
  cargo_id text unique,                                    -- vino de Culqi
  en_caja boolean not null default false,                  -- la tienda lo recibió a mano y ya está en su caja
  con_comprobante uuid references percha.comprobantes (id) on delete cascade,         -- se cobró al emitir; no es una parte anterior
  user_id uuid
);
create index pedido_pagos_pedido on percha.pedido_pagos (pedido_id, cuando);
alter table percha.pedido_pagos enable row level security;
create policy leer on percha.pedido_pagos for select to authenticated using (percha_privado.es_miembro(tienda_id));
revoke all on percha.pedido_pagos from anon, authenticated;
grant select on percha.pedido_pagos to authenticated;
grant all on percha.pedido_pagos to service_role;

-- Lo que ya se había pagado antes de este cambio.
insert into percha.pedido_pagos (tienda_id, pedido_id, medio, monto, nombre, codigo, referencia, cuando, pago_id)
  select p.tienda_id, p.id, g.app, g.monto, nullif(g.nombre, ''), g.codigo, left(concat_ws(', ', nullif(g.nombre, ''), 'cód. ' || g.codigo), 60), g.recibido_at, g.id
    from percha.pedidos p join percha.pagos_recibidos g on g.pedido_id = p.id and g.estado = 'asignado' where p.pago_at is not null and g.monto = p.total;
insert into percha.pedido_pagos (tienda_id, pedido_id, medio, monto, referencia, cuando, cargo_id)
  select tienda_id, id, 'tarjeta', total, left('Culqi ' || cargo_id, 60), pago_at, cargo_id from percha.pedidos where pago_at is not null and cargo_id is not null;
insert into percha.pedido_pagos (tienda_id, pedido_id, medio, monto, codigo, referencia, cuando, con_comprobante)
  select p.tienda_id, p.id, g.medio, g.monto, case when g.medio not in ('vale', 'credito') then g.referencia end, g.referencia, c.created_at, c.id
    from percha.pedidos p join percha.comprobantes c on c.id = p.comprobante_id join percha.comprobante_pagos g on g.comprobante_id = c.id where p.pago_at is null and g.medio <> 'adelanto';
update percha.pedidos p set pagado = total where pago_at is not null;
update percha.pedidos set pasos = jsonb_build_object(estado, updated_at) where estado <> 'nuevo';

create function percha_privado.anotar_paso() returns trigger language plpgsql security definer set search_path = '' as $$
begin new.pasos := new.pasos || jsonb_build_object(new.estado, now()); return new; end $$;
create trigger pedidos_pasos before update of estado on percha.pedidos for each row when (old.estado is distinct from new.estado) execute function percha_privado.anotar_paso();

-- ---------- Sumar un pago ----------
create function percha_privado.en_soles(n numeric) returns text language sql immutable set search_path = '' as $$ select 'S/ ' || trim(to_char(n, '9999990.00')) $$;

-- Anota el pago y dice si con ese ya está completo. Nunca acepta más de lo que falta.
create function percha_privado.abonar_pedido(p_pedido uuid, p_medio text, p_monto numeric, p_nombre text, p_codigo text, p_ref text, p_cuando timestamptz, p_pago uuid, p_cargo text, p_en_caja boolean)
returns boolean language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos; m numeric := round(p_monto, 2); v_completo boolean; v_aviso text;
begin
  select * into v from percha.pedidos where id = p_pedido for update;
  if coalesce(m, 0) <= 0 then raise exception 'Escribe cuánto pagó' using errcode = '22023', hint = 'pago'; end if;
  if v.comprobante_id is not null or v.pago_at is not null then raise exception 'Ese pedido ya está pagado' using errcode = '22023'; end if;
  if v.estado = 'cancelado' then raise exception 'Ese pedido está cancelado' using errcode = '22023'; end if;
  if m > v.total - v.pagado then raise exception 'El pago es de % y al pedido le faltan %', percha_privado.en_soles(m), percha_privado.en_soles(v.total - v.pagado) using errcode = '22023', hint = 'pago'; end if;
  insert into percha.pedido_pagos (tienda_id, pedido_id, medio, monto, nombre, codigo, referencia, cuando, pago_id, cargo_id, en_caja, user_id)
  values (v.tienda_id, v.id, p_medio, m, nullif(p_nombre, ''), nullif(p_codigo, ''), nullif(left(p_ref, 60), ''), p_cuando, p_pago, p_cargo, p_en_caja, auth.uid());
  v_completo := v.pagado + m = v.total;
  -- La tienda ya tiene dinero de este cliente: sus prendas se guardan los mismos días que una separación.
  if not v_completo and not exists (select 1 from percha.reservas where pedido_id = v.id) and not percha_privado.reservar_pedido(v) then v_aviso := 'Llegó una parte, pero ya no hay stock de todas las prendas'; end if;
  update percha.pedidos set pagado = pagado + m, parte = null, parte_at = null, intentos = 0, cobro_intento_at = null, pago_aviso = v_aviso,
      operacion = case when v_completo then coalesce(operacion, left(p_codigo, 40)) end,
      pago_at = case when v_completo then p_cuando end,
      pago_de = (select nullif(left(string_agg(n, ' y ' order by primero), 160), '') from (select nombre n, min(cuando) primero from percha.pedido_pagos where pedido_id = v.id and con_comprobante is null and nombre is not null group by 1) z),
      reserva_hasta = case when v_completo then reserva_hasta else greatest(reserva_hasta, now() + make_interval(days => (select separa_dias from percha.tiendas where id = v.tienda_id))) end, updated_at = now()
   where id = v.id;
  return v_completo;
end $$;

-- ---------- El comprobante, cuando está todo pagado ----------
create or replace function percha_privado.cobrar_pedido(p_id uuid, p_datos jsonb, p_pagos jsonb) returns percha.comprobantes language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos; lineas jsonb; c percha.comprobantes; v_partes jsonb;
begin
  select * into v from percha.pedidos where id = p_id for update;
  if not found then raise exception 'El pedido no existe' using errcode = 'P0002'; end if;
  if v.comprobante_id is not null then select * into c from percha.comprobantes where id = v.comprobante_id; return c; end if;
  if v.estado = 'cancelado' then raise exception 'El pedido está cancelado' using errcode = '22023'; end if;
  if v.pagado >= v.total then p_pagos := '[]'; end if;                 -- ya está todo recibido: no se cobra otra vez
  p_pagos := coalesce(p_pagos, '[]');
  if v.pagado > 0 and (select coalesce(sum(round((x->>'monto')::numeric, 2)), 0) from jsonb_array_elements(p_pagos) x) <> v.total - v.pagado then
    raise exception 'Ya se recibió % de este pedido: faltan %', percha_privado.en_soles(v.pagado), percha_privado.en_soles(v.total - v.pagado) using errcode = '22023', hint = 'pago'; end if;
  select jsonb_agg(jsonb_build_object('variante_id', va.id, 'prenda_id', va.prenda_id, 'codigo', va.sku, 'descripcion', i.descripcion || ' talla ' || i.talla || ' ' || lower(i.color),
      'talla', i.talla, 'color', i.color, 'cantidad', i.cantidad, 'precio', i.precio, 'descuento', i.descuento, 'costo', coalesce(p.costo, 0)) order by i.descripcion, i.talla)
    into lineas from percha.pedido_items i left join percha.variantes va on va.id = i.variante_id left join percha.prendas p on p.id = va.prenda_id where i.pedido_id = v.id;
  if v.costo_envio > 0 then
    lineas := lineas || jsonb_build_object('codigo', 'ENVIO', 'descripcion', 'Envío a domicilio' || coalesce(' ' || v.zona, ''), 'unidad', 'ZZ', 'cantidad', 1, 'precio', v.costo_envio); end if;
  delete from percha.reservas where pedido_id = v.id;            -- lo reservado pasa a vendido en la misma operación
  -- Lo recibido antes entra como adelanto: ya está en la caja de quien lo recibió, o llegó al celular o a Culqi y no pasó por ninguna.
  -- Enseguida se anota con su medio de verdad.
  select coalesce(jsonb_agg(jsonb_build_object('medio', 'adelanto', 'monto', monto, 'referencia', '#' || id) order by cuando), '[]') into v_partes
    from percha.pedido_pagos where pedido_id = v.id and con_comprobante is null;
  c := percha_privado.emitir(v.tienda_id, p_datos || jsonb_build_object('pedido_id', v.id, 'local_id', v.local_id), lineas, v_partes || p_pagos);
  update percha.comprobante_pagos cp set medio = g.medio, referencia = g.referencia from percha.pedido_pagos g where cp.comprobante_id = c.id and g.pedido_id = v.id and cp.referencia = '#' || g.id;
  insert into percha.pedido_pagos (tienda_id, pedido_id, medio, monto, codigo, referencia, user_id, con_comprobante)
    select v.tienda_id, v.id, x->>'medio', round((x->>'monto')::numeric, 2), case when x->>'medio' not in ('vale', 'credito') then nullif(trim(x->>'referencia'), '') end, nullif(trim(x->>'referencia'), ''), auth.uid(), c.id
      from jsonb_array_elements(p_pagos) x where (x->>'monto')::numeric > 0;
  update percha.pedidos set pago_aviso = null, parte = null, parte_at = null, comprobante_id = c.id, estado = case when estado = 'nuevo' then 'preparando' else estado end, updated_at = now() where id = v.id;
  return c;
end $$;

-- El dinero ya llegó. Si algo impide emitir (sin stock, falta el DNI, el RUC no existe), el pago queda registrado y la tienda ve qué falta.
drop function percha_privado.emitir_pagado(uuid, text, text);
create function percha_privado.emitir_pagado(p_pedido uuid) returns void language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos; t percha.tiendas;
begin
  select * into v from percha.pedidos where id = p_pedido for update;
  select * into t from percha.tiendas where id = v.tienda_id;
  begin
    if v.tipo_doc = '6' and v.ruc_existe is false then raise exception 'El RUC % no figura en SUNAT: pide el correcto y emite la factura', v.num_doc; end if;
    if not exists (select 1 from percha.reservas where pedido_id = v.id) and not percha_privado.reservar_pedido(v) then raise exception 'Ya no hay stock de todas las prendas'; end if;
    perform percha_privado.cobrar_pedido(v.id, jsonb_build_object('tipo', case when t.ruc is null and t.dni is not null then 'NV' when v.tipo_doc = '6' then '01' else '03' end,
      'cliente', case when v.tipo_doc = '0' then jsonb_build_object('tipo_doc', '0')
        else jsonb_build_object('tipo_doc', v.tipo_doc, 'num_doc', v.num_doc, 'nombre', coalesce(v.razon_social, v.nombre), 'direccion', v.direccion_fiscal, 'telefono', v.telefono, 'correo', v.correo) end), '[]');
  exception when others then
    update percha.pedidos set pago_aviso = left(sqlerrm, 200) where id = v.id;
    return;
  end;
  begin perform percha_privado.despertar_cola(); exception when others then null; end;          -- a SUNAT en el momento; si no se puede, lo envía la tarea de cada 2 minutos
end $$;

-- Quien vende en la caja envía su comprobante al terminar, y por eso la cola espera un minuto. Uno que salió solo no tiene a nadie que lo envíe: va de inmediato.
create or replace function percha.sunat_pendientes() returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'comprobantes', (select coalesce(jsonb_agg(id), '[]') from (select c.id from percha.comprobantes c join percha.tiendas t on t.id = c.tienda_id
        where c.estado = 'emitido' and c.tipo <> 'NV' and t.sunat_envio_automatico and (c.created_at < now() - interval '1 minute' or (c.user_id is null and c.pedido_id is not null))
          and (c.sunat_proximo is null or c.sunat_proximo <= now())
        order by c.tipo = '07', c.created_at limit 25) x),
    'lotes', (select coalesce(jsonb_agg(id), '[]') from (select id from percha.sunat_lotes where estado = 'enviado'
        and (consultado_at is null or consultado_at < now() - interval '5 minutes') order by consultado_at nulls first limit 5) y),
    'guias', (select coalesce(jsonb_agg(id), '[]') from (select g.id from percha.guias g where g.estado in ('emitido', 'enviado') and g.created_at < now() - interval '1 minute'
        and (g.sunat_proximo is null or g.sunat_proximo <= now()) order by g.created_at limit 10) z))
$$;


create or replace function percha_privado.confirmar_pago(p_pago uuid, p_pedido uuid) returns void language plpgsql security definer set search_path = '' as $$
declare g percha.pagos_recibidos; v percha.pedidos;
begin
  select * into g from percha.pagos_recibidos where id = p_pago;
  update percha.pagos_recibidos set estado = 'asignado', pedido_id = p_pedido, sugerido_id = null, varios = false, motivo = null where id = g.id;
  if percha_privado.abonar_pedido(p_pedido, g.app, g.monto, g.nombre, g.codigo, concat_ws(', ', nullif(g.nombre, ''), 'cód. ' || g.codigo), g.recibido_at, g.id, null, false) then
    perform percha_privado.emitir_pagado(p_pedido);
  else
    select * into v from percha.pedidos where id = p_pedido;
    update percha.pagos_recibidos set motivo = 'Parte del pedido ' || v.numero || ': faltan ' || percha_privado.en_soles(v.total - v.pagado) where id = g.id;
  end if;
end $$;

-- ---------- ¿De quién es este pago? ----------
-- Se aprueba solo si el monto es exacto: lo que falta, o la parte que el comprador anunció. Una parte sin anunciar
-- solo se acepta si la paga alguien con el nombre del comprador, o quien ya pagó otra parte del mismo pedido.
create or replace function percha_privado.emparejar(p_pago uuid) returns void language plpgsql security definer set search_path = '' as $$
declare g percha.pagos_recibidos; w percha.tienda_web; c record; a record; n int := 0;
begin
  select * into g from percha.pagos_recibidos where id = p_pago and estado = 'por_asignar' for update;
  if not found then return; end if;
  select * into w from percha.tienda_web where tienda_id = g.tienda_id;
  for c in
    with p as (
      select p.*, p.total - p.pagado as falta, g.codigo is not null and regexp_replace(coalesce(p.operacion, ''), '\D', '', 'g') = g.codigo as mismo_codigo,
          greatest(percha_privado.nombre_parecido(g.nombre, p.nombre), percha_privado.nombre_parecido(g.nombre, p.paga)) as parecido,
          g.nombre <> '' and exists (select 1 from percha.pedido_pagos x where x.pedido_id = p.id and x.nombre = g.nombre) as ya_pago
        from percha.pedidos p where p.tienda_id = g.tienda_id and p.comprobante_id is null and p.pago_at is null and p.estado <> 'cancelado' and p.metodo_pago in ('yape', 'plin')
         and p.created_at <= g.recibido_at + interval '10 minutes' and (p.created_at >= g.recibido_at - interval '3 days' or p.pagado > 0)),
    q as (
      select p.*, g.monto = p.falta or (w.pago_partes and g.monto = p.parte and g.monto < p.falta
            and (p.mismo_codigo or p.parecido >= 2 or p.ya_pago or g.recibido_at between p.parte_at - interval '2 minutes' and p.parte_at + interval '3 hours')) as exacto from p)
    select * from (
      select 'pedido' as tipo, q.id,
          case when q.mismo_codigo then 100 else 0 end + case when q.parecido >= 2 or q.ya_pago then 50 when q.parecido = 1 then 20 else 0 end
          + case when q.operacion is not null then 15 else 0 end + case when q.created_at > g.recibido_at - interval '1 hour' then 10 else 0 end + case when q.exacto then 35 else 0 end as puntos
        from q where q.exacto or (w.pago_partes and g.monto < q.falta and (q.parecido >= 2 or q.ya_pago))
      union all
      select 'mostrador', e.id, 75 from percha.cobros_espera e where e.tienda_id = g.tienda_id and e.estado = 'esperando' and e.monto = g.monto and e.created_at between g.recibido_at - interval '15 minutes' and g.recibido_at + interval '3 minutes') z
     order by puntos desc, id
  loop
    n := n + 1;
    if n = 1 then a := c; elsif n = 2 and a.puntos - c.puntos < 20 then n := 99; exit; else exit; end if;
  end loop;
  if n = 0 then
    -- Si solo coincide un nombre de pila o el código, puede ser parte de un pedido: se propone, no se aprueba.
    select p.id, p.numero into a from percha.pedidos p where w.pago_partes and p.tienda_id = g.tienda_id and p.comprobante_id is null and p.pago_at is null and p.estado <> 'cancelado' and g.monto < p.total - p.pagado
       and p.created_at between g.recibido_at - interval '3 days' and g.recibido_at + interval '10 minutes'
       and (greatest(percha_privado.nombre_parecido(g.nombre, p.nombre), percha_privado.nombre_parecido(g.nombre, p.paga)) >= 1 or (g.codigo is not null and regexp_replace(coalesce(p.operacion, ''), '\D', '', 'g') = g.codigo))
     order by p.created_at desc limit 1;
    if found then update percha.pagos_recibidos set motivo = 'Puede ser una parte del pedido ' || a.numero, sugerido_id = a.id, varios = false where id = g.id;
    else update percha.pagos_recibidos set motivo = 'Nadie tiene pendiente ese monto', sugerido_id = null, varios = false where id = g.id; end if;
  elsif n = 99 then
    update percha.pagos_recibidos set motivo = 'Hay más de un cobro por ese monto: elige de quién es', sugerido_id = null, varios = true where id = g.id;
  elsif a.tipo = 'mostrador' then
    update percha.cobros_espera set estado = 'pagado', pago_id = g.id where id = a.id;
    update percha.pagos_recibidos set estado = 'asignado', motivo = 'Cobro en el mostrador', sugerido_id = null, varios = false where id = g.id;
  elsif w.aprueba_solo then perform percha_privado.confirmar_pago(g.id, a.id);
  else update percha.pagos_recibidos set motivo = 'Confirma este pago', sugerido_id = a.id, varios = false where id = g.id;
  end if;
end $$;

create or replace function percha.asignar_pago(p_id uuid, p_pedido uuid) returns void language plpgsql security definer set search_path = '' as $$
declare g percha.pagos_recibidos;
begin
  select * into g from percha.pagos_recibidos where id = p_id for update;
  if not found then raise exception 'El pago no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(g.tienda_id, 'admin');
  if g.estado = 'asignado' then raise exception 'Ese pago ya se usó' using errcode = '22023'; end if;
  if not exists (select 1 from percha.pedidos where id = p_pedido and tienda_id = g.tienda_id) then raise exception 'El pedido no existe' using errcode = 'P0002'; end if;
  perform percha_privado.confirmar_pago(p_id, p_pedido);
end $$;

-- ---------- El comprador ----------
-- "Ahora pago S/ 20": así se reconoce una parte aunque la yapee otra persona. Sin monto, vuelve a pagar todo lo que falta.
create function percha.pagar_parte(p_token text, p_monto numeric default null) returns void language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos; m numeric := round(p_monto, 2); r record;
begin
  select * into v from percha.pedidos where token = p_token for update;
  if not found or v.comprobante_id is not null or v.pago_at is not null or v.estado = 'cancelado' then raise exception 'El pedido ya fue atendido' using errcode = '22023'; end if;
  if m is null or m = v.total - v.pagado then update percha.pedidos set parte = null, parte_at = null where id = v.id; return; end if;
  if v.metodo_pago = 'contraentrega' or not (select pago_partes from percha.tienda_web where tienda_id = v.tienda_id) then raise exception 'La tienda no recibe pagos por partes' using errcode = '22023'; end if;
  if m < 1 then raise exception 'Cada parte debe ser de S/ 1.00 o más' using errcode = '22023', hint = 'parte'; end if;
  if m > v.total - v.pagado then raise exception 'Solo faltan %', percha_privado.en_soles(v.total - v.pagado) using errcode = '22023', hint = 'parte'; end if;
  update percha.pedidos set parte = m, parte_at = now(), updated_at = now() where id = v.id;
  for r in select id from percha.pagos_recibidos where tienda_id = v.tienda_id and estado = 'por_asignar' and monto = m and recibido_at > now() - interval '1 day' order by recibido_at loop perform percha_privado.emparejar(r.id); end loop;
end $$;

drop function percha.informar_pago_pedido(text, text, text);
create function percha.informar_pago_pedido(p_token text, p_operacion text, p_paga text default null, p_monto numeric default null) returns void language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos; r record; m numeric := round(p_monto, 2);
begin
  if length(trim(coalesce(p_operacion, ''))) not between 3 and 40 then raise exception 'Escribe el número de operación o el código de seguridad' using errcode = '22023'; end if;
  select * into v from percha.pedidos where token = p_token for update;
  if not found or v.comprobante_id is not null or v.pago_at is not null or v.estado = 'cancelado' then raise exception 'El pedido ya fue atendido' using errcode = '22023'; end if;
  -- El código tiene pocos dígitos: sin este tope se podría adivinar el de otra persona.
  if v.intentos >= 12 then raise exception 'Escribiste muchos códigos. Escríbenos por WhatsApp y lo revisamos' using errcode = '22023'; end if;
  if m > v.total - v.pagado then raise exception 'Solo faltan %', percha_privado.en_soles(v.total - v.pagado) using errcode = '22023', hint = 'parte'; end if;
  if m < 1 or not (select pago_partes from percha.tienda_web where tienda_id = v.tienda_id) then m := null; end if;
  update percha.pedidos set operacion = trim(p_operacion), paga = coalesce(nullif(left(trim(p_paga), 80), ''), paga), intentos = intentos + 1, updated_at = now(), reserva_hasta = greatest(reserva_hasta, now() + interval '48 hours'),
      parte = case when m = total - pagado then null when m is null then parte else m end, parte_at = case when m = total - pagado then null when m is null then parte_at else now() end where id = v.id returning * into v;
  -- Si la reserva ya había vencido, se vuelve a guardar lo que siga disponible.
  if not exists (select 1 from percha.reservas where pedido_id = v.id) then perform percha_privado.reservar_pedido(v); end if;
  for r in select id from percha.pagos_recibidos where tienda_id = v.tienda_id and estado = 'por_asignar' and monto in (v.total - v.pagado, v.parte) and recibido_at > now() - interval '1 day' order by recibido_at loop perform percha_privado.emparejar(r.id); end loop;
end $$;

-- ---------- La tienda recibe una parte a mano ----------
-- Devuelve el comprobante si con ese pago se completó.
create function percha.registrar_parte(p_id uuid, p_medio text, p_monto numeric, p_ref text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos; v_caja uuid; c percha.comprobantes;
begin
  select * into v from percha.pedidos where id = p_id;
  if not found then raise exception 'El pedido no existe' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(v.tienda_id);
  if coalesce(p_medio, '') not in ('efectivo', 'yape', 'plin', 'tarjeta', 'transferencia') then raise exception 'Elige cómo pagó' using errcode = '22023'; end if;
  v_caja := percha_privado.caja_abierta(v.tienda_id);
  if p_medio = 'efectivo' and v_caja is null then raise exception 'Abre tu caja para cobrar en efectivo' using errcode = '22023', hint = 'caja'; end if;
  if percha_privado.abonar_pedido(v.id, p_medio, p_monto, null, left(trim(p_ref), 40), trim(p_ref), now(), null, null, v_caja is not null) then perform percha_privado.emitir_pagado(v.id); end if;
  if v_caja is not null then insert into percha.caja_movimientos (caja_id, tienda_id, tipo, medio, monto, concepto) values (v_caja, v.tienda_id, 'adelanto', p_medio, round(p_monto, 2), 'Pedido ' || v.numero); end if;
  select o.* into c from percha.comprobantes o join percha.pedidos p on p.comprobante_id = o.id where p.id = v.id;
  return case when c.id is not null then to_jsonb(c) end;
end $$;

-- Se anotó por error, o era de otra persona. El del celular vuelve a «Por reconocer».
create function percha.quitar_parte(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
declare g percha.pedido_pagos; v percha.pedidos; v_caja uuid;
begin
  select * into g from percha.pedido_pagos where id = p_id;
  if not found then raise exception 'Ese pago ya no está' using errcode = 'P0002'; end if;
  perform percha_privado.exigir(g.tienda_id, 'admin');
  select * into v from percha.pedidos where id = g.pedido_id for update;
  if v.comprobante_id is not null then raise exception 'El pedido ya tiene comprobante: haz primero la devolución o la baja' using errcode = '22023'; end if;
  if g.cargo_id is not null then raise exception 'Ese pago se devuelve desde tu cuenta de Culqi' using errcode = '22023'; end if;
  if g.en_caja then
    v_caja := percha_privado.caja_abierta(g.tienda_id);
    if v_caja is null then raise exception 'Abre tu caja para quitar este pago' using errcode = '22023', hint = 'caja'; end if;
    insert into percha.caja_movimientos (caja_id, tienda_id, tipo, medio, monto, concepto) values (v_caja, g.tienda_id, 'devolucion', g.medio, -g.monto, 'Se quitó un pago del pedido ' || v.numero);
  end if;
  delete from percha.pedido_pagos where id = g.id;
  if g.pago_id is not null then update percha.pagos_recibidos set estado = 'por_asignar', pedido_id = null, sugerido_id = null, varios = true, motivo = 'Se quitó del pedido ' || v.numero, created_at = now() where id = g.pago_id; end if;
  update percha.pedidos set pagado = pagado - g.monto, pago_at = null, pago_aviso = null, updated_at = now(),
      pago_de = (select nullif(left(string_agg(distinct nombre, ' y '), 160), '') from percha.pedido_pagos where pedido_id = v.id and con_comprobante is null) where id = v.id;
end $$;

-- ---------- Tarjeta o Yape en línea ----------
create or replace function percha.culqi_reservar(p_token text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos; g percha.pasarelas;
begin
  select * into v from percha.pedidos where token = p_token for update;
  if not found then raise exception 'No encontramos tu pedido' using errcode = 'P0002'; end if;
  if v.comprobante_id is not null or v.pago_at is not null then return jsonb_build_object('ya_pagado', true); end if;
  if v.estado = 'cancelado' then raise exception 'Este pedido fue cancelado' using errcode = '22023'; end if;
  if v.cobro_intento_at > now() - interval '60 seconds' then raise exception 'Tu pago anterior se está procesando. Espera un minuto' using errcode = '55P03'; end if;
  select * into g from percha.pasarelas where tienda_id = v.tienda_id and activa;
  if not found then raise exception 'La tienda no recibe pagos en línea por ahora' using errcode = '22023'; end if;
  if not exists (select 1 from percha.reservas where pedido_id = v.id) and not percha_privado.reservar_pedido(v) then raise exception 'Una prenda de tu pedido se agotó. Escríbenos antes de pagar' using errcode = '22023', hint = 'stock'; end if;
  update percha.pedidos set cobro_intento_at = now(), reserva_hasta = greatest(reserva_hasta, now() + interval '1 hour') where id = v.id;
  return jsonb_build_object('pedido_id', v.id, 'tienda_id', v.tienda_id, 'numero', v.numero, 'centimos', round(coalesce(v.parte, v.total - v.pagado) * 100)::int, 'nombre', v.nombre, 'telefono', v.telefono, 'correo', v.correo, 'direccion', v.direccion,
    'publica', g.llave_publica, 'secreta', (select decrypted_secret from vault.decrypted_secrets where id = g.secreto_id));
end $$;

create or replace function percha.culqi_confirmar(p_pedido uuid, p_cargo text, p_centimos int, p_medio text, p_detalle text default '') returns jsonb language plpgsql security definer set search_path = '' as $$
declare v percha.pedidos; m numeric := round(p_centimos / 100.0, 2); v_sobra numeric; v_completo boolean;
begin
  select * into v from percha.pedidos where id = p_pedido for update;
  if not found then return jsonb_build_object('ignorado', true); end if;
  if v.cargo_id = p_cargo or exists (select 1 from percha.pedido_pagos where cargo_id = p_cargo) then return jsonb_build_object('repetido', true); end if;
  if v.pago_at is not null or v.comprobante_id is not null or v.estado = 'cancelado' then
    update percha.pedidos set pago_aviso = left(case when v.estado = 'cancelado' then 'Pagó un pedido cancelado' else 'Pagó dos veces' end || ': devuelve el cargo ' || p_cargo || ' en Culqi', 200) where id = v.id;
    return jsonb_build_object('revisar', true);
  end if;
  v_sobra := greatest(m - (v.total - v.pagado), 0);
  v_completo := percha_privado.abonar_pedido(v.id, case when p_medio = 'yape' then 'yape' else 'tarjeta' end, m - v_sobra, null, null, 'Culqi ' || concat_ws(' ', p_cargo, nullif(p_detalle, '')), now(), null, p_cargo, false);
  update percha.pedidos set cargo_id = p_cargo, operacion = left(p_cargo, 40) where id = v.id and v_completo;
  if v_sobra > 0 then
    update percha.pedidos set pago_aviso = 'Culqi cobró ' || percha_privado.en_soles(v_sobra) || ' de más: devuélvelos y emite el comprobante' where id = v.id;
    return jsonb_build_object('revisar', true);
  end if;
  if v_completo then perform percha_privado.emitir_pagado(v.id); end if;
  return jsonb_build_object('comprobante', (select comprobante_id is not null from percha.pedidos where id = v.id), 'completo', v_completo);
end $$;

-- El DNI no se muestra completo: el enlace puede acabar en otras manos. El RUC es público.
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
    'slug', t.slug, 'reserva_hasta', case when exists (select 1 from percha.reservas r where r.pedido_id = v.id) then v.reserva_hasta end,
    'reservado', exists (select 1 from percha.reservas r where r.pedido_id = v.id),
    'pago', case when v.comprobante_id is null and v.pago_at is null and v.estado <> 'cancelado' then jsonb_build_object('titular', w.titular_pago, 'culqi', case when v.metodo_pago = 'en_linea' then (select jsonb_build_object('llave', g.llave_publica, 'correo', v.correo, 'pruebas', g.llave_publica like 'pk\_test%') from percha.pasarelas g where g.tienda_id = v.tienda_id and g.activa) end, 'qr', case v.metodo_pago when 'yape' then w.yape_qr when 'plin' then w.plin_qr end,
        'destino', case v.metodo_pago when 'yape' then w.yape when 'plin' then w.plin when 'transferencia' then w.cuenta_bancaria end) end,
    'items', (select jsonb_agg(jsonb_build_object('descripcion', i.descripcion, 'talla', i.talla, 'color', i.color, 'cantidad', i.cantidad, 'total', i.total, 'variante_id', i.variante_id) order by i.descripcion, i.talla)
                from percha.pedido_items i where i.pedido_id = v.id));
end $$;


select percha_privado.cerrar_funciones(array['pagar_parte', 'informar_pago_pedido'], array[]::text[]);
