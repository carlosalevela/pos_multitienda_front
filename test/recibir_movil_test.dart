// Recibir mercancía en el celular: reglas, los 5 pasos y la hoja del
// proveedor, con capturas.
//
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/screens/compras/movil/compras_movil_screen.dart';
import 'package:pos_multitienda_app/screens/compras/movil/recibir_movil.dart';
import 'package:pos_multitienda_app/screens/compras/movil/recibir_reglas.dart';
import 'package:pos_multitienda_app/screens/inventario/widgets/inventario_movil.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
const _iconos =
    r'C:\dev\flutter_windows_3.35.4-stable\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf';
final _marco = GlobalKey();
final _hoy = DateTime(2026, 12, 4, 10);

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
    final img = await ro.toImage(pixelRatio: 1.5);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_shotDir${Platform.pathSeparator}$n').writeAsBytes(png!.buffer.asUint8List());
  });
}

Future<void> _montar(WidgetTester t, Widget w, {double ancho = 390, double alto = 900}) async {
  t.view.physicalSize = Size(ancho * 2, alto * 2);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false,
      home: RepaintBoundary(key: _marco, child: w)));
  await t.pump();
}

/// Orden a crédito: collar (6 a Boutique 27, 4 a la bodega) y pulsera
/// (todo a Novacentro), con precios anteriores.
Map<String, dynamic> _orden({String estado = 'pendiente', Map<String, dynamic>? factura}) => {
      'id': 40, 'numero_orden': 'OC-00040', 'proveedor': 3, 'proveedor_nombre': 'Bisutería Lúa',
      'estado': estado, 'total': '157000', 'a_credito': true, 'fecha_vencimiento': '2027-01-04',
      'pagado': false, 'fecha_orden': '2026-12-03T09:00:00', 'tienda': null, 'tienda_nombre': null,
      'tienda_es_bodega': false, 'factura': factura,
      'detalles': [
        {'id': 11, 'producto': 7, 'producto_nombre': 'Collar perla', 'cantidad': '10',
         'cantidad_recibida': '0', 'pendiente': '10', 'precio_unitario': '8500', 'subtotal': '85000',
         'producto_precio_compra': '8000', 'producto_precio_venta': '16000', 'producto_precio_mayoreo': '13000',
         'distribuciones': [
           {'tienda': 1, 'tienda_nombre': 'Boutique 27', 'cantidad': '6', 'cantidad_recibida': '0', 'es_bodega': false},
           {'tienda': 9, 'tienda_nombre': 'Bodega central', 'cantidad': '4', 'cantidad_recibida': '0', 'es_bodega': true},
         ]},
        {'id': 12, 'producto': 8, 'producto_nombre': 'Pulsera tejida', 'cantidad': '36',
         'cantidad_recibida': '0', 'pendiente': '36', 'precio_unitario': '2000', 'subtotal': '72000',
         'producto_precio_compra': '2000', 'producto_precio_venta': '5000',
         'distribuciones': [
           {'tienda': 2, 'tienda_nombre': 'Novacentro', 'cantidad': '36', 'cantidad_recibida': '0', 'es_bodega': false},
         ]},
      ],
    };

/// Lo que responde el servidor al subir el PDF: el collar subió a $9.000 y
/// de la pulsera llegaron 30.
Map<String, dynamic> _comparacion() => {
      'factura': {'nombre': 'FV-2291.pdf', 'total': '210000', 'size_kb': 84},
      'leida': true,
      'comparacion': [
        {'detalle_id': 11, 'producto': 'Collar perla', 'nombre_factura': 'COLLAR PERLA', 'cantidad': '10',
         'costo': '9000', 'cantidad_orden': '10', 'costo_orden': '8500', 'coincide': false},
        {'detalle_id': 12, 'producto': 'Pulsera tejida', 'nombre_factura': 'PULSERA TEJIDA', 'cantidad': '30',
         'costo': '2000', 'cantidad_orden': '36', 'costo_orden': '2000', 'coincide': false},
      ],
      'sin_emparejar': [],
      'total_factura': '150000',
    };

