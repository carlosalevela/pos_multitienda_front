// Cuadre de inventario contra ventas.
//
// - Lee lo que manda el servidor (GET /productos/inventario/cuadre/).
// - Renderiza la vista en celular y en computador sin desbordes.
// - El detalle de un producto explica la diferencia y agrupa las ventas.
// - Exportar: Excel con hojas o PDF; el PDF de una hoja se arma.
// - Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG (y el PDF).

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pos_multitienda_app/models/cuadre.dart';
import 'package:pos_multitienda_app/screens/inventario/cuadre/cuadre_inventario.dart';
import 'package:pos_multitienda_app/screens/inventario/widgets/inventario_movil.dart';
import 'package:pos_multitienda_app/services/pdf/carta_pdf.dart';
import 'package:pos_multitienda_app/services/pdf/cuadre_pdf.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
const _iconos =
    r'C:\dev\flutter_windows_3.35.4-stable\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf';
final _marco = GlobalKey();
final _vertical = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down);

Future<void> _cargarFuentes() async {
  Future<ByteData> leer(String p) async =>
      ByteData.sublistView(await File(p).readAsBytes());
  const sans = [
    r'C:\Windows\Fonts\segoeui.ttf',
    r'C:\Windows\Fonts\seguisb.ttf',
    r'C:\Windows\Fonts\segoeuib.ttf',
  ];
  if (sans.every((p) => File(p).existsSync())) {
    final f = FontLoader('TestSans');
    for (final p in sans) {
      f.addFont(leer(p));
    }
    await f.load();
    InventarioMovil.fuenteDePrueba = 'TestSans';
    pw.Font pf(String p) => pw.Font.ttf(ByteData.sublistView(File(p).readAsBytesSync()));
    Carta.fuentesDePrueba = (pf(sans[0]), pf(sans[1]), pf(sans[2]));
  } else {
    InventarioMovil.fuenteDePrueba = 'Roboto';
  }
  if (File(_iconos).existsSync()) {
    await (FontLoader('MaterialIcons')..addFont(leer(_iconos))).load();
  }
}

Future<void> _foto(WidgetTester t, String nombre) async {
  if (_shotDir.isEmpty) return;
  final ro = _marco.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final img = await ro.toImage(pixelRatio: 1.5);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_shotDir${Platform.pathSeparator}$nombre')
        .writeAsBytes(png!.buffer.asUint8List());
  });
}

