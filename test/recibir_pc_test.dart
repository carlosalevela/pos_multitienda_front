// Recibir mercancía en el computador: una pantalla con la factura al lado y
// tarjetas plegables por producto. Con capturas.
//
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/models/cuenta_bancaria.dart';
import 'package:pos_multitienda_app/screens/compras/recibir_pc.dart';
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
    final img = await ro.toImage(pixelRatio: 1);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_shotDir${Platform.pathSeparator}$n').writeAsBytes(png!.buffer.asUint8List());
  });
}

Future<void> _montar(WidgetTester t, Widget w, {double ancho = 1440, double alto = 900}) async {
  t.view.physicalSize = Size(ancho, alto);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false,
      home: RepaintBoundary(key: _marco, child: w)));
  await t.pumpAndSettle();
}

Map<String, dynamic> _dist(int t, String n, num c, {bool bodega = false}) =>
    {'tienda': t, 'tienda_nombre': n, 'cantidad': '$c', 'cantidad_recibida': '0', 'es_bodega': bodega};

Map<String, dynamic> _det(int id, String n, num cant, num costo, {num antes = 0, num venta = 0, num may = 0,
        bool nuevo = false, required List<Map<String, dynamic>> dist}) =>
    {
      'id': id, 'producto': nuevo ? null : id, 'producto_nombre': nuevo ? null : n, 'nombre_libre': nuevo ? n : null,
      'cantidad': '$cant', 'cantidad_recibida': '0', 'pendiente': '$cant', 'precio_unitario': '$costo',
      'codigo_barras_input': '7701002000$id', 'producto_precio_compra': '$antes', 'producto_precio_venta': '$venta',
      'producto_precio_mayoreo': '$may', 'distribuciones': dist,
    };

Map<String, dynamic> _orden({bool credito = true, bool factura = true}) => {
      'id': 40, 'numero_orden': 'OC-00040', 'proveedor': 3, 'proveedor_nombre': 'Bisutería Lúa',
      'estado': 'pendiente', 'total': '417000', 'a_credito': credito, 'fecha_vencimiento': credito ? '2027-01-04' : null,
      'pagado': false, 'fecha_orden': '2026-12-03T09:00:00', 'tienda': null, 'empleado_nombre': 'Leidy Estrada',
      'factura': factura ? {'nombre': 'FV-2291.pdf', 'total': '284000', 'size_kb': 84} : null,
      'detalles': [
        _det(11, 'Collar perla', 10, 8500, antes: 8000, venta: 16000, may: 13000,
            dist: [_dist(1, 'Boutique 27', 6), _dist(9, 'Bodega central', 4, bodega: true)]),
        _det(12, 'Pulsera tejida', 36, 2000, antes: 2000, venta: 5000, dist: [_dist(2, 'Novacentro', 36)]),
        _det(13, 'Aretes argolla dorada', 24, 3500, nuevo: true,
            dist: [_dist(1, 'Boutique 27', 12), _dist(2, 'Novacentro', 12)]),
        _det(14, 'Diadema terciopelo', 20, 2500, antes: 2500, venta: 6000,
            dist: [_dist(1, 'Boutique 27', 10), _dist(2, 'Novacentro', 10)]),
      ],
    };

Map<String, dynamic> _comparacion() => {
      'factura': {'nombre': 'FV-2291.pdf', 'total': '284000', 'size_kb': 84},
      'leida': true,
      'comparacion': [
        {'detalle_id': 11, 'producto': 'Collar perla', 'nombre_factura': 'COLLAR PERLA BLANCA', 'cantidad': '10',
         'costo': '9000', 'coincide': false},
        {'detalle_id': 12, 'producto': 'Pulsera tejida', 'nombre_factura': 'PULSERA TEJIDA SURT.', 'cantidad': '30',
         'costo': '2000', 'coincide': false},
        {'detalle_id': 13, 'producto': 'Aretes argolla dorada', 'nombre_factura': 'ARETE ARGOLLA DOR',
         'cantidad': '24', 'costo': '3500', 'coincide': true},
        {'detalle_id': 14, 'producto': 'Diadema terciopelo', 'nombre_factura': 'DIADEMA TERCIOP.', 'cantidad': '20',
         'costo': '2500', 'coincide': true},
      ],
      'sin_emparejar': [],
      'total_factura': '284000',
    };

/// En las pruebas el PDF se dibuja como una hoja simple.
Widget _hoja(Uint8List _) => Center(
      child: Container(
        width: 380, height: 300, color: Colors.white, alignment: Alignment.center,
        child: const Text('FACTURA FV-2291'),
      ),
    );

