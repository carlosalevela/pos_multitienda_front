// Abonar a un separado en el computador: ventana en el centro con el
// separado a la izquierda (cómo queda, cómo ha pagado, fecha límite) y el
// pago a la derecha (método, monto, cambio, varios métodos, recibo).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/models/cuenta_bancaria.dart';
import 'package:pos_multitienda_app/models/pago_abono.dart';
import 'package:pos_multitienda_app/models/separado.dart';
import 'package:pos_multitienda_app/screens/separados/pc/abonar_pc.dart';

import 'ayuda_pc.dart';

final _hoy = DateTime(2026, 12, 14, 16, 20);

Separado _sep({String limite = '2026-12-10'}) => Separado.fromJson({
      'id': 24, 'tienda': 1, 'tienda_nombre': 'Centro', 'cliente': 3, 'cliente_nombre': 'Ana Gómez',
      'total': '150000', 'abono_acumulado': '70000', 'saldo_pendiente': '80000',
      'fecha_limite': limite, 'estado': 'activo', 'created_at': '2026-11-18T10:00:00',
      'detalles': [
        {'id': 1, 'producto': 1, 'producto_nombre': 'Chaqueta de jean · M', 'cantidad': '1', 'precio_unitario': '150000', 'subtotal': '150000'},
      ],
      'abonos': [
        {'id': 1, 'separado': 24, 'monto': '50000', 'metodo_pago': 'efectivo', 'empleado_nombre': 'Viviana Ruiz', 'created_at': '2026-11-18T10:05:00'},
        {'id': 2, 'separado': 24, 'monto': '20000', 'metodo_pago': 'transferencia', 'empleado_nombre': 'Ginna', 'created_at': '2026-12-01T15:00:00'},
      ],
    });

const _nequi = CuentaBancaria(id: 5, nombre: 'Nequi', tipo: 'nequi', tipoDisplay: 'Nequi', numero: '300…4412', activo: true, orden: 1);

class _Registro {
  final guardados = <(double, String, int?, List<PagoAbono>?)>[];
  final impresos = <(double, String)>[];
  final fechas = <DateTime>[];
  var cajon = 0;
  var abonado = 0;
}

