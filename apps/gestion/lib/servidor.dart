/// Todo lo que la gestión le pide al servidor pasa por aquí. Las pruebas usan un servidor simulado.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:comun/comun.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ErrorServidor implements Exception {
  ErrorServidor(this.mensaje, [this.pista]) : sinRed = false;
  ErrorServidor.sinRed([this.mensaje = 'No hay conexión. Revisa tu internet e intenta de nuevo.']) : pista = null, sinRed = true;
  final String mensaje;

  /// No se llegó al servidor, o no respondió: no se sabe si alcanzó a hacer lo que se pidió.
  final bool sinRed;

  /// Qué falta resolver, si el servidor lo indicó: caja, stock, pago, cliente, descuento, gestion, web.
  final String? pista;
  @override
  String toString() => mensaje;
}

abstract class Servidor {
  String? get usuario;
  String? get correo;
  Stream<bool> get cambios;
  Future<void> entrar(String correo, String clave);
  Future<void> salir();
  Future<void> cambiarMiClave(String nueva);
  Future<Object?> rpc(String funcion, [Mapa datos = const {}]);

  /// Lee filas. [filtros] usa los operadores de PostgREST: ('fecha_emision', 'gte', '2026-12-01').
  Future<List<Mapa>> leer(String tabla, {String campos = '*', Map<String, Object?> iguales = const {}, List<(String, String, Object?)> filtros = const [], String? o, String? orden, bool desc = false, int? limite, int desde = 0});
  Future<Mapa> insertar(String tabla, Mapa fila);
  Future<void> actualizar(String tabla, Mapa cambios, Map<String, Object> donde);
  Future<void> borrar(String tabla, Map<String, Object> donde);
  Future<Mapa> funcion(String nombre, Mapa cuerpo);
  Future<void> subir(String ruta, Uint8List bytes, String tipo);
  Future<void> borrarArchivos(List<String> rutas, {bool videos = false});
  Future<List<String>> archivos(String carpeta, {bool videos = false});

  /// Avisa cuando entra o cambia un pedido de la tienda. Devuelve cómo dejar de escuchar.
  void Function() escucharPedidos(String tienda, void Function(bool nuevo) alCambiar);
}

String _mensaje(String m) {
  if (m.contains('duplicate key')) return 'Ya existe un registro con esos datos.';
  if (m.contains('violates check constraint')) return 'Revisa los datos: hay uno que no tiene el formato esperado.';
  if (m.contains('row-level security') || m.contains('permission denied')) return 'No tienes permiso para hacer esto, o la tienda está suspendida.';
  if (m.contains('violates foreign key')) return 'No se puede: hay información que depende de este registro.';
  if (m.contains('JWT expired')) return 'Tu sesión venció. Vuelve a entrar.';
  return m;
}

/// Con qué se desempata cada tabla. Las prendas, igual que en la web pública: así el constructor muestra el mismo orden.
const _desempate = {'prendas': 'codigo', 'clientes': 'id', 'comprobantes': 'id', 'pedidos': 'id', 'avisos_envio': 'id', 'movimientos_stock': 'id', 'caja_movimientos': 'id', 'ingresos': 'id', 'reclamos': 'id'};

class ServidorSupabase implements Servidor {
  ServidorSupabase(this.db);
  final SupabaseClient db;

  Future<T> _intentar<T>(Future<T> Function() f) async {
    try {
      return await f().timeout(const Duration(seconds: 90));
    } on ErrorServidor {
      rethrow;
    } on PostgrestException catch (e) {
      throw ErrorServidor(_mensaje(e.message), e.hint);
    } on AuthRetryableFetchException {
      throw ErrorServidor.sinRed();
    } on AuthException catch (e) {
      throw ErrorServidor(switch (e.code) {
        'invalid_credentials' => 'El correo o la contraseña no coinciden.',
        'weak_password' => 'La contraseña debe tener al menos 8 caracteres.',
        'same_password' => 'Escribe una contraseña distinta a la actual.',
        'over_request_rate_limit' => 'Demasiados intentos. Espera un minuto y vuelve a probar.',
        'user_banned' => 'Este acceso está desactivado.',
        _ => 'No se pudo entrar: ${e.message}',
      });
    } on StorageException catch (e) {
      throw ErrorServidor(e.message.contains('size') ? 'La imagen pesa demasiado.' : 'No se pudo guardar la imagen: ${_mensaje(e.message)}');
    } on FunctionException catch (e) {
      final d = e.details;
      throw ErrorServidor(d is Map && d['error'] is String ? d['error'] as String : 'El servicio no respondió. Intenta de nuevo.');
    } on TimeoutException {
      throw ErrorServidor.sinRed('El servidor tardó demasiado. Intenta de nuevo.');
    } catch (e) {
      final t = '$e';
      throw t.contains('ClientException') || t.contains('Failed to fetch') || t.contains('SocketException') || t.contains('XMLHttpRequest') ? ErrorServidor.sinRed() : ErrorServidor(t);
    }
  }

