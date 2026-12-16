// Separados en el computador: tablero por grupos, panel del separado abierto
// e historial, en el alto real de un computador con zoom (1536×640).
//
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/models/separado.dart';
import 'package:pos_multitienda_app/screens/separados/pc/separados_tablero.dart';

import 'ayuda_pc.dart';

final _ahora = DateTime(2026, 12, 14, 16, 20); // lunes

Separado _sep(int id, String cliente, String producto, double total, List<(String, double, String)> abonos,
        {String estado = 'activo', String? limite, String creado = '2026-11-18T10:00:00', String? entregado,
        double cant = 1}) {
  final pagado = abonos.fold(0.0, (t, a) => t + a.$2);
  return Separado.fromJson({
    'id': id, 'tienda': 1, 'tienda_nombre': 'Centro', 'cliente': id, 'cliente_nombre': cliente,
    'cliente_telefono': '3105550192', 'empleado_nombre': 'Viviana López',
    'total': '$total', 'abono_acumulado': '$pagado', 'saldo_pendiente': '${total - pagado}',
    'fecha_limite': limite, 'estado': estado, 'created_at': creado, 'entregado_at': entregado,
    'entregado_por_nombre': entregado == null ? null : 'Ginna Ruiz',
    'motivo_cancelacion': '',
    'detalles': [
      {'id': id, 'producto': id, 'producto_nombre': producto, 'cantidad': '$cant', 'precio_unitario': '$total', 'subtotal': '$total'},
    ],
    'abonos': [
      for (var i = 0; i < abonos.length; i++)
        {'id': id * 10 + i, 'separado': id, 'monto': '${abonos[i].$2}', 'metodo_pago': abonos[i].$3,
         'created_at': abonos[i].$1, 'empleado_nombre': 'Viviana López'},
    ],
  });
}

final _separados = [
  _sep(24, 'Ana Gómez', 'Chaqueta de jean · M', 150000,
      [('2026-11-18T10:00:00', 50000, 'efectivo'), ('2026-12-01T12:00:00', 20000, 'transferencia')],
      limite: '2026-12-10'),
  _sep(25, 'Diana Torres', 'Vestido largo floral', 95000, [('2026-11-25T10:00:00', 60000, 'efectivo')],
      limite: '2026-12-15', creado: '2026-11-25T10:00:00'),
  _sep(26, 'Laura Gustin', 'Chaqueta de jean · S', 150000,
      [('2026-11-20T10:00:00', 70000, 'efectivo'), ('2026-12-14T10:42:00', 35000, 'efectivo')],
      limite: '2026-12-17', creado: '2026-11-20T10:00:00'),
  _sep(27, 'Marta Ruiz', 'Bolso cuero café', 120000,
      [('2026-11-20T10:00:00', 60000, 'efectivo'), ('2026-12-12T10:00:00', 60000, 'tarjeta')],
      estado: 'pagado', limite: '2026-12-20', creado: '2026-11-20T10:00:00'),
  _sep(28, 'Paola Sánchez', 'Jean bota recta', 189800, [('2026-12-02T10:00:00', 40000, 'efectivo')],
      limite: '2026-12-28', creado: '2026-12-02T10:00:00', cant: 3),
  // Ya terminaron.
  _sep(20, 'Luisa María', 'Blusa lino', 149800,
      [('2026-12-01T10:00:00', 49800, 'efectivo'), ('2026-12-12T10:00:00', 100000, 'efectivo')],
      estado: 'pagado', limite: '2026-12-15', creado: '2026-12-01T10:00:00', entregado: '2026-12-12T11:00:00'),
  _sep(21, 'Sandra Bello', 'Vestido de fiesta azul', 189000, [('2026-10-15T10:00:00', 189000, 'efectivo')],
      estado: 'pagado', limite: '2026-11-15', creado: '2026-10-15T10:00:00', entregado: '2026-11-29T10:00:00'),
  _sep(22, 'Yuli Cárdenas', 'Chaqueta cuero sintético', 135000, [('2026-11-05T10:00:00', 50000, 'efectivo')],
      estado: 'cancelado', limite: '2026-12-05', creado: '2026-11-05T10:00:00'),
];

