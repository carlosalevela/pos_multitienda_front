// Contabilidad en el celular: panel de día, mes y año.
//
// Usa la respuesta real del servidor (Consentida 27, noviembre 2026) guardada
// en fixtures_panel_contabilidad.json.
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:pos_multitienda_app/core/api_client.dart';
import 'package:pos_multitienda_app/models/panel_contabilidad.dart';
import 'package:pos_multitienda_app/providers/contabilidad_provider.dart';
import 'package:pos_multitienda_app/screens/contabilidad/movil/dashboard_movil.dart';
import 'package:pos_multitienda_app/screens/contabilidad/movil/panel_movil.dart';
import 'package:pos_multitienda_app/screens/inventario/widgets/inventario_movil.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
const _iconos =
    r'C:\dev\flutter_windows_3.35.4-stable\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf';
final _marco = GlobalKey();
final _hoy = DateTime(2026, 11, 30);
late Map<String, dynamic> _real;

PanelContabilidad _panel(String tipo) =>
    PanelContabilidad.fromJson(Map<String, dynamic>.from(_real[tipo] as Map));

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

Future<void> _montar(WidgetTester t, Widget w, {double alto = 844}) async {
  t.view.physicalSize = Size(390 * 2, alto * 2);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: const Locale('es', 'CO'),
    supportedLocales: const [Locale('es', 'CO')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (_, hijo) => RepaintBoundary(key: _marco, child: hijo),
    home: Scaffold(body: w),
  ));
  await t.pump();
}

/// La pantalla completa desplazada: encabezado + panel, alto para ver todo.
Widget _pantalla(PanelContabilidad p, VistaMovil v, {ValueChanged<DateTime>? dia, ValueChanged<int>? mes}) =>
    Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      EncabezadoPanelMovil(vista: v, titulo: tituloPeriodo(v, DateTime(2026, 11, 14), _hoy),
          puedeSiguiente: true, onVista: (_) {}, onAnterior: () {}, onSiguiente: () {}, onTocarFecha: () {}),
      Expanded(child: ColoredBox(color: const Color(0xFFF0FDF4), child: PanelMovil(
          panel: p, cargando: false, error: false, onReintentar: () {}, onAbrirDia: dia, onAbrirMes: mes))),
    ]);

