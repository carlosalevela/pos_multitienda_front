// lib/services/recibo_pdf_service.dart
//
// Recibos de 8 cm en PDF: venta, cambio/devolución, separado, abono y bono de
// saldo a favor. Un solo estilo para todos (limpio, blanco, el verde solo
// para lo importante) y el papel del largo justo: antes era una tira fija de
// 1,5 m casi toda en blanco, que en el celular se veía diminuta.
//
// Cada recibo se guarda (en el equipo y en el servidor) y, si se pide, se
// abre para imprimir o compartir.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/item_carrito.dart';
import '../models/devolucion_model.dart';
import '../models/separado.dart';
import 'documento_service.dart';
import 'metodo_pago_texto.dart';
import 'windows_printer_service.dart';

// ── Estilo ──────────────────────────────────────────────────────

const _tinta     = PdfColor.fromInt(0xFF0F172A);
const _texto     = PdfColor.fromInt(0xFF334155);
const _gris      = PdfColor.fromInt(0xFF64748B);
const _gris2     = PdfColor.fromInt(0xFF94A3B8);
const _borde     = PdfColor.fromInt(0xFFE2E8F0);
const _verde     = PdfColor.fromInt(0xFF047857);
const _verdeBg   = PdfColor.fromInt(0xFFECFDF5);
const _verdeLn   = PdfColor.fromInt(0xFFA7F3D0);
const _verdeBar  = PdfColor.fromInt(0xFF059669);
const _ambar     = PdfColor.fromInt(0xFF92400E);
const _ambarBg   = PdfColor.fromInt(0xFFFFFBEB);
const _rojo      = PdfColor.fromInt(0xFF9F1239);
const _rojoBg    = PdfColor.fromInt(0xFFFFF1F2);
const _fondoBar  = PdfColor.fromInt(0xFFF1F5F9);

final _fmt = NumberFormat('#,##0', 'es_CO');
String _p(num v) => '\$${_fmt.format(v)}';
String _cant(num c) => c % 1 == 0 ? c.toStringAsFixed(0) : c.toStringAsFixed(2);

