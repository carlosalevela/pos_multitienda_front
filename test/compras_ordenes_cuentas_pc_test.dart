// Pestañas Órdenes y Cuentas por pagar del computador: reglas y pantalla.
//
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pos_multitienda_app/screens/compras/pc/cuentas_pagar_pc.dart';
import 'package:pos_multitienda_app/screens/compras/pc/cuentas_pagar_reglas.dart';
import 'package:pos_multitienda_app/screens/compras/pc/ordenes_pc.dart';
import 'package:pos_multitienda_app/screens/compras/pc/ordenes_reglas.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _marco = GlobalKey();
final _hoy = DateTime(2026, 12, 9);

Map<String, dynamic> _det(String nombre, num cant, num costo, {num llego = 0, int? producto, String cod = '',
        List<Map<String, dynamic>> rep = const []}) =>
    {'producto': producto, 'producto_nombre': nombre, 'nombre_libre': nombre, 'cantidad': cant,
     'cantidad_recibida': llego, 'precio_unitario': costo, 'codigo_proveedor': cod, 'distribuciones': rep};

Map<String, dynamic> _o(int id, String prov, String estado, String fecha, List<Map<String, dynamic>> det,
        {bool credito = false, String? vence, bool pagado = false, String? tienda, String? recibida, Map? factura}) {
  final total = det.fold<num>(0, (s, d) => s + (d['cantidad'] as num) * (d['precio_unitario'] as num));
  return {
    'id': id, 'numero_orden': 'OC-000$id', 'proveedor': prov.hashCode, 'proveedor_nombre': prov, 'estado': estado,
    'fecha_orden': '${fecha}T10:00:00', 'fecha_recepcion': recibida == null ? null : '${recibida}T10:00:00',
    'a_credito': credito, 'fecha_vencimiento': vence, 'pagado': pagado, 'tienda_nombre': tienda,
    'empleado_nombre': 'Empleado Uno', 'factura': factura, 'total': total, 'detalles': det,
  };
}

final _ordenes = [
  _o(77, 'Proveedor Uno', 'pendiente', '2026-12-09', [
    _det('BALACA TERCIOP', 216, 700, producto: 20, cod: 'PRV-0101'),
    _det('TERMO 500ML', 6, 22000, cod: 'PRV-0102'),
    for (var i = 0; i < 8; i++) _det('PRODUCTO $i', 10, 1000),
  ], credito: true, vence: '2027-01-08', factura: {'nombre': 'FV-2291.pdf'}),
  _o(75, 'Proveedor Dos', 'pendiente', '2026-11-10', [_det('COLLAR PERLA', 36, 8500)], tienda: 'Tienda Centro'),
  _o(71, 'Proveedor Tres', 'parcial', '2026-12-02', [
    _det('ARETE ARGOLLA', 450, 1900, llego: 210, rep: [
      {'tienda_nombre': 'Tienda Centro', 'cantidad': 100}, {'tienda_nombre': 'Bodega central', 'cantidad': 110}]),
  ], credito: true, vence: '2027-01-02', recibida: '2026-12-05'),
  _o(60, 'Proveedor Uno', 'recibida', '2026-11-01', [_det('REMACHE', 100, 71, llego: 100)],
      credito: true, vence: '2026-12-01', recibida: '2026-12-03'),
  _o(58, 'Proveedor Dos', 'cancelada', '2026-10-01', [_det('PINZA', 10, 450)]),
];

final _deudas = [
  {'id': 52, 'numero_orden': 'OC-00052', 'proveedor_id': 3, 'proveedor_nombre': 'Proveedor Tres', 'total': 1240000,
   'fecha_recepcion': '2026-10-28', 'fecha_vencimiento': '2026-11-27', 'va_para': ['Tienda Centro', 'Bodega central']},
  {'id': 71, 'numero_orden': 'OC-00071', 'proveedor_id': 3, 'proveedor_nombre': 'Proveedor Tres', 'total': 2176000,
   'fecha_recepcion': '2026-12-08', 'fecha_vencimiento': '2026-12-14', 'va_para': ['Tienda Centro', 'Tienda Norte']},
  {'id': 61, 'numero_orden': 'OC-00061', 'proveedor_id': 1, 'proveedor_nombre': 'Proveedor Uno', 'total': 2468000,
   'fecha_recepcion': '2026-11-21', 'fecha_vencimiento': '2026-12-21', 'va_para': ['Bodega central']},
  {'id': 64, 'numero_orden': 'OC-00064', 'proveedor_id': 2, 'proveedor_nombre': 'Proveedor Dos', 'total': 836000,
   'fecha_recepcion': '2026-12-03', 'fecha_vencimiento': '2027-01-03', 'va_para': ['Tienda Norte']},
];
final _camino = [
  {'id': 77, 'numero_orden': 'OC-00077', 'proveedor_nombre': 'Proveedor Uno', 'total': 6410624, 'fecha_vencimiento': '2027-01-08'},
];

