// La barra de arriba del computador: cambia con la hora y en fechas
// especiales, y siempre se leen la tienda, la caja, la hora y el usuario.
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
import 'package:pos_multitienda_app/providers/caja_provider.dart';
import 'package:pos_multitienda_app/screens/admin_inicio/barra_cielo.dart';
import 'package:pos_multitienda_app/screens/login/cielo_del_dia.dart' show relojCielo;
import 'package:provider/provider.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _marco = GlobalKey();

Future<void> _letras() async {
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
    if (clave.startsWith('assets/') && File(clave).existsSync()) return leer(clave);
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
  await t.pump(const Duration(milliseconds: 100));
  final ro = _marco.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final img = await ro.toImage(pixelRatio: 1);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_shotDir${Platform.pathSeparator}$n').writeAsBytes(png!.buffer.asUint8List());
  });
}

Future<void> _montar(WidgetTester t, DateTime hora, {bool cajero = true, double ancho = 1536}) async {
  relojCielo = () => hora;
  addTearDown(() => relojCielo = DateTime.now);
  t.view.physicalSize = Size(ancho, 120);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final auth = AuthProvider()
    ..entrarDePrueba(rol: cajero ? 'cajero' : 'admin', tiendaId: 1, tiendaNombre: 'VARIEDADES MORENITA', nombre: 'Viviana Rojas');
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: auth),
      ChangeNotifierProvider(create: (_) => CajaProvider()),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: RepaintBoundary(
          key: _marco,
          child: const Align(
            alignment: Alignment.topCenter,
            child: BarraCielo(branch: 'VARIEDADES MORENITA', userName: 'Viviana Rojas', userRole: 'Cajero', pantalla: 'Clientes'),
          ),
        ),
      ),
    ),
  ));
  await t.pump();
  await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await t.pump();
}