const _dias  = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
const _meses = ['', 'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
String _fechaHora(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final dia = _dias[d.weekday - 1];
  return '${dia[0].toUpperCase()}${dia.substring(1)} ${d.day} ${_meses[d.month]} ${d.year} · '
      '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'a. m.' : 'p. m.'}';
}
String _fecha(DateTime d) {
  final dia = _dias[d.weekday - 1];
  return '${dia[0].toUpperCase()}${dia.substring(1)} ${d.day} ${_meses[d.month]} ${d.year}';
}

/// Rollo de 80 mm: el alto se ajusta al contenido.
final _rollo = PdfPageFormat(
  80 * PdfPageFormat.mm, double.infinity,
  marginLeft: 5 * PdfPageFormat.mm, marginRight: 5 * PdfPageFormat.mm,
  marginTop: 6 * PdfPageFormat.mm, marginBottom: 8 * PdfPageFormat.mm,
);

/// Las piezas de los recibos (con las letras ya cargadas).
class _R {
  final pw.Font reg, bold, xbold;
  _R(this.reg, this.bold, this.xbold);

  static Future<_R> cargar() async {
    final f = ReciboPdfService.fuentesDePrueba;
    if (f != null) return _R(f.$1, f.$2, f.$3);
    return _R(
      await PdfGoogleFonts.interRegular(),
      await PdfGoogleFonts.interSemiBold(),
      await PdfGoogleFonts.interExtraBold(),
    );
  }

  pw.TextStyle s(double t, {pw.Font? f, PdfColor c = _tinta, double ls = 0}) =>
      pw.TextStyle(font: f ?? reg, fontSize: t, color: c, letterSpacing: ls);

  pw.Widget encabezado(String tienda, {String nit = '', String direccion = '', String telefono = '',
      bool iva = true}) {
    final l1 = [if (nit.isNotEmpty) 'NIT $nit', if (direccion.isNotEmpty) direccion].join(' · ');
    final l2 = [if (telefono.isNotEmpty) 'Tel. $telefono', if (iva) 'No responsables de IVA'].join(' · ');
    return pw.Column(children: [
      pw.Text(tienda.toUpperCase(), textAlign: pw.TextAlign.center, style: s(12.5, f: xbold, ls: .2)),
      if (l1.isNotEmpty) pw.Text(l1, textAlign: pw.TextAlign.center, style: s(7, c: _gris)),
      if (l2.isNotEmpty) pw.Text(l2, textAlign: pw.TextAlign.center, style: s(7, c: _gris)),
    ]);
  }

  pw.Widget etiqueta(String t) => pw.Center(child: pw.Container(
        margin: const pw.EdgeInsets.only(top: 9, bottom: 8),
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
        decoration: pw.BoxDecoration(color: _verdeBg, border: pw.Border.all(color: _verdeLn, width: .7),
            borderRadius: pw.BorderRadius.circular(10)),
        child: pw.Text(t, style: s(7.5, f: xbold, c: _verde, ls: 1.4)),
      ));

  pw.Widget numero(String n, List<String> derecha) => pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 6),
        padding: const pw.EdgeInsets.symmetric(vertical: 6),
        decoration: const pw.BoxDecoration(border: pw.Border(
            top: pw.BorderSide(color: _borde, width: .7), bottom: pw.BorderSide(color: _borde, width: .7))),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
          pw.Text(n, style: s(11, f: xbold)),
          pw.SizedBox(width: 6),
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            for (final d in derecha) pw.Text(d, textAlign: pw.TextAlign.right, style: s(7, c: _gris)),
          ])),
        ]),
      );

  pw.Widget lbl(String t) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 7, bottom: 3),
        child: pw.Text(t.toUpperCase(), style: s(6.5, f: xbold, c: _gris2, ls: 1.1)),
      );

  pw.Widget item(String nombre, {String? detalle, String? valor, bool fuerte = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(nombre, style: s(8.5, f: fuerte ? bold : reg)),
            if (detalle != null && detalle.isNotEmpty) pw.Text(detalle, style: s(7, c: _gris)),
          ])),
          if (valor != null) ...[
            pw.SizedBox(width: 6),
            pw.Text(valor, style: s(8.5, f: bold)),
          ],
        ]),
      );

  pw.Widget total(String k, num v) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 6, bottom: 2),
        padding: const pw.EdgeInsets.only(top: 7, bottom: 4),
        decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _tinta, width: 1.1))),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Text(k, style: s(8.5, f: xbold, ls: .5)),
          pw.Spacer(),
          pw.Text(_p(v), style: s(17, f: xbold)),
        ]),
      );

  pw.Widget par(String k, String v, {bool gris = false, bool fuerte = true}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1.6),
        child: pw.Row(children: [
          pw.Expanded(child: pw.Text(k, style: s(gris ? 7 : 8, c: gris ? _gris : _texto))),
          pw.Text(v, style: s(gris ? 7 : 8, f: fuerte && !gris ? bold : reg, c: gris ? _gris : _tinta)),
        ]),
      );

  /// Caja de color para lo importante: v = verde, a = ámbar, r = rojo.
  pw.Widget caja(String k, num v, {String tono = 'v'}) {
    final (fondo, color) = switch (tono) {
      'a' => (_ambarBg, _ambar),
      'r' => (_rojoBg, _rojo),
      _ => (_verdeBg, _verde),
    };
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 6),
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: pw.BoxDecoration(color: fondo, borderRadius: pw.BorderRadius.circular(5)),
      child: pw.Row(children: [
        pw.Expanded(child: pw.Text(k, style: s(8, f: xbold, c: color, ls: .4))),
        // En cero ("¡Pagado!", "Cambio exacto") el valor sobra.
        if (v != 0) pw.Text(_p(v), style: s(12.5, f: xbold, c: color)),
      ]),
    );
  }

  pw.Widget avance(double frac) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 3),
        height: 4.5,
        decoration: pw.BoxDecoration(color: _fondoBar, borderRadius: pw.BorderRadius.circular(2.5)),
        child: pw.Row(children: [
          if (frac > 0)
            pw.Expanded(flex: (frac.clamp(0.0, 1.0) * 1000).round().clamp(1, 1000),
                child: pw.Container(decoration: pw.BoxDecoration(color: _verdeBar, borderRadius: pw.BorderRadius.circular(2.5)))),
          if (frac < 1) pw.Expanded(flex: ((1 - frac.clamp(0.0, 1.0)) * 1000).round().clamp(1, 1000), child: pw.SizedBox()),
        ]),
      );

  pw.Widget codigo(String data) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 10),
        child: pw.Column(children: [
          pw.BarcodeWidget(barcode: pw.Barcode.code128(), data: data, width: 52 * PdfPageFormat.mm,
              height: 24, drawText: false, color: _tinta),
          pw.SizedBox(height: 2),
          pw.Text(data, style: s(7, c: _gris, ls: 1)),
        ]),
      );

  pw.Widget pie(String titulo, String texto, {String extra = ''}) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 10),
        child: pw.Column(children: [
          pw.Text(titulo, textAlign: pw.TextAlign.center, style: s(9.5, f: xbold, c: _verde)),
          pw.SizedBox(height: 2),
          pw.Text(texto, textAlign: pw.TextAlign.center, style: s(7, c: _gris)),
          if (extra.isNotEmpty) ...[
            pw.SizedBox(height: 4),
            pw.Text(extra, textAlign: pw.TextAlign.center, style: s(7.5, f: bold, c: _texto)),
          ],
          pw.SizedBox(height: 8),
          pw.Text('SIS POS', style: s(6.5, c: _gris2, ls: 1)),
        ]),
      );

  pw.Widget copia() => pw.Center(child: pw.Container(
        margin: const pw.EdgeInsets.only(top: 6),
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: _gris2, width: .6),
            borderRadius: pw.BorderRadius.circular(8)),
        child: pw.Text('COPIA', style: s(7, f: xbold, c: _gris, ls: 1.4)),
      ));

  pw.Widget firma(String titulo, String texto) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 26),
        child: pw.Column(children: [
          pw.Container(height: .8, color: _texto, margin: const pw.EdgeInsets.symmetric(horizontal: 14)),
          pw.SizedBox(height: 3),
          pw.Text(titulo, textAlign: pw.TextAlign.center, style: s(8.5, f: xbold, c: _texto)),
          pw.Text(texto, textAlign: pw.TextAlign.center, style: s(7, c: _gris)),
          pw.SizedBox(height: 8),
          pw.Text('SIS POS', style: s(6.5, c: _gris2, ls: 1)),
        ]),
      );

  Future<Uint8List> documentoVarias(List<List<pw.Widget>> hojas) async {
    final doc = pw.Document();
    for (final hijos in hojas) {
      doc.addPage(pw.Page(
        pageFormat: _rollo,
        build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: hijos),
      ));
    }
    return doc.save();
  }

  Future<Uint8List> documento(List<pw.Widget> hijos) async {
    final doc = pw.Document();
    doc.addPage(pw.Page(
      pageFormat: _rollo,
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: hijos),
    ));
    return doc.save();
  }
}

