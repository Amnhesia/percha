import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

Future<void>? _cargando;
Future<void> _cargar() {
  if (globalContext.has('CulqiCheckout')) return Future.value();
  return _cargando ??= () {
    final c = Completer<void>(), s = web.HTMLScriptElement()..src = 'https://js.culqi.com/checkout-js';
    s.onload = ((web.Event _) => c.complete()).toJS;
    s.onerror = ((JSAny? _) { _cargando = null; if (!c.isCompleted) c.completeError(Exception('No se pudo abrir el pago con tarjeta. Revisa tu conexión')); }).toJS;
    web.document.head!.append(s);
    return c.future;
  }();
}

/// Abre la ventana de Culqi, donde el cliente escribe su tarjeta. Percha nunca la ve: solo recibe un código de un solo uso.
Future<String?> tokenTarjeta({required String llave, required int centimos, required String correo, required String titulo}) async {
  await _cargar();
  final c = Completer<String?>();
  final config = {
    'settings': {'title': titulo, 'currency': 'PEN', 'amount': centimos}, 'client': {'email': correo},
    'options': {'lang': 'auto', 'installments': false, 'modal': true, 'paymentMethods': {'tarjeta': true, 'yape': false, 'billetera': false, 'bancaMovil': false, 'agente': false, 'cuotealo': false}, 'paymentMethodsSort': ['tarjeta']},
    'appearance': {'theme': 'default', 'menuType': 'sidebar', 'buttonCardPayText': 'Pagar'},
  }.jsify();
  final culqi = (globalContext['CulqiCheckout'] as JSFunction).callAsConstructor<JSObject>(llave.toJS, config);
  culqi['culqi'] = (() {
    final token = culqi['token'], error = culqi['error'];
    if (token != null && token.isA<JSObject>()) {
      culqi.callMethod<JSAny?>('close'.toJS);
      if (!c.isCompleted) c.complete('${(token as JSObject)['id']?.dartify()}');
    } else if (error != null && error.isA<JSObject>()) {
      if (!c.isCompleted) c.completeError(Exception('${(error as JSObject)['user_message']?.dartify() ?? 'Culqi no aceptó la tarjeta'}'));
    }
  }).toJS;
  culqi.callMethod<JSAny?>('open'.toJS);
  // Si cierra la ventana sin pagar, Culqi no avisa.
  return c.future.timeout(const Duration(minutes: 10), onTimeout: () => null);
}
