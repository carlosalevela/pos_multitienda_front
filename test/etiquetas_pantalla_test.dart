// Pantalla de Etiquetas: diseño centrado y ventana de imprimir con el rollo
// de varias etiquetas por fila. Con --dart-define=SHOT_DIR=<carpeta> guarda
// capturas PNG.

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pos_multitienda_app/screens/etiquetas/etiquetas_screen.dart';
import 'package:pos_multitienda_app/screens/etiquetas/vista_etiqueta_pdf.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _marco = GlobalKey();

Future<void> _foto(WidgetTester t, String n) async {
  if (_shotDir.isEmpty) return;
  final ro = _marco.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final img = await ro.toImage(pixelRatio: 1);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_shotDir${Platform.pathSeparator}$n').writeAsBytes(png!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    // En las pruebas no hay motor de PDF: la vista previa queda en blanco.
    VistaEtiquetaPdf.rasterizarPorDefecto = (_, _) async => null;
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
        return ByteData.sublistView(utf8.encode(jsonEncode(
            {for (final k in pesos.keys) 'fonts/Inter-$k.ttf': ['fonts/Inter-$k.ttf']})));
      }
      final m = RegExp(r'Inter-(\w+)\.ttf$').firstMatch(clave);
      if (m != null && pesos[m.group(1)] != null) return leer(pesos[m.group(1)]!);
      return null;
    });
    for (final (fam, k) in [('Inter_regular', 'Regular'), ('Inter_500', 'Medium'),
        ('Inter_600', 'SemiBold'), ('Inter_700', 'Bold'), ('Inter_800', 'ExtraBold')]) {
      await (FontLoader(fam)..addFont(leer(pesos[k]!))).load();
    }
    await (FontLoader('TestSans')..addFont(leer(pesos['Regular']!))
          ..addFont(leer(pesos['Bold']!))).load();
    const iconos = r'C:\dev\flutter_windows_3.35.4-stable\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf';
    if (File(iconos).existsSync()) await (FontLoader('MaterialIcons')..addFont(leer(iconos))).load();
  });

  Future<void> montar(WidgetTester t, Map<String, Object> prefs) async {
    SharedPreferences.setMockInitialValues(prefs);
    t.view.physicalSize = const Size(1366, 860);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'TestSans'),
      builder: (_, child) => RepaintBoundary(key: _marco, child: child),
      home: const EtiquetasScreen(),
    ));
    await t.pump(const Duration(milliseconds: 500));
  }

  testWidgets('diseño centrado por defecto, se puede pasar a libre', (t) async {
    await montar(t, {});
    expect(find.byKey(const Key('vista_centrada')), findsOneWidget);
    expect(find.text('Restablecer posiciones'), findsNothing);
    await _foto(t, 'etq_editor_centrado.png');

    await t.tap(find.byKey(const Key('estilo_libre')));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('vista_centrada')), findsNothing);
    expect(find.text('Restablecer posiciones'), findsOneWidget);
  });

  testWidgets('imprimir: rollo de 3 con espacio entre etiquetas', (t) async {
    await montar(t, {'etiqueta_driver_cols_v1': 3, 'etiqueta_lang_v1': 'Driver'});
    await t.tap(find.text('Imprimir').first);
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Rollo de 101.6 mm'), findsOneWidget);
    expect(find.byKey(const Key('imprimir_prueba')), findsOneWidget);
    await _foto(t, 'etq_dialogo_rollo.png');

    await t.enterText(find.byKey(const Key('sep_rollo')), '3');
    await t.pump();
    expect(find.text('Rollo de 103.6 mm'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getDouble('etiqueta_rollo_sep_v1'), 3);
  });
}