final _abonados = <int>[];
final _detalles = <int>[];
final _reimpresos = <(int, int, List<String>)>[];

Future<void> _abrir(WidgetTester t) async {
  t.view.physicalSize = const Size(1536, 640);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(RepaintBoundary(
    key: marcoPc,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFFECFDF5),
        body: SeparadosTablero(
          separados: _separados,
          cargando: false,
          ahora: _ahora,
          onRefrescar: () async {},
          onAbonar: (s) => _abonados.add(s.id),
          onDetalle: (s) => _detalles.add(s.id),
          onRecordar: (_) {},
          onImprimir: (_) {},
          onReimprimirAbono: (s, a, c) => _reimpresos.add((s.id, a.id, c)),
          onRecordarTodos: () {},
        ),
      ),
    ),
  ));
  await t.pump();
}

void main() {
  setUpAll(letrasPc);

  testWidgets('tablero: cifras, grupos por urgencia y lado con la semana', (t) async {
    await _abrir(t);
    // Por cobrar: 80.000 + 35.000 + 45.000 + 149.800.
    expect(find.descendant(of: find.byKey(const Key('sep_cifras')), matching: find.text(r'$309.800')), findsOneWidget);
    expect(find.text('en 4 separados activos'), findsOneWidget);
    expect(find.text(r'$35.000'), findsWidgets); // abono de hoy
    expect(find.text('1 abono · 1 en efectivo'), findsOneWidget);
    expect(find.text('7 productos'), findsOneWidget);
    for (final g in ['vencidos', 'semana', 'entregar', 'aldia']) {
      expect(find.byKey(Key('sep_grupo_$g')), findsOneWidget, reason: g);
    }
    expect(t.getRect(find.byKey(const Key('sep_grupo_vencidos'))).top,
        lessThan(t.getRect(find.byKey(const Key('sep_grupo_semana'))).top));
    expect(find.text('venció hace 4 días'), findsOneWidget);
    expect(find.text('mañana'), findsWidgets);
    expect(find.byKey(const Key('sep_entregar_27')), findsOneWidget);
    // Los terminados no salen en el tablero.
    expect(find.byKey(const Key('sep_fila_20')), findsNothing);
    expect(find.byKey(const Key('sep_semana')), findsOneWidget);
    expect(find.byKey(const Key('sep_proximo_25')), findsOneWidget);
    expect(t.takeException(), isNull);
    for (final k in ['sep_buscar', 'sep_historial', 'sep_cifras', 'sep_semana', 'sep_proximos']) {
      expect(t.getRect(find.byKey(Key(k))).bottom, lessThanOrEqualTo(640), reason: '$k se sale por abajo');
    }
    await fotoPc(t, 'separados_tablero.png');

    await t.tap(find.byKey(const Key('sep_filtro_vencidos')));
    await t.pump();
    expect(find.byKey(const Key('sep_fila_25')), findsNothing);
    expect(find.byKey(const Key('sep_fila_24')), findsOneWidget);

    await t.tap(find.byKey(const Key('sep_filtro_todos')));
    await t.enterText(find.byKey(const Key('sep_buscar')), 'bolso');
    await t.pump();
    expect(find.byKey(const Key('sep_fila_27')), findsOneWidget);
    expect(find.byKey(const Key('sep_fila_24')), findsNothing);
  });

  testWidgets('panel: al tocar uno se abre con lo que le falta, lo que separó y sus abonos', (t) async {
    await _abrir(t);
    await t.tap(find.byKey(const Key('sep_fila_24')));
    await t.pump();
    expect(find.byKey(const Key('sep_panel')), findsOneWidget);
    expect(find.byKey(const Key('sep_semana')), findsNothing);
    expect(t.widget<Text>(find.byKey(const Key('sep_panel_falta'))).data, r'$80.000');
    expect(find.text('VENCIÓ HACE 4 DÍAS'), findsOneWidget);
    expect(find.text('Separó con · 18 nov'), findsOneWidget);
    expect(find.text('1 × Chaqueta de jean · M'), findsOneWidget);
    expect(t.getRect(find.byKey(const Key('sep_panel_abonar'))).bottom, lessThanOrEqualTo(640));
    expect(t.takeException(), isNull);
    await fotoPc(t, 'separados_abierto.png');

    await t.tap(find.byKey(const Key('sep_panel_abonar')));
    expect(_abonados, [24]);
    await t.tap(find.byKey(const Key('sep_panel_mas')));
    expect(_detalles, [24]);

    // El que ya pagó todo: «Entregar».
    await t.tap(find.byKey(const Key('sep_fila_27')));
    await t.pump();
    expect(find.byKey(const Key('sep_panel_entregar')), findsOneWidget);
    expect(find.text('LISTO PARA ENTREGAR'), findsOneWidget);
    // Volver a imprimir un abono ya hecho: copia del cliente, del comercio o las dos.
    await t.tap(find.byKey(const Key('sep_reimprimir_271')));
    await t.pumpAndSettle();
    expect(find.text('Copia del comercio'), findsOneWidget);
    await fotoPc(t, 'separados_reimprimir_abono.png');
    await t.tap(find.byKey(const Key('sep_reimp_ambas_271')));
    await t.pumpAndSettle();
    expect((_reimpresos.single.$1, _reimpresos.single.$2), (27, 271));
    expect(_reimpresos.single.$3, ['cliente', 'comercio']);
    await t.tap(find.byKey(const Key('sep_panel_cerrar')));
    await t.pump();
    expect(find.byKey(const Key('sep_panel')), findsNothing);
  });

  testWidgets('historial: entregados y cancelados por mes, con cifras y gráficas', (t) async {
    await _abrir(t);
    await t.tap(find.byKey(const Key('sep_historial')));
    await t.pump();
    expect(find.text('Separados que terminaron'), findsOneWidget);
    expect(find.byKey(const Key('hist_mes_2026_12')), findsOneWidget);
    expect(find.byKey(const Key('hist_mes_2026_11')), findsOneWidget);
    expect(find.byKey(const Key('hist_fila_20')), findsOneWidget);
    expect(find.byKey(const Key('hist_fila_22')), findsOneWidget);
    expect(find.text(r'pagó $50.000'), findsOneWidget);
    expect(find.text(r'$50.000 quedó en bonos'), findsOneWidget);
    // Luisa: 11 días; Sandra: 45 días → 28 en promedio.
    expect(find.text('28 días'), findsOneWidget);
    // Luisa a tiempo, Sandra tarde.
    expect(find.text('1 de 2 antes de la fecha'), findsOneWidget);
    expect(find.byKey(const Key('sep_fila_24')), findsNothing);
    expect(t.takeException(), isNull);
    for (final k in ['hist_volver', 'hist_cifras', 'hist_por_mes']) {
      expect(t.getRect(find.byKey(Key(k))).bottom, lessThanOrEqualTo(640), reason: '$k se sale por abajo');
    }
    await fotoPc(t, 'separados_historial.png');

    // Uno ya entregado se abre en el panel: sus abonos y reimprimir.
    await t.tap(find.byKey(const Key('hist_fila_20')));
    await t.pump();
    expect(find.byKey(const Key('sep_panel')), findsOneWidget);
    expect(find.text('ENTREGADO 12 DIC'), findsOneWidget);
    expect(find.byKey(const Key('sep_panel_imprimir')), findsOneWidget);
    expect(find.byKey(const Key('sep_panel_abonar')), findsNothing);
    expect(find.byKey(const Key('sep_reimprimir_200')), findsOneWidget);
    expect(find.byKey(const Key('sep_reimprimir_201')), findsOneWidget);
    expect(t.takeException(), isNull);
    await fotoPc(t, 'separados_historial_panel.png');
    await t.tap(find.byKey(const Key('hist_fila_20')));
    await t.pump();
    expect(find.byKey(const Key('sep_panel')), findsNothing);

    await t.tap(find.byKey(const Key('hist_filtro_cancelados')));
    await t.pump();
    expect(find.byKey(const Key('hist_fila_20')), findsNothing);
    expect(find.byKey(const Key('hist_fila_22')), findsOneWidget);

    await t.tap(find.byKey(const Key('hist_volver')));
    await t.pump();
    expect(find.byKey(const Key('sep_fila_24')), findsOneWidget);
  });
}
