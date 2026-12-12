// Crear la orden en el computador: solo el pedido, leído de la factura PDF.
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
import 'package:pos_multitienda_app/screens/compras/pc/nueva_orden_pc.dart';
import 'package:pos_multitienda_app/screens/compras/pc/nueva_orden_reglas.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _marco = GlobalKey();

Map<String, dynamic> _p(String nombre, String cod, num cant, num costo, {String estado = '', int? producto, int rep = 1}) => {
      'nombre': nombre, 'codigo': cod, 'cantidad': cant, 'precio_unitario': costo, 'repetido': rep,
      if (estado.isNotEmpty) 'estado': estado,
      if (producto != null) 'producto': {'id': producto, 'nombre': nombre},
    };

Map<String, dynamic> _lectura(int? proveedor) => {
      'productos': [
        _p('BALACA TERCIOP', 'PRV-0101', 216, 700, estado: proveedor == null ? '' : 'tienes', producto: proveedor == null ? null : 20),
        _p('TERMO 500ML', 'PRV-0102', 6, 22000, estado: proveedor == null ? '' : 'parecido'),
        _p('REMACHE SURT', 'PRV-0107', 1544, 71, estado: proveedor == null ? '' : 'tienes', producto: proveedor == null ? null : 31, rep: 2),
        _p('ARETE ARGOLLA D', 'PRV-0110', 120, 1900, estado: proveedor == null ? '' : 'nuevo'),
      ],
      'resumen': {'lineas': 4, 'repetidas': 1},
    };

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

Map<String, dynamic>? _enviado;
Map<String, dynamic>? _creada;
final _leidasCon = <int?>[];

Future<void> _abrir(WidgetTester t, {String? errorServidor}) async {
  t.view.physicalSize = const Size(1440, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  _enviado = null;
  _creada = null;
  _leidasCon.clear();
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: (_, h) => RepaintBoundary(key: _marco, child: h),
    home: Builder(builder: (ctx) => Scaffold(body: Center(child: FilledButton(
      key: const Key('abrir'),
      onPressed: () async {
        _creada = await Navigator.of(ctx).push<Map<String, dynamic>>(MaterialPageRoute(
          builder: (_) => NuevaOrdenPc(
            proveedores: const [{'id': 1, 'nombre': 'Proveedor Uno'}, {'id': 2, 'nombre': 'Proveedor Dos'}],
            hoy: DateTime(2026, 12, 9),
            onElegirPdf: () async => (Uint8List.fromList([1, 2, 3]), 'FV-2291.pdf'),
            onLeer: (b, n, prov) async {
              _leidasCon.add(prov);
              return (_lectura(prov), null);
            },
            onCrear: (c, pdf, nombre) async {
              _enviado = c;
              if (errorServidor != null) return (null, errorServidor);
              return (<String, dynamic>{'id': 77, 'numero_orden': 'OC-00077'}, null);
            },
            visorPdf: (_) => Container(color: const Color(0xFFF8F8F8), margin: const EdgeInsets.all(24),
                alignment: Alignment.topCenter, padding: const EdgeInsets.all(24),
                child: const Text('PROVEEDOR UNO S.A.S. · FACTURA FV-2291')),
          ),
        ));
      },
      child: const Text('abrir'),
    )))),
  ));
  await t.tap(find.byKey(const Key('abrir')));
  await t.pumpAndSettle();
}

Future<void> _tocar(WidgetTester t, String k) async {
  final f = find.byKey(Key(k));
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.pumpAndSettle();
}

String _boton(WidgetTester t) {
  final b = t.widget<FilledButton>(find.byKey(const Key('no_crear')));
  return (b.child as Text).data!;
}

