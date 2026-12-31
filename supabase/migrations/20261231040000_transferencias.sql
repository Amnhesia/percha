-- Transferencias a la cuenta de la tienda, leídas del aviso del banco (BCP, Interbank, BBVA, Banco de la Nación y otros).

alter table percha.pagos_recibidos drop constraint pagos_recibidos_app_check, add constraint pagos_recibidos_app_check check (app in ('yape', 'plin', 'transferencia'));
alter table percha.pagos_recibidos add column banco text;
-- Una cuenta por línea, con su CCI.
alter table percha.tienda_web drop constraint tienda_web_cuenta_bancaria_check, add constraint tienda_web_cuenta_bancaria_check check (length(cuenta_bancaria) <= 900);

create or replace function percha.ver_espera(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare e percha.cobros_espera; g percha.pagos_recibidos;
begin
  select * into e from percha.cobros_espera where id = p_id;
  if not found or not percha_privado.es_miembro(e.tienda_id) then return null; end if;
  select * into g from percha.pagos_recibidos where id = e.pago_id;
  return jsonb_build_object('estado', e.estado, 'app', g.app, 'nombre', g.nombre, 'codigo', g.codigo, 'banco', g.banco);
end $$;

create or replace function percha_privado.telefono_pagos(p_llave text, p_pagos jsonb default '[]') returns jsonb language plpgsql security definer set search_path = '' as $$
declare f percha.telefonos_pago; x jsonb; v_id uuid; v_fecha timestamptz; res jsonb := '[]'; g percha.pagos_recibidos;
begin
  select * into f from percha.telefonos_pago where llave_hash = sha256(convert_to(coalesce(p_llave, ''), 'utf8')) and activo;
  if not found then raise exception 'Este celular ya no está vinculado' using errcode = '42501', hint = 'vincular'; end if;
  update percha.telefonos_pago set visto_at = now() where id = f.id;
  if coalesce(jsonb_array_length(p_pagos), 0) > 50 then raise exception 'Demasiados pagos juntos' using errcode = '22023'; end if;
  for x in select * from jsonb_array_elements(coalesce(p_pagos, '[]')) loop
    v_fecha := coalesce((x->>'fecha')::timestamptz, now());
    if v_fecha > now() or v_fecha < now() - interval '7 days' then v_fecha := now(); end if;      -- el reloj del celular puede estar mal
    if (x->>'monto')::numeric is null or (x->>'monto')::numeric not between 0.01 and 50000 or coalesce(x->>'app', '') not in ('yape', 'plin', 'transferencia') or coalesce(x->>'clave', '') = '' then continue; end if;
    v_id := null;
    -- El mismo aviso puede llegar dos veces: misma billetera, monto, nombre y código en un día es el mismo pago.
    select * into g from percha.pagos_recibidos where tienda_id = f.tienda_id and ((telefono_id = f.id and clave = left(x->>'clave', 80))
       or (nullif(x->>'codigo', '') is not null and codigo = x->>'codigo' and app = x->>'app' and monto = round((x->>'monto')::numeric, 2) and nombre = left(coalesce(trim(x->>'nombre'), ''), 80) and recibido_at > v_fecha - interval '1 day')) limit 1;
    if not found then
      insert into percha.pagos_recibidos (tienda_id, telefono_id, clave, app, monto, nombre, codigo, recibido_at, banco)
      values (f.tienda_id, f.id, left(x->>'clave', 80), x->>'app', round((x->>'monto')::numeric, 2), left(coalesce(trim(x->>'nombre'), ''), 80), nullif(left(regexp_replace(coalesce(x->>'codigo', ''), '\D', '', 'g'), 12), ''), v_fecha, nullif(left(trim(x->>'banco'), 40), '')) returning id into v_id;
      perform percha_privado.emparejar(v_id);
      select * into g from percha.pagos_recibidos where id = v_id;
    end if;
    res := res || jsonb_build_object('clave', x->>'clave', 'estado', g.estado, 'detalle', coalesce(g.motivo, (select 'Pedido ' || numero from percha.pedidos where id = g.pedido_id)));
  end loop;
  return res;
end $$;

-- ---------- ¿De quién es este pago? ----------
-- Igual que antes, y además: cuenta para los pedidos que eligieron transferencia, prefiere el que eligió ese medio, y si
-- dos apps avisan del mismo dinero (el Yape y el banco donde cae) solo el primero aprueba.
create or replace function percha_privado.emparejar(p_pago uuid) returns void language plpgsql security definer set search_path = '' as $$
declare g percha.pagos_recibidos; w percha.tienda_web; c record; a record; n int := 0; v_otro text;
begin
  select * into g from percha.pagos_recibidos where id = p_pago and estado = 'por_asignar' for update;
  if not found then return; end if;
  select * into w from percha.tienda_web where tienda_id = g.tienda_id;
  select case x.app when 'yape' then 'Yape' when 'plin' then 'Plin' else coalesce(x.banco, 'el banco') end into v_otro from percha.pagos_recibidos x
   where x.tienda_id = g.tienda_id and x.id <> g.id and x.estado = 'asignado' and x.monto = g.monto and 'transferencia' in (x.app, g.app) and (x.app, coalesce(x.banco, '')) <> (g.app, coalesce(g.banco, ''))
     and x.recibido_at between g.recibido_at - interval '5 minutes' and g.recibido_at + interval '5 minutes' and (x.nombre = '' or g.nombre = '' or percha_privado.nombre_parecido(x.nombre, g.nombre) >= 1) limit 1;
  if v_otro is not null then
    update percha.pagos_recibidos set motivo = 'Parece el mismo pago que ya avisó ' || v_otro, sugerido_id = null, varios = true where id = g.id;
    return;
  end if;
  for c in
    with p as (
      select p.*, p.total - p.pagado as falta, g.codigo is not null and regexp_replace(coalesce(p.operacion, ''), '\D', '', 'g') = g.codigo as mismo_codigo,
          greatest(percha_privado.nombre_parecido(g.nombre, p.nombre), percha_privado.nombre_parecido(g.nombre, p.paga)) as parecido,
          g.nombre <> '' and exists (select 1 from percha.pedido_pagos x where x.pedido_id = p.id and x.nombre = g.nombre) as ya_pago
        from percha.pedidos p where p.tienda_id = g.tienda_id and p.comprobante_id is null and p.pago_at is null and p.estado <> 'cancelado' and p.metodo_pago in ('yape', 'plin', 'transferencia')
         and p.created_at <= g.recibido_at + interval '10 minutes' and (p.created_at >= g.recibido_at - interval '3 days' or p.pagado > 0)),
    q as (
      select p.*, g.monto = p.falta or (w.pago_partes and g.monto = p.parte and g.monto < p.falta
            and (p.mismo_codigo or p.parecido >= 2 or p.ya_pago or g.recibido_at between p.parte_at - interval '2 minutes' and p.parte_at + interval '3 hours')) as exacto from p)
    select * from (
      select 'pedido' as tipo, q.id,
          case when q.mismo_codigo then 100 else 0 end + case when q.parecido >= 2 or q.ya_pago then 50 when q.parecido = 1 then 20 else 0 end
          + case when q.operacion is not null then 15 else 0 end + case when q.created_at > g.recibido_at - interval '1 hour' then 10 else 0 end + case when q.exacto then 35 else 0 end
          + case when (q.metodo_pago = 'transferencia') = (g.app = 'transferencia') then 25 else 0 end as puntos
        from q where q.exacto or (w.pago_partes and g.monto < q.falta and (q.parecido >= 2 or q.ya_pago))
      union all
      select 'mostrador', e.id, 100 from percha.cobros_espera e where e.tienda_id = g.tienda_id and e.estado = 'esperando' and e.monto = g.monto and e.created_at between g.recibido_at - interval '15 minutes' and g.recibido_at + interval '3 minutes') z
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

-- Al comprador se le dice «se confirma solo» en una transferencia recién cuando esta tienda ya recibió una por el celular.
-- Y en una transferencia también ve el celular de la tienda: los bancos dejan enviar dinero a un número.
do $$ declare antes text := pg_get_functiondef('percha.pedido_publico(text)'::regprocedure); medio text; despues text; begin
  medio := replace(antes, $a$v.metodo_pago in ('yape', 'plin') and w.aprueba_solo$a$, $b$(v.metodo_pago in ('yape', 'plin') or v.metodo_pago = 'transferencia' and exists (select 1 from percha.pagos_recibidos r where r.tienda_id = v.tienda_id and r.app = 'transferencia')) and w.aprueba_solo$b$);
  despues := replace(medio, $a$jsonb_build_object('titular', w.titular_pago,$a$, $b$jsonb_build_object('titular', w.titular_pago, 'numero', case when v.metodo_pago = 'transferencia' then coalesce(w.yape, w.plin) end,$b$);
  if medio = antes or despues = medio then raise exception 'pedido_publico cambió: revisa esta migración'; end if;
  execute despues;
end $$;

select percha_privado.cerrar_funciones();
