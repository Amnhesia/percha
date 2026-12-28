// Las funciones del servidor, sin cambios: aquí solo se les da lo que esperan de Deno.
import './deno.mjs';
import '../supabase/functions/sunat/index.ts';
import '../supabase/functions/equipo/index.ts';
import '../supabase/functions/archivo-cpe/index.ts';
import '../supabase/functions/consulta-documento/index.ts';

const [sunat, equipo, archivo, consulta] = globalThis.Deno.registro;
export default { sunat, equipo, 'archivo-cpe': archivo, 'consulta-documento': consulta };
