// El login con el cielo de la hora: colores, textos y que nada se salga
// en el celular ni en el computador.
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
import 'package:pos_multitienda_app/providers/auth_provider.dart';
import 'package:pos_multitienda_app/screens/login/cielo_del_dia.dart';
import 'package:pos_multitienda_app/services/update_service.dart' show currentVersion;
import 'package:pos_multitienda_app/screens/login/login_screen.dart';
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
    'Inter-ExtraBold': r'C:\Windows\Fonts\segoeuib.ttf', 'Inter-Black': r'C:\Windows\Fonts\seguibl.ttf',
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
    ('Inter_700', 'Inter-Bold'), ('Inter_800', 'Inter-ExtraBold'), ('Inter_900', 'Inter-Black'),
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

var _hora = DateTime(2026, 12, 12, 9, 30);

Future<void> _montar(WidgetTester t, Size tam) async {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ChangeNotifierProvider(
    create: (_) => AuthProvider(),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (_, h) => RepaintBoundary(key: _marco, child: h!),
      home: const LoginScreen(),
    ),
  ));
  await t.pumpAndSettle();
}

const _celular = Size(390, 844);
const _pc = Size(1440, 900);

final _horas = {
  'amanecer': DateTime(2026, 12, 12, 6, 15),
  'manana': DateTime(2026, 12, 12, 9, 30),
  'tarde': DateTime(2026, 12, 12, 17, 20),
  'noche': DateTime(2026, 12, 12, 20, 45),
};

String _textoDe(WidgetTester t, Key k) =>
    t.widgetList<Text>(find.descendant(of: find.byKey(k), matching: find.byType(Text)))
        .map((x) => x.data ?? x.textSpan?.toPlainText() ?? '')
        .join(' | ');