void main() {
  setUpAll(_fuentes);

  group('reglas', () {
    test('precioConGanancia redondea a cientos', () {
      expect(precioConGanancia(8500, 100), 17000);
      expect(precioConGanancia(8333, 50), 12500);
      expect(precioConGanancia(0, 50), 0);
    });

    test('las líneas traen lo pendiente y el reparto de la orden', () {
      final o = _orden();
      final l = lineasDeOrden(o);
      expect(l.map((x) => x.id), ['11', '12']);
      expect(l[0].venta, 16000);
      expect(l[0].mayoreo, 13000);
      expect(l[0].reparto, {'1': 6.0, claveBodega: 4.0});
      expect(l[1].reparto, {'2': 36.0});
      final d = destinosDe(o);
      expect(d.map((x) => x.clave), ['1', '2', claveBodega]);
      expect(d.last.bodega, isTrue);
    });

    test('si llega menos se quita primero de la bodega; si llega más, va a la primera tienda', () {
      final o = _orden();
      final d = (o['detalles'] as List)[0] as Map;
      expect(repartoOrden(o, d, 7), {'1': 6.0, claveBodega: 1.0});
      expect(repartoOrden(o, d, 3), {'1': 3.0});
      expect(repartoOrden(o, d, 12), {'1': 8.0, claveBodega: 4.0});
      expect(repartoOrden(o, d, 0), isEmpty);
    });

    test('orden sin distribuciones: todo a su tienda, o a la bodega si la orden es de la bodega', () {
      final d = {'id': 1, 'cantidad': '5', 'distribuciones': []};
      expect(repartoOrden({'tienda': 3}, d, 5), {'3': 5.0});
      expect(repartoOrden({'tienda': 9, 'tienda_es_bodega': true}, d, 5), {claveBodega: 5.0});
      expect(repartoOrden({'tienda': null}, d, 5), isEmpty);
    });

    test('ya llegó una parte: el reparto es lo que falta', () {
      final o = _orden(estado: 'parcial');
      final d = (o['detalles'] as List)[0] as Map;
      ((d['distribuciones'] as List)[0] as Map)['cantidad_recibida'] = '6';
      d['cantidad_recibida'] = '6';
      d.remove('pendiente');
      expect(pendienteDe(d), 4);
      expect(repartoOrden(o, d, 4), {claveBodega: 4.0});
    });

    test('la factura cambia cantidades y costos y dice qué es distinto', () {
      final o = _orden();
      final l = lineasDeOrden(o);
      final r = aplicarFactura(o, l, _comparacion());
      expect(r.iguales, 0);
      expect(r.total, 150000);
      expect(r.diferencias, [
        r'Collar perla: cuesta $9.000 (la orden decía $8.500)',
        'Pulsera tejida: llegan 30 de 36',
      ]);
      expect(l[1].cantidad, 30);
      expect(l[1].reparto, {'2': 30.0});
      expect(etiquetaDiferencia(l[0]), 'Subió el costo');
      expect(etiquetaDiferencia(l[1]), 'Faltan 6');
    });

    test('subió el costo: propone el precio para ganar lo mismo', () {
      final l = lineasDeOrden(_orden());
      l[0].costo = 9000;
      final s = costoSubio(l[0])!;
      expect(s.$1.round(), 100); // antes: 8.000 → 16.000
      expect(s.$2, 18000);
      expect(costoSubio(l[1]), isNull);
    });

    test('ganancia a todos, todo a bodega y errores', () {
      final o = _orden();
      final l = lineasDeOrden(o);
      gananciaATodos(l, 50);
      expect(l[0].venta, 12800);
      expect(l[1].venta, 3000);
      todoABodega(l);
      expect(totalesPorDestino(l), {claveBodega: 46.0});
      comoEnLaOrden(o, l);
      expect(totalesPorDestino(l), {'1': 6.0, claveBodega: 4.0, '2': 36.0});
      l[0].reparto = {'1': 8};
      expect(textoReparto(l[0]), 'Faltan 2 por repartir');
      expect(errorReparto(l), 'Collar perla: faltan 2 por repartir.');
      l[0].reparto = {'1': 12};
      expect(textoReparto(l[0]), 'Sobran 2');
      for (final x in l) {
        cambiarCantidad(o, x, 0);
      }
      expect(errorLlego(l), 'No llegó nada: escribe cuántas unidades llegaron.');
      l[1].noLlega = true;
      expect(errorLlego(l), isNull);
    });

    test('el cuerpo para el servidor', () {
      final o = _orden();
      final l = lineasDeOrden(o);
      cambiarCantidad(o, l[1], 0);
      l[1].noLlega = true;
      final c = cuerpoRecibir(l, manejaMayoreo: true, pago: {'metodo_pago': 'efectivo'});
      expect(c['metodo_pago'], 'efectivo');
      final lin = c['lineas'] as Map;
      expect(lin['11'], {
        'cantidad': 10.0, 'costo': 8500.0, 'precio_venta': 16000.0, 'precio_mayoreo': 13000.0,
        'faltante': 'despues', 'reparto': {'1': 6.0, claveBodega: 4.0},
      });
      expect(lin['12'], {'cantidad': 0.0, 'costo': 2000.0, 'faltante': 'no_llega'});
      final t = totales(l);
      expect(t.pagas, 85000);
      expect(t.vendes, 160000);
    });
  });

  group('pantalla', () {
    testWidgets('los 5 pasos con la factura', (t) async {
      Map<String, dynamic>? enviado;
      await _montar(t, RecibirMovil(
        orden: _orden(), manejaMayoreo: true, cuentas: const [], cajaAbierta: true, hoy: _hoy,
        onSubirFactura: () async => (_comparacion(), null),
        onConfirmar: (c) async {
          enviado = c;
          return null;
        },
      ));
      expect(find.text('Recibir OC-00040'), findsOneWidget);
      expect(find.text('Subir PDF de la factura'), findsOneWidget);
      await _foto(t, 'recibir_1_sin_factura.png');

      await t.tap(find.text('Subir PDF de la factura'));
      await t.pumpAndSettle();
      expect(find.text('FV-2291.pdf'), findsOneWidget);
      expect(find.textContaining('la orden decía'), findsWidgets);
      await _foto(t, 'recibir_1_factura.png');

      await t.tap(find.text('Siguiente: lo que llegó'));
      await t.pumpAndSettle();
      expect(find.text('Subió el costo'), findsOneWidget);
      expect(find.text('Faltan 6'), findsOneWidget);
      await _foto(t, 'recibir_2_llego.png');

      await t.tap(find.text('Siguiente: precios'));
      await t.pumpAndSettle();
      expect(find.textContaining('Subió el costo: antes ganabas 100 %'), findsOneWidget);
      await _foto(t, 'recibir_3_precios.png');

      await t.tap(find.text('Siguiente: repartir'));
      await t.pumpAndSettle();
      expect(find.text('BODEGA'), findsWidgets);
      await _foto(t, 'recibir_4_repartir.png');

      await t.tap(find.text('Siguiente: confirmar'));
      await t.pumpAndSettle();
      await _foto(t, 'recibir_5_confirmar.png');

      await t.tap(find.text('Confirmar recepción'));
      await t.pumpAndSettle();
      final lin = enviado!['lineas'] as Map;
      expect((lin['11'] as Map)['costo'], 9000);
      expect((lin['12'] as Map)['cantidad'], 30);
      expect((lin['12'] as Map)['reparto'], {'2': 30.0});
      expect(enviado!.containsKey('metodo_pago'), isFalse); // es a crédito
    });

    testWidgets('sin factura y con error de reparto', (t) async {
      String? recibido;
      await _montar(t, RecibirMovil(
        orden: _orden(), manejaMayoreo: false, cuentas: const [], cajaAbierta: true, hoy: _hoy,
        onConfirmar: (c) async {
          recibido = 'ok';
          return 'La orden ya fue recibida';
        },
      ));
      await t.tap(find.text('No tengo la factura, seguir sin ella'));
      await t.pumpAndSettle();
      await t.tap(find.text('Siguiente: precios'));
      await t.pumpAndSettle();
      await t.tap(find.text('Siguiente: repartir'));
      await t.pumpAndSettle();
      await t.tap(find.text('Siguiente: confirmar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Confirmar recepción'));
      await t.pumpAndSettle();
      expect(recibido, 'ok');
      expect(find.text('La orden ya fue recibida'), findsOneWidget);
    });
  });

  testWidgets('hoja del proveedor', (t) async {
    final abiertas = <String>[];
    await _montar(t, Material(child: SingleChildScrollView(child: HojaProveedorCompras(
      proveedor: {'id': 3, 'nombre': 'Bisutería Lúa', 'telefono': '3001234567', 'nit': '900123456',
                  'activo': true, 'deuda': '157000'},
      ordenes: [
        _orden(),
        {..._orden(estado: 'recibida', factura: {'nombre': 'FV-2200.pdf', 'total': '98000', 'size_kb': 60}),
         'id': 35, 'numero_orden': 'OC-00035', 'fecha_orden': '2026-11-20T09:00:00'},
      ],
      hoy: _hoy,
      onEditar: () => abiertas.add('editar'),
      onOrden: (o) => abiertas.add('orden ${o['id']}'),
      onRecibir: (o) => abiertas.add('recibir ${o['id']}'),
      onVerFactura: (o) => abiertas.add('ver ${o['id']}'),
      onSubirFactura: (o) => abiertas.add('subir ${o['id']}'),
      onNuevaOrden: () => abiertas.add('nueva'),
      onPagarDeuda: () => abiertas.add('pagar'),
      onActivo: () => abiertas.add('activo'),
    ))));
    expect(find.text('Nueva orden a Bisutería Lúa'), findsOneWidget);
    expect(find.textContaining('Pagar lo que le debemos'), findsOneWidget);
    expect(find.text('POR RECIBIR'), findsOneWidget);
    expect(find.text('ÓRDENES Y FACTURAS'), findsOneWidget);
    await _foto(t, 'proveedor_hoja.png');

    await t.tap(find.text('Recibir').first);
    await t.tap(find.text('Nueva orden a Bisutería Lúa'));
    await t.pump();
    expect(abiertas, containsAll(['recibir 40', 'nueva']));
  });
}
