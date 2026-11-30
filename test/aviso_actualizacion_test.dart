// Aviso de versión nueva: barra discreta arriba, sin interrumpir.
//
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/services/update_service.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _marco = GlobalKey();

Future<void> _foto(WidgetTester t, String n) async {
  if (_shotDir.isEmpty) return;
  final ro = _marco.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final img = await ro.toImage(pixelRatio: 1.5);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_shotDir${Platform.pathSeparator}$n').writeAsBytes(png!.buffer.asUint8List());
  });
}

Future<void> _montar(WidgetTester t) async {
  t.view.physicalSize = const Size(390 * 2, 700 * 2);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    navigatorKey: UpdateService.navigatorKey,
    builder: (_, hijo) => RepaintBoundary(key: _marco, child: AvisoActualizacion(child: hijo!)),
    home: const Scaffold(body: Center(child: Text('Punto de venta'))),
  ));
  await t.pump();
}

Map<String, dynamic> _info({bool obligatoria = false}) => {
      'version': '1.6.2', 'url': 'x', 'apk_url': 'y', 'obligatoria': obligatoria,
      'notas': ['Memorandos con el formato de la empresa.', 'Arreglos en el cierre de caja.'],
    };

void main() {
  setUp(UpdateService.reiniciarParaPruebas);

  testWidgets('sin versión nueva no hay barra', (t) async {
    await _montar(t);
    expect(find.textContaining('versión nueva', findRichText: true), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('la barra sale arriba, no tapa y la ✕ la esconde', (t) async {
    await _montar(t);
    UpdateService.updateDisponible.value = _info();
    await t.pump();
    expect(find.textContaining('Hay una versión nueva', findRichText: true), findsOneWidget);
    expect(find.text('Punto de venta'), findsOneWidget);   // la pantalla sigue visible
    await _foto(t, 'upd_1_barra.png');
    await t.tap(find.byIcon(Icons.close_rounded));
    await t.pump();
    expect(find.textContaining('Hay una versión nueva', findRichText: true), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('con una venta en curso no deja instalar', (t) async {
    await _montar(t);
    UpdateService.updateDisponible.value = _info();
    UpdateService.marcarOcupado('venta', true);
    await t.pump();
    await t.tap(find.text('Actualizar'));
    await t.pumpAndSettle();
    expect(find.text('QUÉ TRAE'), findsOneWidget);
    expect(find.textContaining('Termina la venta'), findsOneWidget);
    final boton = t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Actualizar ahora'));
    expect(boton.onPressed, isNull);
    await _foto(t, 'upd_2_ventana_ocupado.png');
    UpdateService.marcarOcupado('venta', false);
    await t.pump();
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Actualizar ahora')).onPressed, isNotNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('obligatoria: espera a que termine la venta y luego abre la ventana', (t) async {
    await _montar(t);
    UpdateService.marcarOcupado('venta', true);
    UpdateService.updateDisponible.value = _info(obligatoria: true);
    UpdateService.marcarOcupado('venta', true);   // sigue vendiendo
    await t.pump();
    expect(find.text('Actualizar ahora'), findsNothing);
    UpdateService.marcarOcupado('venta', false);  // terminó la venta
    await t.pumpAndSettle();
    expect(find.textContaining('obligatoria'), findsOneWidget);
    expect(find.text('Más tarde'), findsNothing);
    await _foto(t, 'upd_3_obligatoria.png');
    await t.pumpWidget(const SizedBox());
  });
}