void main() {
  setUpAll(_letras);

  test('fechas especiales del año', () {
    expect(fechaEspecialDe(DateTime(2026, 12, 14)), FechaEspecial.navidad);
    expect(fechaEspecialDe(DateTime(2026, 12, 7)), FechaEspecial.velitas);
    expect(fechaEspecialDe(DateTime(2026, 12, 8)), FechaEspecial.velitas);
    expect(fechaEspecialDe(DateTime(2026, 12, 25)), FechaEspecial.navidad);
    expect(fechaEspecialDe(DateTime(2026, 12, 26)), isNull);
    expect(fechaEspecialDe(DateTime(2026, 12, 31)), FechaEspecial.anoNuevo);
    expect(fechaEspecialDe(DateTime(2027, 1, 6)), FechaEspecial.anoNuevo);
    expect(fechaEspecialDe(DateTime(2027, 1, 7)), isNull);
    expect(fechaEspecialDe(DateTime(2026, 2, 14)), FechaEspecial.amor);
    // Amor y amistad 2026: tercer sábado de septiembre = 19; la semana del 13 al 19.
    expect(fechaEspecialDe(DateTime(2026, 9, 19)), FechaEspecial.amor);
    expect(fechaEspecialDe(DateTime(2026, 9, 13)), FechaEspecial.amor);
    expect(fechaEspecialDe(DateTime(2026, 9, 12)), isNull);
    // Día de la Madre en Colombia: último domingo de mayo (31 en 2026).
    expect(fechaEspecialDe(DateTime(2026, 5, 31)), FechaEspecial.madre);
    expect(fechaEspecialDe(DateTime(2026, 5, 25)), FechaEspecial.madre);
    expect(fechaEspecialDe(DateTime(2026, 5, 24)), isNull);
    // Día del Padre: tercer domingo de junio (21 en 2026).
    expect(fechaEspecialDe(DateTime(2026, 6, 21)), FechaEspecial.padre);
    expect(fechaEspecialDe(DateTime(2026, 6, 22)), isNull);
    expect(fechaEspecialDe(DateTime(2026, 7, 20)), FechaEspecial.independencia);
    expect(fechaEspecialDe(DateTime(2026, 10, 31)), FechaEspecial.halloween);
    expect(fechaEspecialDe(DateTime(2026, 10, 24)), isNull);
    expect(fechaEspecialDe(DateTime(2026, 3, 10)), isNull);
  });

  test('saludos', () {
    expect(temaBarraDe(DateTime(2026, 12, 14, 16), 'Viviana Rojas').saludo, '¡Feliz Navidad, Viviana! · faltan 10 días');
    expect(temaBarraDe(DateTime(2026, 12, 23, 9), 'Viviana').saludo, '¡Feliz Navidad, Viviana! · mañana es Nochebuena');
    expect(temaBarraDe(DateTime(2026, 12, 31, 9), 'Viviana').saludo, '¡Feliz 2027, Viviana! Que sea un gran año');
    expect(temaBarraDe(DateTime(2026, 3, 10, 6, 30), 'Viviana').saludo, 'Buenos días, Viviana · llegaste temprano');
    expect(temaBarraDe(DateTime(2026, 3, 10, 21), 'Viviana').oscuro, isTrue);
  });

  final casos = <(String, DateTime)>[
    ('amanecer', DateTime(2026, 3, 10, 6, 10)),
    ('manana', DateTime(2026, 3, 10, 9, 40)),
    ('tarde', DateTime(2026, 3, 10, 14, 20)),
    ('atardecer', DateTime(2026, 3, 10, 17, 45)),
    ('noche', DateTime(2026, 3, 10, 20, 15)),
    ('navidad', DateTime(2026, 12, 14, 16, 20)),
    ('velitas', DateTime(2026, 12, 7, 19, 30)),
    ('ano_nuevo', DateTime(2027, 1, 1, 10, 5)),
    ('amor', DateTime(2026, 9, 19, 15, 10)),
    ('madre', DateTime(2026, 5, 30, 11, 30)),
    ('padre', DateTime(2026, 6, 20, 10, 50)),
    ('independencia', DateTime(2026, 7, 20, 9, 15)),
    ('halloween', DateTime(2026, 10, 31, 17)),
  ];
  for (final (n, hora) in casos) {
    testWidgets('barra: $n', (t) async {
      await _montar(t, hora);
      expect(t.takeException(), isNull);
      expect(find.text('Variedades Morenita'), findsOneWidget);
      expect(find.text('Caja cerrada'), findsOneWidget); // cajero sin caja abierta
      expect(find.byKey(const Key('barra_hora')), findsOneWidget);
      await _foto(t, 'barra_$n.png');
    });
  }

  testWidgets('pantalla ancha (1912): los adornos llenan el hueco entre la tienda y la caja, centrados', (t) async {
    await _montar(t, DateTime(2026, 12, 14, 18, 36), ancho: 1912);
    expect(t.takeException(), isNull);
    final adornos = t.getRect(find.byKey(const Key('barra_adornos')));
    final caja = t.getRect(find.byKey(const Key('barra_caja')));
    expect(caja.left - adornos.right, lessThanOrEqualTo(14));
    expect(adornos.width, greaterThan(800));
    await _foto(t, 'barra_navidad_ancha.png');
  });

  testWidgets('el administrador sin caja no ve la pastilla de caja; el menú cierra sesión', (t) async {
    await _montar(t, DateTime(2026, 3, 10, 14), cajero: false);
    expect(find.byKey(const Key('barra_caja')), findsNothing);
    await t.tap(find.byKey(const Key('barra_usuario')));
    await t.pumpAndSettle();
    expect(find.text('Cerrar sesión'), findsOneWidget);
    expect(find.textContaining('Buscar actualizaciones'), findsOneWidget);
  });

  testWidgets('angosto (tablet): sin overflow', (t) async {
    await _montar(t, DateTime(2026, 12, 14, 16), ancho: 800);
    expect(t.takeException(), isNull);
  });
}
