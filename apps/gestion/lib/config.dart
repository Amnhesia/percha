class Config {
  /// La demostración trae su propio servidor dentro del navegador (carpeta demo/), al lado de las dos webs.
  static const demo = bool.fromEnvironment('DEMO');
  static const _url = String.fromEnvironment('SUPABASE_URL', defaultValue: 'http://127.0.0.1:54321');
  static final url = demo ? '${Uri.base.resolve('../demo')}' : _url;
  static const clave = demo ? 'demo' : String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Dónde está publicada la web de las tiendas (termina en "/").
  static const _tiendaWeb = String.fromEnvironment('TIENDA_WEB', defaultValue: 'http://127.0.0.1:8080/tienda/');
  static final tiendaWeb = demo ? '${Uri.base.resolve('../tienda/')}' : _tiendaWeb;

  /// Número de la publicación. Cada una es mayor que la anterior; 0 si se compiló a mano.
  static const compilacion = int.fromEnvironment('COMPILACION');

  /// Igual que en la web de las tiendas: direcciones sin "#".
  static const rutasLimpias = bool.fromEnvironment('RUTAS_LIMPIAS');
}