void main() {
  setUpAll(_fuentes);

  testWidgets('con factura: lo distinto abierto, lo demás plegado, y confirma', (t) async {
    Map<String, dynamic>? enviado;
    await _montar(t, RecibirPc(
      orden: _orden(), manejaMayoreo: true, cuentas: const [], cajaAbierta: true, hoy: _hoy,
      onCompararFactura: () async => _comparacion(),
      onBytesFactura: () async => [0x25, 0x50, 0x44, 0x46],
      onAbrirFactura: () {},
      onSubirFactura: () async => (null, null),
      visorPdf: _hoja,
      onConfirmar: (c) async {
        enviado = c;
        return null;
      },
    ), alto: 1500);
    expect(find.text('Recibir OC-00040 · Bisutería Lúa'), findsOneWidget);
    expect(find.text('FACTURA FV-2291'), findsOneWidget);
    expect(find.text('2 con diferencias · 2 iguales'), findsOneWidget);
    expect(find.text('4 productos · 2 por revisar'), findsOneWidget);
    // Abiertas: collar (subió el costo) y pulsera (faltan 6); aretes y diadema cuadran.
    expect(find.text('¿CUÁNTOS LLEGARON?'), findsNWidgets(2));
    expect(find.textContaining('Llegaron 20 de 20'), findsOneWidget); // diadema, plegada
    expect(find.textContaining('Antes ganabas 100 %'), findsOneWidget);
    await _foto(t, 'pc_recibir_factura.png');

    await t.tap(find.text('Ganar 30 %'));
    await t.pumpAndSettle();

    // Plegar y desplegar.
    await t.tap(find.text('Cerrar todos'));
    await t.pumpAndSettle();
    expect(find.text('¿CUÁNTOS LLEGARON?'), findsNothing);
    await t.tap(find.text('Diadema terciopelo'));
    await t.pumpAndSettle();
    expect(find.text('¿CUÁNTOS LLEGARON?'), findsOneWidget);
    await t.tap(find.text('Ver solo lo que hay que revisar'));
    await t.pumpAndSettle();
    expect(find.text('Diadema terciopelo'), findsNothing);
    await t.tap(find.text('Ver solo lo que hay que revisar'));
    await t.tap(find.text('Abrir todos'));
    await t.pumpAndSettle();

    // Con 30 % el collar queda en $11.700: usar el sugerido para ganar lo de antes.
    await t.tap(find.text(r'Usar $18.000'));
    await t.pumpAndSettle();
    await t.tap(find.text('Confirmar recepción'));
    await t.pumpAndSettle();
    final lin = enviado!['lineas'] as Map;
    expect((lin['11'] as Map)['costo'], 9000);
    expect((lin['11'] as Map)['precio_venta'], 18000);
    expect((lin['12'] as Map)['cantidad'], 30);
    expect((lin['12'] as Map)['faltante'], 'despues');
    expect((lin['13'] as Map)['precio_venta'], 4600);
    expect(enviado!.containsKey('metodo_pago'), isFalse);
  });

  testWidgets('sin factura, de contado y repartiendo a mano', (t) async {
    Map<String, dynamic>? enviado;
    final cuentas = [CuentaBancaria.fromJson({'id': 5, 'nombre': 'Bancolombia', 'tipo': 'ahorros',
        'tipo_display': 'Ahorros', 'numero': '1234', 'activo': true, 'orden': 1})];
    await _montar(t, RecibirPc(
      orden: _orden(credito: false, factura: false), manejaMayoreo: false, cuentas: cuentas,
      cajaAbierta: true, hoy: _hoy,
      onSubirFactura: () async => (null, null),
      onConfirmar: (c) async {
        enviado = c;
        return null;
      },
    ), alto: 2200);
    expect(find.text('Sube la factura del proveedor'), findsOneWidget);
    expect(find.text('Transferencia · Bancolombia'), findsOneWidget);
    await t.tap(find.text('Abrir todos'));
    await t.pumpAndSettle();
    await t.tap(find.text('Todo a la bodega'));
    await t.pumpAndSettle();
    expect(find.text('Bodega 90'), findsOneWidget);
    // Los aretes no tienen precio todavía.
    await t.enterText(find.byKey(const ValueKey('venta_13')), '7000');
    await t.pumpAndSettle();
    // Quita 1 collar de la bodega: falta repartir 1.
    await t.tap(find.descendant(of: find.byKey(const ValueKey('tarjeta_11')),
        matching: find.byIcon(Icons.remove_rounded)).last);
    await t.pumpAndSettle();
    expect(find.text('Faltan 1 por repartir'), findsOneWidget);
    await _foto(t, 'pc_recibir_sin_factura.png');
    await t.tap(find.text('Repartir como en la orden'));
    await t.pumpAndSettle();
    await t.tap(find.text('Confirmar recepción'));
    await t.pumpAndSettle();
    expect(enviado!['metodo_pago'], 'transferencia');
    expect(enviado!['cuenta_bancaria'], 5);
    expect(((enviado!['lineas'] as Map)['11'] as Map)['reparto'], {'1': 6.0, 'bodega': 4.0});
  });

  testWidgets('pantalla angosta: la factura va arriba y nada se desborda', (t) async {
    await _montar(t, RecibirPc(
      orden: _orden(), manejaMayoreo: true, cuentas: const [], cajaAbierta: true, hoy: _hoy,
      onCompararFactura: () async => _comparacion(),
      onConfirmar: (_) async => null,
    ), ancho: 900, alto: 900);
    expect(find.text('2 con diferencias · 2 iguales'), findsOneWidget);
    expect(t.takeException(), isNull);
    await _foto(t, 'pc_recibir_angosta.png');
  });
}
