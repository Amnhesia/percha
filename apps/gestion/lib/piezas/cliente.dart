/// Documento y nombre del cliente. Con 8 u 11 dígitos busca solo; si no lo encuentra, se escribe a mano.
library;

import 'package:comun/comun.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../servidor.dart';
import '../sesion.dart';
import '../tema.dart';
import 'comunes.dart';

/// Consulta oficial de RUC, para revisar a mano.
const consultaRucSunat = 'https://e-consultaruc.sunat.gob.pe/cl-ti-itmrconsruc/FrameCriterioBusquedaWeb.jsp';

class CamposCliente extends StatefulWidget {
  const CamposCliente({super.key, required this.inicial, required this.alCambiar, this.soloRuc = false, this.opcional = true, this.conContacto = false, this.buscarAlAbrir = false, this.empresa = false});
  final Mapa inicial;
  final ValueChanged<Mapa> alCambiar;

  /// Factura: solo RUC.
  final bool soloRuc, opcional, conContacto;

  /// Es la empresa de transporte de una guía, no un cliente: su dirección no hace falta.
  final bool empresa;

  /// El documento ya viene escrito (un pedido de la web): se completan los datos sin tener que tocarlo.
  final bool buscarAlAbrir;
  @override
  State<CamposCliente> createState() => _CamposClienteState();
}

class _CamposClienteState extends State<CamposCliente> {
  late String tipo = widget.soloRuc ? '6' : ('${widget.inicial['tipo_doc'] ?? '0'}' == '0' ? '1' : '${widget.inicial['tipo_doc']}');
  late final num = TextEditingController(text: widget.inicial['tipo_doc'] == '0' || (widget.soloRuc && widget.inicial['tipo_doc'] != '6') ? '' : widget.inicial['num_doc'] as String? ?? '');
  late final nom = TextEditingController(text: widget.soloRuc && widget.inicial['tipo_doc'] != '6' ? '' : widget.inicial['nombre'] as String? ?? '');
  late final dir = TextEditingController(text: widget.inicial['direccion'] as String? ?? '');
  late final tel = TextEditingController(text: widget.inicial['telefono'] as String? ?? '');
  late final cor = TextEditingController(text: widget.inicial['correo'] as String? ?? '');
  String nota = '';
  bool buscando = false, avisoMalo = false, reintentar = false, verSunat = false;
  int _n = 0;

  /// Lo que se llenó solo, por campo. Si cambia el documento y nadie lo corrigió a mano, se retira: es de otra persona.
  final _puesto = <TextEditingController, String>{};
  void _poner(TextEditingController c, Object? v) { if (v != null && '$v'.isNotEmpty) { c.text = '$v'; _puesto[c] = c.text; } }
  void _retirar() { _puesto.forEach((c, v) { if (c.text == v) c.clear(); }); _puesto.clear(); }

