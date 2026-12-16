// Documentos carta en el estilo nuevo: orden de compra, recepción,
// cotización y reporte del día. Datos reales del servidor
// (fixtures_carta.json; la recepción se hizo y se deshizo en una transacción).
// Con --dart-define=PDF_DIR=<carpeta> guarda los PDF para mirarlos.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pos_multitienda_app/core/api_client.dart';
import 'package:pos_multitienda_app/models/contabilidad_models.dart';
import 'package:pos_multitienda_app/models/item_carrito.dart';
import 'package:pos_multitienda_app/models/producto.dart';
import 'package:pos_multitienda_app/providers/reportes_provider.dart';
import 'package:pos_multitienda_app/services/compras_pdf_service.dart';
import 'package:pos_multitienda_app/services/cotizacion_pdf_service.dart';
import 'package:pos_multitienda_app/services/pdf/carta_pdf.dart';
import 'package:pos_multitienda_app/services/pdf/reporte_dia_pdf.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _pdfDir = String.fromEnvironment('PDF_DIR');
late Map<String, dynamic> _real;

Future<void> _guardar(String n, Uint8List b) async {
  if (_pdfDir.isEmpty) return;
  await File('$_pdfDir${Platform.pathSeparator}$n').writeAsBytes(b);
}

int _paginas(Uint8List b) =>
    RegExp(r'/Type\s*/Page[^s]').allMatches(latin1.decode(b, allowInvalid: true)).length;

/// El servidor falso: lo que contestó el real ese día.
class _Falso implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    final dia = _real['dia'] as Map<String, dynamic>;
    final cuerpo = switch (o.path) {
      final p when p.contains('/ventas/lista/') => dia['ventas'],
      final p when p.contains('/separados/abonos/') => dia['abonos'],
      final p when p.contains('/devoluciones/lista/') => dia['devoluciones'],
      _ => <dynamic>[],
    };
    return ResponseBody.fromString(jsonEncode(cuerpo), 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  setUpAll(() async {
    _real = jsonDecode(await File('test/fixtures_carta.json').readAsString()) as Map<String, dynamic>;
    pw.Font f(String p) => pw.Font.ttf(ByteData.sublistView(File(p).readAsBytesSync()));
    Carta.fuentesDePrueba = (
      f(r'C:\Windows\Fonts\segoeui.ttf'), f(r'C:\Windows\Fonts\seguisb.ttf'), f(r'C:\Windows\Fonts\segoeuib.ttf'),
    );
  });

  test('plata en formato colombiano', () {
    expect(pesos(1234500), '\$1.234.500');
    expect(pesos(-12500), '−\$12.500');
    expect(cantidad(3), '3');
  });

  test('orden de compra (a crédito, con producto nuevo y observaciones)', () async {
    final oc = Map<String, dynamic>.from(_real['orden'] as Map);
    final b = await ComprasPDFService.ordenCompraBytes(oc);
    await _guardar('orden_compra.pdf', b);
    expect(_paginas(b), 1);
  });

  test('orden de compra larga: pasa de hoja', () async {
    final oc = Map<String, dynamic>.from(_real['orden'] as Map);
    final det = (oc['detalles'] as List).cast<Map<String, dynamic>>();
    oc['detalles'] = [for (var i = 0; i < 70; i++) det[i % det.length]];
    final b = await ComprasPDFService.ordenCompraBytes(oc);
    await _guardar('orden_compra_larga.pdf', b);
    expect(_paginas(b), greaterThan(1));
  });

  test('recepción de mercancía', () async {
    final r = _real['recepcion'] as Map<String, dynamic>;
    final b = await ComprasPDFService.recepcionBytes(
        Map<String, dynamic>.from(r['compra'] as Map), Map<String, dynamic>.from(r['resultado'] as Map));
    await _guardar('recepcion.pdf', b);
    expect(_paginas(b), 1);
  });

  test('recepción en parte: costo de lo que llegó y sello «en parte»', () async {
    final compra = {
      'numero_orden': 'OC-0031', 'proveedor_nombre': 'Bolsos del Valle', 'tienda_nombre': 'Centro',
      'total': '900000', 'estado': 'pendiente', 'fecha_orden': '2026-12-01T09:00:00',
      'fecha_recepcion': '2026-12-05T10:00:00', 'a_credito': false,
    };
    final resultado = {
      'estado': 'parcial', 'tienda': 'Centro', 'valor_recibido': 240000, 'total': 900000,
      'productos': [
        {'producto': 'Bolso tejido', 'cantidad_recibida': 4, 'precio_compra': 60000, 'precio_venta': 128000,
         'es_nuevo': false, 'stock_actual': 9},
      ],
    };
    final b = await ComprasPDFService.recepcionBytes(compra, resultado);
    await _guardar('recepcion_parcial.pdf', b);
    expect(_paginas(b), 1);
  });

  test('cotización con precio por mayor y descuento', () async {
    Producto p(int id, String n, double precio, {double? mayor, String ref = ''}) => Producto(
        id: id, nombre: n, precio: precio, categoria: '', referencia: ref,
        precioMayoreo: mayor, manejaMayoreo: mayor != null, umbralMayoreo: mayor != null ? 6 : null);
    final items = [
      ItemCarrito(producto: p(1, 'Blusa lino manga corta', 55000, mayor: 45000, ref: 'BL-204'), cantidad: 6),
      ItemCarrito(producto: p(2, 'Jean tiro alto azul', 89900, ref: 'JN-11'), cantidad: 2),
      ItemCarrito(producto: p(3, 'Pulsera tejida', 12500), cantidad: 3),
    ];
    final subtotal = items.fold<double>(0, (s, i) => s + i.subtotal);
    final b = await CotizacionPdfService.cotizacionBytes(
      items: items, descuento: 10000, total: subtotal - 10000,
      empresaNombre: 'Consentida', tiendaNombre: 'Consentida Boutique 27',
      cajeroNombre: 'Ginna Montilla', clienteNombre: 'María Fernanda López',
      numero: 'COT-20261201-104500', fecha: DateTime(2026, 12, 1, 10, 45),
    );
    await _guardar('cotizacion.pdf', b);
    expect(_paginas(b), 1);
  });

  test('reporte del día con cambios y gastos (datos reales del 14 nov)', () async {
    SharedPreferences.setMockInitialValues({});
    ApiClient.instance.httpClientAdapter = _Falso();
    final dia = _real['dia'] as Map<String, dynamic>;
    final rep = ReportesProvider();
    await rep.cargarVentas(tiendaId: 1, fecha: dia['fecha'] as String);
    expect(rep.ventas.length, 13);
    expect(rep.devoluciones.length, 3);
    final gastos = [for (final g in (dia['gastos'] as List)) Gasto.fromJson(Map<String, dynamic>.from(g as Map))];
    final b = await reporteDiaBytes(
      rep: rep, fecha: dia['fecha'] as String, tiendaNombre: dia['tienda'] as String,
      empresaNombre: dia['empresa'] as String, gastos: gastos,
    );
    await _guardar('reporte_dia.pdf', b);
    expect(_paginas(b), greaterThanOrEqualTo(1));
  });
}
