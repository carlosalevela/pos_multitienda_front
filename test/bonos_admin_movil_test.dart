// Bonos para el admin y el superadmin en el celular, con respuestas reales del
// servidor (fixtures_bonos.json, noviembre de Consentida).
//   • Resumen: saldo por usar, vendidos, usados, por vencer, saldo a favor.
//   • Lista con estados; detalle con dónde se usó; cancelar pide el motivo.
//   • Superadmin: ve todas las empresas y elige empresa o tienda (antes no
//     le salía ningún bono porque pedía los de "la tienda 0").
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:pos_multitienda_app/core/api_client.dart';
import 'package:pos_multitienda_app/providers/auth_provider.dart';
import 'package:pos_multitienda_app/screens/bonos/bonos_admin_movil.dart';
import 'package:pos_multitienda_app/screens/inventario/widgets/inventario_movil.dart';
import 'package:pos_multitienda_app/widgets/encabezado_movil.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
const _iconos =
    r'C:\dev\flutter_windows_3.35.4-stable\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf';
final _marco = GlobalKey();
late Map<String, dynamic> _real;
final _pedidos = <RequestOptions>[];
bool _super = false;

class _Falso implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    _pedidos.add(o);
    final p = o.path;
    final dynamic cuerpo = p.contains('/bonos/resumen/')
        ? _real[_super ? 'resumen_super' : 'resumen_admin']
        : p.endsWith('/bonos/BON-E9F1HT/')
            ? _real['detalle']
            : p.contains('/cancelar/')
                ? {'codigo': 'BON-E9F1HT', 'estado': 'cancelado', 'saldo': '0.00'}
                : o.queryParameters['estado'] == 'redimido'
                    ? _real['usados']
                    : _real['activos'];
    return ResponseBody.fromString(jsonEncode(cuerpo), 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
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

/// La barra de arriba del celular, como en la app (título + selector).
Widget _barra() => ValueListenableBuilder<SelectorEncabezado?>(
      valueListenable: EncabezadoMovil.selector,
      builder: (_, s, _) => Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            const Text('Bonos', style: TextStyle(fontFamily: 'TestSans', fontSize: 18, fontWeight: FontWeight.w800,
                color: Color(0xFF064E3B))),
            if (s != null) SelectorTiendaBarra(selector: s),
          ])),
        ]),
      ),
    );

Future<void> _pintar(WidgetTester t, {required String rol, double alto = 1500}) async {
  _super = rol == 'superadmin';
  t.view.physicalSize = Size(390 * 2, alto * 2);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  final auth = AuthProvider()..entrarDePrueba(rol: rol, tiendaId: rol == 'superadmin' ? 0 : 1,
      tiendaNombre: rol == 'superadmin' ? '' : 'CONSENTIDA BOUTIQUE 27');
  await t.pumpWidget(ChangeNotifierProvider.value(
    value: auth,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (_, h) => RepaintBoundary(key: _marco, child: h),
      home: Scaffold(body: Column(children: [
        _barra(),
        Expanded(child: BonosAdminMovil(hoy: DateTime(2026, 11, 30))),
      ])),
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    _real = jsonDecode(await File('test/fixtures_bonos.json').readAsString()) as Map<String, dynamic>;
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
    if (File(_iconos).existsSync()) await (FontLoader('MaterialIcons')..addFont(leer(_iconos))).load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient.instance.httpClientAdapter = _Falso();
    _pedidos.clear();
  });

  testWidgets('admin: resumen de noviembre y bonos con saldo', (t) async {
    await _pintar(t, rol: 'admin');
    expect(find.text('\$525.000'), findsOneWidget);            // saldo por usar
    expect(find.text('\$790.000'), findsOneWidget);            // vendidos
    expect(find.text('\$265.000'), findsOneWidget);            // usados
    expect(find.text('Efectivo ', findRichText: true), findsNothing);
    expect(find.textContaining('Efectivo'), findsWidgets);
    expect(find.text('BON-E9F1HT'), findsOneWidget);
    expect(find.text('\$412.500'), findsOneWidget);
    expect(find.text('Todas las tiendas'), findsOneWidget);    // en la barra
    // El admin pide los de toda la empresa: sin tienda_id.
    final lista = _pedidos.firstWhere((o) => o.path.endsWith('/bonos/'));
    expect(lista.queryParameters.containsKey('tienda_id'), isFalse);
    expect(find.text('Vender bono'), findsNothing);
    await _foto(t, 'bonos_1_admin.png');
  });

  testWidgets('estados: usados', (t) async {
    await _pintar(t, rol: 'admin');
    await t.tap(find.text('Usados  5', findRichText: true));
    await t.pumpAndSettle();
    expect(find.text('USADO'), findsWidgets);
    expect(find.text('BON-E9F1HT'), findsNothing);
  });

  testWidgets('detalle: dónde se usó y cancelar pide el motivo', (t) async {
    await _pintar(t, rol: 'admin');
    await t.tap(find.text('BON-E9F1HT'));
    await t.pumpAndSettle();
    expect(find.text('DÓNDE SE HA USADO'), findsOneWidget);
    expect(find.text('−\$87.500'), findsOneWidget);
    expect(find.textContaining('FAC-000031'), findsOneWidget);
    await _foto(t, 'bonos_2_detalle.png');
    await t.ensureVisible(find.text('Cancelar este bono'));
    await t.tap(find.text('Cancelar este bono'));
    await t.pumpAndSettle();
    final boton = find.widgetWithText(FilledButton, 'Cancelar bono');
    expect(t.widget<FilledButton>(boton).onPressed, isNull);   // sin motivo no deja
    await t.enterText(find.byType(TextField).last, 'Se vendió por error');
    await t.pump();
    expect(t.widget<FilledButton>(boton).onPressed, isNotNull);
    await t.tap(boton);
    await t.pumpAndSettle();
    final cancel = _pedidos.firstWhere((o) => o.path.contains('/cancelar/'));
    expect((cancel.data as Map)['motivo'], 'Se vendió por error');
  });

  testWidgets('superadmin: ve todas las empresas y elige una tienda', (t) async {
    await _pintar(t, rol: 'superadmin');
    expect(find.text('Todas las empresas'), findsOneWidget);
    expect(find.text('\$2.273.500'), findsOneWidget);
    // Antes pedía tienda_id=0 y no salía nada.
    final lista = _pedidos.firstWhere((o) => o.path.endsWith('/bonos/'));
    expect(lista.queryParameters.containsKey('tienda_id'), isFalse);
    await t.tap(find.text('Todas las empresas'));
    await t.pumpAndSettle();
    expect(find.text('Ver bonos de…'), findsOneWidget);
    expect(find.text('VARIEDADES'), findsOneWidget);
    expect(find.text('Toda la empresa'), findsOneWidget);       // Consentida tiene 2 tiendas
    await _foto(t, 'bonos_3_superadmin.png');
    _pedidos.clear();
    await t.tap(find.text('CONSENTIDA BOUTIQUE 27').last);
    await t.pumpAndSettle();
    final r = _pedidos.firstWhere((o) => o.path.contains('/bonos/resumen/'));
    expect(r.queryParameters['tienda_id'], isNotNull);
    expect(r.queryParameters['empresa_id'], '1');
  });
}
