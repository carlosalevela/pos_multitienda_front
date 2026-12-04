// Aviso de versión nueva.
//
// - Cuando llega una versión, el mensaje sale solo (una vez por versión).
// - "Más tarde" deja el aviso arriba; se contrae a un botoncito con el logo.
// - Con una venta en curso el mensaje espera y no deja instalar.
// - Tocar la versión busca de una vez: "Buscando…" y luego "Ya tienes la
//   última versión", el mensaje de la nueva o "No se pudo revisar".
//
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/core/api_client.dart';
import 'package:pos_multitienda_app/services/update_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
const _iconos =
    r'C:\dev\flutter_windows_3.35.4-stable\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf';
final _marco = GlobalKey();
String? _fuente;

Future<void> _cargarFuentes() async {
  Future<ByteData> leer(String p) async => ByteData.sublistView(await File(p).readAsBytes());
  const sans = [r'C:\Windows\Fonts\segoeui.ttf', r'C:\Windows\Fonts\seguisb.ttf', r'C:\Windows\Fonts\segoeuib.ttf'];
  if (sans.every((p) => File(p).existsSync())) {
    final f = FontLoader('TestSans');
    for (final p in sans) {
      f.addFont(leer(p));
    }
    await f.load();
    _fuente = 'TestSans';
  }
  if (File(_iconos).existsSync()) {
    await (FontLoader('MaterialIcons')..addFont(leer(_iconos))).load();
  }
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

/// Servidor falso de /config/version/.
class _Version implements HttpClientAdapter {
  String version = '1.6.4';
  bool falla = false;
  int pedidos = 0;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    pedidos++;
    if (falla) throw DioException.connectionError(requestOptions: o, reason: 'sin red');
    return ResponseBody.fromString(jsonEncode({
      'version': version, 'download_url': 'https://x/setup.exe', 'apk_url': 'https://x/app.apk',
      'obligatoria': false, 'notas': ['Pestaña Cuentas en Contabilidad', 'Cuadre de inventario contra ventas'],
    }), 200, headers: {Headers.contentTypeHeader: ['application/json']});
  }

  @override
  void close({bool force = false}) {}
}

Future<void> _montar(WidgetTester t, {Size tam = const Size(390, 760)}) async {
  t.view.physicalSize = tam * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(fontFamily: _fuente, useMaterial3: true),
    navigatorKey: UpdateService.navigatorKey,
    builder: (_, hijo) => RepaintBoundary(key: _marco, child: AvisoActualizacion(child: hijo!)),
    home: Scaffold(
      backgroundColor: const Color(0xFFF0FDF4),
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: const Text('Punto de venta'),
        actions: const [ChipActualizacionBarra(), SizedBox(width: 10)],
      ),
      body: const Center(child: TextButton(
        onPressed: UpdateService.verificarAhora,
        child: Text('v1.6.4 — al día'),
      )),
    ),
  ));
  // El logo se carga del bundle: hay que dejarlo decodificar.
  await t.runAsync(() => precacheImage(const AssetImage(logoSisPos), _marco.currentContext!));
  await t.pump();
}

Map<String, dynamic> _info({bool obligatoria = false, String version = '1.6.5'}) => {
      'version': version, 'url': 'x', 'apk_url': 'y', 'obligatoria': obligatoria,
      'notas': ['Pestaña Cuentas en Contabilidad: cuánto debería haber en cada cuenta',
                'Cuadre de inventario contra ventas',
                'Al pagar a un proveedor se elige de qué cuenta salió'],
    };

Finder _botonActualizarAhora() => find.ancestor(
    of: find.text('Actualizar ahora'), matching: find.byWidgetPredicate((w) => w is FilledButton));

