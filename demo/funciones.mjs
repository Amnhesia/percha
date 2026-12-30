// Las funciones del servidor, sin cambios: aquí solo se les da lo que esperan de Deno.
import './deno.mjs';
import '../supabase/functions/percha-sunat/index.ts';
import '../supabase/functions/percha-equipo/index.ts';
import '../supabase/functions/percha-archivo-cpe/index.ts';
import '../supabase/functions/percha-consulta-documento/index.ts';
import '../supabase/functions/percha-acceso/index.ts';
import '../supabase/functions/percha-culqi/index.ts';
import '../supabase/functions/percha-agencias/index.ts';
import '../supabase/functions/percha-rastreo/index.ts';

const [sunat, equipo, archivo, consulta, acceso, culqi, agencias, rastreo] = globalThis.Deno.registro;
export default { 'percha-sunat': sunat, 'percha-equipo': equipo, 'percha-archivo-cpe': archivo, 'percha-consulta-documento': consulta, 'percha-acceso': acceso, 'percha-culqi': culqi, 'percha-agencias': agencias, 'percha-rastreo': rastreo };