/// Lo que manda el servidor (forma de productos/cuadre.py).
const _json = '''
{
  "tienda_id": 3, "tienda": "Consentida Boutique 27",
  "desde": "2026-11-30", "hasta": "2026-12-03",
  "resumen": {"productos": 6, "cuadran": 3, "faltan": 2, "sobran": 0,
    "sin_stock_inicial": 1, "unidades_faltantes": 6.0, "faltante_costo": 62000.0,
    "ventas_sin_cuadrar": 2, "unidades_sin_descontar": 2.0, "movimientos_revisar": 3},
  "productos": [
    {"producto_id": 11, "nombre": "Gafas sol", "codigo": "10000188", "costo": 18000.0,
     "habia": 25.0, "entro": 10.0, "vendido": 14.0, "otras_salidas": 0.0, "ajustes": -1.0,
     "deberia": 20.0, "hay": 18.0, "diferencia": -2.0, "valor": -36000.0,
     "sin_stock_inicial": false, "ventas_sin_descontar": 0.0},
    {"producto_id": 10, "nombre": "Aretes perla", "codigo": "10000214", "costo": 6500.0,
     "habia": 40.0, "entro": 24.0, "vendido": 31.0, "otras_salidas": 0.0, "ajustes": -2.0,
     "deberia": 31.0, "hay": 27.0, "diferencia": -4.0, "valor": -26000.0,
     "sin_stock_inicial": false, "ventas_sin_descontar": 0.0},
    {"producto_id": 12, "nombre": "Billetera Nova", "codigo": "10000231", "costo": 30000.0,
     "habia": null, "entro": 0.0, "vendido": 3.0, "otras_salidas": 0.0, "ajustes": 0.0,
     "deberia": null, "hay": 9.0, "diferencia": null, "valor": null,
     "sin_stock_inicial": true, "ventas_sin_descontar": 0.0},
    {"producto_id": 13, "nombre": "Correa negra", "codigo": "10000301", "costo": 15000.0,
     "habia": 18.0, "entro": 0.0, "vendido": 5.0, "otras_salidas": 1.0, "ajustes": 0.0,
     "deberia": 12.0, "hay": 12.0, "diferencia": 0.0, "valor": 0.0,
     "sin_stock_inicial": false, "ventas_sin_descontar": 2.0},
    {"producto_id": 14, "nombre": "Bolso Lía café", "codigo": "10000102", "costo": 60000.0,
     "habia": 12.0, "entro": 6.0, "vendido": 9.0, "otras_salidas": 0.0, "ajustes": 0.0,
     "deberia": 9.0, "hay": 9.0, "diferencia": 0.0, "valor": 0.0,
     "sin_stock_inicial": false, "ventas_sin_descontar": 0.0},
    {"producto_id": 15, "nombre": "Blusa satín negra", "codigo": "10000145", "costo": 40000.0,
     "habia": 15.0, "entro": 12.0, "vendido": 20.0, "otras_salidas": 0.0, "ajustes": 0.0,
     "deberia": 7.0, "hay": 7.0, "diferencia": 0.0, "valor": 0.0,
     "sin_stock_inicial": false, "ventas_sin_descontar": 0.0}
  ],
  "ventas": [
    {"venta_id": 398, "factura": "FAC-000398", "fecha": "2026-12-01T10:15:00-05:00",
     "anulada": false, "producto_id": 13, "producto": "Correa negra",
     "facturado": 1.0, "salio": 0.0, "diferencia": 1.0},
    {"venta_id": 402, "factura": "FAC-000402", "fecha": "2026-12-02T16:40:00-05:00",
     "anulada": false, "producto_id": 13, "producto": "Correa negra",
     "facturado": 1.0, "salio": 0.0, "diferencia": 1.0}
  ],
  "revisar": [
    {"fecha": "2026-12-02T09:00:00-05:00", "producto_id": 13, "producto": "Correa negra",
     "tipo": "Salida manual sin motivo", "detalle": "1 und", "empleado": "Andrea R.", "observacion": ""},
    {"fecha": "2026-12-01T12:00:00-05:00", "producto_id": 14, "producto": "Bolso Lía café",
     "tipo": "Cambiado al editar", "detalle": "quedó en 9 (antes 11)", "empleado": "Leidy E.", "observacion": ""},
    {"fecha": null, "producto_id": 10, "producto": "Aretes perla",
     "tipo": "Averías repetidas", "detalle": "2 en el período", "empleado": "", "observacion": ""}
  ]
}
''';

CuadreDatos _datos() =>
    CuadreDatos.fromJson(jsonDecode(_json) as Map<String, dynamic>);

const _tiendas = [
  TiendaMovil(3, 'Consentida Boutique 27'),
  TiendaMovil(4, 'Unicentro'),
];

Future<void> _vista(
  WidgetTester t, {
  required Size tam,
  CuadreDatos? datos,
  List<CuadreProducto>? abiertos,
  List<String>? acciones,
}) async {
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final d = datos ?? _datos();
  await t.pumpWidget(MaterialApp(
    home: RepaintBoundary(
      key: _marco,
      child: Scaffold(
        body: CuadreVista(
          datos: d,
          tiendas: _tiendas,
          tienda: 3,
          tiendaNombre: 'Consentida Boutique 27',
          periodo: PeriodoCuadre.semana,
          desde: d.desde,
          ahora: DateTime(2026, 12, 3),
          onTienda: (id) => acciones?.add('tienda $id'),
          onPeriodo: (p, f) => acciones?.add('periodo ${p.name}'),
          onReintentar: () => acciones?.add('reintentar'),
          onProducto: (p) => abiertos?.add(p),
          onExportar: () => acciones?.add('exportar'),
          onVolver: () => acciones?.add('volver'),
        ),
      ),
    ),
  ));
  await t.pumpAndSettle();
}