Future<_Registro> _abrir(WidgetTester t, {Size tam = const Size(1536, 900)}) async {
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final r = _Registro();
  await t.pumpWidget(RepaintBoundary(
    key: marcoPc,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFFECFDF5),
        body: Builder(
          builder: (ctx) => Center(
            child: TextButton(
              key: const Key('abrir'),
              onPressed: () => showDialog<void>(
                context: ctx,
                barrierColor: const Color(0x73062A1E),
                builder: (_) => AbonarPc(
                  separado: _sep(),
                  hoy: _hoy,
                  cuentas: const [_nequi],
                  onAbonado: () => r.abonado++,
                  guardar: (m, me, c, p) async {
                    r.guardados.add((m, me, c, p));
                    return true;
                  },
                  imprimir: (m, me) async => r.impresos.add((m, me)),
                  abrirCajon: () async => r.cajon++,
                  cambiarFecha: (f) async {
                    r.fechas.add(f);
                    return _sep(limite: '${f.year}-${f.month.toString().padLeft(2, '0')}-${f.day.toString().padLeft(2, '0')}');
                  },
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
  // Los íconos SVG se leen fuera del reloj de prueba.
  await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
  await t.pump();
  return r;
}

Finder _en(String k, String texto) => find.descendant(of: find.byKey(Key(k)), matching: find.textContaining(texto));

void main() {
  setUpAll(letrasPc);

  testWidgets('efectivo: cuánto queda, cambio, abona, imprime y queda registrado', (t) async {
    final r = await _abrir(t);
    expect(find.byKey(const Key('abonar_pc')), findsOneWidget);
    expect(find.text('VENCIÓ HACE 4 DÍAS'), findsOneWidget);
    expect(_en('ab_queda', 'LE FALTA'), findsOneWidget);
    expect(_en('ab_queda', r'$80.000'), findsWidgets);
    expect(find.text('Separó · 18 nov'), findsOneWidget);
    expect(find.textContaining('efectivo · Viviana'), findsOneWidget);
    expect(_en('ab_limite', 'Límite: 10 dic'), findsOneWidget);

    await t.enterText(find.byKey(const Key('ab_monto')), '50000');
    await t.pump();
    expect(find.text('50.000'), findsOneWidget);
    expect(_en('ab_queda', 'CON ESTE ABONO QUEDA'), findsOneWidget);
    expect(_en('ab_queda', r'$30.000'), findsWidgets);
    expect(_en('ab_queda', '80%'), findsOneWidget);
    expect(find.textContaining('lo estás registrando'), findsOneWidget);

    await t.enterText(find.byKey(const Key('ab_recibido')), '100000');
    await t.pump();
    expect(_en('ab_cambio', r'$50.000'), findsOneWidget);
    expect(_en('ab_abonar', r'Abonar $50.000'), findsOneWidget);
    await fotoPc(t, 'abonar_efectivo.png');

    await t.tap(find.byKey(const Key('ab_abonar')));
    await t.pumpAndSettle();
    expect(r.guardados.single.$1, 50000);
    expect(r.guardados.single.$2, 'efectivo');
    expect(r.guardados.single.$4, isNull);
    expect(r.cajon, 1);
    expect(r.impresos.length, 1); // «Al cliente» por defecto
    expect(find.byKey(const Key('ab_listo')), findsOneWidget);
    expect(find.text(r'+ $50.000'), findsOneWidget);
    expect(find.text(r'$30.000'), findsOneWidget);
    expect(find.text('dale al cliente'), findsOneWidget);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await t.pump();
    await fotoPc(t, 'abonar_listo.png');

    await t.tap(find.byKey(const Key('ab_terminar')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('ab_listo')), findsNothing);
    expect(r.abonado, 1);
  });

  testWidgets('no deja abonar más de lo que debe ni con menos billete', (t) async {
    final r = await _abrir(t);
    await t.enterText(find.byKey(const Key('ab_monto')), '90000');
    await t.pump();
    expect(find.textContaining(r'Solo debe $80.000'), findsOneWidget);
    await t.tap(find.byKey(const Key('ab_abonar')));
    await t.pump();
    expect(r.guardados, isEmpty);

    await t.tap(find.byKey(const Key('ab_rapido_mitad')));
    await t.pump();
    expect(find.text('40.000'), findsOneWidget);
    await t.enterText(find.byKey(const Key('ab_recibido')), '20000');
    await t.pump();
    expect(find.textContaining('Te pasó menos'), findsOneWidget);

    await t.tap(find.byKey(const Key('ab_rapido_todo')));
    await t.enterText(find.byKey(const Key('ab_recibido')), '');
    await t.pump();
    expect(find.byKey(const Key('ab_problema')), findsNothing);
    expect(find.byKey(const Key('ab_listo_entregar')), findsOneWidget);
    expect(_en('ab_queda', '¡Nada!'), findsOneWidget);
  });

  testWidgets('transferencia: la única cuenta se elige sola y se manda', (t) async {
    final r = await _abrir(t);
    await t.tap(find.byKey(const Key('ab_metodo_transferencia')));
    await t.pump();
    expect(find.text('¿A qué cuenta entró?'), findsOneWidget);
    await t.tap(find.byKey(const Key('ab_rapido_20000')));
    await t.tap(find.byKey(const Key('ab_recibo_no')));
    await t.pump();
    await t.tap(find.byKey(const Key('ab_abonar')));
    await t.pumpAndSettle();
    expect(r.guardados.single, (20000.0, 'transferencia', 5, null));
    expect(r.cajon, 0);
    expect(r.impresos, isEmpty);
    expect(find.text('Imprimir recibo'), findsOneWidget);
    await t.tap(find.byKey(const Key('ab_terminar')));
    await t.pumpAndSettle();
    AbonarPc.ultimoRecibo = ReciboAbono.cliente;
  });

  testWidgets('varios: efectivo + transferencia, queda saldado y manda las dos líneas', (t) async {
    final r = await _abrir(t);
    await t.tap(find.byKey(const Key('ab_metodo_varios')));
    await t.pump();
    expect(find.byKey(const Key('ab_linea_0')), findsOneWidget);
    expect(find.byKey(const Key('ab_linea_1')), findsOneWidget);
    await t.enterText(find.byKey(const Key('ab_linea_monto_0')), '30000');
    await t.enterText(find.byKey(const Key('ab_linea_monto_1')), '50000');
    await t.pump();
    expect(_en('ab_total', '¡Queda saldado!'), findsOneWidget);
    expect(find.byKey(const Key('ab_listo_entregar')), findsOneWidget);
    expect(_en('ab_abonar', r'Abonar $80.000'), findsOneWidget);
    await fotoPc(t, 'abonar_varios.png');

    await t.tap(find.byKey(const Key('ab_abonar')));
    await t.pumpAndSettle();
    final pagos = r.guardados.single.$4!;
    expect(pagos.map((p) => p.toString()).toList(), ['efectivo:30000.0', 'transferencia:50000.0@5']);
    expect(r.cajon, 1);
  });

  testWidgets('varios: pasarse con transferencia no se deja; con efectivo es cambio', (t) async {
    final r = await _abrir(t);
    await t.tap(find.byKey(const Key('ab_metodo_varios')));
    await t.pump();
    await t.enterText(find.byKey(const Key('ab_linea_monto_0')), '10000');
    await t.enterText(find.byKey(const Key('ab_linea_monto_1')), '90000');
    await t.pump();
    expect(find.textContaining('Solo el efectivo puede pasarse'), findsOneWidget);
    await t.enterText(find.byKey(const Key('ab_linea_monto_0')), '40000');
    await t.enterText(find.byKey(const Key('ab_linea_monto_1')), '50000');
    await t.pump();
    expect(find.textContaining(r'dale $10.000 de cambio'), findsOneWidget);
    await t.tap(find.byKey(const Key('ab_abonar')));
    await t.pumpAndSettle();
    expect(r.guardados.single.$1, 80000);
    expect(r.guardados.single.$4!.map((p) => p.toString()).toList(), ['efectivo:30000.0', 'transferencia:50000.0@5']);
  });

  testWidgets('dar más días cambia la fecha límite', (t) async {
    final r = await _abrir(t);
    await t.tap(find.byKey(const Key('ab_mas_dias')));
    await t.pumpAndSettle();
    expect(find.text('NUEVA FECHA LÍMITE'), findsOneWidget);
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(r.fechas.single, DateTime(2026, 12, 29));
    expect(find.text('VENCE EN 15 DÍAS'), findsOneWidget);
    expect(_en('ab_limite', 'Límite: 29 dic'), findsOneWidget);
  });

  testWidgets('cabe en el computador de 640 de alto', (t) async {
    await _abrir(t, tam: const Size(1536, 640));
    final caja = t.getRect(find.byKey(const Key('abonar_pc')));
    expect(caja.bottom, lessThanOrEqualTo(640));
    expect(t.takeException(), isNull);
    await t.enterText(find.byKey(const Key('ab_monto')), '50000');
    await t.pump();
    await fotoPc(t, 'abonar_640.png');
  });

  testWidgets('el pie no se sale con ventana angosta y letra más ancha', (t) async {
    // En el computador del almacén la letra sale más ancha: el botón
    // «Abonar $…» se salía 6 px del borde.
    t.platformDispatcher.textScaleFactorTestValue = 1.12;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await _abrir(t, tam: const Size(1250, 806));
    await t.tap(find.byKey(const Key('ab_metodo_varios')));
    await t.pump();
    await t.enterText(find.byKey(const Key('ab_linea_monto_0')), '80000');
    await t.pump();
    expect(t.takeException(), isNull);
    final caja = t.getRect(find.byKey(const Key('abonar_pc')));
    final boton = t.getRect(find.byKey(const Key('ab_abonar')));
    expect(boton.right, lessThanOrEqualTo(caja.right));
    expect(boton.width, greaterThan(150)); // no se encoge: el que cede es el recibo
    expect(find.text('Cliente + tienda'), findsOneWidget);
    expect(find.textContaining('debía \$80.000'), findsOneWidget);
    await fotoPc(t, 'abonar_angosto.png');
  });
}
