// Entrar con huella (celular): candado, contraseña, activar, salir y
// la sesión cifrada.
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
import 'package:google_fonts/google_fonts.dart';
import 'package:pos_multitienda_app/core/api_client.dart';
import 'package:pos_multitienda_app/core/token_store.dart';
import 'package:pos_multitienda_app/providers/auth_provider.dart';
import 'package:pos_multitienda_app/screens/login/bloqueo_huella.dart';
import 'package:pos_multitienda_app/screens/login/cielo_del_dia.dart';
import 'package:pos_multitienda_app/services/biometria_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _marco = GlobalKey();

class _HuellaFalsa extends BiometriaService {
  _HuellaFalsa() : super.paraPruebas();
  bool hay = true;
  final respuestas = <ResultadoHuella>[];
  int pedidas = 0;
  @override
  bool get soportaPlataforma => true;
  @override
  Future<bool> disponible() async => hay;
  @override
  Future<ResultadoHuella> pedir() async {
    pedidas++;
    return respuestas.isEmpty ? ResultadoHuella.cancelada : respuestas.removeAt(0);
  }
}

class _Servidor implements HttpClientAdapter {
  final logins = <Map>[];
  int logouts = 0;
  ResponseBody _json(Object c, int code) =>
      ResponseBody.fromString(jsonEncode(c), code, headers: {Headers.contentTypeHeader: ['application/json']});
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    if (o.path.contains('/auth/login/')) {
      final d = o.data as Map;
      logins.add(d);
      if (d['password'] != 'clave-buena') return _json({'detail': 'No'}, 401);
      return _json({'access': 'acc-1', 'refresh': 'ref-1', 'empleado': {
        'id': 7, 'nombre': 'ANA', 'apellido': 'Pérez', 'rol': 'supervisor', 'email': d['email'],
        'tienda_id': 1, 'tienda_nombre': 'Tienda Centro', 'empresa_id': 1, 'empresa_nombre': 'Empresa'}}, 200);
    }
    if (o.path.contains('/auth/logout/')) {
      logouts++;
      return _json({}, 200);
    }
    return _json({'ok': true}, 200);
  }

  @override
  void close({bool force = false}) {}
}

class _AlmacenFalso implements AlmacenCifrado {
  final datos = <String, String>{};
  bool falla = false;
  @override
  Future<String?> leer(String k) async {
    if (falla) throw Exception('keystore');
    return datos[k];
  }
  @override
  Future<void> escribir(String k, String v) async {
    if (falla) throw Exception('keystore');
    datos[k] = v;
  }
  @override
  Future<void> borrar(String k) async {
    if (falla) throw Exception('keystore');
    datos.remove(k);
  }
}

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
    // Perfiles de impresora del paquete esc_pos_utils_plus.
    if (clave.startsWith('packages/esc_pos_utils_plus/')) {
      final cfg = jsonDecode(File('.dart_tool/package_config.json').readAsStringSync()) as Map;
      final raiz = (cfg['packages'] as List).cast<Map>().firstWhere((x) => x['name'] == 'esc_pos_utils_plus')['rootUri'];
      final f = File(Uri.parse('$raiz/lib/${clave.substring('packages/esc_pos_utils_plus/'.length)}').toFilePath());
      if (f.existsSync()) return leer(f.path);
    }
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


const _email = 'ana@tienda.co';
late _HuellaFalsa _h;
late _Servidor _srv;
late AuthProvider _auth;
var _reloj = DateTime(2026, 12, 12, 9);

Future<void> _montar(WidgetTester t, {bool bloqueada = true, bool activa = true, Widget? inicio}) async {
  SharedPreferences.setMockInitialValues({
    if (activa) 'huella_email': _email,
    'access_token': 'acc-0', 'refresh_token': 'ref-0',
  });
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  _auth = AuthProvider()
    ..entrarDePrueba(rol: 'supervisor', tiendaNombre: 'Tienda Centro', email: _email, bloqueada: bloqueada,
        nombre: 'ANA Pérez');
  await t.pumpWidget(ChangeNotifierProvider.value(
    value: _auth,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (_, h) => RepaintBoundary(key: _marco, child: CandadoHuella(ahora: () => _reloj, child: h!)),
      home: inicio ?? Scaffold(body: Center(child: TextButton(key: const Key('inicio'), onPressed: () {}, child: const Text('Inicio de la app')))),
    ),
  ));
  await t.pumpAndSettle();
}

Future<void> _ciclo(WidgetTester t, List<AppLifecycleState> estados) async {
  for (final e in estados) {
    t.binding.handleAppLifecycleStateChanged(e);
  }
  await t.pumpAndSettle();
}

const _salir = [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused];
const _volver = [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed];

