// Estilo común de los documentos tamaño carta: orden de compra, recepción,
// cotización y reporte del día. El mismo de los recibos: limpio, blanco, el
// verde solo para lo importante, la plata como $100.000 y el mismo
// encabezado en todos. Pasa de hoja solo cuando hace falta (con el número de
// página al pie).
// El cierre de caja y el registro diario tienen su propio formato.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

const cTinta   = PdfColor.fromInt(0xFF0F172A);
const cTexto   = PdfColor.fromInt(0xFF334155);
const cGris    = PdfColor.fromInt(0xFF64748B);
const cGris2   = PdfColor.fromInt(0xFF94A3B8);
const cBorde   = PdfColor.fromInt(0xFFE2E8F0);
const cSuave   = PdfColor.fromInt(0xFFF1F5F9);
const cVerde   = PdfColor.fromInt(0xFF047857);
const cVerdeBg = PdfColor.fromInt(0xFFECFDF5);
const cVerdeLn = PdfColor.fromInt(0xFFA7F3D0);
const cVerdeOs = PdfColor.fromInt(0xFF064E3B);
const cVerdeBar = PdfColor.fromInt(0xFF059669);
const cAmbar   = PdfColor.fromInt(0xFF92400E);
const cAmbarBg = PdfColor.fromInt(0xFFFFFBEB);
const cRojo    = PdfColor.fromInt(0xFF9F1239);
const cRojoBg  = PdfColor.fromInt(0xFFFFF1F2);

final _fmt = NumberFormat('#,##0', 'es_CO');
/// Plata en formato colombiano: $100.000 (negativos con "−").
String pesos(num v) => '${v < 0 ? '−' : ''}\$${_fmt.format(v.abs())}';
String cantidad(num c) => c % 1 == 0 ? c.toStringAsFixed(0) : c.toStringAsFixed(2);

const _dias  = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const _meses = ['', 'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio',
  'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
/// "Sábado 14 de noviembre de 2026".
String fechaLarga(DateTime d) {
  final dia = _dias[d.weekday - 1];
  return '${dia[0].toUpperCase()}${dia.substring(1)} ${d.day} de ${_meses[d.month]} de ${d.year}';
}
/// "14 nov 2026".
String fechaCorta(DateTime d) => '${d.day} ${_meses[d.month].substring(0, 3)} ${d.year}';
String horaCorta(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'a. m.' : 'p. m.'}';
}

/// Columna de una tabla: título, ancho relativo y si va a la derecha (plata).
class Col {
  final String titulo;
  final double ancho;
  final bool derecha;
  const Col(this.titulo, {this.ancho = 1, this.derecha = false});
}

/// Un número clave de arriba ("VENDIDO $175.000"). tono: '', 'v', 'a', 'r'.
class Kpi {
  final String titulo, valor, sub, tono;
  const Kpi(this.titulo, this.valor, {this.sub = '', this.tono = ''});
}

class Carta {
  /// Solo para pruebas (sin internet no se descargan las letras).
  static (pw.Font, pw.Font, pw.Font)? fuentesDePrueba;

  final pw.Font reg, bold, xbold;
  Carta._(this.reg, this.bold, this.xbold);

  static Future<Carta> cargar() async {
    final f = fuentesDePrueba;
    if (f != null) return Carta._(f.$1, f.$2, f.$3);
    return Carta._(
      await PdfGoogleFonts.interRegular(),
      await PdfGoogleFonts.interSemiBold(),
      await PdfGoogleFonts.interExtraBold(),
    );
  }

  pw.TextStyle s(double t, {pw.Font? f, PdfColor c = cTinta, double ls = 0}) =>
      pw.TextStyle(font: f ?? reg, fontSize: t, color: c, letterSpacing: ls, lineSpacing: 1.2);

