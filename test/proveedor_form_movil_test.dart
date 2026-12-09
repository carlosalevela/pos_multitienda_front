// Crear y editar un proveedor en el celular.
//
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/screens/compras/movil/proveedor_form_movil.dart';
import 'package:pos_multitienda_app/screens/inventario/widgets/inventario_movil.dart';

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
    final img = await ro.toImage(pixelRatio: 1.5);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_shotDir${Platform.pathSeparator}$n').writeAsBytes(png!.buffer.asUint8List());
  });
}

/// Abre la hoja como en la app (desde un botón) y devuelve lo que llega al
/// servidor y el resultado al cerrar.
class _Abierta {
  final enviados = <Map<String, dynamic>>[];
  bool? resultado;
  String? respuesta;   // null: se guardó
}

Future<_Abierta> _abrir(WidgetTester t, {Map<String, dynamic>? proveedor,
    List<Map<String, dynamic>> empresas = const [], String? respuesta}) async {
  t.view.physicalSize = const Size(390 * 2, 800 * 2);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  final a = _Abierta()..respuesta = respuesta;
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(fontFamily: InventarioMovil.fuenteDePrueba),
    builder: (_, hijo) => RepaintBoundary(key: _marco, child: hijo!),
    home: Scaffold(
      backgroundColor: const Color(0xFFF0FDF4),
      body: Builder(builder: (ctx) => Center(child: TextButton(
        onPressed: () async {
          a.resultado = await HojaProveedorForm.mostrar(ctx,
              proveedor: proveedor, empresas: empresas,
              onGuardar: (d) async {
                a.enviados.add(d);
                return a.respuesta;
              });
        },
        child: const Text('abrir'),
      ))),
    ),
  ));
  await t.tap(find.text('abrir'));
  await t.pumpAndSettle();
  return a;
}

Finder _campo(String etiqueta) => find.ancestor(
    of: find.text(etiqueta), matching: find.byType(TextField));

