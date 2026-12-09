// Mercancía nueva con código propio: antes de crear productos nuevos se
// avisa si el código ya lo tiene otro producto y se pregunta «¿es el mismo
// diseño?» si ya existe uno con ese nombre. Con capturas.
//
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/screens/compras/movil/nueva_orden_movil.dart';
import 'package:pos_multitienda_app/screens/inventario/widgets/inventario_movil.dart';
import 'package:pos_multitienda_app/screens/inventario/widgets/producto_form_dialog.dart';
import 'package:pos_multitienda_app/widgets/common/revisar_nuevos.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
const _iconos =
    r'C:\dev\flutter_windows_3.35.4-stable\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf';
final _marco = GlobalKey();

Future<void> _fuentes() async {
  Future<ByteData> leer(String p) async => ByteData.sublistView(await File(p).readAsBytes());
  const sans = [r'C:\Windows\Fonts\segoeui.ttf', r'C:\Windows\Fonts\seguisb.ttf', r'C:\Windows\Fonts\segoeuib.ttf'];
  if (sans.every((p) => File(p).existsSync())) {
    final f = FontLoader('TestSans');
    for (final p in sans) {
      f.addFont(leer(p));
    }
    await f.load();
    InventarioMovil.fuenteDePrueba = 'TestSans';
  } else {
    InventarioMovil.fuenteDePrueba = 'Roboto';
  }
  if (File(_iconos).existsSync()) await (FontLoader('MaterialIcons')..addFont(leer(_iconos))).load();
}

Future<void> _foto(WidgetTester t, String n) async {
  if (_shotDir.isEmpty) return;
  final ro = _marco.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final img = await ro.toImage(pixelRatio: 1);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_shotDir${Platform.pathSeparator}$n').writeAsBytes(png!.buffer.asUint8List());
  });
}

Future<void> _montar(WidgetTester t, Widget w, {double ancho = 1200, double alto = 900}) async {
  t.view.physicalSize = Size(ancho, alto);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  // El marco envuelve también las ventanas (van encima de la pantalla).
  await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false,
      builder: (_, child) => RepaintBoundary(key: _marco, child: child), home: w));
  await t.pumpAndSettle();
}

Map<String, dynamic> _p(int id, String n, num precio, String cod, num stock) =>
    {'id': id, 'nombre': n, 'precio_venta': precio, 'codigo_barras': cod, 'stock': stock};

/// El código 30015205 lo usan varios; ARETE TOPO existe a dos precios.
final _respuesta = [
  RevisionNuevo(
    codigoEnUso: [_p(1, 'ARETE TOPO', 44900, '30015205', 23), _p(2, 'COLLAR', 44900, '30015205', 13),
                  _p(3, 'ANILLOS', 44900, '30015205', 6), _p(4, 'PULSERAS', 44900, '30015205', 2)],
    parecidos: [_p(5, 'ARETE TOPO', 29900, '30015150', 4), _p(6, 'ARETE TOPO', 24900, '30015135', 0)],
  ),
  RevisionNuevo(codigoEnUso: [_p(2, 'COLLAR', 44900, '30015205', 13)]),
  const RevisionNuevo(),
];

final _items = [
  const NuevoARevisar(nombre: 'ARETE TOPO', codigo: '30015205'),
  const NuevoARevisar(nombre: 'COLLAR PERLA', codigo: '30015205', precioVenta: 44900),
  const NuevoARevisar(nombre: 'BOLSO LÍA', codigo: ''),
];

/// Un botón que abre la revisión y guarda lo que devuelve.
class _Lanzador extends StatefulWidget {
  final List<NuevoARevisar> items;
  final Future<List<RevisionNuevo>> Function(List<NuevoARevisar>) consultar;
  final void Function(List<DecisionNuevo>?) alTerminar;
  const _Lanzador({required this.items, required this.consultar, required this.alTerminar});

  @override
  State<_Lanzador> createState() => _LanzadorState();
}

class _LanzadorState extends State<_Lanzador> {
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () async =>
                widget.alTerminar(await revisarProductosNuevos(context, widget.items, consultar: widget.consultar)),
            child: const Text('Crear orden'),
          ),
        ),
      );
}

