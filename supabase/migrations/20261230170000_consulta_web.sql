-- =====================================================================
-- Percha · en la web de la tienda, el comprador escribe su DNI o RUC y se llenan sus datos
-- La consulta no pide sesión, así que tiene tope por visitante y por tienda: no debe servir para averiguar nombres en masa.
-- Del visitante solo queda una huella que cambia cada día, y se borra en 24 horas. El documento consultado no se guarda.
-- =====================================================================
create table percha_privado.consulta_web (
  id bigint generated always as identity primary key,
  tienda_id uuid not null references percha.tiendas (id) on delete cascade,
  quien text not null check (length(quien) between 1 and 64),
  dni boolean not null,
  cuando timestamptz not null default clock_timestamp()
);
create index consulta_web_quien on percha_privado.consulta_web (quien, cuando);
create index consulta_web_tienda on percha_privado.consulta_web (tienda_id, cuando);

-- 'si' = puede consultar; 'padron' = solo el padrón de SUNAT; 'espera' = llegó al tope; 'cerrada' = la tienda no está en línea.
create function percha.consulta_web_turno(p_clave text, p_quien text, p_dni boolean) returns text language plpgsql security definer set search_path = '' as $$
declare v_tienda uuid; v_ahora timestamptz; v_id bigint;
begin
  select t.id into v_tienda from percha_privado.tienda_en_linea(p_clave) t;
  if v_tienda is null then return 'cerrada'; end if;
  perform pg_advisory_xact_lock(hashtext('percha.consulta_web'));
  v_ahora := clock_timestamp();
  delete from percha_privado.consulta_web where cuando < v_ahora - interval '1 day';
  if (select count(*) from percha_privado.consulta_web where quien = p_quien and cuando > v_ahora - interval '10 minutes') >= 8
     or (select count(*) from percha_privado.consulta_web where quien = p_quien) >= 40
     or (select count(*) from percha_privado.consulta_web where tienda_id = v_tienda and cuando > v_ahora - interval '1 hour') >= 90 then
    return 'espera';
  end if;
  insert into percha_privado.consulta_web (tienda_id, quien, dni, cuando) values (v_tienda, p_quien, p_dni, v_ahora) returning id into v_id;
  -- El servicio de DNI admite 2 consultas cada 10 segundos: la web usa una, y la otra queda para quien vende en el mostrador.
  if p_dni and exists (select 1 from percha_privado.consulta_web where dni and id <> v_id and cuando > v_ahora - interval '10 seconds') then return 'padron'; end if;
  return 'si';
end $$;
revoke all on function percha.consulta_web_turno(text, text, boolean) from public, anon, authenticated;
grant execute on function percha.consulta_web_turno(text, text, boolean) to service_role;
