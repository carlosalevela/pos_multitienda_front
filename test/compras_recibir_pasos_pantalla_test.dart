// Recibir en el computador en 5 pasos: se abre la pantalla de verdad, se
// recorre como lo haría una persona y se revisa lo que se manda al servidor.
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
import 'package:pos_multitienda_app/screens/compras/pc/recibir_pasos_pc.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _marco = GlobalKey();

Map<String, dynamic> _det(int id, String nombre, num cant, num costo, {int? producto}) => {
      'id': id, 'producto': producto, 'nombre_libre': producto == null ? nombre : '',
      'producto_nombre': nombre, 'cantidad': cant, 'cantidad_recibida': 0, 'precio_unitario': costo,
      'distribuciones': [],
    };

Map<String, dynamic> _prod(int id, String nombre, num venta, num compra, Map<String, num> ex, {num? mayor}) => {
      'id': id, 'nombre': nombre, 'codigo_barras': '1000${id}00', 'precio_venta': venta, 'precio_compra': compra,
      'precio_mayoreo': mayor, 'existencias': ex,
    };

final _orden = <String, dynamic>{
  'id': 41, 'numero_orden': 'OC-00041', 'proveedor_nombre': 'Proveedor Uno', 'tienda': null,
  'a_credito': false, 'fecha_vencimiento': null,
  'detalles': [
    _det(1, 'Balaca terciopelo negra', 216, 700),
    _det(2, 'Diadema perlas doble', 48, 1500),
    _det(3, 'Termo acero 500 ml', 6, 22000, producto: 30),
    _det(4, 'Llavero peluche osito', 24, 3200),
    _det(5, 'Remache surtido', 1544, 71, producto: 31),
    _det(6, 'Pinza mariposa brillante', 120, 450),
    _det(7, 'Moño satín grande', 60, 900),
  ],
};

Map<String, dynamic> _linea(int id, String nombre, String cod, String estado,
        {Map<String, dynamic>? producto, List<Map<String, dynamic>> parecidos = const [],
        Map<String, dynamic>? sugerida, String? por}) =>
    {'detalle_id': id, 'nombre': nombre, 'codigo_proveedor': cod, 'estado': estado, 'producto': producto,
     'parecidos': parecidos, 'categoria_sugerida': sugerida, 'por': por};

Map<String, dynamic> _revision({bool mayoreo = true}) => {
      'id': 41, 'numero_orden': 'OC-00041', 'proveedor': {'id': 1, 'nombre': 'Proveedor Uno'},
      'a_credito': false,
      'mayoreo': {'activo': mayoreo, 'desde': 6},
      'destinos': [
        {'id': '1', 'nombre': 'Tienda Centro', 'es_bodega': false},
        {'id': '2', 'nombre': 'Tienda Norte', 'es_bodega': false},
        {'id': '9', 'nombre': 'Bodega central', 'es_bodega': true},
      ],
      'categorias': [{'id': 5, 'nombre': 'Accesorios cabello'}, {'id': 6, 'nombre': 'Llaveros'}],
      'lineas': [
        _linea(1, 'Balaca terciopelo negra', 'PRV-0102', 'parecido',
            parecidos: [_prod(20, 'Balaca terciopelo', 2500, 600, {'1': 12, '2': 4})]),
        _linea(2, 'Diadema perlas doble', 'PRV-0117', 'nuevo',
            sugerida: {'id': 5, 'nombre': 'Accesorios cabello', 'razon': 'Como 23 productos que dicen «diadema»'}),
        _linea(3, 'Termo acero 500 ml', 'PRV-0131', 'tienes', por: 'orden',
            producto: _prod(30, 'Termo acero 500 ml', 39900, 21000, {'1': 1, '9': 2})),
        _linea(4, 'Llavero peluche osito', 'PRV-0144', 'nuevo'),
        _linea(5, 'Remache surtido', 'PRV-0108', 'tienes', por: 'libreta',
            producto: _prod(31, 'Remache surtido', 300, 71, {'1': 210, '2': 95, '9': 800})),
        _linea(6, 'Pinza mariposa brillante', 'PRV-0163', 'nuevo',
            sugerida: {'id': 5, 'nombre': 'Accesorios cabello', 'razon': 'Como 8 productos que dicen «pinza»'}),
        _linea(7, 'Moño satín grande', 'PRV-0124', 'nuevo',
            sugerida: {'id': 5, 'nombre': 'Accesorios cabello', 'razon': 'Como «Moño raso»'}),
      ],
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
RecepcionHecha? _hecha;

Future<void> _abrir(WidgetTester t, {bool mayoreo = true, String? errorServidor}) async {
  t.view.physicalSize = const Size(1440, 940);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  _enviado = null;
  _hecha = null;
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: (_, h) => RepaintBoundary(key: _marco, child: h),
    home: Builder(builder: (ctx) => Scaffold(body: Center(child: FilledButton(
      key: const Key('abrir'),
      onPressed: () async {
        _hecha = await Navigator.of(ctx).push<RecepcionHecha>(MaterialPageRoute(
          builder: (_) => RecibirPasosPc(
            orden: jsonDecode(jsonEncode(_orden)) as Map<String, dynamic>,
            revision: _revision(mayoreo: mayoreo),
            cuentas: const [],
            cajaAbierta: true,
            hoy: DateTime(2026, 12, 9),
            onConfirmar: (c) async {
              _enviado = c;
              if (errorServidor != null) return (null, errorServidor);
              return (<String, dynamic>{'estado': 'recibida', 'productos': []}, null);
            },
          ),
        ));
      },
      child: const Text('abrir'),
    )))),
  ));
  await t.tap(find.byKey(const Key('abrir')));
  await t.pumpAndSettle();
}