void main() {
  setUpAll(_fuentes);
  setUp(() => relojCielo = () => _hora);
  tearDown(() => relojCielo = DateTime.now);

  group('la hora', () {
    test('momento, saludo, hora y fecha', () {
      DateTime h(int hh, [int m = 0]) => DateTime(2026, 12, 12, hh, m);
      expect(momentoDe(h(4, 59)), Momento.noche);
      expect(momentoDe(h(5)), Momento.amanecer);
      expect(momentoDe(h(8)), Momento.manana);
      expect(momentoDe(h(12)), Momento.mediodia);
      expect(momentoDe(h(16)), Momento.atardecer);
      expect(momentoDe(h(19)), Momento.noche);
      expect(saludoDe(h(5)), 'Buenos días');
      expect(saludoDe(h(11, 59)), 'Buenos días');
      expect(saludoDe(h(12)), 'Buenas tardes');
      expect(saludoDe(h(18, 59)), 'Buenas tardes');
      expect(saludoDe(h(19)), 'Buenas noches');
      expect(saludoDe(h(2)), 'Buenas noches');
      expect(horaCorta(h(6, 5)), '6:05 a. m.');
      expect(horaCorta(h(0, 30)), '12:30 a. m.');
      expect(horaCorta(h(12)), '12:00 p. m.');
      expect(horaCorta(h(20, 45)), '8:45 p. m.');
      expect(fechaLarga(h(9)), 'Sábado, 12 de diciembre');
      expect(fechaCorta(h(9)), 'Sábado, 12 de dic');
    });

    test('los colores pasan poco a poco y de noche es oscuro', () {
      DateTime h(int hh, [int m = 0]) => DateTime(2026, 12, 12, hh, m);
      expect(cieloDe(h(3)).noche, 1);
      expect(cieloDe(h(3)).oscuro, isTrue);
      expect(cieloDe(h(9, 30)).noche, 0);
      expect(cieloDe(h(13, 30)).arriba, const Color(0xFFFFEFC2), reason: 'mediodía completo');
      // A las 18:00 va entre el atardecer y la noche: ni uno ni otro.
      final medio = cieloDe(h(18, 22));
      expect(medio.noche, closeTo(.5, .02));
      expect(medio.arriba, isNot(const Color(0xFFF9A77E)));
      expect(medio.arriba, isNot(const Color(0xFF17262A)));
      // Los textos nunca quedan a medias: son los del día o los de la noche.
      for (var m = 0; m < 24 * 60; m += 15) {
        final c = cieloDe(DateTime(2026, 12, 12).add(Duration(minutes: m)));
        if (c.oscuro) {
          expect(c.tinta, const Color(0xFFE6F0EA), reason: 'tinta clara sobre cielo oscuro');
        } else {
          expect(c.tinta.computeLuminance(), lessThan(.2), reason: 'tinta oscura sobre cielo claro');
        }
      }
    });
  });

  group('celular', () {
    for (final e in _horas.entries) {
      testWidgets('bienvenida ${e.key}', (t) async {
        _hora = e.value;
        await _montar(t, _celular);
        expect(t.takeException(), isNull);
        final x = textosDe(_hora);
        expect(_textoDe(t, const Key('login_saludo')), x.saludo);
        expect(find.textContaining(x.titulo2), findsOneWidget);
        expect(_textoDe(t, const Key('login_dia')),
            contains('${fechaCorta(_hora)} · ${horaCorta(_hora)}'.toUpperCase()));
        expect(find.text('v$currentVersion — al día'), findsOneWidget);
        await _foto(t, 'cel_bienvenida_${e.key}.png');
      });
    }

    testWidgets('formulario de noche: saludo con la hora y revisa los campos', (t) async {
      _hora = _horas['noche']!;
      await _montar(t, _celular);
      await t.tap(find.byKey(const Key('login_iniciar')));
      await t.pumpAndSettle();
      expect(_textoDe(t, const Key('login_saludo')), 'Buenas noches · 8:45 p. m.');
      expect(find.text('Inicia sesión'), findsOneWidget);
      await _foto(t, 'cel_formulario_noche.png');
      await t.tap(find.byKey(const Key('login_ingresar')));
      await t.pumpAndSettle();
      expect(find.text('Ingresa tu cédula o correo'), findsOneWidget);
      expect(find.text('Ingresa tu contraseña'), findsOneWidget);
      await t.enterText(find.byType(TextFormField).at(1), '123');
      await t.tap(find.byKey(const Key('login_ingresar')));
      await t.pumpAndSettle();
      expect(find.text('Mínimo 6 caracteres'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('celular pequeño con el teclado abierto: se desliza, no se sale', (t) async {
      _hora = _horas['manana']!;
      await _montar(t, const Size(360, 640));
      expect(t.takeException(), isNull);
      await t.tap(find.byKey(const Key('login_iniciar')));
      await t.pumpAndSettle();
      await t.tap(find.byType(TextFormField).first);
      t.view.viewInsets = const FakeViewPadding(bottom: 280);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.byKey(const Key('login_ingresar')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await _foto(t, 'cel_teclado.png');
    });

    testWidgets('cada minuto vuelve a leer la hora', (t) async {
      _hora = DateTime(2026, 12, 12, 11, 59);
      await _montar(t, _celular);
      expect(_textoDe(t, const Key('login_saludo')), 'Buenos días');
      _hora = DateTime(2026, 12, 12, 12, 0);
      await t.pump(const Duration(minutes: 1));
      expect(_textoDe(t, const Key('login_saludo')), 'Buenas tardes');
      // Y al volver a la app.
      _hora = DateTime(2026, 12, 12, 19, 5);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump();
      expect(_textoDe(t, const Key('login_saludo')), 'Buenas noches');
    });
  });

  group('computador', () {
    for (final e in _horas.entries) {
      testWidgets('pantalla grande ${e.key}', (t) async {
        _hora = e.value;
        await _montar(t, _pc);
        expect(t.takeException(), isNull);
        final x = textosDe(_hora);
        expect(_textoDe(t, const Key('login_saludo')), x.saludo);
        expect(find.textContaining(x.titulo2), findsOneWidget);
        expect(_textoDe(t, const Key('login_dia')),
            contains('${fechaLarga(_hora)} · ${horaCorta(_hora)}'.toUpperCase()));
        expect(find.byKey(const Key('login_tarjeta')), findsOneWidget);
        expect(find.text('Soporte técnico'), findsOneWidget);
        expect(find.text('Sistema activo'), findsNothing, reason: 'se quitó');
        await _foto(t, 'pc_${e.key}.png');
      });
    }

    testWidgets('pantalla mediana y bajita: una columna y se desliza', (t) async {
      for (final tam in const [Size(820, 700), Size(1100, 620), Size(1280, 720)]) {
        _hora = _horas['tarde']!;
        await _montar(t, tam);
        expect(t.takeException(), isNull, reason: '$tam');
        expect(find.byKey(const Key('login_tarjeta')), findsOneWidget);
        await _foto(t, 'pc_${tam.width.toInt()}x${tam.height.toInt()}.png');
      }
      expect(find.byKey(const Key('login_dia')), findsOneWidget, reason: '1280 ya es ancha');
    });

    testWidgets('escribe y pide la contraseña', (t) async {
      _hora = _horas['manana']!;
      await _montar(t, _pc);
      await t.tap(find.byKey(const Key('login_ingresar')));
      await t.pumpAndSettle();
      expect(find.text('Ingresa tu cédula o correo'), findsOneWidget);
      await _foto(t, 'pc_errores.png');
    });
  });
}
