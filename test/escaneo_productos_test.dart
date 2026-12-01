// Escanear: solo el código exacto. Si varios productos lo comparten se
// escoge de una lista; si no existe, se avisa. Y la pantalla para corregir
// los códigos repetidos.
// Respuestas reales del servidor en fixtures_escaneo.json.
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
import 'package:pos_multitienda_app/core/api_client.dart';
import 'package:pos_multitienda_app/models/producto.dart';
import 'package:pos_multitienda_app/screens/inventario/widgets/codigos_repetidos.dart';
import 'package:pos_multitienda_app/screens/inventario/widgets/inventario_movil.dart';
import 'package:pos_multitienda_app/widgets/common/escaneo_productos.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _marco = GlobalKey();
late Map<String, dynamic> _real;

class _Falso implements HttpClientAdapter {
  final pedidos = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    pedidos.add(o);
    final q = '${o.queryParameters['q'] ?? ''}';
    Object cuerpo;
    if (o.path.contains('codigos-repetidos')) {
      cuerpo = _real['grupos'];
    } else if (o.path.contains('codigo-nuevo')) {
      cuerpo = {'codigo': '10000011'};
    } else if (o.method == 'PATCH') {
      cuerpo = {'id': 1};
    } else {
      cuerpo = q == '30015205' ? _real['repetido'] : q == '10000003' ? _real['uno'] : [];
    }
    return ResponseBody.fromString(jsonEncode(cuerpo), 200, headers: {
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
    final img = await ro.toImage(pixelRatio: 1.5);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_shotDir${Platform.pathSeparator}$n').writeAsBytes(png!.buffer.asUint8List());
  });
}

void main() {
  late _Falso falso;
  setUpAll(() async {
    _real = jsonDecode(await File('test/fixtures_escaneo.json').readAsString()) as Map<String, dynamic>;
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
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    falso = _Falso();
    ApiClient.instance.httpClientAdapter = falso;
  });

  Future<Future<Producto?> Function()> montar(WidgetTester t, String codigo) async {
    Producto? elegido;
    var listo = false;
    t.view.physicalSize = const Size(390 * 2, 844 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (_, h) => RepaintBoundary(key: _marco, child: h),
      home: Scaffold(body: Builder(builder: (ctx) => Center(child: TextButton(
        onPressed: () async {
          elegido = await resolverEscaneo(ctx, codigo, tiendaId: 2);
          listo = true;
        },
        child: const Text('escanear'),
      )))),
    ));
    return () async => listo ? elegido : null;
  }

  testWidgets('pide solo el código exacto', (t) async {
    final r = await montar(t, '10000003');
    await t.pump();
    await t.tap(find.text('escanear'));
    await t.pumpAndSettle();
    expect(falso.pedidos.single.queryParameters, containsPair('codigo', '1'));
    expect((await r())?.nombre, 'ANILLOS RODIO');   // uno solo: directo, sin lista
    expect(find.text('¿Cuál de estos es?'), findsNothing);
  });

  testWidgets('código repetido (30015205, 7 productos): se escoge de la lista', (t) async {
    final r = await montar(t, '30015205');
    await t.pump();
    await t.tap(find.text('escanear'));
    await t.pumpAndSettle();
    expect(find.text('¿Cuál de estos es?'), findsOneWidget);
    expect(find.textContaining('lo tienen 7 productos'), findsOneWidget);
    expect(find.text('COLLAR'), findsNWidgets(2));
    await _foto(t, 'esc_1_repetido.png');
    await t.tap(find.text('PULSERAS'));
    await t.pumpAndSettle();
    expect((await r())?.nombre, 'PULSERAS');
  });

  testWidgets('código que no existe: avisa y no agrega nada', (t) async {
    final r = await montar(t, '12500');
    await t.pump();
    await t.tap(find.text('escanear'));
    await t.pumpAndSettle();
    expect(find.text('Código no encontrado: 12500'), findsOneWidget);
    expect(await r(), isNull);
  });

  testWidgets('Inventario › Códigos repetidos: aviso y generar un código nuevo', (t) async {
    t.view.physicalSize = const Size(390 * 2, 1400 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (_, h) => RepaintBoundary(key: _marco, child: h),
      home: const Scaffold(body: Padding(padding: EdgeInsets.all(12), child: AvisoCodigosRepetidos())),
    ));
    await t.pumpAndSettle();
    expect(find.textContaining('11 códigos repetidos en 42 productos.'), findsOneWidget);
    await t.tap(find.byType(AvisoCodigosRepetidos));
    await t.pumpAndSettle();
    expect(find.text('Códigos repetidos'), findsOneWidget);
    expect(find.text('30015205'), findsOneWidget);
    await _foto(t, 'esc_2_codigos_repetidos.png');
    await t.tap(find.text('Generar').first);
    await t.pumpAndSettle();
    final patch = falso.pedidos.where((p) => p.method == 'PATCH').single;
    expect(patch.data, {'codigo_barras': '10000011'});
  });
}
