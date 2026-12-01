// Documentos en el celular: nombres claros, por día, buscador, filtros por
// tipo (con "Más"), "Este teléfono", documentos sin subir y los errores
// dichos claro (sin conexión, servidor caído, archivo dañado).
// Lista real del servidor (fixtures_documentos.json).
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
import 'package:pos_multitienda_app/core/api_client.dart';
import 'package:pos_multitienda_app/screens/documentos/documentos_movil.dart';
import 'package:pos_multitienda_app/screens/inventario/widgets/inventario_movil.dart';
import 'package:pos_multitienda_app/services/documento_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
const _iconos =
    r'C:\dev\flutter_windows_3.35.4-stable\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf';
final _marco = GlobalKey();
late List<dynamic> _docs;

/// Cómo responde el servidor falso: 'ok', 'caido' (500) o 'sinRed'.
String _modo = 'ok';
final _pedidos = <RequestOptions>[];

class _Falso implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    _pedidos.add(o);
    if (_modo == 'sinRed') {
      throw DioException(requestOptions: o, type: DioExceptionType.connectionError);
    }
    if (_modo == 'caido') {
      return ResponseBody.fromString('{"error":"x"}', 500, headers: {
        Headers.contentTypeHeader: ['application/json'],
      });
    }
    return ResponseBody.fromString(jsonEncode(_docs), 200, headers: {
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

Future<void> _pintar(WidgetTester t, {Widget? pantalla}) async {
  t.view.physicalSize = const Size(390 * 2, 1250 * 2);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: (_, h) => RepaintBoundary(key: _marco, child: h),
    home: Scaffold(body: pantalla ?? const DocumentosMovil()),
  ));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    _docs = jsonDecode(await File('test/fixtures_documentos.json').readAsString()) as List<dynamic>;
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
    _modo = 'ok';
    _pedidos.clear();
    bytesDePrueba = null;
    DocumentoService.instance.pendientes.value = 0;
  });

  test('nombres claros', () {
    expect(nombreDocumento('cierre', 'cierre_cierre_78_2026-11-21_CONSENTIDA_BOUTIQUE_27.pdf'), 'Cierre de caja · turno #78');
    expect(nombreDocumento('formato', 'formato_78_20261121.pdf'), 'Registro diario · turno #78');
    expect(nombreDocumento('venta', 'venta_FAC-000038.pdf'), 'Recibo FAC-000038');
    expect(nombreDocumento('separado', 'separado_SEP-24.pdf'), 'Separado SEP-24');
    expect(nombreDocumento('abono', 'abono_23_1732140000000.pdf'), 'Abono · separado SEP-23');
    expect(nombreDocumento('devolucion', 'devolucion_DEV-39.pdf'), 'Cambio o devolución DEV-39');
    expect(nombreDocumento('cotizacion', 'cotizacion_COT-20261201-104500.pdf'), 'Cotización COT-20261201-104500');
  });

  test('buscar: sin ceros a la izquierda, sin tildes y sin "#"', () {
    DocItem d(String tipo, String nombre, {String quien = ''}) =>
        DocItem(tipo: tipo, nombre: nombre, fecha: DateTime(2026, 11, 21), quien: quien);
    expect(coincide(d('venta', 'venta_FAC-000038.pdf'), 'FAC-38'), isTrue);
    expect(coincide(d('venta', 'venta_FAC-000038.pdf'), 'fac-000038'), isTrue);
    expect(coincide(d('venta', 'venta_FAC-000038.pdf'), 'FAC-39'), isFalse);
    expect(coincide(d('cierre', 'cierre_78_x.pdf'), 'turno 7'), isTrue);
    expect(coincide(d('cierre', 'cierre_78_x.pdf'), 'turno #78'), isTrue);
    expect(coincide(d('cotizacion', 'cotizacion_COT-1.pdf'), 'cotizacion'), isTrue);   // sin tilde
    expect(coincide(d('separado', 'separado_SEP-24.pdf', quien: 'Ginna Montilla'), 'ginna'), isTrue);
    expect(normalizar('turno #10').$1, 'turno 10');   // el 0 del 10 no se quita
  });

  testWidgets('lista del servidor: por día, nombres claros y filtro por tipo', (t) async {
    await _pintar(t);
    expect(find.text('Cierre de caja · turno #78'), findsOneWidget);
    expect(find.text('Recibo FAC-000038'), findsOneWidget);
    expect(find.textContaining('SÁBADO 21 DE NOVIEMBRE'), findsOneWidget);
    expect(find.text('Cierres  7', findRichText: true), findsOneWidget);
    expect(find.text('2 documentos'), findsWidgets);   // cuántos hay cada día
    await _foto(t, 'doc_1_lista.png');
    // Ventas no está entre los dos de más documentos: se elige en "Más".
    expect(find.text('Ventas  2', findRichText: true), findsNothing);
    await t.tap(find.text('Más'));
    await t.pumpAndSettle();
    await t.tap(find.text('Recibos de venta'));
    await t.pumpAndSettle();
    // Queda a la vista como filtro elegido.
    expect(find.text('Ventas  2', findRichText: true), findsOneWidget);
    expect(find.text('Cierre de caja · turno #78'), findsNothing);
    expect(find.text('Recibo FAC-000036'), findsOneWidget);
  });

  testWidgets('buscador: "turno 7" deja solo esos turnos', (t) async {
    await _pintar(t);
    await t.enterText(find.byType(TextField), 'turno 7');
    await t.pumpAndSettle();
    final esperados = [
      for (final j in _docs.cast<Map>())
        if (coincide(DocItem(tipo: '${j['tipo']}', nombre: '${j['nombre']}', fecha: DateTime(2026)), 'turno 7')) j,
    ].length;
    expect(find.text('$esperados documentos con “turno 7”', findRichText: true), findsOneWidget);
    expect(find.textContaining('Recibo FAC'), findsNothing);
    expect(find.text('Cierre de caja · turno #78', findRichText: true), findsOneWidget);
    await _foto(t, 'doc_2_buscar.png');
    await t.enterText(find.byType(TextField), 'FAC-999');
    await t.pumpAndSettle();
    expect(find.text('Nada con “FAC-999”'), findsOneWidget);
  });

  testWidgets('"Más": todos los tipos; los que no tienen documentos no se eligen', (t) async {
    await _pintar(t);
    await t.tap(find.text('Más'));
    await t.pumpAndSettle();
    expect(find.text('Registros diarios'), findsOneWidget);
    expect(find.text('Cotizaciones'), findsOneWidget);
    await _foto(t, 'doc_3_mas.png');
    await t.tap(find.text('Cotizaciones'));      // 0 documentos: no hace nada
    await t.pumpAndSettle();
    expect(find.text('Ver solo…'), findsOneWidget);
    await t.tap(find.text('Registros diarios'));
    await t.pumpAndSettle();
    expect(find.text('Ver solo…'), findsNothing);
    expect(find.text('Registro diario · turno #78'), findsOneWidget);
    expect(find.text('Cierre de caja · turno #78'), findsNothing);
  });

  testWidgets('sin conexión y servidor caído: lo dice claro, con Reintentar', (t) async {
    _modo = 'sinRed';
    await _pintar(t);
    expect(find.text('Sin conexión con el servidor.'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
    _modo = 'caido';
    await t.tap(find.text('Reintentar'));
    await t.pumpAndSettle();
    expect(find.text('El servidor tuvo un error (500). Intenta en un momento.'), findsOneWidget);
    _modo = 'ok';
    await t.tap(find.text('Reintentar'));
    await t.pumpAndSettle();
    expect(find.text('Cierre de caja · turno #78'), findsOneWidget);
  });

  testWidgets('documentos sin subir: aviso con "Subir ahora"', (t) async {
    await _pintar(t);
    DocumentoService.instance.pendientes.value = 2;
    await t.pump();
    expect(find.text('2 documentos de este equipo aún no llegan al servidor'), findsOneWidget);
    expect(find.text('Subir ahora'), findsOneWidget);
  });

  testWidgets('abrir un archivo dañado: lo dice, no una vista en blanco', (t) async {
    bytesDePrueba = (_) async => Uint8List.fromList(utf8.encode('<html>error</html>'));
    await _pintar(t);
    await t.tap(find.text('Cierre de caja · turno #78'));
    await t.pumpAndSettle();
    expect(find.text('El archivo está dañado: no es un PDF.'), findsOneWidget);
    expect(find.text('Guardado en el servidor'), findsOneWidget);
    // Sin el PDF no se puede compartir ni imprimir.
    final compartir = t.widget<ButtonStyleButton>(find.ancestor(
        of: find.text('Compartir · WhatsApp, correo…'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));
    expect(compartir.onPressed, isNull);
  });

  testWidgets('este teléfono: lo guardado aquí', (t) async {
    await _pintar(t, pantalla: DocumentosMovil(
      cargarLocal: () async => [
        DocItem(tipo: 'venta', nombre: 'venta_FAC-000050.pdf', fecha: DateTime(2026, 12, 1, 10, 5), kb: 14),
      ],
    ));
    await t.tap(find.text('Este teléfono'));
    await t.pumpAndSettle();
    expect(find.text('Recibo FAC-000050'), findsOneWidget);
  });

  testWidgets('este teléfono: si falla la lectura no se queda cargando', (t) async {
    await _pintar(t, pantalla: DocumentosMovil(
      cargarLocal: () async => throw const FileSystemException('sin permiso'),
    ));
    await t.tap(find.text('Este teléfono'));
    await t.pumpAndSettle();
    expect(find.text('No se pudo leer el archivo en este teléfono.'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
