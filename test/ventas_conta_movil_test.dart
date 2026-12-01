// Contabilidad › Ventas en el celular: lista del día, filtros por medio,
// bonos vendidos aparte, detalle y anular; y vendedores.
//
// Usa respuestas reales del servidor (Consentida 27, 14 nov 2026 y noviembre).
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/core/api_client.dart';
import 'package:pos_multitienda_app/screens/contabilidad/movil/ventas_conta_movil.dart';
import 'package:pos_multitienda_app/screens/contabilidad/movil/ventas_movil.dart';
import 'package:pos_multitienda_app/screens/inventario/widgets/inventario_movil.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
const _iconos =
    r'C:\dev\flutter_windows_3.35.4-stable\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf';
final _marco = GlobalKey();
late List<Map<String, dynamic>> _ventas;
late Map<String, dynamic> _vendedores;

Map<String, dynamic> _v(String fac) => _ventas.firstWhere((v) => v['numero_factura'] == fac);

Future<void> _fuentes() async {
  Future<ByteData> leer(String p) async => ByteData.sublistView(await File(p).readAsBytes());
  const sans = [r'C:\Windows\Fonts\segoeui.ttf', r'C:\Windows\Fonts\seguisb.ttf', r'C:\Windows\Fonts\segoeuib.ttf'];
  if (sans.every((p) => File(p).existsSync())) {
    final f = FontLoader('TestSans');
    for (final p in sans) {
      f.addFont(leer(p));
    }
    await f.load();
    InventarioMovil.fuenteDePrueba = 'TestSans';
  } else {
    InventarioMovil.fuenteDePrueba = 'Roboto';
  }
  if (File(_iconos).existsSync()) await (FontLoader('MaterialIcons')..addFont(leer(_iconos))).load();
}

Future<void> _foto(WidgetTester t, String n) async {
  if (_shotDir.isEmpty) return;
  final ro = _marco.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final img = await ro.toImage(pixelRatio: 1.5);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_shotDir${Platform.pathSeparator}$n').writeAsBytes(png!.buffer.asUint8List());
  });
}

Future<void> _montar(WidgetTester t, Widget w, {double alto = 844}) async {
  t.view.physicalSize = Size(390 * 2, alto * 2);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: const Locale('es', 'CO'),
    supportedLocales: const [Locale('es', 'CO')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (_, hijo) => RepaintBoundary(key: _marco, child: hijo),
    home: Scaffold(body: w),
  ));
  await t.pump();
}

