// «Caja de las tiendas» del administrador en el computador.
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pos_multitienda_app/core/api_client.dart';
import 'package:pos_multitienda_app/core/dashboard_cache.dart';
import 'package:pos_multitienda_app/screens/caja/caja_tiendas_escritorio.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _marco = GlobalKey();
final _ahora = DateTime(2026, 12, 13, 15, 0);
final _pedidos = <String>[];
bool _sinFaltantes = false;

String _f(DateTime d) => d.toIso8601String();

Map<String, dynamic> _sesion(int id, int tienda, String nombre, String persona, DateTime ap, DateTime? cierre,
        double vendido, double dif) =>
    {
      'id': id, 'tienda': tienda, 'tienda_nombre': nombre, 'empleado_nombre': persona,
      'estado': cierre == null ? 'abierta' : 'cerrada',
      'fecha_apertura': _f(ap), 'fecha_cierre': cierre == null ? null : _f(cierre),
      'ventas_total': '$vendido', 'diferencia': '$dif', 'saldo_inicial': '200000.00',
    };

class _Falso implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? cuerpo, Future<void>? _) async {
    final p = o.path;
    _pedidos.add('$p ${o.queryParameters}');
    dynamic r = <dynamic>[];
    final ayer = _ahora.subtract(const Duration(days: 1));
    if (p.contains('/tiendas/simple/')) {
      r = [
        {'id': 1, 'nombre': 'Consentida 27'}, {'id': 2, 'nombre': 'Centro'},
        {'id': 3, 'nombre': 'Norte'}, {'id': 4, 'nombre': 'Outlet Sur'},
      ];
    } else if (p.contains('/caja/dashboard/')) {
      r = {
        'kpis': {
          'total_cash_flow': 31200000, 'total_discrepancias': _sinFaltantes ? 0 : -18500,
          'num_tiendas_con_faltante': _sinFaltantes ? 0 : 2, 'net_profit': 23400000,
          'top_store': {'nombre': 'Centro', 'total_hoy': 1420000},
        },
        'ventas_por_tienda': [], 'top_crecimiento': [],
        'alertas_faltantes': _sinFaltantes ? [] : [
          {'sesion_id': 81, 'tienda': 'Consentida 27', 'empleado': 'Ana Gómez', 'diferencia': -12000,
            'fecha': '2026-12-12', 'fecha_cierre': _f(DateTime(2026, 12, 12, 20, 5))},
          {'sesion_id': 60, 'tienda': 'Outlet Sur', 'empleado': 'Marcos Ruiz', 'diferencia': -4500,
            'fecha': '2026-12-08', 'fecha_cierre': _f(DateTime(2026, 12, 8, 19, 40))},
          {'sesion_id': 70, 'tienda': 'Consentida 27', 'empleado': 'Ana Gómez', 'diferencia': -2000,
            'fecha': '2026-12-10', 'fecha_cierre': _f(DateTime(2026, 12, 10, 19, 41))},
          // De otro mes: no cuenta en «este mes».
          {'sesion_id': 20, 'tienda': 'Norte', 'empleado': 'Luisa Paz', 'diferencia': -90000,
            'fecha': '2026-11-20', 'fecha_cierre': _f(DateTime(2026, 11, 20, 19, 0))},
        ],
      };
    } else if (p.contains('/caja/historial/')) {
      final estado = o.queryParameters['estado'];
      r = {
        'count': 0,
        'results': estado == 'abierta'
            ? [
                _sesion(90, 1, 'Consentida 27', 'Ana Gómez', DateTime(2026, 12, 13, 13, 37), null, 690000, 0),
                _sesion(91, 2, 'Centro', 'Pedro Díaz', DateTime(2026, 12, 13, 9, 2), null, 1420000, 0),
              ]
            : [
                _sesion(82, 3, 'Norte', 'Luisa Paz', DateTime(2026, 12, 12, 9), DateTime(ayer.year, ayer.month, ayer.day, 20, 10), 2810000, 0),
                _sesion(81, 1, 'Consentida 27', 'Ana Gómez', DateTime(2026, 12, 12, 9), DateTime(ayer.year, ayer.month, ayer.day, 20, 5), 2430000, -12000),
                _sesion(80, 2, 'Centro', 'Pedro Díaz', DateTime(2026, 12, 12, 9), DateTime(ayer.year, ayer.month, ayer.day, 19, 58), 3105000, 5000),
                _sesion(79, 2, 'Centro', 'Pedro Díaz', DateTime(2026, 12, 11, 9), DateTime(2026, 12, 11, 20, 2), 2950000, 0),
              ],
      };
    }
    return ResponseBody.fromString(jsonEncode(r), 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

Future<void> _foto(WidgetTester t, String n) async {
  if (_shotDir.isEmpty) return;
  final ro = _marco.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final img = await ro.toImage(pixelRatio: 1);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_shotDir${Platform.pathSeparator}$n').writeAsBytes(png!.buffer.asUint8List());
  });
}

