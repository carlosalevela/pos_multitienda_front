// Registro de movimiento diario con ventas mixtas (turno real #81).
//
// FAC-000349 fue mixta: $11.000 en efectivo + $14.000 por Nequi. Antes la
// fila TRANSFERENCIAS solo sumaba las ventas pagadas enteras por
// transferencia ($28.000) y dejaba por fuera los $14.000 de Nequi.

import 'dart:convert';

import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/models/resumen_cierre.dart';
import 'package:pos_multitienda_app/models/sesion_historial.dart';
import 'package:pos_multitienda_app/screens/caja/widgets/registro_movimiento_diario.dart';
import 'package:pos_multitienda_app/services/registro_diario_builder.dart';
import 'package:pos_multitienda_app/services/thermal_printer_service.dart';

Map<String, dynamic> _v(String fac, String metodo, double total,
        {String? cuenta, double ef = 0, double tr = 0, double tar = 0}) =>
    {
      'numero_factura': fac,
      'metodo_pago': metodo,
      'total': total,
      'cuenta_tipo': cuenta,
      'monto_efectivo': ef,
      'monto_transferencia': tr,
      'monto_tarjeta': tar,
      'productos': [{'producto': 'X', 'cantidad': 1}],
    };

SesionHistorial _turno81({bool sinPartes = false}) {
  var ventas = [
    _v('342', 'transferencia', 28000, cuenta: 'nequi', tr: 28000),
    _v('343', 'efectivo', 26000, ef: 26000),
    _v('344', 'efectivo', 44500, ef: 44500),
    _v('345', 'efectivo', 5000, ef: 5000),
    _v('346', 'efectivo', 8000, ef: 8000),
    _v('347', 'efectivo', 19000, ef: 19000),
    _v('348', 'efectivo', 22000, ef: 22000),
    _v('349', 'mixto', 25000, cuenta: 'nequi', ef: 11000, tr: 14000),
  ];
  if (sinPartes) {
    // Servidor viejo: sin monto_* por venta.
    ventas = [for (final v in ventas) {...v}..removeWhere((k, _) => k.startsWith('monto_'))];
  }
  return SesionHistorial(
    id: 81, empleadoNombre: 'Carlos Velasco', tiendaNombre: 'Variedades Morenita',
    fechaApertura: '2026-11-29T12:01:00', fechaCierre: '2026-11-29T18:22:00',
    estado: 'cerrada', observaciones: '', saldoInicial: 100000,
    ventasEfectivo: 124500, ventasTarjeta: 0, ventasTransferencia: 28000,
    ventasMixto: 25000, ventasMixtoEfectivo: 11000, ventasMixtoTransferencia: 14000,
    ventasTotal: 177500, gastosTotal: 0,
    abonosEfectivo: 0, abonosTarjeta: 0, abonosTransferencia: 0, abonosTotal: 0,
    abonosCreditoEfectivo: 0, numAbonos: 0,
    devolucionesEfectivo: 0, numDevoluciones: 0, numCambiosProducto: 0,
    ventasDetalle: ventas,
    montoFinalSistema: 235500, montoFinalReal: 238500, diferencia: 3000,
    numTransacciones: 8,
  );
}

