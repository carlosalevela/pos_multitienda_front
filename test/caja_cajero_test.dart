// Caja del cajero en el computador (rediseño) y las fallas que se corrigieron:
//   1. Montos con puntos: «200.000» abría la caja con $200, «46.500» registraba
//      un gasto de $46,50 y «1.246.500» se cortaba a 1,246 al cerrar.
//   2. Si el resumen del turno no cargaba, la ventana del cierre se quedaba en
//      «Cargando…» sin forma de salir.
//   3. Si el cierre fallaba, no se veía ningún aviso.
//   4. Después de un gasto, «debe haber» no bajaba hasta volver a entrar.
//   5. Recién abierta la caja, «debe haber» salía en $0.
//   6. Si la caja alcanzó a cerrarse y se reintentaba, quedaba pegado en
//      «Esta caja ya está cerrada».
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
import 'package:google_fonts/google_fonts.dart';
import 'package:pos_multitienda_app/core/api_client.dart';
import 'package:pos_multitienda_app/providers/auth_provider.dart';
import 'package:pos_multitienda_app/providers/caja_provider.dart';
import 'package:pos_multitienda_app/providers/config_provider.dart';
import 'package:pos_multitienda_app/screens/caja/caja_screen.dart';
import 'package:pos_multitienda_app/screens/caja/widgets/caja_estilo.dart';
import 'package:pos_multitienda_app/screens/caja/widgets/corte_caja_dialog.dart';
import 'package:pos_multitienda_app/screens/caja/widgets/vista_ticket.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _marco = GlobalKey();
late Map<String, dynamic> _activa;

// ── Servidor falso ───────────────────────────────────────────
bool _abierta = true;
bool _resumenFalla = false;
int _cerrarCodigo = 200;
Map<String, dynamic> _cerrarCuerpo = {};
double _esperado = 1248500;
int _pedidosActiva = 0;
final _enviado = <String, dynamic>{};
int _waCodigo = 200;
int _waPedidos = 0;

Map<String, dynamic> _sesionActiva() => {
      ..._activa,
      'id': 70,
      'tienda_nombre': 'Tienda Centro',
      'empleado_nombre': 'Ana Gómez',
      'monto_esperado': _esperado,
    };

Map<String, dynamic> _cierre(int id, String cierre, double dif, double vendido) => {
      'id': id, 'estado': 'cerrada', 'empleado_nombre': 'Ana Gómez', 'tienda_nombre': 'Tienda Centro',
      'fecha_apertura': cierre, 'fecha_cierre': cierre, 'saldo_inicial': 200000,
      'base_queda': 100000, 'ventas_total': vendido, 'diferencia': dif,
    };

Map<String, dynamic> _resumen() {
  final detalle = [
    for (var i = 0; i < 22; i++) {'id': i, 'monto_efectivo': 1, 'monto_tarjeta': 0, 'monto_transferencia': 0, 'monto_bono': 0},
    for (var i = 0; i < 10; i++) {'id': 100 + i, 'monto_efectivo': 0, 'monto_tarjeta': 1, 'monto_transferencia': 0, 'monto_bono': 0},
    for (var i = 0; i < 6; i++) {'id': 200 + i, 'monto_efectivo': 0, 'monto_tarjeta': 0, 'monto_transferencia': 1, 'monto_bono': 0},
  ];
  return {
    'sesion_id': 70, 'tienda_nombre': 'Tienda Centro', 'empleado_nombre': 'Ana Gómez',
    'fecha_apertura': DateTime.now().subtract(const Duration(hours: 3)).toIso8601String(),
    'monto_inicial': 200000, 'monto_esperado_caja': 1248500,
    'ventas': {'efectivo': 1180000, 'tarjeta': 760000, 'transferencia': 400000, 'total': 2340000,
      'num_transacciones': 38},
    'gastos': {'efectivo': 176500, 'otros': 10000, 'total': 186500, 'cantidad': 3, 'detalle': []},
    'abonos': {'efectivo': 45000, 'total': 45000, 'cantidad': 2, 'detalle': []},
    'devoluciones': {'cantidad': 0, 'detalle': []},
    'anulaciones': {'cantidad': 0, 'detalle': []},
    'compra_bonos': {'total': 0},
    'ventas_detalle': detalle,
  };
}

