import 'dart:js_interop';

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

class MarcoMapa extends StatefulWidget {
  const MarcoMapa({super.key, required this.url, required this.titulo, required this.interactivo});
  final String url, titulo;
  final bool interactivo;
  @override
  State<MarcoMapa> createState() => _MarcoMapaState();
}

class _MarcoMapaState extends State<MarcoMapa> {
  web.HTMLIFrameElement? _marco;
  web.HTMLElement? _caja, _aviso;
  late final JSFunction _fuera = ((web.Event e) { if (!(_caja?.contains(e.target as web.Node?) ?? false)) _mover(false); }).toJS;

  /// Mientras no se toca, la rueda y el dedo siguen bajando la página en vez de mover el mapa.
  void _mover(bool si) {
    _marco?.style.pointerEvents = si ? 'auto' : 'none';
    _aviso?.style.display = si || !widget.interactivo ? 'none' : 'block';
  }

  void _armar(Object e) {
    final caja = _caja = e as web.HTMLElement;
    caja.style.cssText = 'position:relative;width:100%;height:100%;overflow:hidden;background:#E5EAE7;cursor:${widget.interactivo ? 'pointer' : 'inherit'}';
    final marco = _marco = web.HTMLIFrameElement()..src = widget.url..title = widget.titulo..loading = 'lazy'..referrerPolicy = 'no-referrer-when-downgrade'..allowFullscreen = true;
    marco.style.cssText = 'position:absolute;inset:0;width:100%;height:100%;border:0;pointer-events:none';
    final aviso = _aviso = web.HTMLDivElement()..textContent = 'Toca el mapa para moverlo';
    aviso.style.cssText = 'position:absolute;left:50%;top:12px;transform:translateX(-50%);padding:7px 13px;border-radius:4px;background:rgba(22,33,30,.82);color:#fff;font:600 13px system-ui,sans-serif;white-space:nowrap;pointer-events:none';
    caja..append(marco)..append(aviso);
    caja.addEventListener('click', ((web.Event _) { if (widget.interactivo) _mover(true); }).toJS);
    caja.addEventListener('mouseleave', ((web.Event _) => _mover(false)).toJS);
    web.document.addEventListener('pointerdown', _fuera, true.toJS);
    _mover(false);
  }

  @override
  void didUpdateWidget(MarcoMapa o) {
    super.didUpdateWidget(o);
    if (o.url != widget.url) _marco?.src = widget.url;
    if (o.interactivo != widget.interactivo) { _caja?.style.cursor = widget.interactivo ? 'pointer' : 'inherit'; _mover(false); }
  }

  @override
  void dispose() { web.document.removeEventListener('pointerdown', _fuera, true.toJS); super.dispose(); }

  @override
  Widget build(BuildContext context) => HtmlElementView.fromTagName(tagName: 'div', onElementCreated: _armar);
}
