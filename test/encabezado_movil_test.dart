// Celular: un solo encabezado. Contabilidad pone su selector de tienda en la
// barra de la app en vez de tener un segundo encabezado.
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/screens/inventario/widgets/inventario_movil.dart';
import 'package:pos_multitienda_app/widgets/encabezado_movil.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _marco = GlobalKey();
const _tiendas = [
  {'id': 1, 'nombre': 'Consentida Boutique 27'},
  {'id': 2, 'nombre': 'Consentida Novacentro'},
  {'id': 3, 'nombre': 'Variedades Morenita'},
];

Future<void> _foto(WidgetTester t, String n) async {
  if (_shotDir.isEmpty) return;
  final ro = _marco.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final img = await ro.toImage(pixelRatio: 1.5);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_shotDir${Platform.pathSeparator}$n').writeAsBytes(png!.buffer.asUint8List());
  });
}

/// Igual que la barra del celular: título y, debajo, el selector o la sucursal.
Widget _barra() => Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          const Text('Contabilidad', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ValueListenableBuilder<SelectorEncabezado?>(
            valueListenable: EncabezadoMovil.selector,
            builder: (_, s, _) => s == null ? const Text('POS Multimedia') : SelectorTiendaBarra(selector: s),
          ),
        ])),
      ]),
    );

void main() {
  setUpAll(() async {
    Future<ByteData> leer(String p) async => ByteData.sublistView(await File(p).readAsBytes());
    const sans = [r'C:\Windows\Fonts\segoeui.ttf', r'C:\Windows\Fonts\seguisb.ttf', r'C:\Windows\Fonts\segoeuib.ttf'];
    if (sans.every((p) => File(p).existsSync())) {
      final f = FontLoader('TestSans');
      for (final p in sans) {
        f.addFont(leer(p));
      }
      await f.load();
      InventarioMovil.fuenteDePrueba = 'TestSans';
    }
  });
  tearDown(() => EncabezadoMovil.selector.value = null);

  test('solo quien lo puso lo quita, y no avisa si no cambió', () {
    final a = Object(), b = Object();
    var avisos = 0;
    void contar() => avisos++;
    EncabezadoMovil.selector.addListener(contar);
    addTearDown(() => EncabezadoMovil.selector.removeListener(contar));
    void tocar() {}
    EncabezadoMovil.poner(SelectorEncabezado(etiqueta: 'Todas las tiendas', duenio: a, onTap: tocar));
    EncabezadoMovil.poner(SelectorEncabezado(etiqueta: 'Todas las tiendas', duenio: a, onTap: tocar));
    expect(avisos, 1);
    EncabezadoMovil.quitar(b);
    expect(EncabezadoMovil.selector.value, isNotNull);
    EncabezadoMovil.quitar(a);
    expect(EncabezadoMovil.selector.value, isNull);
  });

  testWidgets('la barra muestra la tienda, al tocar abre la lista y devuelve la escogida', (t) async {
    t.view.physicalSize = const Size(390 * 2, 700 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    TiendaElegida? elegida;
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (_, h) => RepaintBoundary(key: _marco, child: h),
      home: Scaffold(body: Builder(builder: (ctx) {
        EncabezadoMovil.poner(SelectorEncabezado(
          etiqueta: 'Todas las tiendas', duenio: ctx,
          onTap: () async => elegida = await elegirTiendaMovil(ctx, tiendas: _tiendas, actual: null),
        ));
        return Column(children: [_barra(), const Expanded(child: SizedBox())]);
      })),
    ));
    await t.pump();
    expect(find.text('POS Multimedia'), findsNothing);
    expect(find.text('Todas las tiendas'), findsOneWidget);
    await _foto(t, 'enc_1_barra.png');
    await t.tap(find.text('Todas las tiendas'));
    await t.pumpAndSettle();
    expect(find.text('Ver contabilidad de'), findsOneWidget);
    expect(find.text('Variedades Morenita'), findsOneWidget);
    await _foto(t, 'enc_2_lista.png');
    await t.tap(find.text('Variedades Morenita'));
    await t.pumpAndSettle();
    expect(elegida?.id, 3);
  });

  testWidgets('cajero: la tienda se ve pero no se puede tocar; sin selector vuelve la sucursal', (t) async {
    final yo = Object();
    EncabezadoMovil.poner(SelectorEncabezado(etiqueta: 'Variedades Morenita', duenio: yo));
    await t.pumpWidget(MaterialApp(home: Scaffold(body: _barra())));
    expect(find.text('Variedades Morenita'), findsOneWidget);
    expect(find.byIcon(Icons.expand_more_rounded), findsNothing);
    EncabezadoMovil.quitar(yo);
    await t.pump();
    expect(find.text('POS Multimedia'), findsOneWidget);
  });
}
