// Resumen de un cierre en el computador: la cuenta en una línea
// (Base + Entró − Salió = Debía haber, contra lo que contó), cómo pagaron, lo
// que pasó en el turno y los datos con la nota.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/models/sesion_historial.dart';
import 'package:pos_multitienda_app/screens/caja/widgets/detalle_cierre_pc.dart';

import 'ayuda_pc.dart';

SesionHistorial _sesion({double real = 130000, double gastos = 0, int numGastos = 0, String nota = ''}) =>
    SesionHistorial.fromJson({
      'id': 157, 'empleado_nombre': 'Viviana', 'tienda_nombre': 'Centro',
      'fecha_apertura': '2026-12-14T08:02:00', 'fecha_cierre': '2026-12-14T14:39:00',
      'estado': 'cerrada', 'observaciones': nota,
      'saldo_inicial': '100000', 'ventas_efectivo': '25022', 'ventas_tarjeta': '12500', 'ventas_transferencia': '12500',
      'ventas_total': '50022', 'gastos_total': '$gastos', 'num_gastos': numGastos, 'num_transacciones': 4,
      'monto_esperado': '${125022 - gastos}', 'monto_final_real': '$real', 'diferencia': '${real - 125022 + gastos}',
    });

Future<List<String>> _abrir(WidgetTester t, SesionHistorial s, {Size tam = const Size(1536, 900)}) async {
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final toques = <String>[];
  await t.pumpWidget(RepaintBoundary(
    key: marcoPc,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Builder(
          builder: (ctx) => Center(
            child: TextButton(
              key: const Key('abrir'),
              onPressed: () => showDialog<void>(
                context: ctx,
                barrierColor: const Color(0x73062A1E),
                builder: (_) => DetalleCierrePc(
                  sesion: s,
                  onFormato: () => toques.add('formato'),
                  onWhatsApp: () => toques.add('whatsapp'),
                  onPdf: () => toques.add('pdf'),
                ),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    ),
  ));
  await t.tap(find.byKey(const Key('abrir')));
  await t.pumpAndSettle();
  await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
  await t.pump();
  return toques;
}

Finder _en(String k, String texto) => find.descendant(of: find.byKey(Key(k)), matching: find.textContaining(texto));

void main() {
  setUpAll(letrasPc);

  test('la cuenta suma igual que el servidor', () {
    final c = CuentaCierre.de(_sesion(gastos: 7000, real: 118000));
    expect(c.base, 100000);
    expect(c.salio, 7000);
    expect(c.entro, 25022);
    expect(c.debia, 118022);
    expect(c.base + c.entro - c.salio, c.debia);
    expect(c.estado, EstadoCierre.falto);
    expect(CuentaCierre.de(_sesion(real: 125022)).estado, EstadoCierre.exacto);
  });

  testWidgets('sobró: la cuenta, cómo pagaron, lo que pasó y los botones', (t) async {
    final toques = await _abrir(t, _sesion(nota: 'Un cliente pagó con billete de \$50.000 y quedó de volver.'));
    expect(find.text('Cierre #157'), findsOneWidget);
    expect(find.textContaining('lunes 14 de diciembre · Viviana · Centro'), findsOneWidget);
    expect(find.text('La caja cuadró con sobrante'), findsOneWidget);
    expect(_en('cierre_cuenta', r'$100.000'), findsOneWidget);
    expect(_en('cierre_cuenta', r'$25.022'), findsOneWidget);
    expect(_en('cierre_cuenta', r'$125.022'), findsOneWidget);
    expect(_en('cierre_cuenta', r'$130.000'), findsOneWidget);
    expect(_en('cierre_resultado', 'SOBRÓ'), findsOneWidget);
    expect(_en('cierre_resultado', r'+$4.978'), findsOneWidget);
    expect(_en('cierre_pagos', '4 ventas'), findsOneWidget);
    expect(_en('cierre_pagos', '50%'), findsOneWidget);
    expect(_en('cierre_pagos', r'$50.022'), findsOneWidget);
    expect(_en('cierre_paso', '8:02 a. m.'), findsOneWidget);
    expect(_en('cierre_paso', '2:39 p. m.'), findsOneWidget);
    expect(_en('cierre_paso', 'duró 6 h 37 min'), findsOneWidget);
    expect(_en('cierre_paso', 'Gastos y devoluciones'), findsOneWidget);
    expect(_en('cierre_nota', 'quedó de volver'), findsOneWidget);
    await fotoPc(t, 'cierre_sobro.png');

    await t.tap(find.byKey(const Key('cierre_formato')));
    await t.tap(find.byKey(const Key('cierre_whatsapp')));
    await t.tap(find.byKey(const Key('cierre_pdf')));
    expect(toques, ['formato', 'whatsapp', 'pdf']);
    await t.tap(find.byKey(const Key('cierre_volver')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('cierre_pc')), findsNothing);
  });

  testWidgets('faltó, con gastos, en el computador de 640 de alto', (t) async {
    await _abrir(t, _sesion(gastos: 7000, numGastos: 1, real: 118000), tam: const Size(1536, 640));
    expect(t.takeException(), isNull);
    expect(find.text('A la caja le faltó plata'), findsOneWidget);
    expect(_en('cierre_resultado', 'FALTÓ'), findsOneWidget);
    expect(_en('cierre_resultado', r'−$22'), findsOneWidget);
    expect(_en('cierre_cuenta', r'$7.000'), findsOneWidget);
    expect(_en('cierre_paso', '1 gasto · sale del cajón'), findsOneWidget);
    expect(t.getRect(find.byKey(const Key('cierre_pc'))).bottom, lessThanOrEqualTo(640));
    await fotoPc(t, 'cierre_falto_640.png');
  });
}