void main() {
  setUpAll(_fuentes);

  testWidgets('nuevo: campos uno debajo del otro y solo el nombre obligatorio', (t) async {
    final a = await _abrir(t);
    expect(find.text('Nuevo proveedor'), findsOneWidget);
    expect(find.text('Solo el nombre es obligatorio.'), findsOneWidget);
    for (final e in ['Nombre *', 'NIT', 'Teléfono o celular', 'Correo', 'Ciudad', 'Dirección']) {
      expect(_campo(e), findsOneWidget, reason: e);
    }
    // Un campo por fila: todos ocupan el ancho de la hoja.
    final anchoNombre = t.getSize(_campo('Nombre *')).width;
    expect(t.getSize(_campo('NIT')).width, anchoNombre);
    expect(anchoNombre, greaterThan(330));
    // Teclados de cada campo.
    expect(t.widget<TextField>(_campo('Teléfono o celular')).keyboardType, TextInputType.phone);
    expect(t.widget<TextField>(_campo('Correo')).keyboardType, TextInputType.emailAddress);
    await _foto(t, 'prov_1_nuevo.png');

    await t.tap(find.text('Crear proveedor'));
    await t.pump();
    expect(find.text('Escribe el nombre del proveedor.'), findsOneWidget);
    expect(a.enviados, isEmpty);

    await t.enterText(_campo('Nombre *'), '  Bisutería  La Perla ');
    await t.enterText(_campo('Teléfono o celular'), '300 123 4567');
    await t.enterText(_campo('Correo'), 'ventas@');
    await t.tap(find.text('Crear proveedor'));
    await t.pump();
    expect(find.text('El correo no es válido.'), findsOneWidget);
    expect(a.enviados, isEmpty);

    await t.enterText(_campo('Correo'), 'ventas@laperla.co');
    await t.tap(find.text('Crear proveedor'));
    await t.pumpAndSettle();
    expect(a.enviados.single['nombre'], 'Bisutería  La Perla');
    expect(a.enviados.single['telefono'], '3001234567');
    expect(a.enviados.single['nit'], '');
    expect(a.enviados.single.containsKey('empresa_id'), isFalse);
    expect(a.resultado, isTrue);
    expect(find.text('Nuevo proveedor'), findsNothing);
  });

  testWidgets('si el servidor no deja, dice por qué y la hoja sigue abierta', (t) async {
    final a = await _abrir(t, respuesta: 'Ya hay un proveedor con el NIT 900123: Accesorios Mía.');
    await t.enterText(_campo('Nombre *'), 'Accesorios Mía 2');
    await t.enterText(_campo('NIT'), '900123');
    await t.tap(find.text('Crear proveedor'));
    await t.pumpAndSettle();
    expect(find.text('Ya hay un proveedor con el NIT 900123: Accesorios Mía.'), findsOneWidget);
    expect(find.text('Nuevo proveedor'), findsOneWidget);
    await _foto(t, 'prov_2_error.png');
    // Corrige y guarda.
    a.respuesta = null;
    await t.enterText(_campo('NIT'), '900124');
    await t.tap(find.text('Crear proveedor'));
    await t.pumpAndSettle();
    expect(a.enviados.last['nit'], '900124');
    expect(a.resultado, isTrue);
  });

  testWidgets('superadmin: elige la empresa (sin tienda)', (t) async {
    final a = await _abrir(t, empresas: [
      {'id': 1, 'nombre': 'Consentida'},
      {'id': 2, 'nombre': 'Variedades Morenita'},
    ]);
    expect(find.text('EMPRESA'), findsOneWidget);
    expect(find.textContaining('Tienda'), findsNothing);
    await t.enterText(_campo('Nombre *'), 'Distribuidora Sol');
    await t.tap(find.text('Crear proveedor'));
    await t.pumpAndSettle();
    expect(find.text('Elige la empresa del proveedor.'), findsOneWidget);
    expect(a.enviados, isEmpty);
    await t.tap(find.text('Variedades Morenita'));
    await t.pump();
    expect(find.text('Elige la empresa del proveedor.'), findsNothing);
    await _foto(t, 'prov_3_superadmin.png');
    await t.tap(find.text('Crear proveedor'));
    await t.pumpAndSettle();
    expect(a.enviados.single['empresa_id'], '2');
  });

  testWidgets('editar: llega con los datos y guarda los cambios', (t) async {
    final a = await _abrir(t, proveedor: {
      'id': 7, 'nombre': 'Accesorios Mía', 'nit': null, 'telefono': '3104445566',
      'email': '', 'ciudad': 'Montería', 'direccion': 'Cra 3 # 30-12', 'empresa_id': '1',
    });
    expect(find.text('Editar proveedor'), findsOneWidget);
    expect(find.text('Guardar cambios'), findsOneWidget);
    expect(t.widget<TextField>(_campo('NIT')).controller!.text, '');   // null no sale como "null"
    expect(t.widget<TextField>(_campo('Ciudad')).controller!.text, 'Montería');
    await _foto(t, 'prov_4_editar.png');
    await t.enterText(_campo('NIT'), '901555');
    await t.tap(find.text('Guardar cambios'));
    await t.pumpAndSettle();
    expect(a.enviados.single['nit'], '901555');
    expect(a.enviados.single['ciudad'], 'Montería');
    expect(a.resultado, isTrue);
  });

  testWidgets('con el teclado abierto el botón sigue a la vista', (t) async {
    await _abrir(t);
    t.view.viewInsets = const FakeViewPadding(bottom: 300 * 2);
    addTearDown(t.view.resetViewInsets);
    await t.pumpAndSettle();
    final boton = t.getRect(find.text('Crear proveedor'));
    expect(boton.bottom, lessThanOrEqualTo(800 - 300));
    expect(t.takeException(), isNull);
    await _foto(t, 'prov_5_teclado.png');
  });
}
