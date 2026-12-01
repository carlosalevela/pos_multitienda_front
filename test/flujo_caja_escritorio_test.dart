// Flujo de caja en el computador, con datos reales del servidor
// (fixtures_conta_resto.json: noviembre de una tienda; fixtures_flujo_todas
// .json: todas las tiendas del año).
//   • Faltantes y sobrantes aparte (antes salía "−$16.200" y se tapaban).
//   • Cómo entró la plata: por medio y por concepto, con la compra de bonos.
//   • Turnos con los descuadres primero y el detalle al tocar uno.
//   • Si el servidor falla, lo dice (antes salía "sin sesiones").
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
import 'package:intl/intl.dart';
import 'package:pos_multitienda_app/core/api_client.dart';
import 'package:pos_multitienda_app/providers/contabilidad_provider.dart';
import 'package:pos_multitienda_app/screens/contabilidad/tabs/tab_flujo_caja.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _marco = GlobalKey();
late Map<String, dynamic> _mes, _todas;
dynamic _respuesta;
int _codigo = 200;

class _Falso implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async =>
      ResponseBody.fromString(jsonEncode(_respuesta), _codigo, headers: {
        Headers.contentTypeHeader: ['application/json'],
      });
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

Future<void> _pintar(WidgetTester t, {double ancho = 1280, double alto = 1500, int? tienda = 1}) async {
  t.view.physicalSize = Size(ancho, alto);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final cont = ContabilidadProvider();
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: (_, h) => RepaintBoundary(key: _marco, child: h),
    home: Scaffold(body: Padding(
      padding: const EdgeInsets.all(24),
      child: ListenableBuilder(
        listenable: cont,
        builder: (_, _) => TabFlujoCaja(cont: cont, fmt: NumberFormat('#,##0', 'es_CO'), tiendaId: tienda),
      ),
    )),
  ));
  await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    _mes = (jsonDecode(await File('test/fixtures_conta_resto.json').readAsString()) as Map)['flujo'] as Map<String, dynamic>;
    _todas = jsonDecode(await File('test/fixtures_flujo_todas.json').readAsString()) as Map<String, dynamic>;
    GoogleFonts.config.allowRuntimeFetching = false;
    Future<ByteData> leer(String p) async => ByteData.sublistView(await File(p).readAsBytes());
    const pesos = {
      'Regular': r'C:\Windows\Fonts\segoeui.ttf', 'Medium': r'C:\Windows\Fonts\segoeui.ttf',
      'SemiBold': r'C:\Windows\Fonts\seguisb.ttf', 'Bold': r'C:\Windows\Fonts\segoeuib.ttf',
      'ExtraBold': r'C:\Windows\Fonts\segoeuib.ttf',
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', (msg) async {
      final clave = utf8.decode(msg!.buffer.asUint8List(msg.offsetInBytes, msg.lengthInBytes));
      if (clave == 'AssetManifest.bin') {
        return const StandardMessageCodec().encodeMessage({
          for (final k in pesos.keys) 'fonts/Inter-$k.ttf': [{'asset': 'fonts/Inter-$k.ttf'}],
        });
      }
      if (clave == 'AssetManifest.json') {
        return ByteData.sublistView(utf8.encode(jsonEncode({for (final k in pesos.keys) 'fonts/Inter-$k.ttf': ['fonts/Inter-$k.ttf']})));
      }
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
    _respuesta = _mes;
    _codigo = 200;
  });

  test('orden: descuadres primero (faltantes, sobrantes), luego lo que más movió', () {
    final l = ordenarTurnos([for (final s in _mes['sesiones'] as List) Map<String, dynamic>.from(s as Map)]);
    expect(l.take(3).map((s) => s['sesion_id']), [73, 78, 76]);
    expect(l[3]['sesion_id'], 70);   // el de más entradas
    expect(fechaTurno(l.firstWhere((s) => s['sesion_id'] == 69)), '9 → 14 nov');
  });

  testWidgets('noviembre: faltantes y sobrantes aparte, medios y turnos', (t) async {
    await _pintar(t);
    expect(find.text('Faltantes en cierres'), findsOneWidget);
    expect(find.text('−\$50.000'), findsOneWidget);
    expect(find.text('+\$33.800'), findsOneWidget);
    expect(find.text('\$1.524.855'), findsWidgets);        // flujo (arriba y total)
    expect(find.textContaining('Efectivo · '), findsOneWidget);
    expect(find.text('Compra de bonos ', findRichText: true), findsNothing);
    expect(find.textContaining('Compra de bonos'), findsOneWidget);
    expect(find.text('Faltó \$30.000'), findsOneWidget);
    expect(find.text('Sobró \$33.800'), findsOneWidget);
    expect(find.text('sin base'), findsOneWidget);           // turno #76
    expect(find.text('9 → 14 nov'), findsOneWidget);        // turno #69
    expect(find.text('TIENDA'), findsNothing);               // una sola tienda
    await _foto(t, 'flujo_1_mes.png');

    // Tocar un turno abre su detalle con el cuadre del cajón.
    await t.tap(find.text('#77'));
    await t.pumpAndSettle();
    expect(find.text('CUADRE DEL CAJÓN'), findsOneWidget);
    expect(find.text('\$196.220'), findsWidgets);
    await _foto(t, 'flujo_2_detalle.png');

    // Por fecha: el primero es el #69.
    await t.tap(find.text('Por fecha'));
    await t.pumpAndSettle();
    final ids = find.textContaining(RegExp(r'^#\d+$')).evaluate().map((e) => (e.widget as Text).data).toList();
    expect(ids.first, '#69');
  });

  testWidgets('todas las tiendas: columna Tienda', (t) async {
    _respuesta = _todas;
    await _pintar(t, tienda: null);
    expect(find.text('TIENDA'), findsOneWidget);
    expect(find.textContaining('todas las tiendas'), findsOneWidget);
  });

  testWidgets('pantalla angosta: la tabla se desliza, no se desborda', (t) async {
    await _pintar(t, ancho: 820);
    expect(t.takeException(), isNull);
    await _foto(t, 'flujo_3_angosto.png');
  });

  testWidgets('si el servidor falla lo dice (antes: "sin sesiones")', (t) async {
    _codigo = 500;
    _respuesta = {'error': 'x'};
    await _pintar(t);
    expect(find.text('El servidor no pudo armar el flujo (500).'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
  });
}