FilaRegistro _fila(RegistroMovimientoData d, String concepto) =>
    d.filas.firstWhere((f) => f.concepto == concepto);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Turno real #114: FAC-000471 fue bono $25.000 + Nequi $44.900. El detalle
  // del servidor manda ventas_bono = 25.000 (todo lo pagado con bono) y la
  // planilla lo ponía en BONOS REDIMIDOS y otra vez en BONOS + DIFERENCIA.
  test('bono + diferencia no se repite en BONOS REDIMIDOS (turno #114)', () {
    final s = SesionHistorial(
      id: 114, empleadoNombre: 'Leidy Estrada', tiendaNombre: 'Consentida',
      fechaApertura: '2026-12-15T09:36:00', fechaCierre: '2026-12-15T20:10:00',
      estado: 'cerrada', observaciones: '', saldoInicial: 100000,
      ventasEfectivo: 249500, ventasTarjeta: 423300, ventasTransferencia: 196500, ventasMixto: 0,
      ventasMixtoEfectivo: 0, ventasMixtoTransferencia: 0,
      ventasBono: 25000, ventasBonoNum: 0, ventasBonoTransferencia: 44900,
      ventasBonoDifBonoParte: 25000, ventasBonoDifNum: 1,
      ventasTotal: 939200, gastosTotal: 76800,
      abonosEfectivo: 548100, abonosTarjeta: 0, abonosTransferencia: 0, abonosTotal: 548100,
      abonosCreditoEfectivo: 0, numAbonos: 1,
      devolucionesEfectivo: 0, numDevoluciones: 1, numCambiosProducto: 0,
      ventasDetalle: [_v('471', 'bono_transferencia', 69900, cuenta: 'nequi', tr: 44900)],
      montoFinalSistema: 903600, montoFinalReal: 903600, diferencia: 0,
      numTransacciones: 12,
    );
    final d = construirRegistroDiario(s);
    expect(_fila(d, 'BONOS REDIMIDOS').montos, isEmpty);
    expect(_fila(d, 'BONOS + DIFERENCIA').montos, {MedioPago.nequi: 44900, MedioPago.bono: 25000});
    // El encabezado no cuenta el bono como plata nueva: 939.200 − 25.000 + 548.100.
    expect(d.totalVentas, 1462300);
  });

  test('desde el resumen del cierre sale igual (allá ventas.bono es solo el bono puro)', () {
    final r = ResumenCierre.fromJson({
      'sesion_id': 114, 'tienda_nombre': 'Consentida', 'empleado_nombre': 'Leidy Estrada',
      'fecha_apertura': '2026-12-15T09:36:00', 'monto_inicial': 100000, 'monto_esperado_caja': 903600,
      'ventas': {'efectivo': 249500, 'tarjeta': 423300, 'transferencia': 196500, 'total': 939200,
                 'bono': 0, 'bono_num': 0, 'bono_transferencia': 44900,
                 'bono_dif_bono_parte': 25000, 'bono_dif_num': 1, 'num_transacciones': 12},
      'gastos': {'efectivo': 0, 'otros': 76800, 'total': 76800, 'detalle': []},
      'ventas_detalle': [_v('471', 'bono_transferencia', 69900, cuenta: 'nequi', tr: 44900)],
    });
    final d = construirRegistroDiario(sesionDesdeResumen(r, montoFinal: 903600));
    expect(_fila(d, 'BONOS REDIMIDOS').montos, isEmpty);
    expect(_fila(d, 'BONOS + DIFERENCIA').montos[MedioPago.bono], 25000);
    expect(d.totalVentas, 939200 - 25000);
  });

  test('transferencias suma la parte Nequi de la venta mixta, en su columna', () {
    final d = construirRegistroDiario(_turno81());
    final tr = _fila(d, 'TRANSFERENCIAS');
    expect(tr.montos, {MedioPago.nequi: 42000});
    expect(tr.cantidad, 2);
    expect(_fila(d, 'VENTAS EN CAJA').montos[MedioPago.efectivo], 135500);
    expect(d.totalEntregado.montos[MedioPago.efectivo], 138500); // contado − base
  });

  test('con el servidor viejo (sin partes por venta) el total igual cuadra', () {
    final d = construirRegistroDiario(_turno81(sinPartes: true));
    final tr = _fila(d, 'TRANSFERENCIAS');
    expect(tr.montos.values.fold<double>(0, (a, b) => a + b), 42000);
  });

  test('paso 4 del cierre (desde el resumen) sale igual: Nequi 42.000', () {
    final r = ResumenCierre.fromJson({
      'sesion_id': 81, 'tienda_nombre': 'Variedades Morenita', 'empleado_nombre': 'Carlos Velasco',
      'fecha_apertura': '2026-11-29T12:01:00', 'monto_inicial': 100000, 'monto_esperado_caja': 235500,
      'ventas': {'efectivo': 124500, 'tarjeta': 0, 'transferencia': 28000, 'mixto': 25000,
                 'mixto_efectivo': 11000, 'mixto_transferencia': 14000, 'total': 177500,
                 'num_transacciones': 8},
      'gastos': {'efectivo': 0, 'otros': 0, 'total': 0, 'detalle': []},
      'ventas_detalle': _turno81().ventasDetalle,
    });
    expect(r.ventas.medioEfectivo, 135500);
    expect(r.ventas.medioTransferencia, 42000);
    expect(r.ventas.medioEfectivo + r.ventas.medioTarjeta + r.ventas.medioTransferencia +
        r.ventas.medioBono + r.ventas.medioOtros, r.ventas.total);
    final d = construirRegistroDiario(sesionDesdeResumen(r, montoFinal: 238500));
    expect(_fila(d, 'TRANSFERENCIAS').montos, {MedioPago.nequi: 42000});
    expect(_fila(d, 'SOBRANTES').montos[MedioPago.efectivo], 3000);
    expect(d.totalEntregado.montos[MedioPago.efectivo], 138500);
  });

  test('ticket del cierre: cuadre claro con el sobrante', () async {
    final bytes = await ThermalPrinterService.buildCierreHistorial(
        sesion: _turno81(), paperSize: PaperSize.mm80);
    final texto = latin1.decode(bytes, allowInvalid: true);
    for (final t in ['CUADRE DE EFECTIVO', 'Base de caja', '\$100.000', '= Debia haber', '\$235.500',
        'Contado', '\$238.500', 'SOBRANTE  +\$3.000', 'EFECTIVO A ENTREGAR', '\$138.500',
        '(incluye sobrante de \$3.000)']) {
      expect(texto, contains(t), reason: t);
    }
  });
}
