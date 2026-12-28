/// Hojas de cálculo: genera .xlsx y lee .xlsx o .csv.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:comun/comun.dart';
import 'package:comun/descarga.dart';
import 'package:xml/xml.dart';

String _esc(String s) => s
    .replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;')
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

String _col(int i) {
  var n = i + 1, s = '';
  while (n > 0) {
    final r = (n - 1) % 26;
    s = String.fromCharCode(65 + r) + s;
    n = (n - 1) ~/ 26;
  }
  return s;
}

/// Una hoja de un libro de Excel.
class HojaXlsx {
  final String nombre;
  final List<String> cabeceras;
  final List<List<Object?>> filas;
  const HojaXlsx(this.nombre, this.cabeceras, this.filas);
}

String _nombreHoja(String nombre, int i) {
  final limpio = nombre.replaceAll(RegExp(r'[\\/?*\[\]:]'), ' ').trim();
  return limpio.isEmpty ? 'Hoja${i + 1}' : (limpio.length > 31 ? limpio.substring(0, 31) : limpio);
}

String _hojaXml(List<String> cabeceras, List<List<Object?>> filas) {
  final sb = StringBuffer()
    ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
    ..write('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">')
    ..write('<sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>')
    ..write('<cols>');
  for (var i = 0; i < cabeceras.length; i++) {
    var ancho = cabeceras[i].length;
    for (final f in filas.take(300)) {
      if (i < f.length && f[i] != null) ancho = ancho < '${f[i]}'.length ? '${f[i]}'.length : ancho;
    }
    sb.write('<col min="${i + 1}" max="${i + 1}" width="${(ancho + 2).clamp(8, 60)}" customWidth="1"/>');
  }
  sb.write('</cols><sheetData>');
  void fila(int r, List<Object?> valores, {bool cabecera = false}) {
    sb.write('<row r="$r">');
    for (var i = 0; i < valores.length; i++) {
      final v = valores[i];
      if (v == null || (v is String && v.isEmpty)) continue;
      final ref = '${_col(i)}$r';
      final estilo = cabecera ? ' s="1"' : '';
      if (v is num && v.isFinite) {
        sb.write('<c r="$ref"$estilo><v>$v</v></c>');
      } else if (v is bool) {
        sb.write('<c r="$ref" t="inlineStr"$estilo><is><t>${v ? 'Sí' : 'No'}</t></is></c>');
      } else {
        sb.write('<c r="$ref" t="inlineStr"$estilo><is><t xml:space="preserve">${_esc('$v')}</t></is></c>');
      }
    }
    sb.write('</row>');
  }
  fila(1, cabeceras, cabecera: true);
  for (var i = 0; i < filas.length; i++) {
    fila(i + 2, filas[i]);
  }
  sb.write('</sheetData></worksheet>');
  return sb.toString();
}