void main() {
  setUpAll(_fuentes);

  group('Revisar productos nuevos', () {
    testWidgets('código en uso y mismo nombre: hay que contestar y se aplica lo elegido', (t) async {
      List<DecisionNuevo>? r;
      var hecho = false;
      await _montar(t, _Lanzador(items: _items, consultar: (_) async => _respuesta,
          alTerminar: (d) { r = d; hecho = true; }), alto: 1000);
      await t.tap(find.text('Crear orden'));
      await t.pumpAndSettle();

      expect(find.text('Antes de crear estos productos'), findsOneWidget);
      // Solo salen los que tienen algo que decidir (el bolso no).
      expect(find.byKey(const Key('revisar_2')), findsNothing);
      expect(find.text('Ya existen 2 productos con ese nombre. ¿Es alguno de estos?'), findsOneWidget);
      expect(find.textContaining('ya lo usan 4 productos'), findsOneWidget);
      // Falta contestar «¿es el mismo diseño?»: no deja seguir.
      expect(t.widget<FilledButton>(find.byKey(const Key('revisar_continuar'))).onPressed, isNull);
      await _foto(t, 'revisar_nuevos_pc.png');

      await t.tap(find.byKey(const Key('revisar_0_otro')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('revisar_0_diseno')), 'CORAZÓN DORADO');
      await t.tap(find.byKey(const Key('revisar_1_igual')));
      await t.pumpAndSettle();
      expect(find.text('Al escanearlo habrá que escoger de una lista cuál es.'), findsOneWidget);
      await _foto(t, 'revisar_nuevos_pc_contestado.png');
      await t.tap(find.byKey(const Key('revisar_continuar')));
      await t.pumpAndSettle();

      expect(hecho, isTrue);
      expect(r, hasLength(3));
      expect(r![0].nombre, 'ARETE TOPO CORAZÓN DORADO');
      expect(r![0].codigo, '', reason: 'código propio: lo pone el sistema');
      expect(r![0].existente, isNull);
      expect(r![1].codigo, '30015205', reason: 'pidieron usar el código igual');
      expect(r![2].nombre, 'BOLSO LÍA');
      expect(r![2].codigo, '');
    });

    testWidgets('es el mismo diseño: devuelve ese producto y no pide código', (t) async {
      List<DecisionNuevo>? r;
      await _montar(t, _Lanzador(items: _items.take(1).toList(), consultar: (_) async => _respuesta.take(1).toList(),
          alTerminar: (d) => r = d));
      await t.tap(find.text('Crear orden'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('revisar_0_es_0')));
      await t.pumpAndSettle();
      // Si es uno que ya existe, el aviso de código ya no aplica.
      expect(find.byKey(const Key('revisar_0_propio')), findsNothing);
      await t.tap(find.byKey(const Key('revisar_continuar')));
      await t.pumpAndSettle();
      expect(r!.single.existente?['id'], 5);
      expect(r!.single.codigo, '30015150');
    });

    testWidgets('celular: la ventana cabe y se lee', (t) async {
      await _montar(t, _Lanzador(items: _items, consultar: (_) async => _respuesta, alTerminar: (_) {}),
          ancho: 390, alto: 844);
      await t.tap(find.text('Crear orden'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await _foto(t, 'revisar_nuevos_movil.png');
    });

    testWidgets('sin nada que decidir, o sin conexión, no pregunta', (t) async {
      List<DecisionNuevo>? r;
      await _montar(t, _Lanzador(items: _items.skip(2).toList(), consultar: (_) async => [const RevisionNuevo()],
          alTerminar: (d) => r = d));
      await t.tap(find.text('Crear orden'));
      await t.pumpAndSettle();
      expect(find.text('Antes de crear este producto'), findsNothing);
      expect(r!.single.nombre, 'BOLSO LÍA');

      r = null;
      await _montar(t, _Lanzador(items: _items, consultar: (_) async => throw Exception('sin red'),
          alTerminar: (d) => r = d));
      await t.tap(find.text('Crear orden'));
      await t.pumpAndSettle();
      expect(r!.map((d) => d.codigo), ['30015205', '30015205', '']);
    });

    testWidgets('Volver: no sigue', (t) async {
      List<DecisionNuevo>? r = const [];
      await _montar(t, _Lanzador(items: _items, consultar: (_) async => _respuesta, alTerminar: (d) => r = d));
      await t.tap(find.text('Crear orden'));
      await t.pumpAndSettle();
      await t.tap(find.text('Volver'));
      await t.pumpAndSettle();
      expect(r, isNull);
    });
  });

  group('Nueva orden en el celular', () {
    testWidgets('si el nuevo es el mismo que ya está en la orden, se juntan', (t) async {
      Map<String, dynamic>? cuerpo;
      List<NuevoARevisar>? revisados;
      await _montar(t, NuevaOrdenMovil(
        hoy: DateTime(2026, 12, 7),
        proveedores: const [{'id': 3, 'nombre': 'Distribuidora Andina', 'nit': ''}],
        tiendas: const [{'id': 1, 'nombre': 'Boutique 27'}],
        proveedorInicial: 3,
        buscar: (q) async => [],
        factura: () async => [
          {'producto': 5, 'nombre': 'ARETE TOPO', 'cantidad': 2, 'precio_unitario': 9000},
          {'producto': null, 'nombre': 'arete topo', 'codigo_barras_input': '30015150', 'cantidad': 3, 'precio_unitario': 9000},
          {'producto': null, 'nombre': 'COLLAR PERLA', 'codigo_barras_input': '30015205', 'cantidad': 1, 'precio_unitario': 20000},
        ],
        revisar: (c, items) async {
          revisados = items;
          return [
            DecisionNuevo(codigo: '30015150', nombre: 'ARETE TOPO', existente: _p(5, 'ARETE TOPO', 29900, '30015150', 4)),
            const DecisionNuevo(codigo: '', nombre: 'COLLAR PERLA'),
          ];
        },
        onCrear: (c) async {
          cuerpo = c;
          return null;
        },
      ), ancho: 390, alto: 1100);
      await t.tap(find.text('Siguiente: productos'));
      await t.pumpAndSettle();
      await t.tap(find.text('Factura PDF'));
      await t.pumpAndSettle();
      await t.tap(find.text('Siguiente: resumen'));
      await t.pumpAndSettle();
      expect(revisados!.map((i) => i.nombre), ['arete topo', 'COLLAR PERLA']);
      await t.tap(find.text('Crear orden y sacar PDF'));
      await t.pumpAndSettle();
      final d = (cuerpo!['detalles'] as List).cast<Map<String, dynamic>>();
      expect(d, hasLength(2));
      expect(d[0]['producto'], 5);
      expect(d[0]['cantidad'], 5, reason: '2 que ya estaban + 3 del «nuevo» que era el mismo');
      expect(d[1]['producto'], isNull);
      expect(d[1]['nombre_libre'], 'COLLAR PERLA');
      expect(d[1]['codigo_barras_input'], '', reason: 'código propio');
    });
  });

  group('Producto nuevo en Inventario', () {
    testWidgets('si es el mismo que ya existe, no se crea otro', (t) async {
      var guardados = 0;
      await _montar(t, Builder(builder: (ctx) => Scaffold(body: Center(child: ElevatedButton(
        onPressed: () => showDialog<void>(context: ctx, builder: (_) => ProductoFormDialog(
          tiendaId: 1,
          onGuardar: (_) async => guardados++,
          consultarNuevos: (_) async => [RevisionNuevo(parecidos: [_p(5, 'ARETE TOPO', 29900, '30015150', 4)])],
        )),
        child: const Text('Nuevo'),
      )))), ancho: 1300, alto: 950);
      await t.tap(find.text('Nuevo'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField).first, 'Arete topo');
      await t.enterText(find.byType(TextFormField).at(5), '29900');
      await t.tap(find.textContaining(RegExp('Guardar [Pp]roducto')).last);
      await t.pumpAndSettle();
      expect(find.text('Sí, es el mismo (no crear otro)'), findsOneWidget);
      await t.tap(find.byKey(const Key('revisar_0_es_0')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('revisar_continuar')));
      await t.pumpAndSettle();
      expect(guardados, 0);
      expect(find.textContaining('No se creó otro'), findsOneWidget);
    });

    testWidgets('código repetido: se guarda con código vacío (el sistema pone uno propio)', (t) async {
      Map<String, dynamic>? data;
      await _montar(t, Builder(builder: (ctx) => Scaffold(body: Center(child: ElevatedButton(
        onPressed: () => showDialog<void>(context: ctx, builder: (_) => ProductoFormDialog(
          tiendaId: 1,
          onGuardar: (d) async => data = d,
          consultarNuevos: (_) async => [RevisionNuevo(codigoEnUso: [_p(2, 'COLLAR', 44900, '30015205', 13)])],
        )),
        child: const Text('Nuevo'),
      )))), ancho: 1300, alto: 950);
      await t.tap(find.text('Nuevo'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField).at(0), 'Collar perla');
      await t.enterText(find.byType(TextFormField).at(1), '30015205');
      await t.enterText(find.byType(TextFormField).at(5), '44900');
      await t.tap(find.textContaining(RegExp('Guardar [Pp]roducto')).last);
      await t.pumpAndSettle();
      await _foto(t, 'revisar_nuevos_inventario.png');
      await t.tap(find.byKey(const Key('revisar_continuar')));
      await t.pumpAndSettle();
      expect(data?['nombre'], 'Collar perla');
      expect(data?['codigo_barras'], '');
    });
  });
}