Future<void> _fuentes() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  Future<ByteData> leer(String p) async => ByteData.sublistView(await File(p).readAsBytes());
  const archivos = {
    'Inter-Regular': r'C:\Windows\Fonts\segoeui.ttf', 'Inter-Medium': r'C:\Windows\Fonts\segoeui.ttf',
    'Inter-SemiBold': r'C:\Windows\Fonts\seguisb.ttf', 'Inter-Bold': r'C:\Windows\Fonts\segoeuib.ttf',
    'Inter-ExtraBold': r'C:\Windows\Fonts\segoeuib.ttf',
  };
  final manifiesto = jsonEncode({for (final k in archivos.keys) 'fonts/$k.ttf': ['fonts/$k.ttf']});
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMessageHandler('flutter/assets', (msg) async {
    final clave = utf8.decode(msg!.buffer.asUint8List(msg.offsetInBytes, msg.lengthInBytes));
    if (clave == 'AssetManifest.json') return ByteData.sublistView(utf8.encode(manifiesto));
    if (clave == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage({
        for (final k in archivos.keys) 'fonts/$k.ttf': [{'asset': 'fonts/$k.ttf'}],
      });
    }
    final m = RegExp(r'fonts/([\w-]+)\.ttf$').firstMatch(clave);
    if (m != null && archivos[m.group(1)] != null) return leer(archivos[m.group(1)]!);
    return null;
  });
  for (final (fam, k) in [
    ('Inter_regular', 'Inter-Regular'), ('Inter_500', 'Inter-Medium'), ('Inter_600', 'Inter-SemiBold'),
    ('Inter_700', 'Inter-Bold'), ('Inter_800', 'Inter-ExtraBold'),
  ]) {
    if (File(archivos[k]!).existsSync()) await (FontLoader(fam)..addFont(leer(archivos[k]!))).load();
  }
  const iconos = r'C:\dev\flutter_windows_3.35.4-stable\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf';
  if (File(iconos).existsSync()) await (FontLoader('MaterialIcons')..addFont(leer(iconos))).load();
}

Future<void> _foto(WidgetTester t, String n) async {
  if (_shotDir.isEmpty) return;
  await t.pump(const Duration(milliseconds: 300));
  final ro = _marco.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final img = await ro.toImage(pixelRatio: 1);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_shotDir${Platform.pathSeparator}$n').writeAsBytes(png!.buffer.asUint8List());
  });
}

