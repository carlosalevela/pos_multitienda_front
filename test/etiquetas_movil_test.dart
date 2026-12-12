// Etiquetas en el celular: lista por escaneo, cantidad, vista previa,
// imprimir y diseño rápido.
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
import 'package:pos_multitienda_app/models/producto.dart';
import 'package:pos_multitienda_app/providers/auth_provider.dart';
import 'package:pos_multitienda_app/screens/etiquetas/movil/etiquetas_movil.dart';
import 'package:pos_multitienda_app/screens/etiquetas/vista_etiqueta_pdf.dart';
import 'package:pos_multitienda_app/services/etiqueta_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

Producto _prod(int id, String nombre, String codigo, double precio, double stock) => Producto(
    id: id, nombre: nombre, referencia: codigo, precio: precio, categoria: 'Accesorios', stockActual: stock);

final _arete = _prod(1, 'ARETE LARGO PLUMA', '7701234', 35000, 12);
final _pulsera = _prod(2, 'PULSERA TEJIDA AZUL', '7705678', 58000, 4);
final _gorra = _prod(3, 'GORRA ESTAMPADA', '7709012', 12000, 0);

late List<List<LoteItem>> _impresos;
late List<String> _codigosPorEscanear;

Future<void> _montar(WidgetTester t) async {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  _impresos = [];
  final auth = AuthProvider()..entrarDePrueba(rol: 'admin', tiendaId: 1, tiendaNombre: 'Tienda Centro');
  final todos = [_arete, _pulsera, _gorra];
  await t.pumpWidget(ChangeNotifierProvider.value(
    value: auth,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (_, h) => RepaintBoundary(key: _marco, child: h!),
      home: Scaffold(body: EtiquetasMovil(
        escanear: (_) async => _codigosPorEscanear.isEmpty ? null : _codigosPorEscanear.removeAt(0),
        resolver: (_, c) async => todos.where((p) => p.referencia == c).firstOrNull,
        buscar: (q) async => [
          for (final p in todos)
            if (p.nombre.toLowerCase().contains(q.toLowerCase())) p.toJson(),
        ],
        imprimir: (items) async {
          _impresos.add(items);
          return null;
        },
        compartir: (_, _) async {},
      )),
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await _fuentes();
    VistaEtiquetaPdf.rasterizarPorDefecto = (_, _) async => null;
  });

  group('reglas', () {
    test('escanear lo mismo suma a la misma fila', () {
      var l = agregarEtiquetas([], _arete.toJson(), 3);
      l = agregarEtiquetas(l, _pulsera.toJson(), 2);
      l = agregarEtiquetas(l, _arete.toJson(), 1);
      expect(l.length, 2);
      expect(l.first.cantidad, 4);
      expect(totalEtiquetas(l), 6);
    });

    test('cambiar tamaño acomoda lo puesto a mano', () {
      final p = PlantillaEtiqueta.defaults();
      final g = plantillaConTamano(p, 64, 30);
      expect(g.anchoMm, 64);
      expect(g.altoMm, 30);
      expect(g.posiciones['precio']!.x, closeTo(p.posiciones['precio']!.x * 2, 0.01));
      expect(tamanoTexto(g), '64 × 30 mm');
    });
  });

  testWidgets('escanear, elegir cuántas, ver e imprimir', (t) async {
    await _montar(t);
    expect(find.text('Todavía no hay etiquetas'), findsOneWidget);
    expect(find.byKey(const Key('em_ver')), findsNothing);
    await _foto(t, 'em_1_vacia.png');

    // Escanea el arete: hoja de cantidad con lo que hay en la tienda.
    _codigosPorEscanear = ['7701234'];
    await t.tap(find.byKey(const Key('em_escanear')));
    await t.pumpAndSettle();
    expect(find.text('Código leído'), findsOneWidget);
    expect(find.text('Hay 12 aquí'), findsOneWidget);
    await t.tap(find.byKey(const Key('em_hoja_mas')));
    await t.tap(find.byKey(const Key('em_hoja_mas')));
    await t.pump();
    expect(find.text('3'), findsWidgets);
    await _foto(t, 'em_2_cantidad.png');
    await t.tap(find.byKey(const Key('em_hoja_lista')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('em_fila_0')), findsOneWidget);

    // Lo escanea otra vez y le da «Todas»: la fila suma, no se repite.
    _codigosPorEscanear = ['7701234'];
    await t.tap(find.byKey(const Key('em_escanear')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('em_chip_12_todas')));
    await t.pump();
    await t.tap(find.byKey(const Key('em_hoja_lista')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('em_fila_1')), findsNothing);
    expect(t.widget<Text>(find.byKey(const Key('em_cant_0'))).data, '15');

    // «Agregar y escanear otro» abre la cámara de una vez.
    _codigosPorEscanear = ['7705678', '7709012'];
    await t.tap(find.byKey(const Key('em_escanear')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('em_chip_2')));
    await t.tap(find.byKey(const Key('em_hoja_seguir')));
    await t.pumpAndSettle();
    expect(find.text('GORRA ESTAMPADA'), findsWidgets);
    expect(find.text('Sin unidades aquí'), findsOneWidget);
    expect(find.byKey(const Key('em_chip_0_todas')), findsNothing);
    await t.tap(find.byKey(const Key('em_hoja_lista')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('em_fila_2')), findsOneWidget);

    // − y quitar.
    await t.tap(find.byKey(const Key('em_mas_2')));
    await t.pump();
    expect(t.widget<Text>(find.byKey(const Key('em_cant_2'))).data, '2');
    await _foto(t, 'em_3_lista.png');

    // Vista previa: pasa entre productos e imprime todo.
    await t.tap(find.byKey(const Key('em_ver')));
    await t.pumpAndSettle();
    expect(find.text('Así van a salir'), findsOneWidget);
    expect(find.text('Producto 1 de 3'), findsOneWidget);
    expect(find.text('Imprimir 19 etiquetas'), findsOneWidget);
    await _foto(t, 'em_4_vista.png');
    await t.tap(find.byKey(const Key('em_sig')));
    await t.pump();
    expect(find.text('Producto 2 de 3'), findsOneWidget);
    await t.tap(find.byKey(const Key('em_imprimir')));
    await t.pumpAndSettle();
    expect(_impresos.length, 1);
    expect(totalEtiquetas(_impresos.first), 19);
    expect(_impresos.first.first.producto['tienda_nombre'], 'Tienda Centro');
  });

  testWidgets('buscar por nombre agrega sin abrir la cámara', (t) async {
    await _montar(t);
    _codigosPorEscanear = ['7701234'];
    await t.enterText(find.byKey(const Key('em_buscar')), 'puls');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('em_sug_0')));
    await t.pumpAndSettle();
    expect(find.text('Producto elegido'), findsOneWidget);
    expect(find.byKey(const Key('em_hoja_lista')), findsNothing);
    await t.tap(find.byKey(const Key('em_hoja_seguir')));
    await t.pumpAndSettle();
    expect(find.text('Código leído'), findsNothing);
    expect(_codigosPorEscanear, ['7701234']);
    expect(find.byKey(const Key('em_fila_0')), findsOneWidget);

    // Vaciar pide confirmación.
    await t.tap(find.byKey(const Key('em_vaciar')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('em_vaciar_si')));
    await t.pumpAndSettle();
    expect(find.text('Todavía no hay etiquetas'), findsOneWidget);
  });

  testWidgets('cambiar diseño guarda tamaño y partes', (t) async {
    await _montar(t);
    await t.tap(find.byKey(const Key('em_diseno')));
    await t.pumpAndSettle();
    expect(find.text('Diseño de la etiqueta'), findsOneWidget);
    await _foto(t, 'em_5_diseno.png');
    await t.tap(find.byKey(const Key('em_tam_58x30')));
    await t.pump();
    await t.ensureVisible(find.byKey(const Key('em_parte_Precio por mayor')));
    await t.tap(find.byKey(const Key('em_parte_Precio por mayor')));
    await t.pump();
    await t.ensureVisible(find.byKey(const Key('em_diseno_listo')));
    await t.tap(find.byKey(const Key('em_diseno_listo')));
    await t.pumpAndSettle();
    expect(find.text('Centrado · 58 × 30 mm'), findsOneWidget);
    final guardada = await EtiquetaService().cargarPlantilla();
    expect(guardada.anchoMm, 58);
    expect(guardada.mostrarPrecioMayoreo, isTrue);
  });
}