void main() {
  setUpAll(_fuentes);

  group('reglas', () {
    test('lo que falta para crear', () {
      final hoy = DateTime(2026, 12, 9);
      final l = lineasDeLectura(_lectura(1));
      expect(errorOrden(proveedor: null, lineas: l, aCredito: false, hoy: hoy), 'Elige el proveedor.');
      expect(errorOrden(proveedor: 1, lineas: const [], aCredito: false, hoy: hoy), 'Agrega al menos un producto.');
      l[1].cantidad = 0;
      expect(errorOrden(proveedor: 1, lineas: l, aCredito: false, hoy: hoy), '1 producto está en cero.');
      l[1].cantidad = 3;
      expect(errorOrden(proveedor: 1, lineas: l, aCredito: true, vence: DateTime(2026, 12, 1), hoy: hoy),
          'La fecha para pagar no puede ser pasada.');
      expect(errorOrden(proveedor: 1, lineas: l, aCredito: true, vence: DateTime(2027, 1, 8), hoy: hoy), isNull);
    });

    test('el cuerpo no lleva tienda ni reparto ni precios de venta', () {
      final l = lineasDeLectura(_lectura(1));
      final c = cuerpoOrden(proveedor: 1, lineas: l, aCredito: true, vence: DateTime(2027, 1, 8), notas: ' x ');
      expect(c.containsKey('tienda'), isFalse);
      expect(c['fecha_vencimiento'], '2027-01-08');
      expect(c['observaciones'], 'x');
      final d = (c['detalles'] as List).cast<Map>();
      expect(d[0]['producto'], 20);
      expect(d[1].containsKey('producto'), isFalse, reason: 'parecido no se une solo');
      expect(d[1]['codigo_proveedor'], 'PRV-0102');
      expect(d.every((x) => !x.containsKey('distribuciones') && !x.containsKey('precio_venta')), isTrue);
      final t = totalesOrden(l);
      expect(t.unidades, 216 + 6 + 1544 + 120);
      expect(t.tienes, 2);
    });
  });

  testWidgets('se lee el PDF, se elige el proveedor y se crea', (t) async {
    await _abrir(t);
    await _foto(t, 'no_1_vacia.png');
    expect(_boton(t), 'Elige el proveedor');

    await _tocar(t, 'no_elegir_pdf');
    expect(_leidasCon, [null]);
    expect(find.text('Leí 4 productos de la factura.'), findsOneWidget);
    expect(find.text('Sin revisar'), findsNWidgets(4));

    await _tocar(t, 'no_cant_1_mas');
    await _tocar(t, 'no_proveedor');
    await t.tap(find.text('Proveedor Uno').last);
    await t.pumpAndSettle();
    expect(_leidasCon, [null, 1], reason: 'al elegir proveedor se vuelve a leer');
    expect(find.text('Ya lo tienes'), findsNWidgets(2));
    expect(find.text('Por revisar'), findsNWidgets(2));
    expect(find.textContaining('venía 2 veces'), findsOneWidget);

    await _tocar(t, 'no_credito');
    expect(find.textContaining('vence el 8 ene 2027'), findsOneWidget);
    await _foto(t, 'no_2_leida.png');

    await _tocar(t, 'no_agregar');
    await t.enterText(find.byKey(const Key('no_a_nombre')), 'Bolso mano textil');
    await t.enterText(find.byKey(const Key('no_a_cant')), '12');
    await t.enterText(find.byKey(const Key('no_a_costo')), '38000');
    await t.pump();
    await _foto(t, 'no_3_agregar.png');
    await _tocar(t, 'no_a_listo');
    await _tocar(t, 'no_quitar_3');

    expect(_boton(t), 'Crear orden y sacar PDF');
    await _tocar(t, 'no_crear');
    final d = (_enviado!['detalles'] as List).cast<Map>();
    expect(d.map((x) => x['nombre_libre']), ['BALACA TERCIOP', 'TERMO 500ML', 'REMACHE SURT', 'Bolso mano textil']);
    expect(d[1]['cantidad'], 7, reason: 'el + se conservó al volver a leer con el proveedor');
    expect(d[3]['precio_unitario'], 38000);
    expect(_enviado!['a_credito'], isTrue);
    expect(_enviado!['fecha_vencimiento'], '2027-01-08');
    expect(_creada?['numero_orden'], 'OC-00077');
  });

  testWidgets('si el servidor dice que no, se ve el error y no se cierra', (t) async {
    await _abrir(t, errorServidor: 'El proveedor no pertenece a tu empresa.');
    await _tocar(t, 'no_elegir_pdf');
    await _tocar(t, 'no_proveedor');
    await t.tap(find.text('Proveedor Dos').last);
    await t.pumpAndSettle();
    await _tocar(t, 'no_crear');
    expect(find.text('El proveedor no pertenece a tu empresa.'), findsOneWidget);
    expect(find.byType(NuevaOrdenPc), findsOneWidget);
    await _foto(t, 'no_4_error.png');
  });
}