void main() {
  setUpAll(_fuentes);
  setUp(() {
    _h = _HuellaFalsa();
    BiometriaService.usar(_h);
    _srv = _Servidor();
    ApiClient.instance.httpClientAdapter = _srv;
    TokenStore.instance.usarAlmacen(null);
    relojCielo = () => DateTime(2026, 12, 12, 20, 45);
  });
  tearDown(() => relojCielo = DateTime.now);

  testWidgets('al abrir: pide la huella sola y entra', (t) async {
    _h.respuestas.add(ResultadoHuella.ok);
    await _montar(t);
    expect(_h.pedidas, 1, reason: 'la ventana de Android se abre sola');
    expect(_auth.bloqueada, isFalse);
    expect(find.byType(PantallaBloqueo), findsNothing);
    await t.tap(find.byKey(const Key('inicio')));
  });

  testWidgets('cancela la huella: queda la pantalla; tocar la huella la pide otra vez', (t) async {
    await _montar(t);
    expect(find.text('Hola, Ana'), findsOneWidget, reason: 'primer nombre, bien escrito');
    expect(find.text('¿No eres Ana? Cambiar de usuario'), findsOneWidget);
    expect(find.text('Supervisor · Tienda Centro'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('hb_hora')), matching: find.text('Buenas noches · 8:45 p. m.')),
        findsOneWidget, reason: 'el cielo de la noche');
    expect(find.byKey(const Key('hb_aviso')), findsNothing, reason: 'cancelar no es un error');
    // Lo de abajo no se puede tocar.
    expect(find.ancestor(of: find.byKey(const Key('inicio')),
        matching: find.byWidgetPredicate((w) => w is AbsorbPointer && w.absorbing)), findsOneWidget);
    await _foto(t, 'hb_1_bloqueo.png');
    _h.respuestas.add(ResultadoHuella.ok);
    await t.tap(find.byKey(const Key('hb_huella')));
    await t.pumpAndSettle();
    expect(_h.pedidas, 2);
    expect(_auth.bloqueada, isFalse);
  });

  testWidgets('muchos intentos o sin huellas: lo explica', (t) async {
    _h.respuestas.add(ResultadoHuella.bloqueada);
    await _montar(t);
    expect(find.textContaining('Muchos intentos'), findsOneWidget);
    _h.respuestas.add(ResultadoHuella.noDisponible);
    await t.tap(find.byKey(const Key('hb_huella')));
    await t.pumpAndSettle();
    expect(find.textContaining('no tiene huellas guardadas'), findsOneWidget);
  });

  testWidgets('con contraseña: equivocada avisa, buena entra', (t) async {
    await _montar(t);
    await t.tap(find.byKey(const Key('hb_con_contrasena')));
    await t.pumpAndSettle();
    expect(find.text(_email), findsOneWidget);
    expect(t.widget<FilledButton>(find.byKey(const Key('hb_entrar'))).onPressed, isNull);
    await t.enterText(find.byKey(const Key('hb_clave')), 'mala');
    await t.pump();
    await t.tap(find.byKey(const Key('hb_entrar')));
    await t.pumpAndSettle();
    expect(find.text('Contraseña incorrecta'), findsOneWidget);
    expect(_srv.logins.last['email'], _email);
    await _foto(t, 'hb_2_contrasena.png');
    await t.enterText(find.byKey(const Key('hb_clave')), 'clave-buena');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(_auth.bloqueada, isFalse);
    expect(find.byType(PantallaBloqueo), findsNothing);
  });

  testWidgets('cambiar de usuario: cierra la sesión y quita la huella', (t) async {
    await _montar(t);
    await t.tap(find.byKey(const Key('hb_cambiar_usuario')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('hb_confirmar_cambio')));
    await t.pumpAndSettle();
    expect(_auth.isLoggedIn, isFalse);
    expect(await _h.activadaPara(_email), isFalse);
    expect(_srv.logouts, 1);
  });

  testWidgets('vuelve a la app: antes de 5 minutos sigue; después pide la huella', (t) async {
    await _montar(t, bloqueada: false);
    expect(find.byType(PantallaBloqueo), findsNothing);
    _reloj = DateTime(2026, 12, 12, 9);
    await _ciclo(t, _salir);
    _reloj = DateTime(2026, 12, 12, 9, 3);
    await _ciclo(t, _volver);
    expect(_auth.bloqueada, isFalse, reason: '3 minutos');
    await _ciclo(t, _salir);
    _reloj = DateTime(2026, 12, 12, 9, 9);
    await _ciclo(t, _volver);
    expect(_auth.bloqueada, isTrue, reason: '6 minutos');
    expect(find.byType(PantallaBloqueo), findsOneWidget);
  });

  testWidgets('sin la huella activa nunca se bloquea', (t) async {
    await _montar(t, bloqueada: false, activa: false);
    await _ciclo(t, _salir);
    _reloj = _reloj.add(const Duration(hours: 2));
    await _ciclo(t, _volver);
    expect(_auth.bloqueada, isFalse);
  });

  testWidgets('ofrecer la huella: activar (confirma con el dedo) y no volver a preguntar', (t) async {
    late BuildContext ctx;
    await _montar(t, bloqueada: false, activa: false,
        inicio: Scaffold(body: Builder(builder: (c) {
          ctx = c;
          return const SizedBox.expand();
        })));
    final f = ofrecerHuella(ctx);
    await t.pumpAndSettle();
    expect(find.text('¿Entrar con tu huella la próxima vez?'), findsOneWidget);
    await _foto(t, 'hb_3_activar.png');
    _h.respuestas.add(ResultadoHuella.ok);
    await t.tap(find.byKey(const Key('hb_activar')));
    await t.pumpAndSettle();
    expect(await f, isTrue);
    expect(await _h.activadaPara(_email), isTrue);
    expect(find.text('Listo: la próxima vez entras con tu huella.'), findsOneWidget);
    expect(await ofrecerHuella(ctx), isFalse, reason: 'ya está activa');
  });

  testWidgets('ofrecer: «Ahora no» no vuelve a preguntar; sin huellas ni pregunta', (t) async {
    late BuildContext ctx;
    await _montar(t, bloqueada: false, activa: false,
        inicio: Scaffold(body: Builder(builder: (c) {
          ctx = c;
          return const SizedBox.expand();
        })));
    _h.hay = false;
    expect(await ofrecerHuella(ctx), isFalse);
    expect(find.byType(HojaActivarHuella), findsNothing);
    _h.hay = true;
    final f = ofrecerHuella(ctx);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('hb_ahora_no')));
    await t.pumpAndSettle();
    expect(await f, isFalse);
    expect(await _h.activadaPara(_email), isFalse);
    expect(await ofrecerHuella(ctx), isFalse);
    await t.pumpAndSettle();
    expect(find.byType(HojaActivarHuella), findsNothing, reason: 'ya se le preguntó');
  });

  testWidgets('perfil: interruptor y «¿Salir de la app?»', (t) async {
    Salida? salida = Salida.cerrar;
    late BuildContext ctx;
    await _montar(t, bloqueada: false,
        inicio: Scaffold(body: Builder(builder: (c) {
          ctx = c;
          return const Padding(padding: EdgeInsets.all(20), child: InterruptorHuella());
        })));
    final sw = find.byKey(const Key('hb_interruptor'));
    expect(t.widget<Switch>(sw).value, isTrue);
    await t.tap(sw);
    await t.pumpAndSettle();
    expect(await _h.activadaPara(_email), isFalse);
    // Activar otra vez pide el dedo.
    _h.respuestas.add(ResultadoHuella.ok);
    await t.tap(sw);
    await t.pumpAndSettle();
    expect(await _h.activadaPara(_email), isTrue);
    expect(t.widget<Switch>(sw).value, isTrue);

    final f = elegirSalida(ctx);
    await t.pumpAndSettle();
    await _foto(t, 'hb_4_salir.png');
    await t.tap(find.byKey(const Key('hb_salida_bloquear')));
    await t.pumpAndSettle();
    salida = await f;
    expect(salida, Salida.bloquear);
    await _auth.bloquear();
    await t.pumpAndSettle();
    expect(find.byType(PantallaBloqueo), findsOneWidget);
  });

  group('sesión cifrada', () {
    test('mueve las llaves viejas al almacén cifrado y las borra de SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({'access_token': 'acc-viejo', 'refresh_token': 'ref-viejo'});
      final a = _AlmacenFalso();
      TokenStore.instance.usarAlmacen(a);
      expect(await TokenStore.instance.acceso, 'acc-viejo');
      expect(a.datos['refresh_token'], 'ref-viejo');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('access_token'), isNull);
      await TokenStore.instance.guardar(acceso: 'acc-2', renovacion: 'ref-2');
      expect(await TokenStore.instance.renovacion, 'ref-2');
      await TokenStore.instance.borrar();
      expect(await TokenStore.instance.acceso, isNull);
      expect(a.datos, isEmpty);
      TokenStore.instance.usarAlmacen(null);
    });

    test('si el almacén cifrado falla, sigue con SharedPreferences (no pierde la sesión)', () async {
      SharedPreferences.setMockInitialValues({'access_token': 'acc-viejo', 'refresh_token': 'ref-viejo'});
      final a = _AlmacenFalso()..falla = true;
      TokenStore.instance.usarAlmacen(a);
      expect(await TokenStore.instance.acceso, 'acc-viejo');
      await TokenStore.instance.guardar(acceso: 'acc-2', renovacion: 'ref-2');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('refresh_token'), 'ref-2');
      TokenStore.instance.usarAlmacen(null);
    });
  });
}