/// Una parte del pago: "Bono BON-7QZS5G" $25.000.
class _Pago {
  final String nombre;
  final double monto;
  const _Pago(this.nombre, this.monto);
}

String _medio(String m) => switch (m) {
      'devolucion' || 'nota_credito' => 'Cambio (lo devuelto)',
      _ => textoMetodoPago(m),
    };

String _corto(String? n) {
  final ps = (n ?? '').trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
  if (ps.isEmpty) return '';
  return ps.length == 1 ? ps.first : '${ps.first} ${ps[1][0]}.';
}

/// Cómo se pagó, a partir de la venta guardada en el servidor (lo más
/// confiable: tiene cada parte del pago).
List<_Pago> _pagosDeVenta(Map<String, dynamic> v) {
  double n(dynamic x) => x is num ? x.toDouble() : double.tryParse('${x ?? 0}') ?? 0;
  final cuenta = _corto(v['cuenta_destino_nombre'] as String?);
  final bono = v['bono_info'] as Map?;
  String nombre(String m) => switch (m) {
        'bono' => bono?['codigo'] != null ? 'Bono ${bono!['codigo']}' : 'Bono',
        'transferencia' || 'tarjeta' => cuenta.isEmpty ? _medio(m) : '${_medio(m)} · $cuenta',
        _ => _medio(m),
      };
  final pagos = (v['pagos'] as List? ?? const []).cast<Map>();
  if (pagos.isNotEmpty) return [for (final p in pagos) _Pago(nombre('${p['metodo']}'), n(p['monto']))];
  final m = '${v['metodo_pago'] ?? 'efectivo'}';
  final medio = m == 'mixto' ? 'efectivo' : m.startsWith('bono_') ? m.substring(5) : m;
  return [_Pago(nombre(medio), n(v['total']))];
}

class ReciboPdfService {
  /// Solo para pruebas (sin internet no se descargan las letras).
  static (pw.Font, pw.Font, pw.Font)? fuentesDePrueba;

  // ── Abrir PDF: web → diálogo del navegador / exe → visor predeterminado ──
  static Future<void> _abrirPdf(List<int> bytes, String nombre) async {
    if (kIsWeb) {
      await Printing.layoutPdf(onLayout: (_) async => Uint8List.fromList(bytes), name: nombre);
      return;
    }
    // Celular: diálogo de impresión/compartir del sistema.
    if (Platform.isAndroid || Platform.isIOS) {
      await Printing.layoutPdf(onLayout: (_) async => Uint8List.fromList(bytes), name: nombre);
      return;
    }
    // Exe nativo: intentar imprimir directo a la impresora configurada
    final printed = await WindowsPrinterService.printPdf(bytes, nombre);
    if (printed) return;

    // Sin impresora configurada → abrir con el visor PDF del sistema
    final dir  = await getTemporaryDirectory();
    final safe = nombre.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final file = File('${dir.path}${Platform.pathSeparator}$safe');
    await file.writeAsBytes(bytes);
    if (Platform.isWindows) {
      await Process.run('cmd', ['/c', 'start', '', file.path]);
    } else if (Platform.isMacOS) {
      await Process.run('open', [file.path]);
    } else {
      await Process.run('xdg-open', [file.path]);
    }
  }

  // ══════════════════════════════════════════════════════════════
  //  RECIBO DE VENTA
  // ══════════════════════════════════════════════════════════════

