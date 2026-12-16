// Inicio del cajero en el computador, como tablero: con la caja abierta y
// cerrada, en el alto real de un computador con zoom (1536×640).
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
import 'package:pos_multitienda_app/models/separado.dart';
import 'package:pos_multitienda_app/models/sesion_caja.dart';
import 'package:pos_multitienda_app/providers/auth_provider.dart';
import 'package:pos_multitienda_app/providers/caja_provider.dart';
import 'package:pos_multitienda_app/screens/caja/widgets/caja_cerrada_card.dart' show AbrirCajaPc;
import 'package:pos_multitienda_app/screens/cajero_inicio/inicio_cajero_escritorio.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _cajaProv = CajaProvider();
final _base = TextEditingController();
final _marco = GlobalKey();
final _ahora = DateTime(2026, 12, 14, 16, 20);

Future<void> _letras() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  Future<ByteData> leer(String p) async => ByteData.sublistView(await File(p).readAsBytes());
  const archivos = {
    'Inter-Regular': r'C:\Windows\Fonts\segoeui.ttf', 'Inter-Medium': r'C:\Windows\Fonts\segoeui.ttf',
    'Inter-SemiBold': r'C:\Windows\Fonts\seguisb.ttf', 'Inter-Bold': r'C:\Windows\Fonts\segoeuib.ttf',
    'Inter-ExtraBold': r'C:\Windows\Fonts\segoeuib.ttf',
    'IBMPlexMono-Regular': r'C:\Windows\Fonts\consola.ttf', 'IBMPlexMono-SemiBold': r'C:\Windows\Fonts\consolab.ttf',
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
    ('IBMPlexMono_regular', 'IBMPlexMono-Regular'), ('IBMPlexMono_600', 'IBMPlexMono-SemiBold'),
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

SesionCaja _sesion() => SesionCaja(
      id: 9,
      estado: 'abierta',
      saldo_inicial: 300000,
      saldo_final: 0,
      fecha_apertura: DateTime(2026, 12, 14, 8, 2),
      ventasTotal: 503700,
      numTransacciones: 6,
      montoEsperado: 553800,
      gastosTotal: 35000,
      numGastos: 2,
      abonosTotal: 80000,
      numAbonos: 3,
    );

Map<String, dynamic> _venta(int id, int h, int m, double total, String metodo,
        {String cliente = '', List<Map<String, dynamic>> pagos = const [], String estado = 'completada'}) =>
    {
      'id': id,
      'numero_factura': 'FAC-0000$id',
      'sesion_caja': 9,
      'estado': estado,
      'total': '$total',
      'metodo_pago': metodo,
      'a_credito': false,
      'cliente_nombre': cliente,
      'pagos': pagos,
      'created_at': DateTime(2026, 12, 14, h, m).toIso8601String(),
    };

final _ventas = [
  _venta(61, 9, 15, 64900, 'efectivo', cliente: 'María Esperanza'),
  _venta(62, 10, 40, 129900, 'transferencia'),
  _venta(63, 11, 5, 89900, 'tarjeta', cliente: 'Laura Pérez'),
  _venta(64, 14, 20, 100000, 'mixto',
      pagos: [{'metodo': 'efectivo', 'monto': '40000'}, {'metodo': 'transferencia', 'monto': '60000'}]),
  _venta(65, 15, 10, 99100, 'efectivo', cliente: 'Diana Torres'),
  _venta(66, 16, 5, 19900, 'efectivo'),
  _venta(67, 16, 8, 50000, 'efectivo', estado: 'anulada'),
];

List<Separado> _separados() => [
      for (final (id, cli, prod, saldo, limite) in [
        (1, 'María Esperanza', 'ANILLO RODIO', 2500.0, '2026-11-29'),
        (2, 'Laura Pérez', 'CHAQUETA DE JEAN', 45000.0, '2026-12-14'),
        (3, 'Marta Ruiz', 'BLUSA BLANCA', 0.0, '2026-12-20'),
        (4, 'Diana Torres', 'ZAPATOS NEGROS 37', 120000.0, '2026-12-17'),
      ])
        Separado.fromJson({
          'id': id, 'tienda': 1, 'cliente': id, 'cliente_nombre': cli, 'total': '150000',
          'saldo_pendiente': '$saldo', 'fecha_limite': limite,
          'detalles': [{'id': id, 'producto': id, 'producto_nombre': prod}],
        }),
    ];

Future<List<String>> _abrir(WidgetTester t, {required bool abierta, bool conTarjeta = false}) async {
  t.view.physicalSize = const Size(1536, 640);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final nav = <String>[];
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    home: RepaintBoundary(
      key: _marco,
      child: Scaffold(
        backgroundColor: const Color(0xFFECFDF5),
        body: InicioCajeroEscritorio(
          nombre: 'Ginna Montilla',
          sesion: abierta ? _sesion() : null,
          separados: _separados(),
          ventas: _ventas,
          fiadosHoy: 0,
          fiadoTotal: 0,
          cargando: false,
          onNavigate: nav.add,
          onAbrirSeparado: (_) {},
          onActualizar: () {},
          ahora: _ahora,
          abrirCaja: !conTarjeta
              ? null
              : (armar) => AbrirCajaPc(
                    caja: _cajaProv,
                    auth: AuthProvider()..entrarDePrueba(rol: 'cajero', tiendaId: 1, nombre: 'Ginna Montilla'),
                    ctrl: _base,
                    enInicio: true,
                    builder: armar,
                  ),
        ),
      ),
    ),
  ));
  await t.pump();
  return nav;
}

