class Config {
  static const url = String.fromEnvironment('SUPABASE_URL', defaultValue: 'http://127.0.0.1:54321');
  static const clave = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Si se compila para una sola tienda, su dirección (por ejemplo "retama"); así la web vive en la raíz del dominio.
  static const tienda = String.fromEnvironment('TIENDA');

  /// Direcciones sin "#". Necesita que el servidor devuelva index.html en cualquier ruta (Cloudflare sí; GitHub Pages no).
  static const rutasLimpias = bool.fromEnvironment('RUTAS_LIMPIAS');
}