/// Crea un .xlsx con varias hojas (mismo formato que [crearXlsx]).
Uint8List crearLibroXlsx(List<HojaXlsx> hojas) {
  final n = hojas.length;
  final archivo = Archive()
    ..addFile(ArchiveFile.string('[Content_Types].xml',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '${[for (var i = 1; i <= n; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '</Types>'))
    ..addFile(ArchiveFile.string('_rels/.rels',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>'))
    ..addFile(ArchiveFile.string('xl/workbook.xml',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
        '${[for (var i = 0; i < n; i++) '<sheet name="${_esc(_nombreHoja(hojas[i].nombre, i))}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
        '</sheets></workbook>'))
    ..addFile(ArchiveFile.string('xl/_rels/workbook.xml.rels',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '${[for (var i = 1; i <= n; i++) '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>'].join()}'
        '<Relationship Id="rId${n + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>'))
    ..addFile(ArchiveFile.string('xl/styles.xml',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
        '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
        '<fill><patternFill patternType="solid"><fgColor rgb="FFDCE8E2"/></patternFill></fill></fills>'
        '<borders count="1"><border/></borders><cellStyleXfs count="1"><xf/></cellStyleXfs>'
        '<cellXfs count="2"><xf/><xf fontId="1" fillId="2" applyFont="1" applyFill="1"/></cellXfs></styleSheet>'));
  for (var i = 0; i < n; i++) {
    archivo.addFile(ArchiveFile.string('xl/worksheets/sheet${i + 1}.xml', _hojaXml(hojas[i].cabeceras, hojas[i].filas)));
  }
  return ZipEncoder().encodeBytes(archivo);
}

/// Descarga una tabla con el nombre `base_aaaa-mm-dd.xlsx`.
void exportarExcel(String base, List<HojaXlsx> hojas) => descargar(crearLibroXlsx(hojas), '${base.replaceAll(' ', '_')}_${fechaIso(hoyLima())}.xlsx', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');

/// Lee la primera hoja de un .xlsx o un .csv como filas de texto (sin filas vacías al final).
List<List<String>> leerHoja(Uint8List bytes, String nombreArchivo) {
  final n = nombreArchivo.toLowerCase();
  if (n.endsWith('.csv') || n.endsWith('.txt')) return _leerCsv(bytes);
  if (!n.endsWith('.xlsx')) throw const FormatException('Usa un archivo .xlsx (Excel) o .csv');
  final zip = ZipDecoder().decodeBytes(bytes);
  String? texto(String ruta) {
    final f = zip.findFile(ruta);
    final b = f?.readBytes();
    return b == null ? null : utf8.decode(b, allowMalformed: true);
  }

  // Cadenas compartidas
  final compartidas = <String>[];
  final ss = texto('xl/sharedStrings.xml');
  if (ss != null) {
    for (final si in XmlDocument.parse(ss).findAllElements('si')) {
      compartidas.add(si.findAllElements('t').map((t) => t.innerText).join());
    }
  }
  // Primera hoja según el libro (o sheet1.xml)
  var rutaHoja = 'xl/worksheets/sheet1.xml';
  final wb = texto('xl/workbook.xml'), rels = texto('xl/_rels/workbook.xml.rels');
  if (wb != null && rels != null) {
    final primera = XmlDocument.parse(wb).findAllElements('sheet').firstOrNull;
    final rid = primera?.attributes.where((a) => a.name.local == 'id').firstOrNull?.value;
    final rel = XmlDocument.parse(rels).findAllElements('Relationship').where((r) => r.getAttribute('Id') == rid).firstOrNull;
    final destino = rel?.getAttribute('Target');
    if (destino != null) rutaHoja = destino.startsWith('/') ? destino.substring(1) : 'xl/$destino';
  }
  final xml = texto(rutaHoja) ?? (throw const FormatException('El archivo no tiene hojas'));

  final filas = <List<String>>[];
  for (final row in XmlDocument.parse(xml).findAllElements('row')) {
    final valores = <String>[];
    var siguiente = 0;
    for (final c in row.findElements('c')) {
      final ref = c.getAttribute('r');
      var idx = siguiente;
      if (ref != null) {
        final letras = RegExp(r'^[A-Z]+').stringMatch(ref) ?? '';
        idx = 0;
        for (final u in letras.codeUnits) {
          idx = idx * 26 + (u - 64);
        }
        idx -= 1;
      }
      final tipo = c.getAttribute('t');
      final v = c.findElements('v').firstOrNull?.innerText;
      String valor;
      if (tipo == 's') {
        valor = compartidas[int.tryParse(v ?? '') ?? 0];
      } else if (tipo == 'inlineStr') {
        valor = c.findAllElements('t').map((t) => t.innerText).join();
      } else if (tipo == 'b') {
        valor = v == '1' ? 'Sí' : 'No';
      } else {
        valor = _numeroTexto(v ?? '');
      }
      while (valores.length < idx) {
        valores.add('');
      }
      if (valores.length == idx) {
        valores.add(valor.trim());
      } else {
        valores[idx] = valor.trim();
      }
      siguiente = idx + 1;
    }
    filas.add(valores);
  }
  while (filas.isNotEmpty && filas.last.every((v) => v.isEmpty)) {
    filas.removeLast();
  }
  return filas;
}

/// Excel guarda 7750000000011 como "7.750000000011E12" y 4.5 como "4.5": se devuelve como lo vería el usuario.
String _numeroTexto(String v) {
  if (!RegExp(r'[eE]').hasMatch(v)) return v;
  final d = double.tryParse(v);
  if (d == null) return v;
  return d == d.roundToDouble() ? d.toStringAsFixed(0) : d.toString();
}

List<List<String>> _leerCsv(Uint8List bytes) {
  var texto = utf8.decode(bytes, allowMalformed: true);
  if (texto.contains('�')) texto = latin1.decode(bytes); // CSV de Excel en Windows (ANSI)
  if (texto.startsWith('﻿')) texto = texto.substring(1);
  final primera = texto.split('\n').first;
  final sep = ';'.allMatches(primera).length > ','.allMatches(primera).length ? ';' : ',';
  final filas = <List<String>>[];
  var fila = <String>[];
  final campo = StringBuffer();
  var comillas = false;
  for (var i = 0; i < texto.length; i++) {
    final ch = texto[i];
    if (comillas) {
      if (ch == '"') {
        if (i + 1 < texto.length && texto[i + 1] == '"') { campo.write('"'); i++; } else { comillas = false; }
      } else {
        campo.write(ch);
      }
    } else if (ch == '"') {
      comillas = true;
    } else if (ch == sep) {
      fila.add(campo.toString().trim()); campo.clear();
    } else if (ch == '\n') {
      fila.add(campo.toString().trim()); campo.clear();
      filas.add(fila); fila = <String>[];
    } else if (ch != '\r') {
      campo.write(ch);
    }
  }
  if (campo.isNotEmpty || fila.isNotEmpty) { fila.add(campo.toString().trim()); filas.add(fila); }
  while (filas.isNotEmpty && filas.last.every((v) => v.isEmpty)) {
    filas.removeLast();
  }
  return filas;
}

/// Normaliza una cabecera ("Código de barras" → "codigo_barras") para mapear columnas.
String claveCabecera(String s) {
  const tildes = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u', 'ñ': 'n'};
  var t = s.toLowerCase().trim();
  tildes.forEach((k, v) => t = t.replaceAll(k, v));
  t = t.replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_|_$'), '');
  return t.replaceAll('_de_', '_');
}

/// Convierte filas (la primera = cabeceras) en mapas usando [alias]: clave normalizada → campo.
List<Map<String, String>> filasComoMapas(List<List<String>> filas, Map<String, String> alias) {
  if (filas.isEmpty) return const [];
  final campos = filas.first.map((c) => alias[claveCabecera(c)]).toList();
  return [
    for (final f in filas.skip(1))
      if (f.any((v) => v.isNotEmpty))
        {
          for (var i = 0; i < campos.length && i < f.length; i++)
            if (campos[i] != null && f[i].isNotEmpty) campos[i]!: f[i],
        },
  ];
}