void main() {
  setUpAll(_letras);

  testWidgets('caja abierta: todo cabe en 640 de alto y con datos del turno', (t) async {
    final nav = await _abrir(t, abierta: true);
    expect(t.takeException(), isNull);
    await _foto(t, 'inicio_cajero_abierta.png');

    expect(find.text('Buenas tardes, Ginna 👋'), findsOneWidget);
    for (final k in ['cajero_cifras', 'cajero_por_hora', 'cajero_como_pagaron', 'cajero_ultimas',
        'cajero_separados', 'cajero_atajos']) {
      expect(t.getRect(find.byKey(Key(k))).bottom, lessThanOrEqualTo(640), reason: '$k se sale por abajo');
    }

    // Por hora: de 8 a. m. hasta ahora (4 p. m.) = 9 barras; la anulada no cuenta.
    expect(find.byKey(const Key('barra_8')), findsOneWidget);
    expect(find.byKey(const Key('barra_9')), findsNothing);
    expect(find.text('ahora'), findsOneWidget);
    expect(find.text('\$129.900'), findsWidgets); // la mejor hora (10 a. m.) lleva su valor

    // Cómo te pagaron: la venta en dos formas se reparte.
    final m = InicioCajeroEscritorio.porMetodo(_ventas.where((v) => v['estado'] == 'completada').toList());
    expect(m['efectivo'], 64900 + 40000 + 99100 + 19900);
    expect(m['transferencia'], 129900 + 60000);
    expect(m['tarjeta'], 89900);
    expect(find.byKey(const Key('pago_efectivo')), findsOneWidget);

    // Últimas ventas: la más nueva primero, sin la anulada.
    expect(find.byKey(const Key('ultima_67')), findsNothing);
    expect(t.getRect(find.byKey(const Key('ultima_66'))).top,
        lessThan(t.getRect(find.byKey(const Key('ultima_65'))).top));
    expect(find.text('Sin registrar'), findsWidgets);

    // Atajos centrados en su tarjeta.
    final tarjeta = t.getRect(find.byKey(const Key('cajero_atajos')));
    final titulo = t.getRect(find.text('⚡ Atajos'));
    final arriba = t.getRect(find.byKey(const Key('atajo_pos'))).top - (titulo.bottom + 8);
    final abajo = (tarjeta.bottom - 12) - t.getRect(find.byKey(const Key('atajo_reports'))).bottom;
    expect((arriba - abajo).abs(), lessThan(3));

    await t.tap(find.text('Ver todas →'));
    await t.tap(find.byKey(const Key('cajero_nueva_venta')));
    expect(nav, ['reports', 'pos']);
  });

  testWidgets('caja cerrada: se abre desde el inicio y todo cabe en 640 de alto', (t) async {
    final nav = await _abrir(t, abierta: false, conTarjeta: true);
    await t.pump(const Duration(milliseconds: 200));
    expect(t.takeException(), isNull);
    await _foto(t, 'inicio_cajero_cerrada.png');

    expect(find.text('Buenas tardes, Ginna'), findsOneWidget);
    expect(find.text('Caja cerrada'), findsOneWidget);
    expect(find.byKey(const Key('caja_tarjeta_abrir')), findsOneWidget);
    expect(find.byKey(const Key('caja_revisa')), findsOneWidget);
    // Hoy en la tienda: 6 ventas completadas (sin la anulada), separados que necesitan algo y 1 listo.
    expect(find.text('6 ventas'), findsOneWidget);
    expect(find.text('\$503.700'), findsOneWidget);
    expect(find.text('4 necesitan algo'), findsOneWidget);
    // La letra del cliente al lado de cada separado.
    expect(find.descendant(of: find.byKey(const Key('sep_1')), matching: find.text('M')), findsOneWidget);
    for (final k in ['cajero_caja_cerrada', 'cajero_hoy_tienda', 'caja_revisa', 'cajero_atajos', 'cajero_separados']) {
      expect(t.getRect(find.byKey(Key(k))).bottom, lessThanOrEqualTo(640), reason: '$k se sale por abajo');
    }
    // Las tres cifras del mismo tamaño, y las dos columnas parejas abajo.
    final cifras = [for (final k in ['hoy_ventas', 'hoy_separados', 'hoy_listos']) t.getRect(find.byKey(Key(k)))];
    expect(cifras.map((r) => r.width.round()).toSet().length, 1);
    expect(t.getRect(find.byKey(const Key('cajero_separados'))).bottom,
        t.getRect(find.byKey(const Key('cajero_atajos'))).bottom);
    expect(t.getRect(find.byKey(const Key('caja_revisa'))).bottom,
        t.getRect(find.byKey(const Key('cajero_caja_cerrada'))).bottom);

    // Escribir la base cambia el botón.
    await t.enterText(find.byKey(const Key('caja_base')), '300000');
    await t.pump();
    expect(find.text('Abrir caja con \$300.000'), findsOneWidget);
    expect(find.text('Al abrir, el cajón se abre solo y ya puedes vender.'), findsOneWidget);
    await t.tap(find.byKey(const Key('atajo_separados')));
    expect(nav, ['separados']);
    _base.clear();
  });

  testWidgets('caja cerrada sin tarjeta: lleva a Caja', (t) async {
    final nav = await _abrir(t, abierta: false);
    expect(t.takeException(), isNull);
    await t.tap(find.byKey(const Key('cajero_abrir_caja')));
    expect(nav, ['cash']);
  });

  testWidgets('turno sin ventas: avisos amables en vez de gráficas vacías', (t) async {
    t.view.physicalSize = const Size(1536, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: InicioCajeroEscritorio(
          nombre: 'Ginna',
          sesion: _sesion(),
          separados: const [],
          fiadosHoy: 0,
          fiadoTotal: 0,
          cargando: false,
          onNavigate: (_) {},
          onAbrirSeparado: (_) {},
          onActualizar: () {},
          ahora: _ahora,
        ),
      ),
    ));
    await t.pump();
    expect(t.takeException(), isNull);
    expect(find.textContaining('Todavía no hay ventas en este turno'), findsNWidgets(2));
    expect(find.text('Ningún separado necesita algo hoy.'), findsOneWidget);
  });
}