Future<void> _montar(WidgetTester t, Widget w) async {
  t.view.physicalSize = const Size(1440, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: (_, h) => RepaintBoundary(key: _marco, child: h),
    home: Scaffold(backgroundColor: const Color(0xFFF5F7F8), body: w),
  ));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(_fuentes);

  group('reglas', () {
    test('órdenes: filtros, búsqueda y números', () {
      final c = conteos(_ordenes);
      expect([c[FiltroOrden.porRecibir], c[FiltroOrden.parcial], c[FiltroOrden.recibidas], c[FiltroOrden.canceladas]],
          [2, 1, 1, 1]);
      expect(ordenesFiltradas(_ordenes, FiltroOrden.todas, 'termo').map((o) => o['id']), [77]);
      expect(ordenesFiltradas(_ordenes, FiltroOrden.todas, 'prv-0101').map((o) => o['id']), [77]);
      expect(ordenesFiltradas(_ordenes, FiltroOrden.todas, 'proveedor dos').length, 2);
      final n = numerosOrdenes(_ordenes, _hoy);
      expect(n.porRecibir, 2);
      expect(n.faltan, 240);
      expect(n.recibidasMes, 2);
      expect(n.recibidoMes, 210 * 1900 + 100 * 71);
      expect(n.debes, 100 * 71);
      expect(n.vencidas, 1);
      expect(vaA(_ordenes[0]), 'Se decide al recibir');
      expect(vaA(_ordenes[2]), 'Centro · Bodega central');
      expect(comoSePaga(_ordenes[1]), ('De contado', 'se paga al recibir'));
      expect(comoSePaga(_ordenes[0]), ('A crédito', 'vence 8 ene'));
      expect(diasSinRecibir(_ordenes[1], _hoy), 29);
      expect(diasSinRecibir(_ordenes[0], _hoy), isNull);
    });

    test('cuentas: grupos, vencidas primero y números', () {
      final g = agruparDeudas(_deudas, _hoy);
      expect(g.map((x) => x.proveedor), ['Proveedor Tres', 'Proveedor Uno', 'Proveedor Dos']);
      expect(g.first.vencidas(_hoy), 1);
      expect(g.first.total, 1240000 + 2176000);
      final n = numerosDeudas(_deudas, _camino, _hoy);
      expect((n.vencido, n.nVencidas, n.masVieja), (1240000, 1, 12));
      expect((n.semana, n.nSemana), (2176000, 1));
      expect(n.enCamino, 6410624);
      expect(cuandoVence(-12), 'hace 12 días');
      expect(cuandoVence(5), 'en 5 días');
      expect(_deudas.where((c) => cumpleDeuda(c, FiltroDeuda.vencidas, '', _hoy)).length, 1);
    });
  });

  testWidgets('pestaña Órdenes: filtrar, buscar, elegir y recibir', (t) async {
    Object? sel;
    Map<String, dynamic>? recibida;
    var irCuentas = false;
    late StateSetter refrescar;
    await _montar(t, StatefulBuilder(builder: (_, set) {
      refrescar = set;
      return OrdenesPc(
        ordenes: _ordenes, cargando: false, hoy: _hoy, seleccionId: sel,
        onSeleccionar: (o) => refrescar(() => sel = o['id']),
        onNueva: () {}, onRecibir: (o) => recibida = o, onVerFactura: (_) {}, onSubirFactura: (_) {},
        onPdfOrden: (_) {}, onCancelar: (_) {}, onIrCuentas: () => irCuentas = true,
      );
    }));
    expect(find.byKey(const Key('or_fila_77')), findsOneWidget);
    expect(find.byKey(const Key('or_fila_71')), findsNothing, reason: 'por defecto: por recibir');
    expect(find.text('hace 29 días'), findsOneWidget);

    await t.tap(find.byKey(const Key('or_fila_77')));
    await t.pumpAndSettle();
    expect(find.text('Ver los 10 productos'), findsOneWidget);
    expect(find.text('Pagar antes del 8 ene 2027'), findsOneWidget);
    await _foto(t, 'or_1_por_recibir.png');
    await t.tap(find.byKey(const Key('or_recibir')));
    expect(recibida?['id'], 77);

    await t.tap(find.byKey(const Key('or_f_parcial')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('or_fila_71')));
    await t.pumpAndSettle();
    expect(find.text('Recibir lo que falta'), findsOneWidget);
    expect(find.byKey(const Key('or_cancelar')), findsNothing);
    await _foto(t, 'or_2_parcial.png');

    await t.tap(find.byKey(const Key('or_f_todas')));
    await t.enterText(find.byKey(const Key('or_buscar')), 'remache');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('or_fila_60')), findsOneWidget);
    expect(find.byKey(const Key('or_fila_77')), findsNothing);

    await t.tap(find.byKey(const Key('or_n_cuentas')));
    expect(irCuentas, isTrue);
  });

  testWidgets('Cuentas por pagar: vencidas abiertas, plegar y pagar', (t) async {
    Map<String, dynamic>? pagar;
    await _montar(t, CuentasPagarPc(compras: _deudas, porRecibir: _camino, cargando: false, hoy: _hoy, pagando: null,
        onPagar: (c) => pagar = c, onActualizar: () {}));
    expect(find.byKey(const Key('cp_fila_52')), findsOneWidget, reason: 'con vencidas empieza abierto');
    expect(find.byKey(const Key('cp_fila_61')), findsNothing, reason: 'al día empieza plegado');
    expect(find.text('hace 12 días'), findsOneWidget);
    await t.tap(find.byKey(const Key('cp_prov_1')));
    await t.tap(find.byKey(const Key('cp_camino')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('cp_fila_61')), findsOneWidget);
    await _foto(t, 'cp_1_todo.png');
    await t.tap(find.byKey(const Key('cp_pagar_52')));
    expect(pagar?['id'], 52);

    await t.tap(find.byKey(const Key('cp_f_vencidas')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('cp_fila_71')), findsNothing);
    expect(find.byKey(const Key('cp_fila_52')), findsOneWidget);
  });
}
