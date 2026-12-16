// El recibo del cierre no se cae por caracteres raros («—», «→», emojis…).

import 'dart:convert';

import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/models/sesion_caja.dart';
import 'package:pos_multitienda_app/services/thermal_printer_service.dart';
import 'package:pos_multitienda_app/services/ticket_texto.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cambia lo que la impresora no entiende y deja tildes y ñ', () {
    expect(textoParaTicket('Pago — EFECTIVO'), 'Pago - EFECTIVO');
    expect(textoParaTicket('− Gastos en efectivo'), '- Gastos en efectivo');
    expect(textoParaTicket('Nequi → Carlos'), 'Nequi -> Carlos');
    expect(textoParaTicket('“Billete” falso…'), '"Billete" falso...');
    expect(textoParaTicket('Camiseta 👕 niño'), 'Camiseta  niño');
    expect(textoParaTicket('Señora Martínez ¿pagó? «sí» · \$50.000'), 'Señora Martínez ¿pagó? «sí» · \$50.000');
    expect(textoParaTicket('Łódź Œuvre'), 'Lódz OEuvre');
    // Antes: así se caía.
    expect(() => latin1.encode('Pago — EFECTIVO'), throwsArgumentError);
    expect(() => latin1.encode(textoParaTicket('Pago — EFECTIVO 💵 → ✓')), returnsNormally);
  });

  test('el ticket del cierre sale aunque los datos traigan «—», emojis y flechas', () async {
    final sesion = SesionCaja(
      id: 41, estado: 'cerrada', saldo_inicial: 100000, saldo_final: 245000,
      fecha_apertura: DateTime(2026, 12, 12, 8), fecha_cierre: DateTime(2026, 12, 12, 20),
      ventasTotal: 150000, ventasEfectivo: 150000, numTransacciones: 2, gastosTotal: 5000,
      montoEsperado: 245000, tiendaNombre: 'Tienda Centro', empleadoNombre: 'Ana Pérez — cajera',
      observaciones: 'Faltó — EFECTIVO “billete” 💵',
    );
    final bytes = await ThermalPrinterService.buildCierreTurno(
      sesion: sesion,
      empresaNombre: 'Tienda Centro',
      metodosPago: {'efectivo': 150000},
      totalGastos: 5000,
      paperSize: PaperSize.mm80,
      resumenCuentas: [
        {'nombre': 'Nequi → Carlos', 'tipo_display': 'Nequi', 'sesion_total': 20000},
      ],
      gastosSesion: [
        {'categoria': 'Aseo — EFECTIVO', 'descripcion': 'Jabón 🧼', 'monto': '5000', 'metodo_pago': 'efectivo'},
      ],
      ventasDia: [
        {'id': 9, 'total': '150000', 'metodo_pago': 'efectivo', 'estado': 'completada', 'detalles': [
          {'producto_nombre': 'Camiseta 👕 – talla M', 'cantidad': '1', 'subtotal': '150000'},
        ]},
      ],
      separadosDia: [
        {'id': 3, 'total': '80000', 'metodo_pago': 'efectivo'}, // sin cliente → «—»
      ],
    );
    final texto = latin1.decode(bytes);
    expect(texto, contains('Aseo - EFECTIVO'));
    expect(texto, contains('Nequi -> Carlos'));
    expect(texto, contains('Faltó - EFECTIVO "billete"'));
    expect(texto, contains('CUADRE DE EFECTIVO'));
  });
}