Future<void> _escribir(WidgetTester t, String k, String v) async {
  await t.enterText(find.byKey(Key(k)), v);
  await t.pump();
}

Future<void> _tocar(WidgetTester t, String k) async {
  final f = find.byKey(Key(k));
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.pumpAndSettle();
}

bool _activo(WidgetTester t) =>
    t.widget<FilledButton>(find.byKey(const Key('rp_siguiente'))).onPressed != null;

void main() {
  setUpAll(_fuentes);

  testWidgets('los 5 pasos de punta a punta: lo que llegó, unir/nuevo, precios, reparto y confirmar', (t) async {
    await _abrir(t);

    // ① Lo que llegó: la pinza llegó incompleta y lo demás ya no llega.
    expect(find.text('Lo que llegó'), findsWidgets);
    await _escribir(t, 'rp_cant_6', '108');
    expect(find.text('Faltan 12'), findsOneWidget);
    await _tocar(t, 'rp_nollega_6');
    await _foto(t, 'recibir_1_llego.png');
    await _tocar(t, 'rp_siguiente');

    // ② Productos: la balaca se parece; hasta decidir no se sigue.
    expect(find.text('Falta 1 por decidir'), findsOneWidget);
    expect(_activo(t), isFalse);
    expect(find.text('4 códigos propios nuevos'), findsOneWidget);
    await _foto(t, 'recibir_2_productos.png');
    await _tocar(t, 'rp_unir_1');
    expect(find.text('✓ Es el mismo: se suma a ese'), findsOneWidget);
    // El llavero no tenía categoría sugerida: se elige.
    expect(find.text('No encontré parecidos: elígela tú'), findsOneWidget);
    await _tocar(t, 'rp_cat_4');
    await t.tap(find.text('Llaveros').last);
    await t.pumpAndSettle();
    await _escribir(t, 'rp_nombre_2', 'DIADEMA PERLAS DOBLE');
    expect(_activo(t), isTrue);
    await _tocar(t, 'rp_siguiente');

    // ③ Precios: empieza por los que no tienen precio.
    expect(find.text('Faltan 4 precios'), findsOneWidget);
    expect(find.byKey(const Key('rp_caja_mayor')), findsOneWidget);
    await _foto(t, 'recibir_3_precios.png');
    await _tocar(t, 'rp_pct_100');
    expect(find.text('✓ Todos tienen precio.'), findsOneWidget);
    await _tocar(t, 'rp_f_todos');
    // El termo subió de costo: se ofrece ganar como antes.
    expect(find.text('Usar \$41.800'), findsOneWidget);
    await _tocar(t, 'rp_usar_3');
    // Vender a pérdida se ve en rojo.
    await _escribir(t, 'rp_venta_4', '3000');
    expect(find.text('Más barato que lo que te cuesta'), findsOneWidget);
    await _escribir(t, 'rp_venta_4', '6900');
    await _escribir(t, 'rp_may_4', '5900');
    await _foto(t, 'recibir_3_precios_llenos.png');
    await _tocar(t, 'rp_siguiente');

    // ④ A dónde va: todo empieza en bodega; se reparte la diadema.
    expect(_activo(t), isTrue);
    await _escribir(t, 'rp_dest_2_bodega', '0');
    await _escribir(t, 'rp_dest_2_1', '12');
    await _escribir(t, 'rp_dest_2_2', '200');
    expect(t.widget<TextField>(find.byKey(const Key('rp_dest_2_2'))).controller!.text, '36',
        reason: 'no deja pasar de lo que llegó');
    await _escribir(t, 'rp_dest_2_2', '12');
    expect(find.text('Faltan 24 por repartir'), findsOneWidget);
    expect(_activo(t), isFalse);
    await _foto(t, 'recibir_4_destino.png');
    await _tocar(t, 'rp_resto_2');
    expect(_activo(t), isTrue);
    await _tocar(t, 'rp_siguiente');

    // ⑤ Confirmar: el resumen y el pago de contado.
    expect(find.byKey(const Key('rp_caja_pago')), findsOneWidget);
    expect(find.text('Se une'), findsOneWidget);
    await _foto(t, 'recibir_5_confirmar.png');
    await _tocar(t, 'rp_ff_incompletos');
    expect(find.byKey(const Key('rp_final_6')), findsOneWidget);
    expect(find.byKey(const Key('rp_final_1')), findsNothing);
    await _tocar(t, 'rp_siguiente');

    final l = _enviado!['lineas'] as Map;
    expect(l['1'], allOf(containsPair('unir_a', 20), containsPair('codigo_proveedor', 'PRV-0102')));
    expect(l['2'], allOf(containsPair('nombre', 'DIADEMA PERLAS DOBLE'), containsPair('categoria', 5),
        containsPair('reparto', {'1': 12.0, '2': 12.0, 'bodega': 24.0})));
    expect(l['3'], containsPair('precio_venta', 41800.0));
    expect(l['4'], allOf(containsPair('categoria', 6), containsPair('precio_mayoreo', 5900.0)));
    expect(l['6'], allOf(containsPair('cantidad', 108.0), containsPair('faltante', 'no_llega')));
    expect(_enviado!['metodo_pago'], isNotNull, reason: 'de contado lleva cómo se pagó');
    expect(_hecha, isNotNull);
    expect(_hecha!.etiquetasNuevos, isTrue);
  });

  testWidgets('sin mayoreo no aparece la columna por mayor', (t) async {
    await _abrir(t, mayoreo: false);
    await _tocar(t, 'rp_siguiente');
    await _tocar(t, 'rp_unir_1');
    await _tocar(t, 'rp_siguiente');
    expect(find.byKey(const Key('rp_caja_mayor')), findsNothing);
    expect(find.text('POR MAYOR'), findsNothing);
    expect(find.byKey(const Key('rp_may_2')), findsNothing);
    await _foto(t, 'recibir_3_precios_sin_mayor.png');
  });

  testWidgets('si el servidor dice que no, el error se ve y no se cierra', (t) async {
    await _abrir(t, errorServidor: 'Diadema perlas doble: llegaron 48 y repartiste 40.');
    await _tocar(t, 'rp_siguiente');
    await _tocar(t, 'rp_nuevo_1');
    await _tocar(t, 'rp_siguiente');
    await _tocar(t, 'rp_pct_50');
    await _tocar(t, 'rp_siguiente');
    await _tocar(t, 'rp_siguiente');
    // «Cambiar» vuelve al paso sin perder lo escrito.
    await _tocar(t, 'rp_cambiar_precios');
    expect(find.text('✓ Todos tienen precio.'), findsOneWidget);
    await _tocar(t, 'rp_paso_confirmar');
    await _tocar(t, 'rp_siguiente');
    expect(find.text('Diadema perlas doble: llegaron 48 y repartiste 40.'), findsOneWidget);
    expect(_hecha, isNull);
    expect(find.byType(RecibirPasosPc), findsOneWidget);
  });
}