  /// Arma el documento: encabezado en la primera hoja, pie en todas.
  Future<Uint8List> documento({
    required String tienda,
    String meta = '',          // "NIT … · dirección · tel."
    String meta2 = '',         // segunda línea (quién, horas…)
    required String tipo,      // "ORDEN DE COMPRA"
    required String numero,    // "OC-0012"
    String fecha = '',
    String estado = '',        // etiqueta opcional ("PENDIENTE")
    String tonoEstado = 'a',
    required List<pw.Widget> contenido,
    String pie = '',
    bool horizontal = false,
  }) async {
    final doc = pw.Document();
    final formato = horizontal ? PdfPageFormat.letter.landscape : PdfPageFormat.letter;
    doc.addPage(pw.MultiPage(
      pageFormat: formato,
      margin: const pw.EdgeInsets.fromLTRB(40, 36, 40, 30),
      header: (ctx) => ctx.pageNumber == 1
          ? _encabezado(tienda, meta, meta2, tipo, numero, fecha, estado, tonoEstado)
          : pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 10),
              padding: const pw.EdgeInsets.only(bottom: 6),
              decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: cBorde))),
              child: pw.Row(children: [
                pw.Text(tienda.toUpperCase(), style: s(8, f: xbold)),
                pw.Spacer(),
                pw.Text('$tipo · $numero', style: s(8, c: cGris)),
              ]),
            ),
      footer: (ctx) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 10),
        padding: const pw.EdgeInsets.only(top: 6),
        decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: cSuave))),
        child: pw.Row(children: [
          pw.Expanded(child: pw.Text(pie.isEmpty ? '$tienda · $numero' : pie, style: s(7.5, c: cGris2))),
          pw.Text('SIS POS · ${ctx.pageNumber} de ${ctx.pagesCount}', style: s(7.5, c: cGris2)),
        ]),
      ),
      build: (_) => contenido,
    ));
    return doc.save();
  }

  pw.Widget _encabezado(String tienda, String meta, String meta2, String tipo, String numero,
      String fecha, String estado, String tonoEstado) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 14),
      padding: const pw.EdgeInsets.only(bottom: 12),
      decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: cVerdeBar, width: 2))),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(tienda.toUpperCase(), style: s(15, f: xbold)),
          if (meta.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 2),
              child: pw.Text(meta, style: s(8.5, c: cGris))),
          if (meta2.isNotEmpty) pw.Text(meta2, style: s(8.5, c: cGris)),
        ])),
        pw.SizedBox(width: 12),
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          etiqueta(tipo),
          pw.SizedBox(height: 5),
          pw.Text(numero, style: s(16, f: xbold)),
          if (fecha.isNotEmpty) pw.Text(fecha, style: s(8.5, c: cGris)),
          if (estado.isNotEmpty) ...[pw.SizedBox(height: 4), chip(estado, tono: tonoEstado)],
        ]),
      ]),
    );
  }

  pw.Widget etiqueta(String t) => pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
        decoration: pw.BoxDecoration(color: cVerdeBg, border: pw.Border.all(color: cVerdeLn, width: .7),
            borderRadius: pw.BorderRadius.circular(10)),
        child: pw.Text(t, style: s(8, f: xbold, c: cVerde, ls: 1.2)),
      );

  pw.Widget chip(String t, {String tono = 'a'}) {
    final (fondo, color) = _tono(tono);
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: pw.BoxDecoration(color: fondo, borderRadius: pw.BorderRadius.circular(5)),
      child: pw.Text(t, style: s(7.5, f: xbold, c: color, ls: .6)),
    );
  }

  (PdfColor, PdfColor) _tono(String t) => switch (t) {
        'v' => (cVerdeBg, cVerde),
        'a' => (cAmbarBg, cAmbar),
        'r' => (cRojoBg, cRojo),
        _ => (PdfColors.white, cTinta),
      };

  /// Fila de números clave (2 a 4).
  pw.Widget kpis(List<Kpi> ks) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 12),
        child: pw.Row(children: [
          for (final (i, k) in ks.indexed) ...[
            if (i > 0) pw.SizedBox(width: 8),
            pw.Expanded(child: () {
              final (fondo, color) = _tono(k.tono);
              return pw.Container(
                padding: const pw.EdgeInsets.fromLTRB(10, 8, 10, 8),
                decoration: pw.BoxDecoration(color: fondo,
                    border: pw.Border.all(color: k.tono == '' ? cBorde : (k.tono == 'v' ? cVerdeLn : fondo)),
                    borderRadius: pw.BorderRadius.circular(7)),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Text(k.titulo.toUpperCase(), style: s(7, f: xbold, c: cGris2, ls: .9)),
                  pw.SizedBox(height: 2),
                  pw.Text(k.valor, style: s(13.5, f: xbold, c: k.tono == '' ? cTinta : color)),
                  if (k.sub.isNotEmpty) pw.Text(k.sub, style: s(7.5, c: cGris)),
                ]),
              );
            }()),
          ],
        ]),
      );

  /// Datos en columnas ("PROVEEDOR / Textiles SAS").
  pw.Widget datos(List<(String, String)> ds) => pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 12),
        padding: const pw.EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: cBorde), borderRadius: pw.BorderRadius.circular(7)),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          for (final (k, v) in ds)
            pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(k.toUpperCase(), style: s(7, f: xbold, c: cGris2, ls: .9)),
              pw.SizedBox(height: 2),
              pw.Text(v.isEmpty ? '—' : v, style: s(9.5, f: bold)),
            ])),
        ]),
      );

  pw.Widget seccion(String t, {String sub = ''}) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 6, bottom: 5),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Text(t.toUpperCase(), style: s(8, f: xbold, c: cVerde, ls: 1.2)),
          if (sub.isNotEmpty) ...[pw.SizedBox(width: 6), pw.Text(sub, style: s(7.5, c: cGris2))],
        ]),
      );

  /// Tabla simple: encabezado gris, líneas finas, total en negrita al final.
  /// Una celda "Nombre\nnota" muestra la nota debajo, pequeña y gris.
  pw.Widget tabla(List<Col> cols, List<List<String>> filas, {List<String>? total}) {
    pw.Widget celda(String t, Col c, {bool th = false, bool fuerte = false}) {
      final estilo = th ? s(7, f: xbold, c: cGris2, ls: .8) : s(8.5, f: fuerte ? xbold : reg, c: fuerte ? cTinta : cTexto);
      final alin = c.derecha ? pw.TextAlign.right : pw.TextAlign.left;
      final salto = th ? -1 : t.indexOf('\n');
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3.6),
        child: salto < 0
            ? pw.Text(t, textAlign: alin, style: estilo)
            : pw.Column(
                crossAxisAlignment: c.derecha ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(t.substring(0, salto), textAlign: alin, style: estilo),
                  pw.Text(t.substring(salto + 1), textAlign: alin, style: s(7, c: cGris)),
                ]),
      );
    }

    return pw.Table(
      columnWidths: {for (final (i, c) in cols.indexed) i: pw.FlexColumnWidth(c.ancho)},
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: cBorde))),
          children: [for (final c in cols) celda(c.titulo.toUpperCase(), c, th: true)],
          repeat: true,
        ),
        for (final f in filas)
          pw.TableRow(
            decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: cSuave))),
            children: [for (final (j, c) in cols.indexed) celda(j < f.length ? f[j] : '', c)],
          ),
        if (total != null)
          pw.TableRow(
            decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: cTinta, width: 1.1))),
            children: [for (final (j, c) in cols.indexed) celda(j < total.length ? total[j] : '', c, fuerte: true)],
          ),
      ],
    );
  }

  /// Total grande a la derecha ("TOTAL $1.234.000").
  pw.Widget totalGrande(String k, num v, {List<(String, String)> antes = const []}) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 8, bottom: 6),
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.end, children: [
          pw.SizedBox(
            width: 220,
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
              for (final (a, b) in antes)
                pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 1.5), child: pw.Row(children: [
                  pw.Expanded(child: pw.Text(a, style: s(8.5, c: cGris))),
                  pw.Text(b, style: s(8.5, c: cTexto)),
                ])),
              pw.Container(
                margin: const pw.EdgeInsets.only(top: 4),
                padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: pw.BoxDecoration(color: cVerdeOs, borderRadius: pw.BorderRadius.circular(7)),
                child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
                  pw.Text(k.toUpperCase(), style: s(8, f: xbold, c: cVerdeLn, ls: 1)),
                  pw.Spacer(),
                  pw.Text(pesos(v), style: s(16, f: xbold, c: PdfColors.white)),
                ]),
              ),
            ]),
          ),
        ]),
      );

  /// Caja de texto (observaciones, avisos). tono: '', 'v', 'a', 'r'.
  pw.Widget nota(String t, {String titulo = '', String tono = ''}) {
    final (fondo, color) = tono == '' ? (cSuave, cTexto) : _tono(tono);
    return pw.Container(
      width: double.infinity,
      margin: const pw.EdgeInsets.only(top: 6, bottom: 4),
      padding: const pw.EdgeInsets.fromLTRB(10, 7, 10, 7),
      decoration: pw.BoxDecoration(color: fondo, borderRadius: pw.BorderRadius.circular(6)),
      child: pw.RichText(text: pw.TextSpan(children: [
        if (titulo.isNotEmpty) pw.TextSpan(text: '${titulo.toUpperCase()}\n', style: s(7, f: xbold, c: color, ls: .9)),
        pw.TextSpan(text: t, style: s(8.5, c: color)),
      ])),
    );
  }

  /// Líneas para firmar.
  pw.Widget firmas(List<String> quienes) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 28),
        child: pw.Row(children: [
          for (final (i, q) in quienes.indexed) ...[
            if (i > 0) pw.SizedBox(width: 30),
            pw.Expanded(child: pw.Container(
              padding: const pw.EdgeInsets.only(top: 4),
              decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: cGris2))),
              child: pw.Text(q, textAlign: pw.TextAlign.center, style: s(8, c: cGris)),
            )),
          ],
        ]),
      );
}

/// Abre el PDF: en el celular el diálogo para imprimir o compartir; en el
/// computador el visor del sistema. (En el celular no hay "xdg-open": antes
/// la cotización no abría.)
Future<void> abrirPdfCarta(List<int> bytes, String nombre) async {
  final b = Uint8List.fromList(bytes);
  if (kIsWeb || Platform.isAndroid || Platform.isIOS) {
    await Printing.layoutPdf(onLayout: (_) async => b, name: nombre);
    return;
  }
  final dir = await getTemporaryDirectory();
  final safe = nombre.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  final file = File('${dir.path}${Platform.pathSeparator}$safe');
  await file.writeAsBytes(b);
  if (Platform.isWindows) {
    await Process.run('cmd', ['/c', 'start', '', file.path]);
  } else if (Platform.isMacOS) {
    await Process.run('open', [file.path]);
  } else {
    await Process.run('xdg-open', [file.path]);
  }
}
