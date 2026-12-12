// Barra de abajo del celular: pastilla flotante, solo íconos, punto rojo
// en «Más» cuando hay versión nueva.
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
import 'package:pos_multitienda_app/screens/admin_inicio/admin_dashboard.dart';
import 'package:pos_multitienda_app/services/update_service.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _marco = GlobalKey();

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

Future<void> _montar(WidgetTester t, String activa, List<String> tocadas) async {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: (_, h) => RepaintBoundary(key: _marco, child: h!),
    home: Scaffold(
      backgroundColor: const Color(0xFFECFDF5),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        for (var i = 0; i < 8; i++)
          Container(height: 90, margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFD1FAE5)))),
      ]),
      bottomNavigationBar: barraMovilDePrueba(rol: 'admin', activa: activa,
          onNavigate: tocadas.add, onMas: () => tocadas.add('mas')),
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(_fuentes);
  tearDown(() => UpdateService.updateDisponible.value = null);

  testWidgets('solo íconos; la sección activa se marca y cada uno navega', (t) async {
    final tocadas = <String>[];
    await _montar(t, 'dashboard', tocadas);
    for (final k in ['nav_dashboard', 'nav_cash', 'nav_inventory', 'nav_clientes', 'nav_mas']) {
      expect(find.byKey(Key(k)), findsOneWidget);
    }
    expect(find.text('Inicio'), findsNothing);
    expect(find.bySemanticsLabel('Caja'), findsOneWidget);
    await _foto(t, 'nav_1_inicio.png');
    await t.tap(find.byKey(const Key('nav_cash')));
    await t.tap(find.byKey(const Key('nav_mas')));
    expect(tocadas, ['cash', 'mas']);
  });

  testWidgets('en una sección de Más se marca Más, con punto si hay versión nueva', (t) async {
    UpdateService.updateDisponible.value = {'version': '1.6.7'};
    await _montar(t, 'etiquetas', []);
    expect(find.bySemanticsLabel('Más, hay algo nuevo'), findsOneWidget);
    await _foto(t, 'nav_2_mas.png');
  });

  Future<void> montarMas(WidgetTester t, String rol, List<String> tocadas, {int alto = 844}) async {
    t.view.physicalSize = Size(390, alto.toDouble());
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (_, h) => RepaintBoundary(key: _marco, child: h!),
      home: Scaffold(
        backgroundColor: const Color(0xFF959B98),
        body: Align(alignment: Alignment.bottomCenter,
            child: masMovilDePrueba(rol: rol, activa: 'etiquetas',
                onNavigate: tocadas.add, onActualizar: () => tocadas.add('actualizar'))),
      ),
    ));
    await t.pumpAndSettle();
  }

  testWidgets('menú Más: grupos con descripción, buscar y actualizar', (t) async {
    UpdateService.updateDisponible.value = {'version': '1.6.7'};
    final tocadas = <String>[];
    await montarMas(t, 'admin', tocadas, alto: 1100);
    expect(find.text('Más secciones'), findsOneWidget);
    expect(find.text('OPERACIONES'), findsOneWidget);
    expect(find.text('ADMINISTRACIÓN'), findsOneWidget);
    expect(find.text('Pedidos a proveedores y recibir mercancía'), findsOneWidget);
    expect(find.text('Aquí'), findsOneWidget);
    expect(find.text('Versión 1.6.7 lista'), findsOneWidget);
    // Las de la barra no se repiten aquí.
    expect(find.byKey(const Key('mas_cash')), findsNothing);
    await _foto(t, 'mas_1_admin.png');

    await t.tap(find.byKey(const Key('mas_actualizar')));
    await t.tap(find.byKey(const Key('mas_compras')));
    expect(tocadas, ['actualizar', 'compras']);

    await t.enterText(find.byKey(const Key('mas_buscar')), 'nomina');
    await t.pump();
    expect(find.byKey(const Key('mas_nomina')), findsOneWidget);
    expect(find.byKey(const Key('mas_gastos')), findsOneWidget); // «Gastos y nómina»
    expect(find.byKey(const Key('mas_compras')), findsNothing);
    expect(find.text('Versión 1.6.7 lista'), findsNothing);
    await t.enterText(find.byKey(const Key('mas_buscar')), 'zzz');
    await t.pump();
    expect(find.text('No hay ninguna sección con «zzz».'), findsOneWidget);
  });

  testWidgets('menú Más del cajero: cabe en el celular', (t) async {
    await montarMas(t, 'cajero', []);
    expect(find.byKey(const Key('mas_pos')), findsOneWidget);
    expect(find.byKey(const Key('mas_compras')), findsNothing);
    await _foto(t, 'mas_2_cajero.png');
  });
}
