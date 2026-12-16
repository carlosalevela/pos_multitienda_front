// Lo que sale en la tirilla de la impresora térmica dice lo que pasó:
// método de pago, fecha de la venta, saldo a favor y separados.

import 'dart:convert';

import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/models/devolucion_model.dart';
import 'package:pos_multitienda_app/models/item_carrito.dart';
import 'package:pos_multitienda_app/models/producto.dart';
import 'package:pos_multitienda_app/models/separado.dart';
import 'package:pos_multitienda_app/models/sesion_caja.dart';
import 'package:pos_multitienda_app/services/metodo_pago_texto.dart';
import 'package:pos_multitienda_app/services/thermal_printer_service.dart';

String _txt(List<int> b) => latin1.decode(b, allowInvalid: true);

final _items = [
  ItemCarrito(producto: Producto(id: 1, nombre: 'Bolso tejido', precio: 64000, categoria: ''), cantidad: 1),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('método de pago: nada desconocido sale como «Efectivo»', () {
    expect(textoMetodoPago('credito'), 'Crédito');
    expect(textoMetodoPago('saldo_favor'), 'Saldo a favor (bono)');
    expect(textoMetodoPago('Efectivo + Transferencia'), 'Efectivo + Transferencia');
    expect(textoMetodoPago('bono_transferencia', corto: true), 'Bono+Tra.');
    expect(textoMetodoPago('algo_nuevo'), 'Algo nuevo');
    expect(textoMetodoPago(''), 'Efectivo');
  });

  test('venta: mixto con transferencia, a crédito y reimpresa con su fecha', () async {
    final mixto = _txt(await ThermalPrinterService.buildRecibo(
      items: _items, numeroFactura: 'FAC-000038', tiendaNombre: 'Centro', cajeroNombre: 'Ana',
      metodoPago: 'mixto', descuento: 0, total: 64000, montoRecibido: 64000, vuelto: 0,
      montoEfectivo: 40000, montoTarjeta: 24000, metodoOtro: 'transferencia',
      fecha: DateTime(2026, 11, 12, 15, 30), esCopia: true, paperSize: PaperSize.mm80,
    ));
    expect(mixto, contains('Transferencia:'));
    expect(mixto, isNot(contains('Tarjeta:')));
    expect(mixto, contains('12/11/2026'), reason: 'la fecha de la venta, no la de hoy');

    final credito = _txt(await ThermalPrinterService.buildRecibo(
      items: _items, numeroFactura: 'FAC-000039', tiendaNombre: 'Centro', cajeroNombre: 'Ana',
      metodoPago: 'credito', descuento: 0, total: 64000, montoRecibido: 0, vuelto: 0,
    ));
    expect(credito, contains('dito'));
    expect(RegExp(r'Metodo[^\n]*Efectivo').hasMatch(credito), isFalse);
  });

  test('abono pagado con varios métodos y copia del comercio con firma', () async {
    final s = Separado.fromJson({
      'id': 27, 'tienda': 1, 'tienda_nombre': 'Centro', 'cliente': 3, 'cliente_nombre': 'Marta Ruiz',
      'total': '120000', 'abono_acumulado': '60000', 'saldo_pendiente': '60000', 'estado': 'activo',
      'created_at': '2026-11-20T10:00:00', 'detalles': [], 'abonos': [], 'motivo_cancelacion': '',
    });
    final t = _txt(await ThermalPrinterService.buildReciboAbono(
      separado: s, monto: 60000, metodoPago: 'Efectivo + Transferencia', empresaNombre: 'Centro',
      copia: 'comercio', reimpresion: true, fecha: DateTime(2026, 12, 12, 10),
    ));
    expect(t, contains('Efectivo + Transferencia'));
    expect(t, contains('COPIA COMERCIO'));
    expect(t, contains('REIMPRESION'));
    expect(t, contains('Firma del cliente'));
    expect(t, contains('12/12/2026'));
    expect(t, contains('SEPARADO COMPLETAMENTE PAGADO'));
  });

  test('comprobante: devolución de un separado, parte en plata y parte en bono', () async {
    final d = DevolucionModel.fromJson({
      'id': 7, 'venta': null, 'venta_numero': 'SEP-000001', 'tienda': 1, 'tienda_nombre': 'Centro',
      'empleado': 1, 'empleado_nombre': 'Ana', 'cliente_nombre': 'Carolina Paz', 'tipo': 'devolucion',
      'estado': 'procesada', 'total_devuelto': '64000', 'a_bono': '24000', 'metodo_devolucion': 'transferencia',
      'created_at': '2026-12-15T15:00:00-05:00', 'observaciones': '',
      'detalles': [{'id': 1, 'producto': 1, 'producto_nombre': 'Bolso tejido', 'cantidad': '1',
                    'precio_unitario': '64000', 'subtotal': '64000', 'motivo': ''}],
      'reemplazos': [],
    });
    final t = _txt(await ThermalPrinterService.buildComprobanteDevolucion(dev: d, empresaNombre: 'Centro'));
    expect(t, contains('Separado:'));
    expect(t, isNot(contains('Fact. orig.')));
    expect(t, contains('Se le devolvio:'));
    expect(t, contains('40.000'), reason: '64.000 - 24.000 en bono');
    expect(t, contains('Transferencia'));
  });

  test('cierre: cambio que quedó en bono, devolución a bono y cambio de un separado', () async {
    final sesion = SesionCaja(
      id: 41, estado: 'cerrada', saldo_inicial: 100000, saldo_final: 119000,
      fecha_apertura: DateTime(2026, 12, 15, 8), fecha_cierre: DateTime(2026, 12, 15, 20),
      ventasTotal: 0, numTransacciones: 0, montoEsperado: 119000,
      tiendaNombre: 'Centro', empleadoNombre: 'Ana',
    );
    final t = _txt(await ThermalPrinterService.buildCierreTurno(
      sesion: sesion, empresaNombre: 'Centro', metodosPago: const {}, totalGastos: 0,
      paperSize: PaperSize.mm80,
      devolucionesDia: [
        {'id': 1, 'venta_numero': 'FAC-000040', 'tipo': 'cambio', 'tipo_diferencia': 'saldo_favor',
         'total_devuelto': 64000, 'diferencia': 44000, 'metodo': 'saldo_favor', 'a_bono': 44000,
         'bono_codigo': 'BON-YTBX', 'producto_reemplazo': 'Monedero',
         'productos_devueltos': [{'producto': 'Bolso tejido', 'cantidad': 1}]},
        {'id': 2, 'venta_numero': 'FAC-000041', 'tipo': 'devolucion', 'tipo_diferencia': '',
         'total_devuelto': 30000, 'diferencia': 0, 'metodo': 'saldo_favor', 'a_bono': 30000,
         'productos_devueltos': [{'producto': 'Gorra', 'cantidad': 1}]},
        {'id': 3, 'venta_numero': 'SEP-000001', 'tipo': 'cambio', 'tipo_diferencia': 'cobrar',
         'total_devuelto': 128000, 'diferencia': 19000, 'metodo': 'efectivo', 'a_bono': 0,
         'producto_reemplazo': 'Bolso café',
         'productos_devueltos': [{'producto': 'Bolso tejido', 'cantidad': 2}]},
      ],
    ));
    expect(t, contains('Cambio+Bono'));
    expect(t, isNot(contains('Cambio Exacto')));
    expect(t, contains('A bono:'));
    expect(t, contains('BON-YTBX'));
    expect(t, isNot(contains('Dev.:')), reason: 'la devolución quedó toda en bono: no salió plata');
    expect(t, contains('SEP-000001'));
    expect(t, isNot(contains('FAC #')));
    expect(t, contains('Cambio+Cobro'));
  });
}
