class Config {
  /// La demostración trae su propio servidor dentro del navegador (carpeta demo/), al lado de las dos webs.
  static const demo = bool.fromEnvironment('DEMO');
  static const _url = String.fromEnvironment('SUPABASE_URL', defaultValue: 'http://127.0.0.1:54321');
  static final url = demo ? '${Uri.base.resolve('../demo')}' : _url;
  static const clave = demo ? 'demo' : String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Si se compila para una sola tienda, su dirección (por ejemplo "retama"); así la web vive en la raíz del dominio.
  static const tienda = String.fromEnvironment('TIENDA');

  /// Hay páginas armadas para WhatsApp y Google en /t/ (herramientas/compartir.mjs).
  static const compartir = bool.fromEnvironment('COMPARTIR');

  /// Direcciones sin "#". Necesita que el servidor devuelva index.html en cualquier ruta (Cloudflare sí; GitHub Pages no).
  static const rutasLimpias = bool.fromEnvironment('RUTAS_LIMPIAS');
}