  /// Arma el recibo de venta. Con [venta] (la respuesta del servidor) los
  /// pagos salen de ahí, parte por parte; si no, de los montos que se pasan.
  static Future<Uint8List> reciboVentaBytes({
    required List<ItemCarrito> items,
    required String            numeroFactura,
    required String            tiendaNombre,
    required String            cajeroNombre,
    required String            metodoPago,
    required double            descuento,
    required double            total,
    required double            montoRecibido,
    required double            vuelto,
    Map<String, dynamic>?      venta,
    String nit = '', String direccion = '', String telefono = '',
    String clienteNombre = '',
    double montoEfectivo = 0, double montoTarjeta = 0, double montoBono = 0, double faltanteBono = 0,
    String mensajePie = '',
    bool esCopia = false,
    DateTime? fecha,
  }) async {
    final r = await _R.cargar();
    final cuando = fecha ?? DateTime.tryParse('${venta?['created_at']}')?.toLocal() ?? DateTime.now();
    final subtotal = items.fold(0.0, (a, i) => a + i.subtotal);
    final unidades = items.fold(0, (a, i) => a + i.cantidad);

    // Pagos
    List<_Pago> pagos;
    if (venta != null) {
      pagos = _pagosDeVenta(venta);
    } else {
      final m = metodoPago;
      if (m == 'mixto') {
        pagos = [if (montoEfectivo > 0) _Pago('Efectivo', montoEfectivo),
                 if (montoTarjeta > 0) _Pago('Otro medio', montoTarjeta)];
      } else if (m == 'bono' || m.startsWith('bono_')) {
        final bono = montoBono > 0 ? montoBono : total;
        final resto = (total - bono).clamp(0.0, double.infinity);
        pagos = [_Pago('Bono', bono), if (resto > 0 && m != 'bono') _Pago(_medio(m.substring(5)), resto)];
      } else {
        pagos = [_Pago(_medio(m), total)];
      }
    }
    final bono = venta?['bono_info'] as Map?;
    final cliente = clienteNombre.isNotEmpty ? clienteNombre : '${venta?['cliente_nombre'] ?? ''}';

    final bytes = await r.documento([
      r.encabezado(tiendaNombre, nit: nit, direccion: direccion, telefono: telefono),
      r.etiqueta('RECIBO DE VENTA'),
      r.numero(numeroFactura, [_fechaHora(cuando), if (cajeroNombre.isNotEmpty) 'Atendió: ${_corto(cajeroNombre)}']),
      if (cliente.isNotEmpty && cliente != 'Consumidor Final') r.par('Cliente', cliente),
      r.lbl('Productos'),
      for (final i in items)
        r.item(i.producto.nombre,
            detalle: '${_cant(i.cantidad)} × ${_p(i.precioUnitario)}', valor: _p(i.subtotal)),
      if (descuento > 0) ...[
        pw.SizedBox(height: 4),
        r.par('Subtotal ($unidades artículos)', _p(subtotal), gris: true),
        r.par('Descuento', '−${_p(descuento)}', gris: true),
      ],
      r.total('TOTAL', total),
      r.lbl('Cómo pagó'),
      for (final p in pagos) r.par(p.nombre, _p(p.monto)),
      if (bono != null && bono['saldo_despues'] != null)
        r.par('Al bono le quedaron ${_p((bono['saldo_despues'] as num?) ?? 0)}', '', gris: true),
      if (montoRecibido > 0 && vuelto > 0) ...[
        r.par('Recibido en efectivo', _p(montoRecibido), gris: true),
        r.caja('SU VUELTO', vuelto),
      ],
      if (esCopia) r.copia(),
      r.codigo(numeroFactura),
      r.pie('¡Gracias por tu compra!', 'Para cambios, trae este recibo. Tienes 8 días.', extra: mensajePie),
    ]);
    return bytes;
  }

  static Future<void> imprimirRecibo({
    required List<ItemCarrito> items,
    required String            numeroFactura,
    required String            tiendaNombre,
    String                     empresaNombre = '',
    required String            cajeroNombre,
    required String            metodoPago,
    required double            descuento,
    required double            total,
    required double            montoRecibido,
    required double            vuelto,
    String                     nit           = '',
    String                     direccion     = '',
    String                     telefono      = '',
    String                     clienteNombre = '',
    String                     sesionId      = '',
    double                     montoEfectivo = 0,
    double                     montoTarjeta  = 0,
    double                     montoBono     = 0,
    double                     faltanteBono  = 0,
    String                     mensajePie    = '',
    bool                       soloGuardar   = false,
    bool                       esCopia       = false,
    /// La venta como la devolvió el servidor (para los pagos exactos).
    Map<String, dynamic>?      venta,
  }) async {
    final bytes = await reciboVentaBytes(
      items: items, numeroFactura: numeroFactura, tiendaNombre: tiendaNombre,
      cajeroNombre: cajeroNombre, metodoPago: metodoPago, descuento: descuento, total: total,
      montoRecibido: montoRecibido, vuelto: vuelto, venta: venta,
      nit: nit, direccion: direccion, telefono: telefono, clienteNombre: clienteNombre,
      montoEfectivo: montoEfectivo, montoTarjeta: montoTarjeta, montoBono: montoBono,
      faltanteBono: faltanteBono, mensajePie: mensajePie, esCopia: esCopia,
    );
    // La copia (reimpresión) no se vuelve a guardar: ya está.
    if (!esCopia) {
      unawaited(DocumentoService.instance.guardarVenta(bytes: bytes, numeroFactura: numeroFactura));
    }
    if (soloGuardar) return;
    await _abrirPdf(bytes, 'Recibo_$numeroFactura.pdf');
  }

