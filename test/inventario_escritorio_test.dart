// Inventario en el computador (administrador y cajero), con la barra de abajo.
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
import 'package:pos_multitienda_app/providers/auth_provider.dart';
import 'package:pos_multitienda_app/providers/inventario_provider.dart';
import 'package:pos_multitienda_app/screens/inventario/inventario_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _marco = GlobalKey();
final _pedidos = <String>[];

const _cats = [
  {'id': 1, 'nombre': 'Blusas'}, {'id': 2, 'nombre': 'Jeans'}, {'id': 3, 'nombre': 'Vestidos'},
  {'id': 4, 'nombre': 'Accesorios'}, {'id': 5, 'nombre': 'Calzado'}, {'id': 6, 'nombre': 'Bolsos'},
];

Map<String, dynamic> _p(int id, String n, String cod, int cat, double costo, double precio, double st, double mn) => {
      'id': id, 'nombre': n, 'codigo_barras': cod, 'categoria': cat,
      'categoria_nombre': _cats.firstWhere((c) => c['id'] == cat)['nombre'],
      'precio_compra': '$costo', 'precio_venta': '$precio', 'stock_actual': '$st', 'stock_minimo': '$mn', 'activo': true,
    };

final _productos = [
  _p(1, 'Blusa manga corta lino', 'BL-0142', 1, 38000, 79900, 14, 4),
  _p(2, 'Jean tiro alto azul clásico', 'JN-0310', 2, 62000, 129900, 3, 4),
  _p(3, 'Vestido midi flores', 'VS-0088', 3, 71000, 149900, 9, 3),
  _p(4, 'Aretes argolla dorada', 'AC-0521', 4, 6500, 19900, 0, 6),
  _p(5, 'Sandalia plataforma beige', 'CZ-0207', 5, 54000, 119900, 6, 3),
  _p(6, 'Bolso bandolera café', 'BO-0063', 6, 48000, 99900, 2, 3),
  _p(7, 'Blusa crop tejida negra', 'BL-0157', 1, 29000, 64900, 21, 5),
  _p(8, 'Jean mom fit gris', 'JN-0322', 2, 58000, 119900, 0, 4),
  _p(9, 'Vestido camisero rayas', 'VS-0094', 3, 66000, 139900, 5, 3),
  _p(10, 'Blusa off shoulder blanca', 'BL-0160', 1, 31000, 69900, 12, 4),
  _p(11, 'Collar perlas corto', 'AC-0530', 4, 9000, 29900, 18, 5),
  _p(12, 'Tenis plataforma blancos', 'CZ-0215', 5, 70000, 159900, 7, 2),
];

Map<String, dynamic> _alerta(int prod, String n, String cat, int st, int mn) =>
    {'producto': prod, 'producto_nombre': n, 'categoria_nombre': cat, 'stock_actual': st, 'stock_minimo': mn};

String _hoy(int h, int m) {
  final a = DateTime.now();
  return DateTime(a.year, a.month, a.day, h, m).toIso8601String();
}

