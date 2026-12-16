// Recibos de 8 cm: largo justo, cada parte del pago y un solo estilo.
// Usa una venta, un separado y un cambio reales (fixtures_recibos.json).
// Con --dart-define=PDF_DIR=<carpeta> guarda los PDF para mirarlos.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pos_multitienda_app/models/devolucion_model.dart';
import 'package:pos_multitienda_app/models/item_carrito.dart';
import 'package:pos_multitienda_app/models/producto.dart';
import 'package:pos_multitienda_app/models/separado.dart';
import 'package:pos_multitienda_app/screens/clientes/widgets/recibo_abono.dart' show antesDelAbono;
import 'package:pos_multitienda_app/services/recibo_pdf_service.dart';

const _pdfDir = String.fromEnvironment('PDF_DIR');
late Map<String, dynamic> _real;

Future<void> _guardar(String n, Uint8List b) async {
  if (_pdfDir.isEmpty) return;
  await File('$_pdfDir${Platform.pathSeparator}$n').writeAsBytes(b);
}

/// Texto del PDF (sin comprimir) para buscar palabras.
String _texto(Uint8List b) => latin1.decode(b, allowInvalid: true);

void main() {
  setUpAll(() async {
    _real = jsonDecode(await File('test/fixtures_recibos.json').readAsString()) as Map<String, dynamic>;
    pw.Font f(String p) => pw.Font.ttf(ByteData.sublistView(File(p).readAsBytesSync()));
    ReciboPdfService.fuentesDePrueba = (
      f(r'C:\Windows\Fonts\segoeui.ttf'), f(r'C:\Windows\Fonts\seguisb.ttf'), f(r'C:\Windows\Fonts\segoeuib.ttf'),
    );
  });

  test('venta FAC-000038: bono + efectivo, papel del largo justo', () async {
    final v = Map<String, dynamic>.from(_real['venta'] as Map);
    final items = [
      for (final d in (v['detalles'] as List).cast<Map>())
        ItemCarrito(producto: Producto(id: d['producto'] as int, nombre: '${d['producto_nombre']}',
            precio: double.parse('${d['precio_unitario']}'), categoria: ''), cantidad: double.parse('${d['cantidad']}').toInt()),
    ];
    final b = await ReciboPdfService.reciboVentaBytes(
      items: items, numeroFactura: 'FAC-000038', tiendaNombre: 'Consentida Boutique 27',
      cajeroNombre: 'Ginna Montilla', metodoPago: 'bono_efectivo', descuento: 0, total: 37500,
      montoRecibido: 0, vuelto: 0, venta: v,
      nit: '1081275502', direccion: 'Carrera 27 calle 18-12', telefono: '3167525926',
    );
    await _guardar('recibo_venta.pdf', b);
    // Alto del papel: ya no es la tira de 1,5 m (4252 pt).
    final alto = RegExp(r'/MediaBox\s*\[\s*0\s+0\s+[\d.]+\s+([\d.]+)').firstMatch(_texto(b));
    expect(alto, isNotNull);
    expect(double.parse(alto!.group(1)!), lessThan(900));
  });

  test('separado SEP-24 y abono a SEP-23', () async {
    final s = Separado.fromJson(Map<String, dynamic>.from(_real['sep'] as Map));
    await _guardar('recibo_separado.pdf', await ReciboPdfService.separadoBytes(separado: s,
        nit: '1081275502', telefono: '3167525926'));
    final s23 = Separado.fromJson(Map<String, dynamic>.from(_real['sep23'] as Map));
    await _guardar('recibo_abono.pdf', await ReciboPdfService.reciboAbonoBytes(
        separado: s23, monto: 2500, metodoPago: 'transferencia', telefono: '3167525926'));
  });

  test('reimprimir un abono viejo: cuentas de ese día, copia cliente y comercio', () async {
    final s = Separado.fromJson({
      'id': 27, 'tienda': 1, 'tienda_nombre': 'Centro', 'cliente': 3, 'cliente_nombre': 'Marta Ruiz',
      'total': '120000', 'abono_acumulado': '120000', 'saldo_pendiente': '0', 'estado': 'pagado',
      'created_at': '2026-11-20T10:00:00', 'detalles': [], 'motivo_cancelacion': '',
      'abonos': [
        {'id': 271, 'separado': 27, 'monto': '60000', 'metodo_pago': 'tarjeta', 'created_at': '2026-12-12T10:00:00'},
        {'id': 270, 'separado': 27, 'monto': '60000', 'metodo_pago': 'efectivo', 'created_at': '2026-11-20T10:00:00'},
      ],
    });
    // El primero: antes no había nada. El último: ya había 60.000 y quedó pagado.
    final primero = antesDelAbono(s, s.abonos.firstWhere((a) => a.id == 270));
    expect(primero.abonoAcumulado, 0);
    expect(primero.saldoPendiente, 120000);
    final ultimo = antesDelAbono(s, s.abonos.firstWhere((a) => a.id == 271));
    expect(ultimo.abonoAcumulado, 60000);
    final b = await ReciboPdfService.reciboAbonoBytes(separado: ultimo, monto: 60000, metodoPago: 'tarjeta',
        fecha: DateTime(2026, 12, 12, 10), copias: const ['cliente', 'comercio'], reimpresion: true,
        telefono: '3167525926');
    await _guardar('recibo_abono_reimpreso.pdf', b);
    expect(RegExp(r'/Type\s*/Page[^s]').allMatches(_texto(b)).length, 2, reason: 'una hoja por copia');
  });

  test('bono de regalo en PDF (sin impresora térmica)', () async {
    final b = await ReciboPdfService.bonoRegaloBytes(codigo: 'BON-7Q2K', valor: 50000, metodoPago: 'efectivo',
        tiendaNombre: 'Centro', cajeroNombre: 'Ginna Montilla', numeroFactura: 'FAC-000050',
        montoRecibido: 100000, vuelta: 50000, fechaVencimiento: '2027-12-15', telefono: '3167525926');
    await _guardar('recibo_bono_regalo.pdf', b);
    expect(b.length, greaterThan(1000));
  });

  test('cambio DEV-39: lo que devolvió, lo que se lleva y la diferencia', () async {
    final d = DevolucionModel.fromJson(Map<String, dynamic>.from(_real['dev'] as Map));
    await _guardar('recibo_cambio.pdf', await ReciboPdfService.comprobanteDevolucionBytes(dev: d,
        telefono: '3167525926'));
  });
}
