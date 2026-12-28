-- =====================================================================
-- Percha · turno para consultar DNI en datos.org.pe
-- Protección propia: 2 consultas cada 10 segundos entre todas las tiendas (no es un límite publicado por el servicio).
-- No guarda documentos, tiendas ni resultados.
-- =====================================================================
create table private.consulta_dni_turno (
  id boolean primary key default true check (id),
  intentos timestamptz[] not null default '{}',
  pausa_hasta timestamptz not null default '-infinity'
);
insert into private.consulta_dni_turno default values;

-- Pide turno. Devuelve 0 si puede consultar ya, o cuántos milisegundos faltan.
create function public.consulta_dni_turno() returns int language plpgsql security definer set search_path = '' as $$
declare v_intentos timestamptz[]; v_pausa timestamptz; v_ahora timestamptz; v_libre timestamptz;
begin
  select intentos, pausa_hasta into v_intentos, v_pausa from private.consulta_dni_turno for update;
  v_ahora := clock_timestamp();
  select coalesce(array_agg(t order by t), '{}') into v_intentos from unnest(v_intentos) t where t > v_ahora - interval '10 seconds';
  v_libre := greatest(v_pausa, case when cardinality(v_intentos) >= 2 then v_intentos[1] + interval '10 seconds' else '-infinity' end);
  if v_libre > v_ahora then
    return least(86400000, greatest(1, ceil(extract(epoch from v_libre - v_ahora) * 1000)))::int;
  end if;
  update private.consulta_dni_turno set intentos = v_intentos || v_ahora;
  return 0;
end $$;

-- El servicio pidió esperar: nadie consulta hasta entonces.
create function public.consulta_dni_pausa(p_segundos int) returns void language sql security definer set search_path = '' as $$
  update private.consulta_dni_turno set pausa_hasta = greatest(pausa_hasta, clock_timestamp() + make_interval(secs => least(86400, greatest(1, p_segundos))))
$$;

revoke all on function public.consulta_dni_turno(), public.consulta_dni_pausa(int) from public, anon, authenticated;
grant execute on function public.consulta_dni_turno(), public.consulta_dni_pausa(int) to service_role;