Future<void> _esperar(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await t.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _abrir(WidgetTester t, {Size tam = const Size(1440, 790)}) async {
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: (_, h) => RepaintBoundary(key: _marco, child: h),
    home: Scaffold(body: CajaTiendasEscritorio(ahora: _ahora)),
  ));
  await _esperar(t);
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    Future<ByteData> leer(String p) async => ByteData.sublistView(await File(p).readAsBytes());
    const pesos = {
      'Regular': r'C:\Windows\Fonts\segoeui.ttf', 'Medium': r'C:\Windows\Fonts\segoeui.ttf',
      'SemiBold': r'C:\Windows\Fonts\seguisb.ttf', 'Bold': r'C:\Windows\Fonts\segoeuib.ttf',
      'ExtraBold': r'C:\Windows\Fonts\segoeuib.ttf',
    };
    final manifiesto = jsonEncode({for (final k in pesos.keys) 'fonts/Inter-$k.ttf': ['fonts/Inter-$k.ttf']});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', (msg) async {
      final clave = utf8.decode(msg!.buffer.asUint8List(msg.offsetInBytes, msg.lengthInBytes));
      if (clave == 'AssetManifest.json') return ByteData.sublistView(utf8.encode(manifiesto));
      if (clave == 'AssetManifest.bin') {
        return const StandardMessageCodec().encodeMessage({
          for (final k in pesos.keys) 'fonts/Inter-$k.ttf': [{'asset': 'fonts/Inter-$k.ttf'}],
        });
      }
      if (clave.startsWith('assets/') && File(clave).existsSync()) return leer(clave);
      final m = RegExp(r'Inter-(\w+)\.ttf$').firstMatch(clave);
      if (m != null && pesos[m.group(1)] != null) return leer(pesos[m.group(1)]!);
      return null;
    });
    for (final (fam, k) in [('Inter_regular', 'Regular'), ('Inter_500', 'Medium'),
        ('Inter_600', 'SemiBold'), ('Inter_700', 'Bold'), ('Inter_800', 'ExtraBold')]) {
      await (FontLoader(fam)..addFont(leer(pesos[k]!))).load();
    }
    const iconos = r'C:\dev\flutter_windows_3.35.4-stable\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf';
    if (File(iconos).existsSync()) await (FontLoader('MaterialIcons')..addFont(leer(iconos))).load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient.instance.httpClientAdapter = _Falso();
    cajaTiendasCache = null;
    cajaDashboardCache.clear();
    _pedidos.clear();
    _sinFaltantes = false;
  });

  testWidgets('muestra cajas ahora, últimos cierres y faltantes del mes', (t) async {
    await _abrir(t);
    await _foto(t, 'caja_tiendas.png');

    // Cifras de arriba.
    expect(find.text('\$31.200.000'), findsOneWidget);
    expect(find.text('−\$18.500'), findsWidgets);
    expect(find.text('en 2 tiendas · 3 cierres'), findsOneWidget);   // el de noviembre no cuenta
    expect(find.text('\$23.400.000'), findsOneWidget);

    // Cajas ahora: 2 abiertas con lo vendido, Norte con su último cierre, Outlet sin cierres.
    expect(find.text('2 abiertas de 4'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('tienda_caja_1')), matching: find.text('\$690.000')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('tienda_caja_1')), matching: find.text('desde 1:37 p. m.')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('tienda_caja_3')), matching: find.text('Cuadró')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('tienda_caja_4')), matching: find.text('sin cierres recientes')), findsOneWidget);

    // Últimos cierres agrupados por día, con el resumen.
    expect(find.text('AYER'), findsOneWidget);
    expect(find.text('VIE 11 DIC'), findsOneWidget);
    expect(find.text('Faltó \$12.000'), findsOneWidget);
    expect(find.text('Sobró \$5.000'), findsOneWidget);
    expect(find.textContaining('2 cuadraron', findRichText: true), findsOneWidget);

    // Faltantes: solo los de este mes, con la barra por tienda.
    expect(find.byKey(const Key('faltante_81')), findsOneWidget);
    expect(find.byKey(const Key('faltante_20')), findsNothing);
    expect(find.text('−\$14.000'), findsOneWidget);   // Consentida 27: 12.000 + 2.000
    expect(find.text('cierre de ayer'), findsOneWidget);
  });

  testWidgets('cambiar a «Esta semana» vuelve a pedir el resumen semanal', (t) async {
    await _abrir(t);
    _pedidos.clear();
    await t.tap(find.byKey(const Key('periodo_semanal')));
    await _esperar(t);
    expect(_pedidos.any((p) => p.contains('/caja/dashboard/') && p.contains('semanal')), isTrue);
    expect(find.text('Vendido esta semana'), findsOneWidget);
    // Semana del lunes 7 al domingo 13: el faltante del 8, 10 y 12 cuentan.
    expect(find.byKey(const Key('faltante_60')), findsOneWidget);
  });

  testWidgets('sin faltantes lo celebra', (t) async {
    _sinFaltantes = true;
    await _abrir(t);
    expect(find.text('No faltó plata en ningún cierre este mes.'), findsOneWidget);
    expect(find.text('todos los cierres cuadraron o sobró'), findsOneWidget);
  });

  testWidgets('en una pantalla de 1100 de ancho no se desborda', (t) async {
    await _abrir(t, tam: const Size(1100, 760));
    await _foto(t, 'caja_tiendas_1100.png');
    expect(t.takeException(), isNull);
  });
}