class _Falso implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? cuerpo, Future<void>? _) async {
    final p = o.path;
    final q = o.queryParameters;
    _pedidos.add('$p $q');
    dynamic r = <dynamic>[];
    if (p == '/productos/') {
      var l = _productos;
      if (q['categoria'] != null) l = l.where((x) => '${x['categoria']}' == q['categoria']).toList();
      if (q['alerta'] == 'agotado') l = l.where((x) => double.parse(x['stock_actual'] as String) <= 0).toList();
      final b = (q['q'] ?? '').toString().toLowerCase();
      if (b.isNotEmpty) l = l.where((x) => (x['nombre'] as String).toLowerCase().contains(b)).toList();
      r = {'count': l.length, 'next': null, 'results': l};
    } else if (p.contains('/productos/categorias/')) {
      r = _cats;
    } else if (p.contains('/productos/dashboard/')) {
      r = {
        'total_valor_inventario': 186400000, 'alertas_stock_bajo': 18, 'alertas_criticas': 7,
        'ingresos_mes_unidades': 412, 'perdidas_mes_valor': 84000, 'perdidas_mes_cantidad': 3,
      };
    } else if (p.contains('/productos/top-productos/')) {
      r = [
        {'producto': 'Blusa crop tejida negra', 'categoria': 'Blusas', 'total_vendido': 38, 'total_ingresos': 2466200},
        {'producto': 'Jean tiro alto azul', 'categoria': 'Jeans', 'total_vendido': 27, 'total_ingresos': 3507300},
        {'producto': 'Aretes argolla dorada', 'categoria': 'Accesorios', 'total_vendido': 22, 'total_ingresos': 437800},
        {'producto': 'Vestido midi flores', 'categoria': 'Vestidos', 'total_vendido': 15, 'total_ingresos': 2248500},
      ];
    } else if (p.contains('/productos/movimientos/recientes/')) {
      r = [
        {'tipo': 'salida', 'referencia_tipo': 'venta', 'producto_nombre': 'Blusa crop tejida negra', 'cantidad': '2', 'created_at': _hoy(14, 41)},
        {'tipo': 'entrada', 'referencia_tipo': 'devolucion', 'producto_nombre': 'Vestido midi flores', 'cantidad': '1', 'created_at': _hoy(13, 15)},
        {'tipo': 'entrada', 'referencia_tipo': 'compra', 'producto_nombre': 'Jean tiro alto azul', 'cantidad': '6', 'created_at': _hoy(12, 30)},
        {'tipo': 'salida', 'referencia_tipo': 'venta', 'producto_nombre': 'Sandalia plataforma', 'cantidad': '1', 'created_at': _hoy(11, 2)},
        {'tipo': 'salida', 'referencia_tipo': 'venta', 'producto_nombre': 'Aretes argolla dorada', 'cantidad': '3', 'created_at': _hoy(10, 18)},
        {'tipo': 'salida', 'referencia_tipo': 'venta', 'producto_nombre': 'Blusa de ayer', 'cantidad': '5', 'created_at': '2020-01-01T10:00:00'},
      ];
    } else if (p.contains('/productos/inventario/')) {
      r = q['alerta'] == 'agotado'
          ? [_alerta(4, 'Aretes argolla dorada', 'Accesorios', 0, 6), _alerta(8, 'Jean mom fit gris', 'Jeans', 0, 4)]
          : [_alerta(6, 'Bolso bandolera café', 'Bolsos', 2, 3), _alerta(2, 'Jean tiro alto azul clásico', 'Jeans', 3, 4)];
    } else if (p.contains('/tiendas/')) {
      r = [
        {'id': 1, 'nombre': 'Consentida 27', 'empresa': 1}, {'id': 2, 'nombre': 'Centro', 'empresa': 1},
        {'id': 3, 'nombre': 'Norte', 'empresa': 1}, {'id': 9, 'nombre': 'Bodega central', 'empresa': 1, 'es_bodega': true},
      ];
    } else if (p.contains('/codigos-repetidos/')) {
      r = {'grupos': []};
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
  for (var i = 0; i < 8; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await t.pump(const Duration(milliseconds: 300));
  }
}

final _modulos = <String>[];

Future<void> _abrir(WidgetTester t, String rol, {Size tam = const Size(1440, 790)}) async {
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final auth = AuthProvider()
    ..entrarDePrueba(rol: rol, tiendaId: rol == 'cajero' ? 1 : 0, tiendaNombre: 'Consentida 27', nombre: 'Ana');
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: auth),
      ChangeNotifierProvider(create: (_) => InventarioProvider()),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (_, h) => RepaintBoundary(key: _marco, child: h),
      home: Scaffold(body: InventarioScreen(onNavigate: _modulos.add)),
    ),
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
    _pedidos.clear();
    _modulos.clear();
  });

  testWidgets('administrador: cifras, tiendas, tabla y paneles', (t) async {
    await _abrir(t, 'admin');
    await _foto(t, 'inv_admin.png');
    expect(t.takeException(), isNull);
    expect(find.text('Inventario · Consentida 27'), findsOneWidget);
    expect(find.text('\$186,4 M'), findsOneWidget);
    expect(find.text('25'), findsWidgets); // 18 con poco + 7 agotados
    expect(find.byKey(const Key('inv_tienda_9')), findsOneWidget); // bodega
    expect(find.byKey(const Key('inv_tabla')), findsOneWidget);
    expect(find.text('Costo'.toUpperCase()), findsOneWidget);
    expect(find.text('110%'), findsWidgets); // 38.000 → 79.900
    expect(find.text('Blusa crop tejida negra'), findsWidgets);
    // Lo más vendido se pide solo del mes.
    expect(_pedidos.any((x) => x.contains('top-productos') && x.contains('fecha_ini')), isTrue);
    // Hacer pedido lleva a Compras.
    await t.tap(find.byKey(const Key('inv_pedido_compra')));
    expect(_modulos, ['compras']);
  });

  testWidgets('administrador: categoría y tienda vuelven a pedir los productos', (t) async {
    await _abrir(t, 'admin');
    await t.tap(find.byKey(const Key('inv_cat_2')));
    await _esperar(t);
    expect(_pedidos.last.contains('categoria: 2') || _pedidos.any((x) => x.startsWith('/productos/ ') && x.contains('categoria: 2')), isTrue);
    expect(find.text('Jean mom fit gris'), findsWidgets);
    expect(find.text('Blusa manga corta lino'), findsNothing);
    await _foto(t, 'inv_admin_jeans.png');
    _pedidos.clear();
    await t.tap(find.byKey(const Key('inv_tienda_2')));
    await _esperar(t);
    expect(_pedidos.any((x) => x.startsWith('/productos/ ') && x.contains('tienda_id: 2')), isTrue);
    expect(find.text('Inventario · Centro'), findsOneWidget);
  });

  testWidgets('cajero: tarjetas, se están acabando y hoy en la tienda', (t) async {
    await _abrir(t, 'cajero');
    await _foto(t, 'inv_cajero.png');
    expect(t.takeException(), isNull);
    expect(find.byKey(const Key('inv_tarjetas')), findsOneWidget);
    expect(find.text('COSTO'), findsNothing);
    expect(find.byKey(const Key('inv_tienda_1')), findsNothing);
    expect(find.byKey(const Key('inv_cuadre')), findsNothing);
    // Hoy: 6 vendidas (2+1+3), 1 devuelta, 6 llegaron; lo de otro día no cuenta.
    expect(find.descendant(of: find.byKey(const Key('inv_hoy_vendidas')), matching: find.text('6')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('inv_hoy_devueltas')), matching: find.text('1')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('inv_hoy_llegaron')), matching: find.text('6')), findsOneWidget);
    expect(find.text('Blusa de ayer'), findsNothing);
    // Copiar la lista.
    String? copiado;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copiado = (c.arguments as Map)['text'] as String?;
      return null;
    });
    await t.tap(find.byKey(const Key('inv_copiar_lista')));
    await t.pump();
    expect(copiado, contains('Aretes argolla dorada — agotado'));
    expect(copiado, contains('Bolso bandolera café — quedan 2'));
  });

  testWidgets('cajero: «Agotados» filtra la lista', (t) async {
    await _abrir(t, 'cajero');
    await t.tap(find.byKey(const Key('inv_ver_agotado')));
    await _esperar(t);
    expect(find.byKey(const Key('inv_producto_4')), findsOneWidget);
    expect(find.byKey(const Key('inv_producto_1')), findsNothing);
    expect(find.byKey(const Key('inv_limpiar')), findsOneWidget);
  });

  testWidgets('en 1100 y 800 de ancho no se desborda', (t) async {
    await _abrir(t, 'admin', tam: const Size(1100, 760));
    await _foto(t, 'inv_admin_1100.png');
    expect(t.takeException(), isNull);
    await _abrir(t, 'cajero', tam: const Size(800, 700));
    await _foto(t, 'inv_cajero_800.png');
    expect(t.takeException(), isNull);
  });
}