class _Falso implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? cuerpo, Future<void>? _) async {
    final p = o.path;
    dynamic r = <dynamic>[];
    var cod = 200;
    if (o.data is Map) _enviado[p] = Map<String, dynamic>.from(o.data as Map);
    if (p.contains('enviar-pdf-whatsapp') || p.contains('enviar-formato-diario')) {
      if (p.contains('enviar-pdf-whatsapp')) _waPedidos++;
      cod = _waCodigo;
      r = cod == 200 ? {'enviados': 2, 'errores': []} : {'error': 'Sin conexión con WhatsApp'};
    } else if (p.contains('/caja/activa/')) {
      _pedidosActiva++;
      if (_abierta) {
        r = _sesionActiva();
      } else {
        cod = 404;
        r = {'error': 'No hay caja abierta en esta tienda.'};
      }
    } else if (p.contains('/caja/historial/')) {
      final ahora = DateTime.now();
      final ayer = ahora.subtract(const Duration(days: 1));
      final items = [
        _cierre(69, DateTime(ayer.year, ayer.month, ayer.day, 20, 5).toIso8601String(), 0, 2810000),
        _cierre(68, ahora.subtract(const Duration(days: 3)).toIso8601String(), -2000, 1950000),
        _cierre(67, ahora.subtract(const Duration(days: 4)).toIso8601String(), 5000, 2105000),
      ];
      final limite = int.tryParse('${o.queryParameters['limit'] ?? 20}') ?? 20;
      r = {'count': items.length, 'results': items.take(limite).toList()};
    } else if (p.contains('/resumen-cierre/')) {
      if (_resumenFalla) {
        cod = 500;
        r = {'error': 'caído'};
      } else {
        r = _resumen();
      }
    } else if (p.contains('/cerrar/')) {
      cod = _cerrarCodigo;
      r = _cerrarCuerpo;
    } else if (p.contains('/caja/abrir/')) {
      cod = 201;
      _abierta = true;
      r = {'sesion_id': 70, 'tienda_id': 1, 'monto_inicial': 200000,
        'fecha_apertura': DateTime.now().toIso8601String()};
    } else if (p.contains('/gastos/') && o.method == 'GET') {
      r = {'gastos': [
        {'id': 1, 'categoria': 'insumos', 'descripcion': 'Bolsas y papel de regalo', 'monto': '46500.00',
          'metodo_pago': 'efectivo', 'created_at': DateTime.now().toIso8601String()},
      ], 'resumen': {'total': 46500}};
    } else if (p.contains('/contabilidad/gastos/')) {
      cod = 201;
      r = {'id': 9};
    }
    return ResponseBody.fromString(jsonEncode(r), cod, headers: {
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
    final img = await ro.toImage(pixelRatio: 1);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_shotDir${Platform.pathSeparator}$n').writeAsBytes(png!.buffer.asUint8List());
  });
}

/// Carpeta de un paquete según .dart_tool/package_config.json.
String? _raizPaquete(String nombre) {
  final cfg = jsonDecode(File('.dart_tool/package_config.json').readAsStringSync()) as Map;
  for (final p in cfg['packages'] as List) {
    if (p['name'] == nombre) return Uri.parse(p['rootUri'] as String).toFilePath();
  }
  return null;
}

Rect _caja(WidgetTester t, String k) => t.getRect(find.byKey(Key(k)));

String _total(WidgetTester t) => t.widget<Text>(find.byKey(const Key('cierre_total'))).data!;

Future<void> _esperar(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await t.pump(const Duration(milliseconds: 300));
  }
}

