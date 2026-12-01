// Contabilidad en el celular: Finanzas, Productos, Clientes y Tiendas.
// Usa respuestas reales del servidor (noviembre 2026 y el año) guardadas en
// fixtures_conta_resto.json (la cartera es un ejemplo: en los datos nadie debe).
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
import 'package:pos_multitienda_app/screens/contabilidad/movil/clientes_conta_movil.dart';
import 'package:pos_multitienda_app/screens/contabilidad/movil/comun_movil.dart';
import 'package:pos_multitienda_app/screens/contabilidad/movil/finanzas_movil.dart';
import 'package:pos_multitienda_app/screens/contabilidad/movil/productos_conta_movil.dart';
import 'package:pos_multitienda_app/screens/contabilidad/movil/tiendas_movil.dart';
import 'package:pos_multitienda_app/screens/inventario/widgets/inventario_movil.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
const _iconos =
    r'C:\dev\flutter_windows_3.35.4-stable\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf';
final _marco = GlobalKey();
final _hoy = DateTime(2026, 11, 30);
late Map<String, dynamic> _real;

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
  await t.pumpAndSettle();
}

class _Falso implements HttpClientAdapter {
  final pedidos = <String>[];
  bool fallar = false;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    pedidos.add('${o.path} ${o.queryParameters}');
    await Future<void>.delayed(const Duration(milliseconds: 5));
    if (fallar) return ResponseBody.fromString('{}', 500);
    final p = o.path;
    final cuerpo = p.contains('estado-resultados') ? _real['estado']
        : p.contains('punto-equilibrio') ? _real['pe']
        : p.contains('flujo-caja') ? _real['flujo']
        : p.contains('/cuentas/') ? _real['cuentas']
        : p.contains('rentabilidad') ? _real['rentab']
        : p.contains('comparativo') ? _real['comparativo']
        : p.contains('top-clientes') ? _real['top']
        : p.contains('cartera') ? _real['cartera']
        : {};
    return ResponseBody.fromString(jsonEncode(cuerpo), 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _Falso falso;
  setUpAll(() async {
    _real = jsonDecode(await File('test/fixtures_conta_resto.json').readAsString()) as Map<String, dynamic>;
    await _fuentes();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    falso = _Falso();
    ApiClient.instance.httpClientAdapter = falso;
  });

  group('período', () {
    test('semana, mes, año y rango: flechas sin pasar de hoy', () {
      final m = Periodo.de(TipoPeriodo.mes, _hoy, _hoy);
      expect(m.titulo(_hoy), 'Noviembre 2026');
      expect(m.puedeSiguiente(_hoy), isFalse);
      expect(m.mover(-1, _hoy).params, {'fecha_ini': '2026-10-01', 'fecha_fin': '2026-10-31'});
      final s = Periodo.de(TipoPeriodo.semana, DateTime(2026, 11, 12), _hoy);
      expect(s.params, {'fecha_ini': '2026-11-09', 'fecha_fin': '2026-11-15'});
      expect(Periodo.de(TipoPeriodo.anio, _hoy, _hoy).params['fecha_fin'], '2026-11-30');
      final r = Periodo(TipoPeriodo.rango, DateTime(2026, 11, 1), DateTime(2026, 11, 10));
      expect(r.mover(-1, _hoy).params, {'fecha_ini': '2026-10-22', 'fecha_fin': '2026-10-31'});
    });

    test('productos para revisar: sin costo o margen bajo', () {
      final ps = (_real['rentab']['productos'] as List).map((e) => ProductoConta.fromJson(e as Map)).toList();
      final r = paraRevisar(ps);
      expect(r.any((p) => p.nombre == 'PAÑOLETAS'), isTrue);   // 26%
      // Solo sin costo o con margen bajo (hay dos "ARETES PLATA": uno de 96% no entra).
      expect(r.every((p) => !p.tieneCosto || p.margen < margenBajo), isTrue);
      expect(r.any((p) => p.nombre == 'ARETES PLATA' && p.margen > 90), isFalse);
    });
  });

  testWidgets('Finanzas: estado de resultados, punto de equilibrio, flujo y cuentas', (t) async {
    await _montar(t, FinanzasMovil(tiendaId: 1, hoy: _hoy), alto: 2400);
    expect(falso.pedidos.where((p) => p.contains('fecha_ini: 2026-11-01')).length, 3);
    expect(find.text('\$693.620'), findsOneWidget);
    expect(find.text('+\$50.015'), findsOneWidget);
    expect(find.text('\$702.563'), findsOneWidget);
    expect(find.text('\$675.563'), findsOneWidget);
    expect(find.textContaining('7 bonos vendidos por \$790.000'), findsOneWidget);
    expect(find.textContaining('No hay gastos fijos registrados'), findsOneWidget);
    expect(find.text('+\$1.544.855'), findsOneWidget);
    // Faltantes y sobrantes aparte (antes: "−$16.200", el sobrante tapaba).
    expect(find.text('−\$16.200'), findsNothing);
    expect(find.text('−\$50.000'), findsOneWidget);
    expect(find.text('+\$33.800'), findsWidgets);
    expect(find.text('Ginna M. · turno #73'), findsOneWidget);   // el faltante sale primero
    expect(find.text('\$82.620'), findsOneWidget);   // datáfono
    // Punto de equilibrio con un valor de prueba.
    await t.enterText(find.byType(TextField), '1500000');
    await t.pump();
    // 1.500.000 / 91,79% de margen de contribución.
    expect(find.text('Necesitas \$1.634.211'), findsOneWidget);
    await _foto(t, 'resto_1_finanzas.png');
  });

  testWidgets('Productos: aviso de sin costo, más ganancia y para revisar', (t) async {
    await _montar(t, ProductosContaMovil(tiendaId: null, hoy: _hoy), alto: 1500);
    expect(find.textContaining('57 de 83 productos no tienen precio de compra.'), findsOneWidget);
    expect(find.text('Los que más ganancia dejan'), findsOneWidget);
    expect(find.text('ARETES PLATA'), findsWidgets);
    await _foto(t, 'resto_2_productos.png');
    await t.tap(find.textContaining('Para revisar').first);
    await t.pumpAndSettle();
    expect(find.textContaining('Margen 26%'), findsWidgets);
    await t.tap(find.textContaining('57 de 83'));
    await t.pumpAndSettle();
    expect(find.text('Sin precio de compra (57)'), findsOneWidget);
  });

  testWidgets('Clientes: aviso de consumidor final y cartera con WhatsApp', (t) async {
    await _montar(t, ClientesContaMovil(tiendaId: null, tiendaNombre: 'Consentida 27', hoy: _hoy), alto: 1000);
    expect(find.textContaining('Consumidor final'), findsOneWidget);
    expect(find.text('Natalia Quintana'), findsOneWidget);
    await _foto(t, 'resto_3_clientes.png');
    await t.tap(find.text('Cartera'));
    await t.pumpAndSettle();
    expect(find.text('\$185.000'), findsOneWidget);
    expect(find.text('Maria Esperanza'), findsOneWidget);
    expect(find.textContaining('debe hace 41 días'), findsOneWidget);
    expect(find.bySemanticsLabel('Cobrar a Maria Esperanza por WhatsApp'), findsOneWidget);
    await _foto(t, 'resto_4_cartera.png');
  });

  testWidgets('Tiendas: ordenadas por ganancia, bonos aparte y la que no vendió', (t) async {
    await _montar(t, TiendasMovil(hoy: _hoy), alto: 1200);
    expect(find.text('\$678.563'), findsOneWidget);
    expect(find.text('Consentida Boutique 27'), findsOneWidget);
    expect(find.text('\$675.563'), findsOneWidget);
    expect(find.textContaining('casi todo lo del período fue venta de bonos'), findsOneWidget);
    expect(find.text('sin ventas'), findsOneWidget);
    await _foto(t, 'resto_5_tiendas.png');
  });

  testWidgets('si falla dice que no se pudo cargar y reintenta', (t) async {
    falso.fallar = true;
    await _montar(t, TiendasMovil(hoy: _hoy));
    expect(find.text('No se pudo cargar'), findsOneWidget);
    falso.fallar = false;
    await t.tap(find.text('Reintentar'));
    await t.pumpAndSettle();
    expect(find.text('\$678.563'), findsOneWidget);
  });
}
