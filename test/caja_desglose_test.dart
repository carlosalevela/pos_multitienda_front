// Tarjeta de caja abierta: "Ventas del turno" y "Efectivo esperado" con su
// desglose, para que se entienda por qué no es base + ventas (las ventas
// con tarjeta, transferencia o bono no entran al cajón).
// Datos reales del servidor (fixtures_caja_activa.json: turnos #70 y #77).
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
import 'package:pos_multitienda_app/models/sesion_caja.dart';
import 'package:pos_multitienda_app/providers/caja_provider.dart';
import 'package:pos_multitienda_app/screens/caja/widgets/caja_abierta_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _marco = GlobalKey();
late Map<String, dynamic> _real;
String _turno = '70';

class _Falso implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    final cuerpo = o.path.contains('/caja/activa/') ? _real[_turno] : <dynamic>[];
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
    final img = await ro.toImage(pixelRatio: 1.2);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_shotDir${Platform.pathSeparator}$n').writeAsBytes(png!.buffer.asUint8List());
  });
}

Future<CajaProvider> _caja(WidgetTester t, String turno) async {
  _turno = turno;
  final caja = CajaProvider();
  await t.runAsync(() => caja.verificarSesion(1));
  return caja;
}

Future<void> _pintar(WidgetTester t, CajaProvider caja, Size tam) async {
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: (_, h) => RepaintBoundary(key: _marco, child: h),
    home: Scaffold(
      backgroundColor: const Color(0xFFF7F9FB),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: CajaAbiertaCard(caja: caja, onCerrarCaja: () {}),
      ),
    ),
  ));
  await t.pump(const Duration(milliseconds: 50));
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    _real = jsonDecode(await File('test/fixtures_caja_activa.json').readAsString()) as Map<String, dynamic>;
    Future<ByteData> leer(String p) async => ByteData.sublistView(await File(p).readAsBytes());
    // Sin internet: google_fonts busca "Inter-<peso>.ttf" en los assets;
    // se le sirven las letras de Windows con esos nombres.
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
      final m = RegExp(r'Inter-(\w+)\.ttf$').firstMatch(clave);
      if (m != null && pesos[m.group(1)] != null) return leer(pesos[m.group(1)]!);
      return null;
    });
    // Y ya cargadas con el nombre que usa google_fonts, para que se vean
    // desde el primer cuadro (si no, salen cuadritos y todo se desborda).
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
  });

  test('el desglose suma el esperado y el total de ventas', () {
    for (final k in ['70', '77']) {
      final s = SesionCaja.fromJson(Map<String, dynamic>.from(_real[k] as Map));
      final d = s.desglose!;
      final suma = d.pieza('base') + d.pieza('ventas') + d.pieza('abonos') + d.pieza('ingresos') +
          d.pieza('cambios') - d.pieza('gastos') - d.pieza('devuelto') - d.pieza('cancelaciones');
      expect(suma, closeTo(s.montoEsperado, .5), reason: 'turno $k');
      expect(d.ventas.values.fold<double>(0, (a, b) => a + b), closeTo(s.ventasTotal, .5));
    }
  });

  testWidgets('computador: turno #70 con tarjeta, transferencia y bono', (t) async {
    final caja = await _caja(t, '70');
    await _pintar(t, caja, const Size(1280, 900));
    expect(find.text('\$690.000'), findsWidgets);      // ventas del turno
    expect(find.text('\$803.400'), findsWidgets);      // efectivo esperado
    expect(find.text('Base al abrir'), findsOneWidget);
    expect(find.text('+ Ventas en efectivo'), findsOneWidget);
    expect(find.text('\$540.000'), findsWidgets);      // ventas en efectivo
    expect(find.textContaining('pagados con bono'), findsOneWidget);
    expect(find.text('+ Abonos en efectivo'), findsOneWidget);
    expect(find.text('− Gastos en efectivo'), findsOneWidget);
    expect(find.text('\$142.200'), findsOneWidget);  // abonos en efectivo (pieza del esperado)
    await _foto(t, 'caja_escritorio.png');
  });

  testWidgets('celular: turno #77', (t) async {
    final caja = await _caja(t, '77');
    await _pintar(t, caja, const Size(400, 1100));
    expect(find.text('\$196.220'), findsWidgets);
    expect(find.text('Base'), findsOneWidget);
    await _foto(t, 'caja_celular.png');
  });
}