  // ══════════════════════════════════════════════════════════════
  //  CAMBIO / DEVOLUCIÓN
  // ══════════════════════════════════════════════════════════════

  static Future<Uint8List> comprobanteDevolucionBytes({
    required DevolucionModel dev,
    String nit = '', String direccion = '', String telefono = '',
  }) async {
    final r = await _R.cargar();
    final esCambio = dev.tipo == 'cambio';
    final devId = 'DEV-${dev.id}';
    final tipoDif = (dev.tipoDiferencia ?? 'exacto').toLowerCase();
    final dif = dev.diferencia ?? 0;
    final llevaTotal = dev.totalReemplazo ??
        (dev.reemplazos.isNotEmpty ? dev.reemplazos.fold<double>(0, (a, x) => a + x.subtotal) : dev.subtotalReemplazo);
    final reembolso = dev.reembolsado;
    // Saldo a favor que quedó en un bono (en cambios viejos venía en la diferencia).
    final aBono = dev.aBono > 0 ? dev.aBono : (tipoDif == 'saldo_favor' ? dif : 0.0);
    final vence = dev.bonoVence;

    return r.documento([
      r.encabezado(dev.tiendaNombre, nit: nit, direccion: direccion, telefono: telefono, iva: false),
      r.etiqueta(esCambio ? 'CAMBIO' : 'DEVOLUCIÓN'),
      r.numero(devId, [
        '${dev.ventaNumero.startsWith('SEP') ? 'Separado' : 'Venta'} ${dev.ventaNumero}',
        _fechaHora(dev.createdAt.toLocal()),
        if (dev.empleadoNombre.isNotEmpty) 'Atendió: ${_corto(dev.empleadoNombre)}',
      ]),
      if (dev.clienteNombre.isNotEmpty && dev.clienteNombre != 'Consumidor Final') r.par('Cliente', dev.clienteNombre),
      r.lbl('Devolvió'),
      for (final d in dev.detalles)
        r.item(d.productoNombre,
            detalle: '${_cant(d.cantidad)} × ${_p(d.precioUnitario)}'
                '${d.aAverias ? ' · a averías' : ''}${d.motivo.isNotEmpty ? ' · ${d.motivo}' : ''}',
            valor: _p(d.subtotal)),
      if (esCambio) ...[
        r.lbl('Se lleva'),
        if (dev.reemplazos.isNotEmpty)
          for (final x in dev.reemplazos)
            r.item(x.productoNombre, detalle: '${_cant(x.cantidad)} × ${_p(x.precioUnitario)}', valor: _p(x.subtotal))
        else if (dev.productoReemplazoNombre != null)
          r.item(dev.productoReemplazoNombre!,
              detalle: dev.cantidadReemplazo == null ? null : '${_cant(dev.cantidadReemplazo!)} unidad(es)',
              valor: dev.subtotalReemplazo == null ? null : _p(dev.subtotalReemplazo!)),
        if (llevaTotal != null) ...[
          pw.SizedBox(height: 3),
          r.par('Lo devuelto vale', _p(dev.totalDevuelto), gris: true),
          r.par('Lo que se lleva vale', _p(llevaTotal), gris: true),
        ],
        if (dev.abonadoCredito > 0) r.par('Abonado a su deuda', _p(dev.abonadoCredito)),
        if (tipoDif == 'cobrar' && dif > 0)
          r.caja('PAGÓ DE DIFERENCIA', dif)
        else if (tipoDif == 'devolver' && dif > 0)
          r.caja('SE LE DEVOLVIÓ', dif, tono: 'a')
        else if (aBono <= 0 && dev.abonadoCredito <= 0)
          r.caja('CAMBIO EXACTO', 0),
        if (aBono > 0) r.caja('SALDO A FAVOR', aBono),
        if ((tipoDif == 'cobrar' || tipoDif == 'devolver') && dif > 0 && (dev.metodoPagoDiferencia ?? '').isNotEmpty)
          r.par('En ${_medio(dev.metodoPagoDiferencia!).toLowerCase()}', '', gris: true),
      ] else ...[
        r.total('DEVUELTO', dev.totalDevuelto),
        if (dev.abonadoCredito > 0) r.par('Abonado a su deuda', _p(dev.abonadoCredito)),
        if (aBono > 0) r.par('Saldo a favor (bono)', _p(aBono)),
        if (reembolso > 0) r.par('Devuelto en ${_medio(dev.metodoDevolucion).toLowerCase()}', _p(reembolso)),
      ],
      if (dev.bonoCodigo != null) ...[
        pw.SizedBox(height: 3),
        r.par('Bono ${dev.bonoCodigo}', vence == null ? '' : 'vence ${_fecha(vence)}'),
        r.par('Úsalo como pago en tu próxima compra.', '', gris: true),
      ],
      if (dev.autorizadoPorNombre != null) r.par('Autorizó', _corto(dev.autorizadoPorNombre!), gris: true),
      if (dev.motivoPlata.trim().isNotEmpty) r.par('Motivo: ${dev.motivoPlata.trim()}', '', gris: true),
      if (dev.observaciones.isNotEmpty) ...[
        pw.SizedBox(height: 4),
        r.par('Nota: ${dev.observaciones}', '', gris: true),
      ],
      r.codigo(devId),
      r.pie('¡Gracias!', 'Guarda este comprobante como respaldo.'),
    ]);
  }