  @override
  void initState() {
    super.initState();
    if (widget.buscarAlAbrir) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted && num.text.length == (tipo == '6' ? 11 : 8)) _documento(num.text); });
  }

  void _emitir() {
    final n = num.text.trim();
    widget.alCambiar({'tipo_doc': n.isEmpty ? '0' : tipo, 'num_doc': n, 'nombre': nom.text.trim(), 'direccion': dir.text.trim(), 'telefono': tel.text.trim(), 'correo': cor.text.trim()});
  }

  Future<void> _documento(String v) async {
    // Un RUC pegado o escrito en el campo de DNI cambia solo el tipo.
    if (tipo == '1' && v.length == 11 && rucValido(v)) setState(() => tipo = '6');
    _retirar();
    _emitir();
    final yo = ++_n, largo = tipo == '6' ? 11 : 8;
    if (tipo != '1' && tipo != '6') return;
    if (v.length != largo) {
      return setState(() {
        buscando = avisoMalo = reintentar = verSunat = false;
        nota = tipo == '6' && rucPorCompletar(v) != null ? 'Falta el último dígito del RUC' : v.length > largo ? 'El DNI tiene 8 dígitos y el RUC, 11' : faltanDigitos(v, largo);
      });
    }
    if (tipo == '6' && !rucValido(v)) return setState(() { nota = 'Ese RUC no existe: revisa los números'; avisoMalo = true; buscando = reintentar = verSunat = false; });
    setState(() { buscando = true; nota = 'Buscando'; avisoMalo = reintentar = verSunat = false; });
    final s = Alcance.leer(context);
    // Quien escribe un RUC en este campo pasa por 8 dígitos: se espera un momento para no buscar el DNI de otra persona.
    if (tipo == '1') { await Future<void>.delayed(const Duration(milliseconds: 500)); if (!mounted || yo != _n) return; }
    Mapa r;
    try {
      r = await s.s.funcion('consulta-documento', {'tienda_id': s.id, 'tipo': tipo == '6' ? 'ruc' : 'dni', 'numero': v});
    } on ErrorServidor catch (e) {
      r = {'mensaje': e.mensaje, 'reintentar': true};
    }
    if (!mounted || yo != _n) return;
    setState(() {
      buscando = false;
      avisoMalo = false;
      if (r['nombre'] != null) {
        _poner(nom, r['nombre']);
        _poner(dir, r['direccion']);
        _poner(tel, r['telefono']);
        _poner(cor, r['correo']);
        final mal = r['estado'] != null && r['estado'] != 'ACTIVO' || r['condicion'] != null && r['condicion'] != 'HABIDO';
        avisoMalo = mal;
        nota = switch (r['fuente']) {
          'clientes' => 'Ya es cliente de la tienda',
          'dni' => 'Nombre encontrado por el DNI. Confírmalo con el cliente.',
          _ when mal => 'En SUNAT figura ${r['estado']} y ${r['condicion']}. Revísalo antes de emitir una factura.',
          _ when tipo == '6' && r['direccion'] == null => 'Encontrado en SUNAT, que no publica la dirección de este RUC: escríbela a mano.',
          _ => 'Encontrado en SUNAT',
        };
      } else {
        nota = Config.demo && tipo == '1' ? 'En la demostración solo se encuentra a personas con RUC. Escribe el nombre a mano.' : '${r['mensaje'] ?? 'Escribe el nombre a mano'}';
        reintentar = r['reintentar'] == true && !(Config.demo && tipo == '1');
        verSunat = tipo == '6';
      }
    });
    _emitir();
  }

  @override
  void didUpdateWidget(CamposCliente v) {
    super.didUpdateWidget(v);
    if (widget.soloRuc && !v.soloRuc && tipo != '6') {
      tipo = '6';
      num.clear();
      nom.clear();
      nota = '';
      WidgetsBinding.instance.addPostFrameCallback((_) => _emitir());
    } else if (!widget.soloRuc && v.soloRuc && num.text.isEmpty) {
      tipo = '1';
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (!widget.soloRuc) ...[
        SizedBox(width: 118, child: Elegir('Documento', tipo, const {'1': 'DNI', '6': 'RUC', '4': 'Carné ext.', '7': 'Pasaporte'}, (v) { setState(() { tipo = v!; nota = ''; reintentar = verSunat = false; }); _documento(num.text); })), const SizedBox(width: 10),
      ],
      Expanded(child: TextField(controller: num, keyboardType: tipo == '1' || tipo == '6' ? TextInputType.number : TextInputType.text, onChanged: _documento,
        inputFormatters: [if (tipo == '1' || tipo == '6') FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(tipo == '1' || tipo == '6' ? 11 : 12)],
        decoration: InputDecoration(labelText: widget.empresa ? 'RUC de la empresa' : widget.soloRuc ? 'RUC del cliente' : (widget.opcional ? 'Número (opcional)' : 'Número'), suffixIcon: buscando ? const Esperando() : null))),
    ]),
    if (nota.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(4, 6, 4, 0), child: Semantics(liveRegion: true, child: Text(nota, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: avisoMalo ? Tinte.mal : Tinte.tenue)))),
    if (reintentar || verSunat || (tipo == '6' && rucPorCompletar(num.text) != null)) Wrap(children: [
      if (tipo == '6' && rucPorCompletar(num.text) != null) TextButton(onPressed: () { num.text = rucPorCompletar(num.text)!; _documento(num.text); }, child: Text('Completar con ${ultimoDigitoRuc(num.text)}')),
      if (reintentar) TextButton(onPressed: () => _documento(num.text), child: const Text('Buscar otra vez')),
      if (verSunat) TextButton(onPressed: () => Alcance.leer(context).abrir(Uri.parse(consultaRucSunat)), child: const Text('Ver en SUNAT')),
    ]),
    if (num.text.isNotEmpty || !widget.opcional) ...[
      const SizedBox(height: 10),
      CampoTexto(tipo == '6' ? 'Razón social o nombre' : 'Nombre completo', nom, max: 200, alCambiar: (_) => _emitir()),
      if (!widget.empresa && (tipo == '6' || widget.conContacto)) ...[const SizedBox(height: 10), CampoTexto('Dirección', dir, max: 200, alCambiar: (_) => _emitir())],
      if (widget.conContacto) ...[const SizedBox(height: 10), Campos([CampoTexto('Celular', tel, teclado: TextInputType.phone, max: 20, alCambiar: (_) => _emitir()), CampoTexto('Correo', cor, teclado: TextInputType.emailAddress, max: 120, alCambiar: (_) => _emitir())], minimo: 180)],
    ],
  ]);
}
