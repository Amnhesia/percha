import 'dart:js_interop';

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

class MarcoExterno extends StatelessWidget {
  const MarcoExterno({super.key, required this.url, required this.titulo});
  final String url, titulo;

  @override
  Widget build(BuildContext context) => HtmlElementView.fromTagName(key: ValueKey(url), tagName: 'iframe', onElementCreated: (e) {
    final m = e as web.HTMLIFrameElement;
    m..title = titulo..allow = 'autoplay; encrypted-media; picture-in-picture; fullscreen'..allowFullscreen = true..referrerPolicy = 'strict-origin-when-cross-origin'..src = url;
    m.style.cssText = 'width:100%;height:100%;border:0;background:#111';
  });
}

class VideoHtml extends StatefulWidget {
  const VideoHtml({super.key, required this.url, required this.solo, required this.arrancar, required this.controles, required this.contener, required this.titulo, this.portada});
  final String url, titulo;
  final bool solo, arrancar, controles, contener;
  final String? portada;
  @override
  State<VideoHtml> createState() => _VideoHtmlState();
}

class _VideoHtmlState extends State<VideoHtml> {
  web.HTMLVideoElement? _v;
  web.IntersectionObserver? _mira;

  void _armar(Object e) {
    final v = _v = e as web.HTMLVideoElement;
    v..title = widget.titulo..controls = widget.controles..loop = widget.solo..muted = widget.solo..playsInline = true..preload = 'none';
    if (widget.portada != null) v.poster = widget.portada!;
    v.setAttribute('playsinline', '');
    v.style.cssText = 'width:100%;height:100%;object-fit:${widget.contener ? 'contain' : 'cover'};background:#111;display:block;${widget.solo ? 'pointer-events:none' : ''}';
    v.src = widget.url;
    if (!widget.solo) {
      if (widget.arrancar) v.play().toDart.then((_) {}, onError: (_) {});
      return;
    }
    // Solo se baja y se mueve mientras está a la vista: así no gasta datos de quien no llegó hasta ahí.
    _mira = web.IntersectionObserver(((JSArray<web.IntersectionObserverEntry> l, web.IntersectionObserver _) {
      l.toDart.last.isIntersecting ? v.play().toDart.then((_) {}, onError: (_) {}) : v.pause();
    }).toJS)..observe(v);
  }

  @override
  void dispose() { _mira?.disconnect(); _v?.pause(); _v?.removeAttribute('src'); super.dispose(); }

  @override
  Widget build(BuildContext context) => HtmlElementView.fromTagName(key: ValueKey(widget.url), tagName: 'video', onElementCreated: _armar);
}