/// Servidor falso: responde el panel real según tipo y anota lo pedido.
class _Falso implements HttpClientAdapter {
  final pedidos = <Map<String, dynamic>>[];
  bool fallar = false;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    pedidos.add({'path': o.path, ...o.queryParameters});
    await Future<void>.delayed(const Duration(milliseconds: 10));
    if (fallar) return ResponseBody.fromString('{"error":"x"}', 500);
    final tipo = '${o.queryParameters['tipo'] ?? 'dia'}';
    return ResponseBody.fromString(jsonEncode(_real[tipo]), 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  setUpAll(() async {
    _real = jsonDecode(await File('test/fixtures_panel_contabilidad.json').readAsString()) as Map<String, dynamic>;
    await _fuentes();
  });

  group('datos reales', () {
    testWidgets('día 14 nov: vendido (productos), bonos aparte, ganancia, plata y caja', (t) async {
      await _montar(t, _pantalla(_panel('dia'), VistaMovil.dia), alto: 2350);
      await t.pumpAndSettle();
      expect(find.text('VENDIDO (PRODUCTOS)'), findsOneWidget);
      expect(find.text('\$251.200'), findsWidgets);
      expect(find.text('9 ventas · ticket \$27.911'), findsOneWidget);
      expect(find.text('Bonos vendidos: 4'), findsOneWidget);
      expect(find.text('\$690.000'), findsOneWidget);
      expect(find.text('El sábado anterior: sin ventas'), findsOneWidget);
      expect(find.text('\$255.500'), findsWidgets);                  // ganancia real
      expect(find.text('los cambios sumaron'), findsOneWidget);
      expect(find.text('Cambios (la clienta pagó diferencia)'), findsOneWidget);
      expect(find.text('+ \$23.800'), findsOneWidget);
      expect(find.text('− \$14.500'), findsOneWidget);                // costo
      expect(find.text('\$745.900'), findsOneWidget);                 // efectivo
      expect(find.text('\$956.200'), findsOneWidget);                 // plata nueva
      expect(find.textContaining('Incluye \$690.000 de bonos vendidos'), findsOneWidget);
      expect(find.textContaining('152.500 en productos se pagaron con bonos (bonos redimidos)'), findsOneWidget);
      expect(find.textContaining('Caja cuadrada. 2 cierres de Ginna M.'), findsOneWidget);
      expect(find.textContaining('740.900'), findsOneWidget);         // efectivo que debía quedar
      expect(find.text('pico 2 p. m.'), findsOneWidget);
      expect(find.text('VENDIDO (PRODUCTOS)'), findsOneWidget);
      expect(find.text('gana 94%'), findsOneWidget);
      expect(find.text('Ginna Montilla'), findsOneWidget);
      await _foto(t, 'conta_1_dia.png');
    });

    testWidgets('mes: calendario, cierres con faltantes y productos', (t) async {
      DateTime? abierto;
      await _montar(t, _pantalla(_panel('mes'), VistaMovil.mes, dia: (d) => abierto = d), alto: 2300);
      await t.pumpAndSettle();
      expect(find.text('VENDIDO EN NOVIEMBRE (PRODUCTOS)'), findsOneWidget);
      expect(find.text('\$693.620'), findsWidgets);
      expect(find.text('\$675.563'), findsWidgets);
      expect(find.text('Bonos vendidos: 7'), findsOneWidget);
      expect(find.text('2 cierres con faltante (\$50.000).'), findsOneWidget);
      expect(find.text('7 exactos'), findsOneWidget);
      expect(find.text('1 sobrante +\$33.800'), findsOneWidget);
      expect(find.text('2 faltantes −\$50.000'), findsOneWidget);
      expect(find.textContaining('Mejor día: sábado 14 con \$251.200'), findsOneWidget);
      expect(find.text('Productos que más dejan'), findsOneWidget);
      await _foto(t, 'conta_2_mes.png');
      await t.tap(find.bySemanticsLabel(RegExp(r'^Día 14: ')));
      expect(abierto, DateTime(2026, 11, 14));
    });

    testWidgets('año: mes a mes, meses en rojo y tabla', (t) async {
      int? abierto;
      await _montar(t, _pantalla(_panel('anio'), VistaMovil.anio, mes: (m) => abierto = m), alto: 3000);
      await t.pumpAndSettle();
      expect(find.text('VENDIDO EN 2026 (PRODUCTOS)'), findsOneWidget);
      expect(find.text('\$1.831.879'), findsWidgets);
      expect(find.text('\$1.628.734'), findsWidgets);
      expect(find.text('Meses en rojo: Agosto, Octubre.'), findsOneWidget);
      expect(find.textContaining('Mejor mes: '), findsOneWidget);
      expect(find.text('Mes por mes'), findsOneWidget);
      expect(find.text('Total'), findsOneWidget);
      await _foto(t, 'conta_3_anio.png');
      await t.tap(find.bySemanticsLabel(RegExp(r'^Noviembre: ')));
      expect(abierto, 11);
    });

    testWidgets('semana 9–15 nov: barra por día y la barra abre el día', (t) async {
      DateTime? abierto;
      await _montar(t, _pantalla(_panel('semana'), VistaMovil.semana, dia: (d) => abierto = d), alto: 2300);
      await t.pumpAndSettle();
      expect(find.text('9 nov – 15 nov'), findsOneWidget);
      expect(find.text('VENDIDO EN LA SEMANA (PRODUCTOS)'), findsOneWidget);
      expect(find.text('\$416.100'), findsWidgets);
      expect(find.text('\$417.215'), findsWidgets);
      expect(find.text('Bonos vendidos: 5'), findsOneWidget);
      expect(find.text('\$740.000'), findsOneWidget);
      expect(find.text('pico: sábado 14'), findsOneWidget);
      expect(find.textContaining('Se vendió 3 de 7 días.'), findsOneWidget);
      expect(find.text('Caja cuadrada: los 2 cierres salieron exactos.'), findsOneWidget);
      await _foto(t, 'conta_6_semana.png');
      await t.tap(find.bySemanticsLabel(RegExp(r'^sábado 14: ')));
      expect(abierto, DateTime(2026, 11, 14));
    });

    testWidgets('movimientos: la fila de abonos abre el detalle', (t) async {
      await _montar(t, _pantalla(_panel('dia'), VistaMovil.dia));
      await t.scrollUntilVisible(find.text('toca para ver el detalle'), 300, scrollable: find.byType(Scrollable).last);
      await t.drag(find.byType(Scrollable).last, const Offset(0, -300));
      await t.pumpAndSettle();
      await t.tap(find.text('Abonos'));
      await t.pumpAndSettle();
      expect(find.text('maria esperazna · efectivo'), findsWidgets);
      expect(find.text('Natalia Quintana · efectivo'), findsOneWidget);
      await _foto(t, 'conta_4_hoja_abonos.png');
    });
  });

  group('carga desde el servidor', () {
    late _Falso falso;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      falso = _Falso();
      ApiClient.instance.httpClientAdapter = falso;
    });

    Widget dash(ContabilidadProvider c, int? tienda) => ListenableBuilder(
          listenable: c,
          builder: (_, _) => DashboardMovil(cont: c, fmt: NumberFormat('#,##0', 'es_CO'),
              tiendaId: tienda, hoy: _hoy),
        );

    testWidgets('abre en hoy, cambia a mes y navega; no deja ir al futuro', (t) async {
      final c = ContabilidadProvider();
      await _montar(t, dash(c, 1));
      await t.pumpAndSettle();
      expect(falso.pedidos.last, containsPair('tipo', 'dia'));
      expect(falso.pedidos.last, containsPair('fecha', '2026-11-30'));
      expect(falso.pedidos.last, containsPair('tienda_id', 1));
      expect(find.text('Hoy · lunes 30 de noviembre'), findsOneWidget);

      await t.tap(find.text('Mes'));
      await t.pumpAndSettle();
      expect(falso.pedidos.last, containsPair('tipo', 'mes'));
      expect(find.text('Noviembre 2026'), findsOneWidget);
      // Noviembre es el mes actual: "siguiente" no hace nada.
      final n = falso.pedidos.length;
      await t.tap(find.bySemanticsLabel('Siguiente'));
      await t.pumpAndSettle();
      expect(falso.pedidos.length, n);
      await t.tap(find.bySemanticsLabel('Anterior'));
      await t.pumpAndSettle();
      expect(find.text('Octubre 2026'), findsOneWidget);
      expect(falso.pedidos.last, containsPair('fecha', '2026-10-01'));
    });

    testWidgets('semana: carga la semana y las flechas van de semana en semana', (t) async {
      final c = ContabilidadProvider();
      await _montar(t, dash(c, 1));
      await t.pumpAndSettle();
      await t.tap(find.text('Semana'));
      await t.pumpAndSettle();
      expect(falso.pedidos.last, containsPair('tipo', 'semana'));
      expect(find.text('Esta semana · 30 nov – 6 dic'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('Anterior'));
      await t.pumpAndSettle();
      expect(falso.pedidos.last, containsPair('fecha', '2026-11-23'));
      expect(find.text('23 nov – 29 nov'), findsOneWidget);
    });

    testWidgets('cambiar de tienda recarga con el mismo período y fecha (domingo 29)', (t) async {
      final c = ContabilidadProvider();
      final tienda = ValueNotifier<int?>(1);
      await _montar(t, ValueListenableBuilder<int?>(valueListenable: tienda, builder: (_, v, _) => dash(c, v)));
      await t.pumpAndSettle();
      await t.tap(find.bySemanticsLabel('Anterior'));   // sábado 29
      await t.pumpAndSettle();
      tienda.value = 3;
      await t.pump();
      await t.pumpAndSettle();
      expect(falso.pedidos.last, containsPair('tienda_id', 3));
      expect(falso.pedidos.last, containsPair('fecha', '2026-11-29'));
      expect(falso.pedidos.last, containsPair('tipo', 'dia'));
    });

    testWidgets('si falla muestra reintentar y al reintentar carga', (t) async {
      final c = ContabilidadProvider();
      falso.fallar = true;
      await _montar(t, dash(c, 1));
      await t.pumpAndSettle();
      expect(find.text('No se pudo cargar'), findsOneWidget);
      await _foto(t, 'conta_5_error.png');
      falso.fallar = false;
      await t.tap(find.text('Reintentar'));
      await t.pumpAndSettle();
      expect(find.text('No se pudo cargar'), findsNothing);
      expect(find.text('VENDIDO (PRODUCTOS)'), findsOneWidget);
    });
  });
}