  @override
  String? get usuario => db.auth.currentUser?.id;
  @override
  String? get correo => db.auth.currentUser?.email;
  @override
  Stream<bool> get cambios => db.auth.onAuthStateChange.map((e) => e.session != null);
  @override
  Future<void> entrar(String correo, String clave) => _intentar(() => db.auth.signInWithPassword(email: correo.trim().toLowerCase(), password: clave));
  @override
  Future<void> salir() => _intentar(() => db.auth.signOut(scope: SignOutScope.local));
  @override
  Future<void> cambiarMiClave(String nueva) => _intentar(() => db.auth.updateUser(UserAttributes(password: nueva)));
  @override
  Future<Object?> rpc(String funcion, [Mapa datos = const {}]) => _intentar(() async => await db.rpc<Object?>(funcion, params: datos));

  @override
  Future<List<Mapa>> leer(String tabla, {String campos = '*', Map<String, Object?> iguales = const {}, List<(String, String, Object?)> filtros = const [], String? o, String? orden, bool desc = false, int? limite, int desde = 0}) => _intentar(() async {
    final todo = <Mapa>[];
    while (true) {
      var q = db.from(tabla).select(campos);
      for (final e in iguales.entries) {
        q = e.value == null ? q.isFilter(e.key, null) : q.eq(e.key, e.value!);
      }
      for (final (c, op, v) in filtros) {
        q = q.filter(c, op, v);
      }
      if (o != null) q = q.or(o);
      PostgrestTransformBuilder<PostgrestList> t = q;
      if (orden != null) t = t.order(orden, ascending: !desc);
      // Desempate fijo: sin él, al leer por partes se podría repetir o saltar una fila.
      if (orden != null && orden != _desempate[tabla] && _desempate[tabla] != null) t = t.order(_desempate[tabla]!, ascending: true);
      final n = limite == null ? 1000 : (limite - todo.length).clamp(1, 1000), i = desde + todo.length;
      final r = await t.range(i, i + n - 1);
      todo.addAll(listaDe(r));
      if (r.length < n || (limite != null && todo.length >= limite)) return todo;
    }
  });

  @override
  Future<Mapa> insertar(String tabla, Mapa fila) => _intentar(() async => await db.from(tabla).insert(fila).select().single());
  @override
  Future<void> actualizar(String tabla, Mapa cambios, Map<String, Object> donde) => _intentar(() async {
    final r = await db.from(tabla).update(cambios).match(donde).select(donde.keys.first);
    if (r.isEmpty) throw ErrorServidor('No se guardó: no tienes permiso o la tienda está suspendida.');
  });
  @override
  Future<void> borrar(String tabla, Map<String, Object> donde) => _intentar(() async {
    final r = await db.from(tabla).delete().match(donde).select(donde.keys.first);
    if (r.isEmpty) throw ErrorServidor('No se borró: no tienes permiso o ya no existe.');
  });
  @override
  Future<Mapa> funcion(String nombre, Mapa cuerpo) => _intentar(() async => Mapa.from((await db.functions.invoke('percha-$nombre', body: cuerpo)).data as Map));
  @override
  Future<void> subir(String ruta, Uint8List bytes, String tipo) =>
      _intentar(() => db.storage.from(_almacen(tipo.startsWith('video/'))).uploadBinary(ruta, bytes, fileOptions: FileOptions(contentType: tipo, cacheControl: '31536000')));
  @override
  Future<void> borrarArchivos(List<String> rutas, {bool videos = false}) => _intentar(() => db.storage.from(_almacen(videos)).remove(rutas));
  static String _almacen(bool videos) => videos ? 'percha-videos' : 'percha-tiendas';
  @override
  Future<List<String>> archivos(String carpeta, {bool videos = false}) => _intentar(() async => [
    for (final f in await db.storage.from(_almacen(videos)).list(path: carpeta, searchOptions: const SearchOptions(limit: 500, sortBy: SortBy(column: 'created_at', order: 'desc'))))
      if (f.id != null) '$carpeta/${f.name}',
  ]);

  @override
  void Function() escucharPedidos(String tienda, void Function(bool nuevo) alCambiar) {
    final canal = db.channel('pedidos_$tienda').onPostgresChanges(event: PostgresChangeEvent.all, schema: 'percha', table: 'pedidos',
      filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'tienda_id', value: tienda), callback: (p) => alCambiar(p.eventType == PostgresChangeEvent.insert)).subscribe();
    return () => db.removeChannel(canal);
  }
}