  static Future<void> imprimirComprobanteDevolucion({
    required DevolucionModel dev,
    required String          empresaNombre,
    String                   nit       = '',
    String                   direccion = '',
    String                   telefono  = '',
  }) async {
    final bytes = await comprobanteDevolucionBytes(dev: dev, nit: nit, direccion: direccion, telefono: telefono);
    final devId = 'DEV-${dev.id}';
    unawaited(DocumentoService.instance.guardarDevolucion(bytes: bytes, referencia: devId));
    await _abrirPdf(bytes, 'Comprobante_$devId.pdf');
  }

  // ══════════════════════════════════════════════════════════════
  //  SEPARADO
  // ══════════════════════════════════════════════════════════════

  /// [copias]: vacío = recibo de siempre; si no, una hoja por copia
  /// ('cliente' / 'comercio').
  static Future<Uint8List> separadoBytes({
    required Separado separado,
    String nit = '', String direccion = '', String telefono = '',
    List<String> copias = const [],
  }) async {
    final r = await _R.cargar();
    final hojas = [
      for (final c in (copias.isEmpty ? const <String?>[null] : copias))
        _hojaSeparado(r, separado, c, nit: nit, direccion: direccion, telefono: telefono),
    ];
    return r.documentoVarias(hojas);
  }

  static List<pw.Widget> _hojaSeparado(_R r, Separado separado, String? copia,
      {String nit = '', String direccion = '', String telefono = ''}) {
    final s = separado;
    final comercio = copia == 'comercio';
    final sepId = 'SEP-${s.id}';
    final limite = DateTime.tryParse(s.fechaLimite ?? '');
    final frac = s.total > 0 ? s.abonoAcumulado / s.total : 0.0;
    final entregado = s.entregadoAt != null;
    return [
      r.encabezado(s.tiendaNombre, nit: nit, direccion: direccion, telefono: telefono, iva: false),
      r.etiqueta(copia == null ? 'SEPARADO' : comercio ? 'SEPARADO · COPIA COMERCIO' : 'SEPARADO · COPIA CLIENTE'),
      r.numero(sepId, [_fechaHora(s.createdAt.toLocal()),
        if ((s.empleadoNombre ?? '').isNotEmpty) 'Atendió: ${_corto(s.empleadoNombre)}']),
      r.lbl('Cliente'),
      r.item(s.clienteNombre, fuerte: true, detalle: [
        if ((s.clienteCedulaNit ?? '').isNotEmpty) 'C.C. ${s.clienteCedulaNit}',
        if (!comercio && (s.clienteTelefono ?? '').isNotEmpty) s.clienteTelefono!,
      ].join(' · ')),
      if (comercio && (s.clienteTelefono ?? '').isNotEmpty)
        r.par('Cel', s.clienteTelefono!),
      r.lbl('Productos'),
      for (final d in s.detalles)
        r.item(d.productoNombre, detalle: '${_cant(d.cantidad)} × ${_p(d.precioUnitario)}', valor: _p(d.subtotal)),
      r.total('TOTAL', s.total),
      if (s.abonos.isNotEmpty) ...[
        r.lbl('Abonos'),
        for (final a in s.abonos)
          r.par('${a.createdAt.toLocal().day} ${_meses[a.createdAt.toLocal().month]} · ${_medio(a.metodoPago).toLowerCase()}',
              _p(a.monto), fuerte: false),
      ],
      pw.SizedBox(height: 3),
      r.par('Abonado', _p(s.abonoAcumulado)),
      r.avance(frac.toDouble()),
      if (s.saldoPendiente > 0)
        r.caja('FALTA', s.saldoPendiente, tono: 'a')
      else
        r.caja(entregado ? 'PAGADO Y ENTREGADO' : 'PAGADO · LISTO PARA RECOGER', 0),
      if (limite != null && s.saldoPendiente > 0) ...[
        pw.SizedBox(height: 4),
        r.par('Paga antes del', _fecha(limite)),
      ],
      r.codigo(sepId),
      if (comercio)
        r.firma('Firma del cliente', 'Acepto la fecha límite de este separado')
      else
        r.pie('Guarda este comprobante', 'Lo necesitas para abonar y para recoger tus productos.'),
    ];
  }