List<MovimientoKardexMovil> _movsAretes() {
  MovimientoKardexMovil m(String tipo, String ref, double c, DateTime f,
          {String emp = '', String obs = ''}) =>
      MovimientoKardexMovil(tipo: tipo, referencia: ref, cantidad: c, fecha: f,
          empleado: emp, observacion: obs);
  return [
    m('entrada', 'producto_nuevo', 40, DateTime(2026, 10, 2)),  // antes del período
    m('entrada', 'compra', 24, DateTime(2026, 12, 1, 9), emp: 'Leidy E.'),
    for (var i = 0; i < 5; i++)
      m('salida', 'venta', i == 0 ? 11 : 5, DateTime(2026, 11, 30 + (i ~/ 2), 10 + i)),
    m('dano', 'manual', 1, DateTime(2026, 12, 2, 15), emp: 'Andrea R.', obs: 'Broche partido'),
    m('dano', 'manual', 1, DateTime(2026, 12, 2, 18), emp: 'Leidy E.'),
  ];
}

void main() {
  setUpAll(_cargarFuentes);

  group('datos', () {
    test('lee la respuesta del servidor', () {
      final d = _datos();
      expect(d.tienda, 'Consentida Boutique 27');
      expect(d.desde, DateTime(2026, 11, 30));
      expect(d.resumen.faltanteCosto, 62000);
      expect(d.productos, hasLength(6));
      final a = d.producto(10)!;
      expect(a.falta, isTrue);
      expect(a.diferencia, -4);
      expect(a.valor, -26000);
      final b = d.producto(12)!;
      expect(b.sinStockInicial, isTrue);
      expect(b.habia, isNull);
      expect(b.cuadra, isFalse);
      expect(d.noCuadran.map((p) => p.id), [11, 10, 12]);
      expect(d.ventas.first.nota, 'Se vendió y no se descontó');
      expect(d.revisar.last.fecha, isNull);
    });

    test('agrupa las ventas que no cuadran por producto', () {
      final g = _datos().ventasPorProducto;
      expect(g, hasLength(1));
      expect(g.first.producto, 'Correa negra');
      expect(g.first.diferencia, 2);
      expect(g.first.facturas, ['FAC-000398', 'FAC-000402']);
    });

    test('inicio de cada período', () {
      final hoy = DateTime(2026, 12, 3, 19, 15); // jueves
      expect(inicioPeriodoCuadre(PeriodoCuadre.hoy, hoy), DateTime(2026, 12, 3));
      expect(inicioPeriodoCuadre(PeriodoCuadre.semana, hoy), DateTime(2026, 11, 30));
      expect(inicioPeriodoCuadre(PeriodoCuadre.mes, hoy), DateTime(2026, 12, 1));
      expect(inicioPeriodoCuadre(PeriodoCuadre.fecha, hoy, fecha: DateTime(2026, 11, 12, 8)),
          DateTime(2026, 11, 12));
      expect(fechaIsoCuadre(DateTime(2026, 1, 5)), '2026-01-05');
    });

    test('formatos', () {
      expect(plataCuadre(62000), '\$62.000');
      expect(plataCuadre(-26000), '−\$26.000');
      expect(conSignoCuadre(24), '+24');
      expect(conSignoCuadre(-31), '−31');
      expect(conSignoCuadre(0), '0');
      expect(undCuadre(1.5), '1.5');
      expect(rangoCuadre(DateTime(2026, 11, 27), DateTime(2026, 12, 3)), '27 nov al 3 dic');
      expect(rangoCuadre(DateTime(2026, 12, 3), DateTime(2026, 12, 3)), '3 dic');
      expect(rangoCuadre(DateTime(2025, 12, 20), DateTime(2026, 1, 3)),
          '20 dic 2025 al 3 ene 2026');
    });
  });

  group('celular', () {
    for (final ancho in [360.0, 390.0, 430.0]) {
      testWidgets('sin desbordes a $ancho px', (t) async {
        await _vista(t, tam: Size(ancho, 844));
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('resumen, los que no cuadran y lo que hay que revisar', (t) async {
      final abiertos = <CuadreProducto>[];
      final acciones = <String>[];
      await _vista(t, tam: const Size(390, 844), abiertos: abiertos, acciones: acciones);
      await _foto(t, 'cuadre_movil_resumen.png');

      expect(find.text('Faltan a precio de costo'), findsOneWidget);
      expect(find.text('\$62.000'), findsOneWidget);
      expect(find.text('3 de 6'), findsOneWidget);
      expect(find.textContaining('2 de Correa negra vendidas sin descontar'), findsOneWidget);
      expect(find.textContaining('FAC-000398 y FAC-000402'), findsOneWidget);
      expect(find.text('NO CUADRAN'), findsOneWidget);
      expect(find.text('Debería haber 31 · hay 27'), findsOneWidget);
      expect(find.text('−\$26.000'), findsOneWidget);
      expect(find.text('Sin stock inicial registrado · no es faltante'), findsOneWidget);

      await t.tap(find.text('Aretes perla'));
      expect(abiertos.single.id, 10);

      await t.scrollUntilVisible(find.text('Ver los 3 que cuadran'), 200, scrollable: _vertical);
      expect(find.text('Salida manual sin motivo'), findsOneWidget);
      await t.tap(find.text('Ver los 3 que cuadran'));
      await t.pumpAndSettle();
      expect(find.text('CUADRAN'), findsOneWidget);
      await t.scrollUntilVisible(find.text('Blusa satín negra'), 200, scrollable: _vertical);
      await _foto(t, 'cuadre_movil_cuadran.png');

      await t.tap(find.byTooltip('Exportar el reporte'));
      await t.tap(find.text('Unicentro'));
      await t.tap(find.text('Este mes'));
      expect(acciones, ['exportar', 'tienda 4', 'periodo mes']);
    });

    testWidgets('sin faltante muestra que no falta nada', (t) async {
      final j = jsonDecode(_json) as Map<String, dynamic>;
      j['resumen'] = {'productos': 2, 'cuadran': 2};
      j['productos'] = (j['productos'] as List).sublist(4);
      j['ventas'] = [];
      j['revisar'] = [];
      await _vista(t, tam: const Size(390, 844), datos: CuadreDatos.fromJson(j));
      expect(find.text('No falta nada'), findsOneWidget);
      expect(find.text('NO CUADRAN'), findsNothing);
      expect(find.text('Ver los 2 que cuadran'), findsOneWidget);
    });
  });

  group('computador', () {
    testWidgets('KPIs, tabla y panel; las pestañas cambian la tabla', (t) async {
      final abiertos = <CuadreProducto>[];
      await _vista(t, tam: const Size(1440, 900), abiertos: abiertos);
      expect(t.takeException(), isNull);
      await _foto(t, 'cuadre_pc_stock.png');

      expect(find.text('Faltante a precio de costo'), findsOneWidget);
      expect(find.text('6 unidades que deberían estar y no están'), findsOneWidget);
      expect(find.text('2 con diferencia · 1 sin stock inicial'), findsOneWidget);
      expect(find.text('Correa negra · en 2 facturas'), findsOneWidget);
      expect(find.text('SIN STOCK INICIAL REGISTRADO'), findsOneWidget);
      expect(find.text('2 vendidas sin descontar · ver Ventas'), findsOneWidget);
      expect(find.text('CÓMO SE CALCULA'), findsOneWidget);
      expect(find.text('Cuadra'), findsNWidgets(3));

      await t.tap(find.byType(Switch));
      await t.pumpAndSettle();
      expect(find.text('Cuadra'), findsNothing);
      expect(find.text('Gafas sol'), findsOneWidget);

      await t.tap(find.text('Gafas sol'));
      expect(abiertos.single.id, 11);

      await t.tap(find.text('Ver las facturas'));
      await t.pumpAndSettle();
      expect(find.text('FAC-000398'), findsOneWidget);
      expect(find.text('Se vendió y no se descontó'), findsNWidgets(2));
      await _foto(t, 'cuadre_pc_ventas.png');

      await t.tap(find.text('Movimientos para revisar').at(1)); // la pestaña
      await t.pumpAndSettle();
      expect(find.text('quedó en 9 (antes 11)'), findsOneWidget);
      expect(find.text('En el período'), findsOneWidget);
      await _foto(t, 'cuadre_pc_revisar.png');
    });

    testWidgets('sin desbordes a 1000 px', (t) async {
      await _vista(t, tam: const Size(1000, 760));
      expect(t.takeException(), isNull);
    });
  });

  group('detalle de un producto', () {
    Future<List<String>> abrir(WidgetTester t, CuadreProducto p,
        {List<CuadreVenta> ventas = const [], List<MovimientoKardexMovil>? movs}) async {
      final llamadas = <String>[];
      t.view.physicalSize = const Size(390, 760);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final d = _datos();
      await t.pumpWidget(MaterialApp(
        home: RepaintBoundary(
          key: _marco,
          child: Scaffold(
            body: DetalleCuadre(
              producto: p,
              desde: d.desde,
              hasta: d.hasta,
              periodo: 'Esta semana',
              ventas: ventas,
              cargar: () async => movs ?? _movsAretes(),
              onCerrar: () => llamadas.add('cerrar'),
              onAjustar: () => llamadas.add('ajustar'),
              onKardex: (todos) => llamadas.add('kardex ${todos.length}'),
            ),
          ),
        ),
      ));
      await t.pumpAndSettle();
      return llamadas;
    }

    testWidgets('explica lo que falta y agrupa las ventas', (t) async {
      final llamadas = await abrir(t, _datos().producto(10)!);
      expect(t.takeException(), isNull);
      await _foto(t, 'cuadre_detalle.png');

      expect(find.text('Había el 30 nov'), findsOneWidget);
      expect(find.text('+24'), findsWidgets);
      expect(find.text('Faltan'), findsOneWidget);
      expect(find.text('4 · \$26.000'), findsOneWidget);
      expect(find.textContaining('Ningún movimiento explica esas 4'), findsOneWidget);
      expect(find.textContaining('Las ventas sí cuadran'), findsOneWidget);
      // Las 5 ventas en una línea; la entrada de octubre no es del período.
      expect(find.text('Ventas'), findsOneWidget);
      expect(find.text('−31'), findsWidgets);
      expect(find.textContaining('5 ventas'), findsOneWidget);
      expect(find.text('Compra recibida'), findsOneWidget);
      expect(find.text('Stock inicial · producto nuevo'), findsNothing);
      expect(find.text('Avería reportada'), findsNWidgets(2));
      expect(find.textContaining('“Broche partido”'), findsOneWidget);

      await t.tap(find.text('Contar y ajustar'));
      await t.tap(find.text('Ver el kardex completo'));
      expect(llamadas, ['ajustar', 'kardex 9']);
    });

    testWidgets('producto que cuadra con ventas sin descontar', (t) async {
      final d = _datos();
      await abrir(t, d.producto(13)!,
          ventas: d.ventas.where((v) => v.productoId == 13).toList(), movs: const []);
      expect(find.text('Vendido (7 en facturas)'), findsOneWidget);
      expect(find.textContaining('2 vendidas no se descontaron'), findsOneWidget);
      expect(find.textContaining('FAC-000398: 1 facturada, salió 0'), findsOneWidget);
      expect(find.text('Sin movimientos en el período.'), findsOneWidget);
    });

    testWidgets('sin stock inicial pide contar', (t) async {
      await abrir(t, _datos().producto(12)!, movs: const []);
      expect(find.textContaining('no tiene un stock inicial registrado'), findsOneWidget);
      expect(find.text('Sin stock inicial'), findsOneWidget);
    });

    testWidgets('si falla la carga deja reintentar', (t) async {
      var veces = 0;
      t.view.physicalSize = const Size(390, 760);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final d = _datos();
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DetalleCuadre(
            producto: d.producto(10)!,
            desde: d.desde,
            hasta: d.hasta,
            periodo: 'Esta semana',
            cargar: () async {
              veces++;
              if (veces == 1) throw Exception('Sin conexión');
              return _movsAretes();
            },
            onCerrar: () {},
            onAjustar: () {},
            onKardex: (_) {},
          ),
        ),
      ));
      await t.pumpAndSettle();
      expect(find.text('Sin conexión'), findsOneWidget);
      await t.tap(find.text('Reintentar'));
      await t.pumpAndSettle();
      expect(find.text('Compra recibida'), findsOneWidget);
    });
  });

  group('exportar', () {
    Future<List<String>> abrir(WidgetTester t, {String? error}) async {
      final llamadas = <String>[];
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        home: RepaintBoundary(
          key: _marco,
          child: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: ExportarCuadre(
                tienda: 'Consentida Boutique 27',
                periodo: 'esta semana (30 nov al 3 dic)',
                productos: 186,
                onCerrar: () => llamadas.add('cerrar'),
                onExportar: (pdf, hojas, solo) async {
                  final h = hojas.toList()..sort();
                  llamadas.add('${pdf ? 'pdf' : 'excel'} ${h.join(',')} $solo');
                  return error;
                },
              ),
            ),
          ),
        ),
      ));
      await t.pumpAndSettle();
      return llamadas;
    }

    testWidgets('Excel con las hojas elegidas y solo diferencias', (t) async {
      final l = await abrir(t);
      expect(t.takeException(), isNull);
      await _foto(t, 'cuadre_exportar.png');
      expect(find.text('Apagado: van los 186'), findsOneWidget);
      await t.tap(find.text('Ventas contra salidas'));
      await t.tap(find.text('Solo los productos que no cuadran'));
      await t.pump();
      await t.tap(find.text('Exportar Excel'));
      await t.pumpAndSettle();
      expect(l, ['excel revisar,stock true']);
    });

    testWidgets('sin hojas no deja exportar; PDF no pide hojas', (t) async {
      final l = await abrir(t);
      for (final h in ['Stock que debería haber', 'Ventas contra salidas',
          'Movimientos para revisar']) {
        await t.tap(find.text(h));
      }
      await t.pump();
      await t.tap(find.text('Exportar Excel'));
      await t.pump();
      expect(l, isEmpty);
      await t.tap(find.text('PDF'));
      await t.pump();
      expect(find.text('Stock que debería haber'), findsNothing);
      await t.tap(find.text('Exportar PDF'));
      await t.pumpAndSettle();
      expect(l, ['pdf  false']);
    });

    testWidgets('muestra el error del servidor', (t) async {
      await abrir(t, error: 'Hoja desconocida: x.');
      await t.tap(find.text('Exportar Excel'));
      await t.pumpAndSettle();
      expect(find.text('Hoja desconocida: x.'), findsOneWidget);
    });
  });

  test('PDF de resumen en una hoja', () async {
    if (Carta.fuentesDePrueba == null) return; // sin las letras de Windows
    final bytes = await cuadrePdfBytes(_datos(),
        quien: 'Carlos A.', periodo: 'Esta semana', ahora: DateTime(2026, 12, 3, 19, 15));
    expect(String.fromCharCodes(bytes.sublist(0, 4)), '%PDF');
    final paginas = RegExp(r'/Type\s*/Page[^s]').allMatches(latin1.decode(bytes)).length;
    expect(paginas, 1);
    if (_shotDir.isNotEmpty) {
      await File('$_shotDir${Platform.pathSeparator}cuadre_resumen.pdf').writeAsBytes(bytes);
    }
  });
}
