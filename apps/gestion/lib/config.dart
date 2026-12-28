class Config {
  static const url = String.fromEnvironment('SUPABASE_URL', defaultValue: 'http://127.0.0.1:54321');
  static const clave = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Dónde está publicada la web de las tiendas (termina en "/").
  static const tiendaWeb = String.fromEnvironment('TIENDA_WEB', defaultValue: 'http://127.0.0.1:8080/tienda/');

  /// Igual que en la web de las tiendas: direcciones sin "#".
  static const rutasLimpias = bool.fromEnvironment('RUTAS_LIMPIAS');
}
