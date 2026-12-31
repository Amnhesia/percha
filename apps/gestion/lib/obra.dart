/// La web en construcción: diseño, página abierta, cuadro elegido, deshacer y guardado automático del borrador.
library;

import 'dart:async';

import 'package:comun/comun.dart';
import 'package:flutter/foundation.dart';

import 'servidor.dart';

class Obra extends ChangeNotifier {
  Obra(this._diseno, {required this.guardar, this.espera = const Duration(milliseconds: 1200)}) : _guardada = _diseno.huella;
  final Future<void> Function(Mapa borrador) guardar;
  final Duration espera;
  Diseno _diseno;
  String _guardada;
  final _atras = <Diseno>[], _adelante = <Diseno>[];
  String _pagina = 'inicio', _grupo = '';
  String? _elegido;
  DateTime _ultimo = DateTime(2000);
  Timer? _reloj;
  bool guardando = false;
  String? error;

  Diseno get diseno => _diseno;
  Pagina get pagina => _diseno.pagina(_pagina) ?? _diseno.inicio;
  List<Bloque> get bloques => pagina.bloques;
  Bloque? get elegido => bloques.where((b) => b.id == _elegido).firstOrNull;
  bool get puedeDeshacer => _atras.isNotEmpty;
  bool get puedeRehacer => _adelante.isNotEmpty;
  bool get sinGuardar => _diseno.huella != _guardada;

  void elegir(String? id) {
    if (_elegido == id) return;
    _elegido = id;
    notifyListeners();
  }

  void abrirPagina(String id) {
    _pagina = id;
    _elegido = null;
    notifyListeners();
  }

  /// [grupo] junta cambios seguidos del mismo control (escribir, arrastrar) en un solo paso de deshacer.
  void cambiar(Diseno n, {String grupo = ''}) {
    if (n.huella == _diseno.huella) return;
    final ahora = DateTime.now(), sigue = grupo.isNotEmpty && grupo == _grupo && ahora.difference(_ultimo) < const Duration(milliseconds: 1500);
    if (!sigue) {
      _atras.add(_diseno);
      if (_atras.length > 80) _atras.removeAt(0);
    }
    _adelante.clear();
    _grupo = grupo;
    _ultimo = ahora;
    _diseno = n;
    _programar();
    notifyListeners();
  }

  void _ir(List<Diseno> de, List<Diseno> a) {
    if (de.isEmpty) return;
    a.add(_diseno);
    _diseno = de.removeLast();
    _grupo = '';
    if (_diseno.pagina(_pagina) == null) _pagina = 'inicio';
    _programar();
    notifyListeners();
  }

  void deshacer() => _ir(_atras, _adelante);
  void rehacer() => _ir(_adelante, _atras);

  // ---------- Cuadros ----------
  void _poner(List<Bloque> l, {String grupo = ''}) => cambiar(_diseno.conPagina(pagina.con(bloques: l)), grupo: grupo);

  void agregar(String tipo, {String? junto, bool despues = true}) {
    final b = tipoBloque(tipo).crear(), l = [...bloques], i = l.indexWhere((x) => x.id == (junto ?? _elegido));
    l.insert(i < 0 ? l.length : i + (despues ? 1 : 0), b);
    _elegido = b.id;
    _poner(l);
  }

  void mover(String id, String destino, {required bool despues}) {
    _elegido = id;
    final l = moverBloque(bloques, id, destino, despues: despues);
    identical(l, bloques) ? notifyListeners() : _poner(l);
  }

  void alFinal(String id) {
    if (bloques.isNotEmpty && bloques.last.id != id) mover(id, bloques.last.id, despues: true);
  }

  void correr(String id, int pasos) {
    final i = bloques.indexWhere((b) => b.id == id), j = i + pasos;
    if (i < 0 || j < 0 || j >= bloques.length) return;
    mover(id, bloques[j].id, despues: pasos > 0);
  }

  void duplicar(String id) {
    final i = bloques.indexWhere((b) => b.id == id);
    if (i < 0) return;
    final c = bloques[i].copia();
    _elegido = c.id;
    _poner([...bloques]..insert(i + 1, c));
  }

  void quitar(String id) {
    _elegido = null;
    _poner([for (final b in bloques) if (b.id != id) b]);
  }

  void ancho(String id, int columnas) => _poner([for (final b in bloques) b.id == id ? b.con(ancho: columnas) : b], grupo: 'ancho$id');
  void opcion(String id, String clave, Object? valor) => _poner([for (final b in bloques) b.id == id ? b.con(p: {clave: valor}) : b], grupo: '$id/$clave');

  // ---------- Páginas y estilo ----------
  void agregarPagina(String titulo) {
    final p = Pagina(id: nuevoId(), titulo: titulo, bloques: [Bloque.nuevo('titulo', p: {'texto': titulo, 'talla': 'L'})]);
    cambiar(_diseno.con(paginas: [..._diseno.paginas, p]));
    abrirPagina(p.id);
  }

  void quitarPagina(String id) {
    if (id == 'inicio') return;
    if (_pagina == id) _pagina = 'inicio';
    cambiar(_diseno.con(paginas: [for (final p in _diseno.paginas) if (p.id != id) p]));
  }

  void tema(Mapa cambios, {String grupo = 'tema'}) => cambiar(_diseno.con(tema: _diseno.tema.con(cambios)), grupo: grupo + cambios.keys.join());

  /// Cambia de plantilla. Con [conservar] solo cambia el estilo y deja los cuadros como están.
  void plantilla(Diseno n, {bool conservar = false}) {
    _pagina = 'inicio';
    _elegido = null;
    cambiar(conservar ? Diseno(plantilla: n.plantilla, tema: n.tema, anuncio: _diseno.anuncio, encabezado: n.encabezado, menu: _menuDe(n), paginas: _diseno.paginas) : n);
  }

  /// El menú de la plantilla, sin enlaces a páginas que esta web no tiene.
  MenuWeb _menuDe(Diseno n) {
    bool hay(String a) => !a.startsWith('pagina:') || _diseno.pagina(a.substring(7)) != null;
    return n.menu.con({'items': _diseno.menu.items, if (!hay(n.menu.accion)) ...{'boton': _diseno.menu.boton, 'accion': _diseno.menu.accion}});
  }

  // ---------- Guardado ----------
  void _programar() {
    _reloj?.cancel();
    _reloj = Timer(espera, () => guardarYa());
  }

  /// Guarda lo pendiente. Devuelve false si no se pudo.
  Future<bool> guardarYa() async {
    _reloj?.cancel();
    while (guardando) {
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
    if (!sinGuardar) return true;
    final d = _diseno;
    guardando = true;
    notifyListeners();
    try {
      await guardar(d.aMapa());
      _guardada = d.huella;
      error = null;
    } on ErrorServidor catch (e) {
      error = e.mensaje;
    }
    guardando = false;
    if (!_cerrada) notifyListeners();
    if (error == null && sinGuardar) _programar();
    return error == null;
  }

  bool _cerrada = false;
  @override
  void dispose() {
    _cerrada = true;
    _reloj?.cancel();
    super.dispose();
  }
}
