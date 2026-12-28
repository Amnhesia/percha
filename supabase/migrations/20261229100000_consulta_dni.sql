-- =====================================================================
-- Percha · turno para consultar DNI en datos.org.pe
-- Protección propia: 2 consultas cada 10 segundos entre todas las tiendas (no es un límite publicado por el servicio).
-- Si ROM Systems consulta el mismo servicio desde esta base, Percha solo usa los turnos que él deja libres y respeta sus
-- pausas. Nunca escribe en su control, así que ROM Systems no espera por Percha.
-- (El "where id" es necesario: la API de Supabase rechaza un update sin where.)
-- No guarda documentos, tiendas ni resultados.
-- =====================================================================
create table percha_privado.consulta_dni_turno (
  id boolean primary key default true check (id),
  intentos timestamptz[] not null default '{}',
  pausa_hasta timestamptz not null default '-infinity'
);
insert into percha_privado.consulta_dni_turno default values;

-- Pide turno. Devuelve 0 si puede consultar ya, o cuántos milisegundos faltan.
create function percha.consulta_dni_turno() returns int language plpgsql security definer set search_path = '' as $$
declare v_intentos timestamptz[]; v_pausa timestamptz; v_ahora timestamptz; v_libre timestamptz; v_otros timestamptz[]; v_otra_pausa timestamptz; v_todos timestamptz[];
begin
  select intentos, pausa_hasta into v_intentos, v_pausa from percha_privado.consulta_dni_turno where id for update;
  if to_regclass('public.consultas_datos_org_pe_control') is not null then
    execute 'select intentos, pausa_hasta from public.consultas_datos_org_pe_control where proveedor = $1' into v_otros, v_otra_pausa using 'datos_org_pe';
  end if;
  v_ahora := clock_timestamp();
  select coalesce(array_agg(t order by t), '{}') into v_intentos from unnest(v_intentos) t where t > v_ahora - interval '10 seconds';
  select coalesce(array_agg(t order by t), '{}') into v_todos from unnest(v_intentos || coalesce(v_otros, '{}')) t where t > v_ahora - interval '10 seconds';
  v_libre := greatest(v_pausa, coalesce(v_otra_pausa, '-infinity'),
    case when cardinality(v_todos) >= 2 then v_todos[cardinality(v_todos) - 1] + interval '10 seconds' else '-infinity' end);
  if v_libre > v_ahora then
    return least(86400000, greatest(1, ceil(extract(epoch from v_libre - v_ahora) * 1000)))::int;
  end if;
  update percha_privado.consulta_dni_turno set intentos = v_intentos || v_ahora where id;
  return 0;
end $$;

-- El servicio pidió esperar: nadie consulta hasta entonces.
create function percha.consulta_dni_pausa(p_segundos int) returns void language sql security definer set search_path = '' as $$
  update percha_privado.consulta_dni_turno set pausa_hasta = greatest(pausa_hasta, clock_timestamp() + make_interval(secs => least(86400, greatest(1, p_segundos)))) where id
$$;

revoke all on function percha.consulta_dni_turno(), percha.consulta_dni_pausa(int) from public, anon, authenticated;
grant execute on function percha.consulta_dni_turno(), percha.consulta_dni_pausa(int) to service_role;