  static Future<void> imprimirSeparado({
    required Separado separado,
    required String   empresaNombre,
    String            nit       = '',
    String            direccion = '',
    String            telefono  = '',
    bool              soloGuardar = false,
    List<String>      copias = const [],
  }) async {
    final bytes = await separadoBytes(separado: separado, nit: nit, direccion: direccion, telefono: telefono,
        copias: copias);
    final sepId = 'SEP-${separado.id}';
    unawaited(DocumentoService.instance.guardarSeparado(bytes: bytes, numeroSeparado: sepId));
    if (soloGuardar) return;
    await _abrirPdf(bytes, 'Separado_$sepId.pdf');
  }

  // ══════════════════════════════════════════════════════════════
  //  BONO DE SALDO A FAVOR (separado cancelado)
  // ══════════════════════════════════════════════════════════════

  static Future<Uint8List?> bonoSaldoFavorBytes({
    required Separado separado, required String empresaNombre,
    String nit = '', String direccion = '', String telefono = '',
  }) async {
    final codigo = separado.bonoCodigo;
    if (codigo == null) return null;
    final r = await _R.cargar();
    final saldo = separado.bonoSaldo ?? separado.abonoAcumulado;
    final vence = DateTime.tryParse(separado.bonoVence ?? '');
    return r.documento([
      r.encabezado(separado.tiendaNombre.isNotEmpty ? separado.tiendaNombre : empresaNombre,
          nit: nit, direccion: direccion, telefono: telefono, iva: false),
      r.etiqueta('BONO · SALDO A FAVOR'),
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 10),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: _verdeLn, width: 1),
            borderRadius: pw.BorderRadius.circular(6), color: _verdeBg),
        child: pw.Column(children: [
          pw.Text(codigo, style: r.s(15, f: r.xbold, ls: 2)),
          pw.SizedBox(height: 3),
          pw.Text(_p(saldo), style: r.s(20, f: r.xbold, c: _verde)),
        ]),
      ),
      pw.SizedBox(height: 6),
      r.par('Cliente', separado.clienteNombre),
      r.par('Origen', 'Separado SEP-${separado.id} cancelado'),
      if (vence != null) r.par('Válido hasta', _fecha(vence)),
      r.codigo(codigo),
      r.pie('Úsalo en tu próxima compra',
          'Si compras algo de mayor valor pagas la diferencia; si es de menor valor, '
          'el resto queda en el bono. No se cambia por dinero.'),
    ]);
  }

  static Future<void> imprimirBonoSaldoFavor({
    required Separado separado,
    required String   empresaNombre,
    String            nit       = '',
    String            direccion = '',
    String            telefono  = '',
  }) async {
    final bytes = await bonoSaldoFavorBytes(separado: separado, empresaNombre: empresaNombre,
        nit: nit, direccion: direccion, telefono: telefono);
    if (bytes == null) return;
    await _abrirPdf(bytes, 'Bono_${separado.bonoCodigo}.pdf');
  }

  // ══════════════════════════════════════════════════════════════
  //  BONO DE REGALO (vendido en Bonos)
  // ══════════════════════════════════════════════════════════════

  /// El recibo del bono de regalo cuando no hay impresora térmica: antes
  /// no salía nada.
  static Future<Uint8List> bonoRegaloBytes({
    required String codigo, required double valor, required String metodoPago,
    required String tiendaNombre, String cajeroNombre = '', String numeroFactura = '',
    double montoRecibido = 0, double vuelta = 0, String fechaVencimiento = '',
    String nit = '', String direccion = '', String telefono = '',
  }) async {
    final r = await _R.cargar();
    final vence = DateTime.tryParse(fechaVencimiento);
    return r.documento([
      r.encabezado(tiendaNombre, nit: nit, direccion: direccion, telefono: telefono, iva: false),
      r.etiqueta('BONO DE REGALO'),
      r.numero(numeroFactura.isEmpty ? codigo : numeroFactura, [
        _fechaHora(DateTime.now()),
        if (cajeroNombre.isNotEmpty) 'Atendió: ${_corto(cajeroNombre)}',
      ]),
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 10),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: _verdeLn, width: 1),
            borderRadius: pw.BorderRadius.circular(6), color: _verdeBg),
        child: pw.Column(children: [
          pw.Text(codigo, style: r.s(15, f: r.xbold, ls: 2)),
          pw.SizedBox(height: 3),
          pw.Text(_p(valor), style: r.s(20, f: r.xbold, c: _verde)),
        ]),
      ),
      pw.SizedBox(height: 6),
      r.par('Pagó con', _medio(metodoPago)),
      if (metodoPago == 'efectivo' && montoRecibido > 0) ...[
        r.par('Recibido', _p(montoRecibido)),
        if (vuelta > 0) r.par('Vueltas', _p(vuelta)),
      ],
      if (vence != null) r.par('Válido hasta', _fecha(vence)),
      r.codigo(codigo),
      r.pie('Úsalo como pago en la tienda',
          'Si compras algo de mayor valor pagas la diferencia; si es de menor valor, '
          'el resto queda en el bono. No se cambia por dinero.'),
    ]);
  }

  static Future<void> imprimirBonoRegalo({
    required String codigo, required double valor, required String metodoPago,
    required String tiendaNombre, String cajeroNombre = '', String numeroFactura = '',
    double montoRecibido = 0, double vuelta = 0, String fechaVencimiento = '',
    String nit = '', String direccion = '', String telefono = '',
  }) async {
    final bytes = await bonoRegaloBytes(codigo: codigo, valor: valor, metodoPago: metodoPago,
        tiendaNombre: tiendaNombre, cajeroNombre: cajeroNombre, numeroFactura: numeroFactura,
        montoRecibido: montoRecibido, vuelta: vuelta, fechaVencimiento: fechaVencimiento,
        nit: nit, direccion: direccion, telefono: telefono);
    await _abrirPdf(bytes, 'Bono_$codigo.pdf');
  }

  // ══════════════════════════════════════════════════════════════
  //  ABONO A SEPARADO
  // ══════════════════════════════════════════════════════════════

  static Future<Uint8List> reciboAbonoBytes({
    required Separado separado, required double monto, required String metodoPago,
    String nit = '', String direccion = '', String telefono = '', DateTime? fecha,
    List<String> copias = const [], bool reimpresion = false,
  }) async {
    final r = await _R.cargar();
    final s = separado;
    final sepId = 'SEP-${s.id}';
    // [separado] es como estaba antes de este abono.
    final abonado = s.abonoAcumulado + monto;
    final falta = (s.total - abonado).clamp(0.0, double.infinity);
    return r.documentoVarias([
      for (final copia in (copias.isEmpty ? const <String?>[null] : copias))
        _hojaAbono(r, s, sepId, copia, monto, metodoPago, abonado, falta, fecha, reimpresion,
            nit: nit, direccion: direccion, telefono: telefono),
    ]);
  }

  static List<pw.Widget> _hojaAbono(_R r, Separado s, String sepId, String? copia, double monto, String metodoPago,
      double abonado, double falta, DateTime? fecha, bool reimpresion,
      {String nit = '', String direccion = '', String telefono = ''}) {
    final comercio = copia == 'comercio';
    return [
      r.encabezado(s.tiendaNombre, nit: nit, direccion: direccion, telefono: telefono, iva: false),
      r.etiqueta(copia == null ? 'ABONO' : comercio ? 'ABONO · COPIA COMERCIO' : 'ABONO · COPIA CLIENTE'),
      if (reimpresion) r.copia(),
      r.numero(sepId, [_fechaHora((fecha ?? DateTime.now()).toLocal())]),
      r.lbl('Cliente'),
      r.item(s.clienteNombre, fuerte: true),
      r.total(reimpresion ? 'ABONÓ' : 'ABONÓ HOY', monto),
      r.par('Por ${_medio(metodoPago).toLowerCase()}', _p(monto)),
      r.lbl('El separado'),
      r.par('Total', _p(s.total)),
      r.par(reimpresion ? 'Abonado hasta ese día' : 'Abonado hasta hoy', _p(abonado)),
      r.avance(s.total > 0 ? (abonado / s.total).toDouble() : 0),
      if (falta > 0) r.caja('FALTA', falta, tono: 'a') else r.caja('¡PAGADO! LISTO PARA RECOGER', 0),
      r.codigo(sepId),
      if (comercio)
        r.firma('Firma del cliente', 'Confirmo este abono a mi separado')
      else
        r.pie('¡Gracias!', 'Guarda este comprobante con el del separado.'),
    ];
  }

  /// Genera el recibo del abono en PDF, lo guarda (local + servidor) y,
  /// si [abrir] es true, lo muestra o lo manda a imprimir.
  static Future<void> imprimirReciboAbono({
    required Separado separado,
    required double   monto,
    required String   metodoPago,
    required String   empresaNombre,
    String            nit       = '',
    String            direccion = '',
    String            telefono  = '',
    bool              abrir     = true,
    DateTime?         fecha,
    List<String>      copias    = const [],
    bool              reimpresion = false,
  }) async {
    final bytes = await reciboAbonoBytes(separado: separado, monto: monto, metodoPago: metodoPago,
        nit: nit, direccion: direccion, telefono: telefono, fecha: fecha, copias: copias, reimpresion: reimpresion);
    if (reimpresion) {
      // Ya quedó guardado cuando se abonó: solo se muestra.
      await _abrirPdf(bytes, 'Abono_SEP-${separado.id}_copia.pdf');
      return;
    }
    // La referencia usa el id numérico porque así lo busca el detalle del
    // abono en Reportes ("abono_<id>_").
    await DocumentoService.instance.guardarAbono(
      bytes: bytes,
      referencia: '${separado.id}_${DateTime.now().millisecondsSinceEpoch}',
    );
    if (abrir) await _abrirPdf(bytes, 'Abono_SEP-${separado.id}.pdf');
  }
}