class _Falso implements HttpClientAdapter {
  final pedidos = <String>[];
  bool fallar = false;
  int anuladas = 0;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    pedidos.add('${o.method} ${o.path} ${o.queryParameters}');
    await Future<void>.delayed(const Duration(milliseconds: 10));
    if (fallar) return ResponseBody.fromString('{"error":"x"}', 500);
    Object cuerpo;
    if (o.path.contains('/anular/')) {
      anuladas++;
      cuerpo = {'ok': true};
    } else if (o.path.contains('ventas-por-empleado')) {
      cuerpo = _vendedores;
    } else {
      cuerpo = _ventas;
    }
    return ResponseBody.fromString(jsonEncode(cuerpo), 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  setUpAll(() async {
    _ventas = (jsonDecode(await File('test/fixtures_ventas_dia.json').readAsString()) as List)
        .map((e) => Map<String, dynamic>.from(e as Map)).toList();
    _vendedores = jsonDecode(await File('test/fixtures_vendedores_mes.json').readAsString()) as Map<String, dynamic>;
    await _fuentes();
  });

  group('reglas', () {
    test('cada venta en cada medio que usó', () {
      final mixta = partesPago(_v('FAC-000029'));
      expect(mixta.map((p) => p.medio), ['efectivo', 'transferencia']);
      expect(cumpleFiltro(_v('FAC-000029'), FiltroVenta.efectivo), isTrue);
      expect(cumpleFiltro(_v('FAC-000029'), FiltroVenta.transferencia), isTrue);
      // Bono + efectivo: sale en efectivo y en "con bono".
      expect(cumpleFiltro(_v('FAC-000038'), FiltroVenta.efectivo), isTrue);
      expect(cumpleFiltro(_v('FAC-000038'), FiltroVenta.conBono), isTrue);
      final n = {for (final f in FiltroVenta.values) f: _ventas.where((v) => cumpleFiltro(v, f)).length};
      expect(n[FiltroVenta.efectivo], 7);
      expect(n[FiltroVenta.tarjeta], 3);
      expect(n[FiltroVenta.transferencia], 2);
      expect(n[FiltroVenta.conBono], 4);
    });

    test('compra de bonos aparte y no se anula con la caja cerrada', () {
      final r = ResumenVentasDia.de(_ventas);
      expect(r.productos, 251200);
      expect(r.nProductos, 9);
      expect(r.bonos, 690000);
      expect(r.nBonos, 4);
      expect(motivoNoAnular(_v('FAC-000038'), puedeAnular: true), contains('ya se cerró'));
      expect(motivoNoAnular({..._v('FAC-000038'), 'sesion_estado': 'abierta'}, puedeAnular: true), isNull);
      expect(motivoNoAnular({..._v('FAC-000038'), 'sesion_estado': 'abierta'}, puedeAnular: false),
          contains('administrador'));
    });
  });

  group('pantalla', () {
    late _Falso falso;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      falso = _Falso();
      ApiClient.instance.httpClientAdapter = falso;
    });

    testWidgets('lista del día: resumen, bonos vendidos marcados y filtro', (t) async {
      await _montar(t, VentasContaMovil(tiendaId: 1, puedeAnular: true, hoy: DateTime(2026, 11, 14)),
          alto: 1900);
      await t.pumpAndSettle();
      expect(find.text('Hoy · sábado 14 de noviembre'), findsOneWidget);
      expect(find.text('\$251.200'), findsOneWidget);
      expect(find.text('9 ventas · 0 anuladas'), findsOneWidget);
      expect(find.text('\$690.000'), findsOneWidget);
      expect(find.text('BONO VENDIDO'), findsNWidgets(4));
      expect(find.text('Bono BON-LI32LY · le quedan \$125.000'), findsOneWidget);
      await _foto(t, 'ventas_1_lista.png');
      await t.tap(find.text('Transf.  2', findRichText: true));
      await t.pumpAndSettle();
      expect(find.text('FAC-000029'), findsOneWidget);
      expect(find.text('FAC-000028'), findsOneWidget);
      expect(find.text('FAC-000038'), findsNothing);
    });

    testWidgets('detalle: pagos con bono y explica por qué no se anula', (t) async {
      await _montar(t, VentasContaMovil(tiendaId: 1, puedeAnular: true, hoy: DateTime(2026, 11, 14)));
      await t.pumpAndSettle();
      await t.tap(find.text('FAC-000038'));
      await t.pumpAndSettle();
      expect(find.text('Bono BON-7QZS5G'), findsOneWidget);
      expect(find.text('Al bono le quedaron \$0'), findsOneWidget);
      expect(find.text('No se puede anular: la caja de ese turno ya se cerró.'), findsOneWidget);
      final b = t.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Anular venta'));
      expect(b.onPressed, isNull);
      await _foto(t, 'ventas_2_detalle.png');
    });

    testWidgets('anular con la caja abierta: confirma, anula y recarga', (t) async {
      _ventas = [for (final v in _ventas) {...v, 'sesion_estado': 'abierta'}];
      addTearDown(() => _ventas = [for (final v in _ventas) {...v, 'sesion_estado': 'cerrada'}]);
      await _montar(t, VentasContaMovil(tiendaId: 1, puedeAnular: true, hoy: DateTime(2026, 11, 14)));
      await t.pumpAndSettle();
      await t.tap(find.text('FAC-000038'));
      await t.pumpAndSettle();
      await t.tap(find.text('Anular venta'));
      await t.pumpAndSettle();
      expect(find.text('¿Anular FAC-000038?'), findsOneWidget);
      await t.tap(find.text('Sí, anular'));
      await t.pumpAndSettle();
      expect(falso.anuladas, 1);
      expect(find.text('Venta FAC-000038 anulada. El stock volvió al inventario.'), findsOneWidget);
      expect(falso.pedidos.where((p) => p.contains('/ventas/lista/')).length, 2);   // recargó
    });

    testWidgets('si falla dice que no se pudo cargar (no "sin ventas")', (t) async {
      falso.fallar = true;
      await _montar(t, VentasContaMovil(tiendaId: 1, puedeAnular: true, hoy: DateTime(2026, 11, 14)));
      await t.pumpAndSettle();
      expect(find.text('No se pudo cargar'), findsOneWidget);
      expect(find.text('Sin ventas este día'), findsNothing);
    });

    testWidgets('vendedores: productos, bonos que vendió y día a día', (t) async {
      await _montar(t, VentasContaMovil(tiendaId: 1, puedeAnular: true, hoy: DateTime(2026, 11, 30)),
          alto: 1100);
      await t.pumpAndSettle();
      await t.tap(find.text('Vendedores'));
      await t.pumpAndSettle();
      expect(falso.pedidos.last, contains('fecha_ini: 2026-11-01'));
      expect(find.text('Noviembre 2026'), findsOneWidget);
      expect(find.text('Ginna Montilla'), findsOneWidget);
      expect(find.text('\$693.620'), findsOneWidget);
      expect(find.text('7 · \$790K'), findsOneWidget);
      expect(find.textContaining('las clientas pagaron \$50.015'), findsOneWidget);
      await t.tap(find.text('Ginna Montilla'));
      await t.pumpAndSettle();
      expect(find.text('DÍA POR DÍA'), findsOneWidget);
      expect(find.text('sáb 14'), findsOneWidget);
      await _foto(t, 'ventas_3_vendedores.png');
    });

    testWidgets('cajero: sin la parte de vendedores', (t) async {
      await _montar(t, VentasContaMovil(tiendaId: 1, puedeAnular: false, conVendedores: false,
          hoy: DateTime(2026, 11, 14)));
      await t.pumpAndSettle();
      expect(find.text('Vendedores'), findsNothing);
    });
  });
}