Future<CajaProvider> _abrir(WidgetTester t, {Size tam = const Size(1300, 860)}) async {
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final caja = CajaProvider();
  final auth = AuthProvider()
    ..entrarDePrueba(rol: 'cajero', tiendaId: 1, tiendaNombre: 'Tienda Centro', nombre: 'Ana Gómez');
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: auth),
      ChangeNotifierProvider.value(value: caja),
      ChangeNotifierProvider(create: (_) => ConfigProvider()),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (_, h) => RepaintBoundary(key: _marco, child: h),
      home: const Scaffold(body: CajaScreen()),
    ),
  ));
  await _esperar(t);
  return caja;
}

Future<void> _tocar(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.pump(const Duration(milliseconds: 300));
}

bool _habilitado(WidgetTester t, Key k) {
  final w = t.widget(find.byKey(k));
  if (w is ElevatedButton) return w.onPressed != null;
  final b = find.descendant(of: find.byKey(k), matching: find.byType(ElevatedButton));
  return t.widget<ElevatedButton>(b.first).onPressed != null;
}

Future<void> _cerrarApp(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 1));
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    _activa = Map<String, dynamic>.from(
        (jsonDecode(await File('test/fixtures_caja_activa.json').readAsString()) as Map)['70'] as Map);
    Future<ByteData> leer(String p) async => ByteData.sublistView(await File(p).readAsBytes());
    const pesos = {
      'Regular': r'C:\Windows\Fonts\segoeui.ttf', 'Medium': r'C:\Windows\Fonts\segoeui.ttf',
      'SemiBold': r'C:\Windows\Fonts\seguisb.ttf', 'Bold': r'C:\Windows\Fonts\segoeuib.ttf',
      'ExtraBold': r'C:\Windows\Fonts\segoeuib.ttf',
    };
    // Inter y PlusJakartaSans (los avisos) con las letras de Windows.
    const familias = ['Inter', 'PlusJakartaSans'];
    final manifiesto = jsonEncode({
      for (final f in familias) for (final k in pesos.keys) 'fonts/$f-$k.ttf': ['fonts/$f-$k.ttf'],
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', (msg) async {
      final clave = utf8.decode(msg!.buffer.asUint8List(msg.offsetInBytes, msg.lengthInBytes));
      if (clave == 'AssetManifest.json') return ByteData.sublistView(utf8.encode(manifiesto));
      if (clave == 'AssetManifest.bin') {
        return const StandardMessageCodec().encodeMessage({
          for (final f in familias) for (final k in pesos.keys) 'fonts/$f-$k.ttf': [{'asset': 'fonts/$f-$k.ttf'}],
        });
      }
      if (clave.startsWith('assets/') && File(clave).existsSync()) return leer(clave);   // íconos SVG
      // Archivos de los paquetes (la tabla de impresoras de esc_pos para el recibo).
      final pq = RegExp(r'^packages/([^/]+)/(.+)$').firstMatch(clave);
      if (pq != null && _raizPaquete(pq.group(1)!) != null) {
        final raiz = _raizPaquete(pq.group(1)!)!;
        for (final f in [File('$raiz/${pq.group(2)}'), File('$raiz/lib/${pq.group(2)}')]) {
          if (f.existsSync()) return leer(f.path);
        }
      }
      final m = RegExp(r'(?:Inter|PlusJakartaSans)-(\w+)\.ttf$').firstMatch(clave);
      if (m != null && pesos[m.group(1)] != null) return leer(pesos[m.group(1)]!);
      return null;
    });
    for (final f in familias) {
      for (final (fam, k) in [('${f}_regular', 'Regular'), ('${f}_500', 'Medium'),
          ('${f}_600', 'SemiBold'), ('${f}_700', 'Bold'), ('${f}_800', 'ExtraBold')]) {
        await (FontLoader(fam)..addFont(leer(pesos[k]!))).load();
      }
    }
    await (FontLoader('monospace')..addFont(leer(r'C:\Windows\Fonts\consola.ttf'))).load();
    const iconos = r'C:\dev\flutter_windows_3.35.4-stable\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf';
    if (File(iconos).existsSync()) await (FontLoader('MaterialIcons')..addFont(leer(iconos))).load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient.instance.httpClientAdapter = _Falso();
    _abierta = true;
    _resumenFalla = false;
    _cerrarCodigo = 200;
    _cerrarCuerpo = {'detail': 'Caja cerrada correctamente.'};
    _esperado = 1248500;
    _pedidosActiva = 0;
    _enviado.clear();
    _waCodigo = 200;
    _waPedidos = 0;
  });

  group('montos con puntos de miles', () {
    test('se leen completos', () {
      expect(leerMonto('200.000'), 200000);
      expect(leerMonto('1.246.500'), 1246500);
      expect(leerMonto('\$ 46.500'), 46500);
      expect(leerMonto('46,500'), 46500);
      expect(leerMonto('0'), 0);
      expect(leerMonto(''), isNull);
    });

    test('se escriben con puntos mientras se teclea', () {
      const f = MontoFormatter();
      TextEditingValue v(String s) => TextEditingValue(text: s, selection: TextSelection.collapsed(offset: s.length));
      expect(f.formatEditUpdate(TextEditingValue.empty, v('1246500')).text, '1.246.500');
      // Un punto de más (como antes cortaba el número) no borra nada.
      expect(f.formatEditUpdate(v('1.246'), v('1.246.')).text, '1.246');
      expect(f.formatEditUpdate(TextEditingValue.empty, v('007')).text, '7');
      expect(f.formatEditUpdate(TextEditingValue.empty, v('abc')).text, '');
    });
  });

  testWidgets('caja cerrada: abrir con 200.000 abre con 200 mil y luego muestra la base', (t) async {
    _abierta = false;
    await _abrir(t, tam: const Size(1536, 640));
    expect(find.text('Revisa tus equipos'), findsOneWidget);
    // El recuadro de abrir y la columna de la derecha terminan a la misma altura.
    final abrirRect = t.getRect(find.byKey(const Key('caja_tarjeta_abrir')));
    final cierresRect = t.getRect(find.byKey(const Key('caja_mis_cierres')));
    expect(cierresRect.bottom, moreOrLessEquals(abrirRect.bottom, epsilon: 1));
    expect(t.getRect(find.byKey(const Key('caja_revisa'))).top, moreOrLessEquals(abrirRect.top, epsilon: 1));
    expect(abrirRect.bottom, lessThanOrEqualTo(640));
    // Contar por billetes es opcional: va en una ventana aparte.
    expect(find.byKey(const Key('caja_billete_50000')), findsNothing);
    await _tocar(t, find.byKey(const Key('caja_contar_billetes')));
    await t.enterText(find.byKey(const Key('caja_billete_50000')), '3');
    await t.pump();
    expect(find.text('Listo · usar \$150.000'), findsOneWidget);
    await _tocar(t, find.byKey(const Key('caja_conteo_listo')));
    expect(find.text('Abrir caja con \$150.000'), findsOneWidget);
    t.widget<TextField>(find.byKey(const Key('caja_base'))).controller!.clear();
    await t.pump();
    expect(find.text('Mis últimos cierres'), findsOneWidget);
    expect(find.text('Faltó \$2.000'), findsOneWidget);
    expect(find.text('Sobró \$5.000'), findsOneWidget);
    expect(find.textContaining('Buen'), findsOneWidget);   // saludo con el nombre
    await _foto(t, 'caja_cerrada.png');

    // Sin escribir nada no abre con $0 sin avisar.
    await _tocar(t, find.byKey(const Key('caja_abrir')));
    await _esperar(t);
    expect(find.textContaining('Escribe con cuánto efectivo empiezas'), findsOneWidget);
    expect(_enviado.keys.where((k) => k.contains('/caja/abrir/')), isEmpty);

    // «Igual a lo que dejó Ana» usa la base que quedó en el cajón al cerrar.
    expect(find.text('↺ Igual a lo que dejó Ana · \$100.000'), findsOneWidget);
    await _tocar(t, find.byKey(const Key('caja_usar_base')));
    expect(find.text('Abrir caja con \$100.000'), findsOneWidget);
    expect(find.text('Dejó Ana'), findsOneWidget);
    expect(find.text('\$0'), findsWidgets);
    await t.enterText(find.byKey(const Key('caja_base')), '200000');
    await t.pump();
    expect(find.text('+ \$100.000'), findsOneWidget);   // hay más de lo que dejó
    expect(find.textContaining('Hay más de lo que dejó'), findsOneWidget);
    await _foto(t, 'caja_abrir_compara.png');
    expect(t.widget<TextField>(find.byKey(const Key('caja_base'))).controller!.text, '200.000');
    await _tocar(t, find.byKey(const Key('caja_abrir')));
    await _esperar(t);
    final abrir = _enviado.entries.firstWhere((e) => e.key.contains('/caja/abrir/')).value as Map;
    expect(abrir['monto_inicial'], 200000);

    // Abierta: «debe haber» viene del servidor, no $0.
    expect(find.text('DEBE HABER EN EL CAJÓN'), findsOneWidget);
    expect(find.text('\$1.248.500'), findsWidgets);
    await _cerrarApp(t);
  });

  testWidgets('caja abierta: gasto de 46.500 y «debe haber» se pone al día', (t) async {
    // Pantalla del computador del almacén (1536 × 640): todo cabe sin bajar.
    await _abrir(t, tam: const Size(1536, 640));
    expect(find.byType(SingleChildScrollView), findsNothing);
    // Arriba, tres recuadros del mismo alto; abajo, dos iguales lado a lado.
    final arriba = [
      t.getRect(find.byKey(const Key('caja_vendido'))),
      t.getRect(find.byKey(const Key('caja_separados_cambios'))),
    ];
    for (final r in arriba) {
      expect(r.height, moreOrLessEquals(arriba.first.height, epsilon: 1));
      expect(r.top, moreOrLessEquals(arriba.first.top, epsilon: 1));
    }
    final gastos = t.getRect(find.byKey(const Key('caja_gastos')));
    final cierres = t.getRect(find.byKey(const Key('caja_mis_cierres')));
    expect(gastos.top, moreOrLessEquals(cierres.top, epsilon: 1));
    expect(gastos.height, moreOrLessEquals(cierres.height, epsilon: 1));
    expect(gastos.width, moreOrLessEquals(cierres.width, epsilon: 1));
    expect(gastos.height, greaterThan(120));
    expect(find.text('Separados y cambios'), findsOneWidget);
    expect(find.text('\$1.248.500'), findsWidgets);
    expect(find.text('Gastos del turno'), findsOneWidget);
    expect(find.text('Bolsas y papel de regalo'), findsOneWidget);
    expect(find.text('Cuadró'), findsOneWidget);
    await _foto(t, 'caja_abierta.png');

    await _tocar(t, find.byKey(const Key('caja_registrar_gasto')));
    await t.pump(const Duration(milliseconds: 400));
    final campos = find.byType(TextFormField);
    await t.enterText(campos.at(0), '46500');
    await t.enterText(campos.at(1), 'Bolsas');
    await t.pump();
    expect(find.text('46.500'), findsOneWidget);
    final antes = _pedidosActiva;
    _esperado = 1202000;                 // el servidor ya descuenta el gasto
    await _tocar(t, find.text('Registrar Gasto').last);
    await _esperar(t);
    final gasto = _enviado.entries.firstWhere((e) => e.key.contains('/contabilidad/gastos/')).value as Map;
    expect(gasto['monto'], '46500.00');
    expect(_pedidosActiva, greaterThan(antes));
    expect(find.text('\$1.202.000'), findsWidgets);
    await _cerrarApp(t);
  });

  testWidgets('cerrar: deja la base, entrega 1.146.500, faltante con nota, error visible y reintento', (t) async {
    await _abrir(t, tam: const Size(1536, 640));
    await _tocar(t, find.byKey(const Key('caja_cerrar')));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Deja la base y cuenta lo demás'), findsOneWidget);
    expect(find.text('Deja \$100.000 de base en el cajón'), findsOneWidget);
    expect(find.text('EN EL CAJÓN QUEDA'), findsOneWidget);
    expect(_caja(t, 'aviso_seguir').bottom, lessThan(640));
    expect(_habilitado(t, const Key('aviso_seguir')), isFalse);
    await _foto(t, 'cierre_0_aviso.png');
    await _tocar(t, find.byKey(const Key('aviso_check')));
    expect(_habilitado(t, const Key('aviso_seguir')), isTrue);
    await _tocar(t, find.byKey(const Key('aviso_seguir')));
    await _esperar(t);

    // Contar: lo que entra al cajón, con la base que se queda restada, y
    // cuánto debe entregar escondido hasta «Ver si cuadra». Todo sin bajar.
    expect(find.text('LO QUE VAS A ENTREGAR'), findsOneWidget);
    expect(find.text('EFECTIVO DEL TURNO'), findsOneWidget);
    expect(find.text('22 en efectivo'), findsOneWidget);
    expect(find.text('− Base que queda'), findsOneWidget);
    expect(find.text('Lo ves en «Ver si cuadra»'), findsOneWidget);
    expect(find.text('\$1.148.500'), findsNothing);
    expect(_caja(t, 'cierre_base_chip').bottom, lessThan(640));
    expect(_caja(t, 'cierre_debe_entregar_oculto').bottom, lessThan(640));
    expect(_caja(t, 'cierre_reiniciar').bottom, lessThan(640));
    expect(_caja(t, 'cierre_den_b1000').bottom, lessThan(640));
    expect(_habilitado(t, const Key('cierre_ver_si_cuadra')), isFalse);

    // Contar billete por billete: + y − y el total sube solo.
    await _tocar(t, find.byKey(const Key('cierre_mas_b50000')));
    await _tocar(t, find.byKey(const Key('cierre_mas_b50000')));
    await _tocar(t, find.byKey(const Key('cierre_mas_m500')));
    expect(_total(t), '\$100.500');
    expect(t.widget<TextField>(find.byKey(const Key('cierre_contado'))).controller!.text, '100.500');
    await _tocar(t, find.byKey(const Key('cierre_menos_b50000')));
    expect(_total(t), '\$50.500');
    await t.enterText(find.byKey(const Key('cierre_den_b20000')), '3');
    await t.pump();
    expect(_total(t), '\$110.500');
    await _tocar(t, find.byKey(const Key('cierre_reiniciar')));
    expect(_total(t), '\$0');
    expect(t.widget<TextField>(find.byKey(const Key('cierre_den_b20000'))).controller!.text, '');

    await t.enterText(find.byKey(const Key('cierre_contado')), '1.146.500');
    await t.pump();
    expect(t.widget<TextField>(find.byKey(const Key('cierre_contado'))).controller!.text, '1.146.500');
    expect(_total(t), '\$1.146.500');
    await _foto(t, 'cierre_1_contar.png');

    // Revisar: faltan $2.000 y sin nota no deja cerrar.
    await _tocar(t, find.byKey(const Key('cierre_ver_si_cuadra')));
    expect(find.text('Faltan \$2.000'), findsOneWidget);
    expect(find.text('de \$1.148.500 que debías entregar'), findsOneWidget);
    expect(_habilitado(t, const Key('cierre_cerrar')), isFalse);
    expect(find.text('Elige un motivo o escribe qué pasó para poder cerrar.'), findsOneWidget);
    await _tocar(t, find.text('Di mal un cambio'));
    await t.enterText(find.byKey(const Key('cierre_nota')), 'Di mal un cambio: a un cliente le devolví \$2.000 de más');
    await t.pump();
    expect(_habilitado(t, const Key('cierre_cerrar')), isTrue);
    expect(find.text('Cerrar caja con −\$2.000'), findsOneWidget);
    expect(find.text('Listo para cerrar: ya explicaste la diferencia.'), findsOneWidget);
    expect(_caja(t, 'cierre_volver_contar').bottom, lessThan(640));
    expect(_caja(t, 'cierre_recibo').bottom, lessThan(640));

    // El recibo de la pantalla es el mismo que arma la impresora (la tabla de
    // impresoras se lee aparte, por eso se espera un poco más).
    for (var i = 0; i < 40 && find.byType(VistaTicket).evaluate().isEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(milliseconds: 100));
    }
    final ticket = t.widget<VistaTicket>(find.byType(VistaTicket));
    final lineas = leerTicket(ticket.bytes).map((l) => l.texto).toList();
    expect(lineas, contains('CIERRE DE CAJA'));
    expect(lineas.any((l) => l.startsWith('FALTANTE')), isTrue);
    expect(lineas.any((l) => l.contains('1.148.500')), isTrue);   // debía entregar
    expect(lineas.any((l) => l.startsWith('Obs: Di mal un cambio')), isTrue);
    await _foto(t, 'cierre_2_revisar.png');

    // Se cae el servidor: lo dice y la caja sigue abierta.
    _cerrarCodigo = 500;
    _cerrarCuerpo = {'error': 'Error del servidor'};
    await _tocar(t, find.byKey(const Key('cierre_cerrar')));
    await _esperar(t);
    expect(find.byKey(const Key('cierre_error')), findsOneWidget);
    expect(find.text('Faltan \$2.000'), findsOneWidget);

    // Sí alcanzó a cerrarse: al reintentar «ya está cerrada» cuenta como hecho.
    _cerrarCodigo = 400;
    _cerrarCuerpo = {'error': 'Esta caja ya está cerrada.'};
    await _tocar(t, find.byKey(const Key('cierre_cerrar')));
    await _esperar(t);
    expect(find.byKey(const Key('cierre_hecho')), findsOneWidget);
    expect(find.text('Faltó'), findsOneWidget);
    expect(find.text('− \$2.000'), findsOneWidget);
    // A entregar: justo lo que contó; la base se queda en el cajón.
    expect(t.widget<Text>(find.byKey(const Key('cierre_entregar'))).data, '\$1.146.500');
    expect(t.widget<Text>(find.byKey(const Key('cierre_queda'))).data, '\$100.000');
    // Al servidor va todo lo que había (entregado + base) y la base aparte.
    final cerrar = _enviado.entries.lastWhere((e) => e.key.contains('/cerrar/')).value as Map;
    expect(cerrar['monto_final_real'], '1246500.0');
    expect(cerrar['base_queda'], '100000.0');
    expect(cerrar['observaciones'], contains('Di mal un cambio'));
    await _foto(t, 'cierre_3_listo.png');

    // «Listo, ya entregué» → ventana «Todo listo» en vivo. El WhatsApp falla
    // primero: lo dice con «Reintentar» y no deja el cierre a medias.
    _waCodigo = 500;
    await _tocar(t, find.byKey(const Key('cierre_listo')));
    for (var i = 0; i < 30 && find.text('Casi listo').evaluate().isEmpty; i++) {
      await _esperar(t);
    }
    await t.pump(const Duration(seconds: 1)); // termina de salir la ventana del cierre
    expect(find.byKey(const Key('cierre_hecho')), findsNothing);
    expect(find.text('Casi listo'), findsOneWidget);
    expect(find.text('Falta enviar el cierre por WhatsApp.'), findsOneWidget);
    expect(find.text('No se envió: Sin conexión con WhatsApp'), findsOneWidget);
    // En la prueba no hay impresora: lo dice en vez de fingir que salió.
    expect(find.text('No hay impresora configurada en este equipo'), findsOneWidget);
    expect(find.text('Cerrar sesión igual'), findsOneWidget);
    await _foto(t, 'cierre_4_falta.png');

    _waCodigo = 200;
    await _tocar(t, find.byKey(const Key('todo_listo_whatsapp_reintentar')));
    for (var i = 0; i < 30 && find.text('¡Todo listo!').evaluate().isEmpty; i++) {
      await _esperar(t);
    }
    expect(find.text('¡Todo listo!'), findsOneWidget);
    expect(find.text('Enviado a 2 personas'), findsOneWidget);
    expect(_waPedidos, 2);
    expect(find.textContaining('Cierra sesión para que nadie use la app'), findsOneWidget);
    // Ventana pequeña (520 de ancho), no una pantalla entera.
    expect(t.getRect(find.byKey(const Key('todo_listo_propuesta'))).width, lessThanOrEqualTo(520));
    await _foto(t, 'cierre_5_todo_listo.png');

    // «Seguir en la app» solo cierra la ventana; la sesión sigue.
    await _tocar(t, find.byKey(const Key('todo_listo_seguir')));
    await _esperar(t);
    expect(find.text('¡Todo listo!'), findsNothing);
    await _cerrarApp(t);
  });

  testWidgets('si el resumen no carga, lo dice y deja salir o reintentar', (t) async {
    _resumenFalla = true;
    await _abrir(t);
    await _tocar(t, find.byKey(const Key('caja_cerrar')));
    await t.pump(const Duration(milliseconds: 400));
    await _tocar(t, find.byKey(const Key('aviso_check')));
    await _tocar(t, find.byKey(const Key('aviso_seguir')));
    await _esperar(t);
    expect(find.byKey(const Key('cierre_sin_resumen')), findsOneWidget);
    await _foto(t, 'cierre_sin_resumen.png');

    _resumenFalla = false;
    await _tocar(t, find.byKey(const Key('cierre_reintentar')));
    await _esperar(t);
    expect(find.byKey(const Key('cierre_contado')), findsOneWidget);

    await _tocar(t, find.byKey(const Key('cierre_volver')));
    await _esperar(t);
    expect(find.byType(CorteCajaDialog), findsNothing);
    expect(find.text('DEBE HABER EN EL CAJÓN'), findsOneWidget);
    await _cerrarApp(t);
  });

  testWidgets('cierre cuadrado en una pantalla angosta: sin desbordes', (t) async {
    t.view.physicalSize = const Size(420, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final caja = CajaProvider();
    await t.runAsync(() => caja.verificarSesion(1));
    final auth = AuthProvider()..entrarDePrueba(rol: 'cajero', tiendaId: 1, nombre: 'Ana');
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: caja),
        ChangeNotifierProvider(create: (_) => ConfigProvider()),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        builder: (_, h) => RepaintBoundary(key: _marco, child: h),
        home: Builder(builder: (c) => Scaffold(
          body: Center(child: TextButton(
            onPressed: () => showDialog(context: c, builder: (_) => const CorteCajaDialog()),
            child: const Text('abrir'),
          )),
        )),
      ),
    ));
    await t.tap(find.text('abrir'));
    await _esperar(t);
    await t.enterText(find.byKey(const Key('cierre_contado')), '1148500');
    await t.pump();
    await _tocar(t, find.byKey(const Key('cierre_ver_si_cuadra')));
    expect(find.text('Cuadra exacto'), findsOneWidget);
    expect(_habilitado(t, const Key('cierre_cerrar')), isTrue);   // cuadra: la nota no es obligatoria
    await _foto(t, 'cierre_angosto.png');
    await _cerrarApp(t);
  });
}