void main() {
  setUpAll(_cargarFuentes);
  setUp(UpdateService.reiniciarParaPruebas);

  testWidgets('sin versión nueva no hay aviso', (t) async {
    await _montar(t);
    expect(find.byType(BarraActualizacion), findsNothing);
    expect(find.text('1.6.5'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('celular: sale el mensaje, «Más tarde» deja el aviso y se contrae', (t) async {
    await _montar(t);
    UpdateService.recibirParaPruebas(_info());
    await t.pumpAndSettle();
    expect(find.text('SIS POS 1.6.5 ya está lista'), findsOneWidget);
    expect(find.text('QUÉ TRAE'), findsOneWidget);
    expect(find.byType(LogoSisPos), findsWidgets);
    await _foto(t, 'upd_movil_1_mensaje.png');

    await t.tap(find.text('Más tarde'));
    await t.pumpAndSettle();
    expect(find.text('Versión 1.6.5 lista'), findsOneWidget);
    expect(find.text('Pestaña Cuentas en Contabilidad y 2 cosas más'), findsOneWidget);
    expect(find.text('Punto de venta'), findsOneWidget);   // la pantalla sigue visible
    await _foto(t, 'upd_movil_2_aviso.png');

    // La misma versión otra vez (la revisión de cada minuto): no vuelve a salir sola.
    UpdateService.recibirParaPruebas(_info());
    await t.pumpAndSettle();
    expect(find.text('QUÉ TRAE'), findsNothing);

    await t.tap(find.byIcon(Icons.keyboard_arrow_up_rounded));
    await t.pumpAndSettle();
    expect(find.byType(BarraActualizacion), findsNothing);
    expect(find.text('1.6.5'), findsOneWidget);   // el chip de la barra
    await _foto(t, 'upd_movil_3_contraido.png');

    // Sigue contraído en la siguiente revisión de la misma versión...
    UpdateService.recibirParaPruebas(_info());
    await t.pumpAndSettle();
    expect(find.byType(BarraActualizacion), findsNothing);
    // ...y tocar el chip vuelve a abrir el mensaje.
    await t.tap(find.text('1.6.5'));
    await t.pumpAndSettle();
    expect(find.text('QUÉ TRAE'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('una versión más nueva vuelve a salir sola', (t) async {
    await _montar(t);
    UpdateService.recibirParaPruebas(_info());
    await t.pumpAndSettle();
    await t.tap(find.text('Más tarde'));
    await t.pumpAndSettle();
    UpdateService.contraido.value = true;
    UpdateService.recibirParaPruebas(_info(version: '1.6.6'));
    await t.pumpAndSettle();
    expect(find.text('SIS POS 1.6.6 ya está lista'), findsOneWidget);
    expect(UpdateService.contraido.value, isFalse);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('computador: mensaje en el centro, aviso arriba y botoncito abajo', (t) async {
    await _montar(t, tam: const Size(1280, 800));
    UpdateService.recibirParaPruebas(_info());
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('NUEVA'), findsWidgets);
    expect(find.text('Tienes 1.6.4'), findsOneWidget);
    await _foto(t, 'upd_pc_1_mensaje.png');
    await t.tap(find.text('Más tarde'));
    await t.pumpAndSettle();
    expect(find.text('SIS POS 1.6.5 está lista'), findsOneWidget);
    await _foto(t, 'upd_pc_2_aviso.png');
    await t.tap(find.byIcon(Icons.keyboard_arrow_up_rounded));
    await t.pumpAndSettle();
    expect(find.byType(BotonActualizacion), findsOneWidget);
    expect(find.text('Versión 1.6.5'), findsOneWidget);
    await _foto(t, 'upd_pc_3_contraido.png');
    await t.tap(find.byType(BotonActualizacion));
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(UpdateService.contraido.value, isFalse);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('con una venta en curso el mensaje espera y no deja instalar', (t) async {
    await _montar(t);
    UpdateService.marcarOcupado('venta', true);
    UpdateService.recibirParaPruebas(_info());
    await t.pumpAndSettle();
    expect(find.text('QUÉ TRAE'), findsNothing);       // no interrumpe la venta
    expect(find.text('Versión 1.6.5 lista'), findsOneWidget);
    await t.tap(find.text('Actualizar'));
    await t.pumpAndSettle();
    expect(find.textContaining('Termina la venta'), findsOneWidget);
    expect(t.widget<FilledButton>(_botonActualizarAhora()).onPressed, isNull);
    UpdateService.marcarOcupado('venta', false);
    await t.pump();
    expect(t.widget<FilledButton>(_botonActualizarAhora()).onPressed, isNotNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('la venta termina y entonces sale el mensaje', (t) async {
    await _montar(t);
    UpdateService.marcarOcupado('venta', true);
    UpdateService.recibirParaPruebas(_info());
    await t.pumpAndSettle();
    expect(find.text('QUÉ TRAE'), findsNothing);
    UpdateService.marcarOcupado('venta', false);
    await t.pumpAndSettle();
    expect(find.text('QUÉ TRAE'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('obligatoria: sin «Más tarde» y espera a que termine la venta', (t) async {
    await _montar(t);
    UpdateService.marcarOcupado('venta', true);
    UpdateService.recibirParaPruebas(_info(obligatoria: true));
    await t.pump();
    expect(find.text('Actualizar ahora'), findsNothing);
    UpdateService.marcarOcupado('venta', false);
    await t.pumpAndSettle();
    expect(find.textContaining('obligatoria'), findsOneWidget);
    expect(find.text('Más tarde'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  group('tocar la versión', () {
    late _Version servidor;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      servidor = _Version();
      ApiClient.instance.httpClientAdapter = servidor;
    });

    // La petición pasa por Dio (tiempo real) y luego espera 700 ms (tiempo
    // de prueba): se alternan los dos relojes.
    // Sin red, ApiClient reintenta 3 veces (1 s, 2 s, 4 s): [paso] más largo.
    Future<void> esperar(WidgetTester t, {Duration paso = const Duration(milliseconds: 100)}) async {
      for (var i = 0; i < 12; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump(paso);
      }
    }

    testWidgets('al día: busca y dice que ya tiene la última', (t) async {
      await _montar(t);
      await t.tap(find.text('v1.6.4 — al día'));
      await t.pump();
      expect(find.text('Buscando actualizaciones…'), findsOneWidget);
      await _foto(t, 'upd_revision_1_buscando.png');
      await esperar(t);
      expect(servidor.pedidos, 1);
      expect(find.text('Ya tienes la última versión'), findsOneWidget);
      await _foto(t, 'upd_revision_2_al_dia.png');
      await t.pump(const Duration(seconds: 5));
      expect(find.text('Ya tienes la última versión'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('hay una nueva: abre el mensaje', (t) async {
      servidor.version = '1.6.5';
      await _montar(t);
      await t.tap(find.text('v1.6.4 — al día'));
      await t.pump();
      await esperar(t);
      await t.pumpAndSettle();
      expect(find.text('SIS POS 1.6.5 ya está lista'), findsOneWidget);
      expect(find.text('Buscando actualizaciones…'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('sin internet: no se pudo revisar, con Reintentar', (t) async {
      servidor.falla = true;
      await _montar(t);
      await t.tap(find.text('v1.6.4 — al día'));
      await t.pump();
      await t.pump(const Duration(seconds: 2));
      expect(find.text('Buscando actualizaciones…'), findsOneWidget);   // sigue intentando
      for (var i = 0; i < 60 && UpdateService.revision.value != RevisionManual.error; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await t.pump(const Duration(milliseconds: 500));
      }
      expect(servidor.pedidos, greaterThanOrEqualTo(4));
      expect(find.text('No se pudo revisar'), findsOneWidget);
      await _foto(t, 'upd_revision_3_error.png');
      servidor.falla = false;
      await t.tap(find.text('Reintentar'));
      await t.pump();
      await esperar(t);
      expect(find.text('Ya tienes la última versión'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
      await t.pumpWidget(const SizedBox());
    });
  });
}
