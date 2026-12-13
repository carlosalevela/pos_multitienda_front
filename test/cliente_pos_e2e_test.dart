// test/cliente_pos_e2e_test.dart
//
// Crear cliente desde el POS de punta a punta, con el ClienteService real y
// las respuestas reales del servidor (copiadas de una prueba de Django):
// qué recibe el servidor y cómo carga la app el cliente creado.

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pos_multitienda_app/core/api_client.dart';
import 'package:pos_multitienda_app/models/cliente.dart';
import 'package:pos_multitienda_app/screens/pos/pc/cliente_pos_dialog.dart';
import 'package:pos_multitienda_app/screens/pos/pc/cliente_pos_reglas.dart';
import 'package:pos_multitienda_app/screens/pos/pc/franja_cliente_pos.dart';
import 'package:pos_multitienda_app/services/cliente_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _marco = GlobalKey();

// Respuesta real de POST /api/clientes/ (Django, 201) sin cédula.
const _creadaAna = {
  'id': 1, 'empresa': 1, 'tienda': 1, 'nombre': 'Ana', 'apellido': 'Gómez', 'cedula_nit': null,
  'telefono': '573150000009', 'email': '', 'direccion': '', 'activo': true,
  'total_acumulado': '0.00', 'limite_credito': '0.00', 'tier_info': null,
  'created_at': '2026-12-12T18:01:01.097019-05:00',
  'saldos': {'separados': 0.0, 'separados_activos': 0, 'proximo_vencimiento': null, 'credito': 0.0, 'total': 0.0},
};

class _Servidor implements HttpClientAdapter {
  final pedidos = <(String, String, Object?)>[];
  int codigoCrear = 201;
  Object respuestaCrear = _creadaAna;
  final clientes = <Map<String, dynamic>>[];

  ResponseBody _json(Object c, int code) => ResponseBody.fromString(jsonEncode(c), code,
      headers: {Headers.contentTypeHeader: ['application/json; charset=utf-8']});

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    pedidos.add((o.method, o.path, o.data));
    if (o.path.endsWith('/clientes/simple/')) {
      final q = (o.queryParameters['q'] ?? '').toString().replaceAll(' ', '');
      return _json(clientes.where((x) => q.isEmpty || '${x['telefono']}'.contains(q)).toList(), 200);
    }
    if (o.path.endsWith('/clientes/') && o.method == 'POST') {
      if (codigoCrear == 201) clientes.add(Map<String, dynamic>.from(respuestaCrear as Map));
      return _json(respuestaCrear, codigoCrear);
    }
    return _json({'detail': 'No encontrado'}, 404);
  }

  @override
  void close({bool force = false}) {}
}

// Igual que _svcClientes del POS (pos_screen.dart).
ServiciosClientePos _svcComoElPos(int tiendaId) => ServiciosClientePos(
      buscar: (q) => ClienteService().getClientesSimple(q: q),
      crear: (datos) async {
        final r = await ClienteService().crearCliente({...datos, if (tiendaId > 0) 'tienda': tiendaId});
        return r['success'] == true
            ? (cliente: r['data'] as Cliente, error: null)
            : (cliente: null, error: r['error']?.toString() ?? 'No se pudo crear el cliente.');
      },
    );

Future<void> _fuentes() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  Future<ByteData> leer(String p) async => ByteData.sublistView(await File(p).readAsBytes());
  const archivos = {
    'Inter-Regular': r'C:\Windows\Fonts\segoeui.ttf', 'Inter-Medium': r'C:\Windows\Fonts\segoeui.ttf',
    'Inter-SemiBold': r'C:\Windows\Fonts\seguisb.ttf', 'Inter-Bold': r'C:\Windows\Fonts\segoeuib.ttf',
    'Inter-ExtraBold': r'C:\Windows\Fonts\segoeuib.ttf',
  };
  final manifiesto = jsonEncode({for (final k in archivos.keys) 'fonts/$k.ttf': ['fonts/$k.ttf']});
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMessageHandler('flutter/assets', (msg) async {
    final clave = utf8.decode(msg!.buffer.asUint8List(msg.offsetInBytes, msg.lengthInBytes));
    if (clave == 'AssetManifest.json') return ByteData.sublistView(utf8.encode(manifiesto));
    if (clave == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage({
        for (final k in archivos.keys) 'fonts/$k.ttf': [{'asset': 'fonts/$k.ttf'}],
      });
    }
    final m = RegExp(r'fonts/([\w-]+)\.ttf$').firstMatch(clave);
    if (m != null && archivos[m.group(1)] != null) return leer(archivos[m.group(1)]!);
    // Perfiles de impresora del paquete esc_pos_utils_plus.
    if (clave.startsWith('packages/esc_pos_utils_plus/')) {
      final cfg = jsonDecode(File('.dart_tool/package_config.json').readAsStringSync()) as Map;
      final raiz = (cfg['packages'] as List).cast<Map>().firstWhere((x) => x['name'] == 'esc_pos_utils_plus')['rootUri'];
      final f = File(Uri.parse('$raiz/lib/${clave.substring('packages/esc_pos_utils_plus/'.length)}').toFilePath());
      if (f.existsSync()) return leer(f.path);
    }
    return null;
  });
  for (final (fam, k) in [
    ('Inter_regular', 'Inter-Regular'), ('Inter_500', 'Inter-Medium'), ('Inter_600', 'Inter-SemiBold'),
    ('Inter_700', 'Inter-Bold'), ('Inter_800', 'Inter-ExtraBold'),
  ]) {
    if (File(archivos[k]!).existsSync()) await (FontLoader(fam)..addFont(leer(archivos[k]!))).load();
  }
  const iconos = r'C:\dev\flutter_windows_3.35.4-stable\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf';
  if (File(iconos).existsSync()) await (FontLoader('MaterialIcons')..addFont(leer(iconos))).load();
}

Future<void> _foto(WidgetTester t, String n) async {
  if (_shotDir.isEmpty) return;
  await t.pump(const Duration(milliseconds: 300));
  final ro = _marco.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final img = await ro.toImage(pixelRatio: 1);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_shotDir${Platform.pathSeparator}$n').writeAsBytes(png!.buffer.asUint8List());
  });
}

/// Monta una pantalla vacía con un botón que abre [abrir].

/// Dio responde fuera del reloj falso de las pruebas: deja correr la red.
Future<void> _red(WidgetTester t) async {
  for (var i = 0; i < 3; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await t.pump(const Duration(milliseconds: 350));
  }
  await t.pumpAndSettle();
}

class _Pos extends StatefulWidget {
  const _Pos();
  @override
  State<_Pos> createState() => _PosState();
}

class _PosState extends State<_Pos> {
  Cliente? cliente;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF5F7F8),
        body: Center(
          child: SizedBox(
            width: 420,
            child: FranjaClientePos(
              cliente: cliente,
              onAgregar: () async {
                final c = await elegirClientePos(context, _svcComoElPos(1));
                if (c != null) setState(() => cliente = c);
              },
              onQuitar: () => setState(() => cliente = null),
            ),
          ),
        ),
      );
}

Future<void> _llenar(WidgetTester t, {String ced = ''}) async {
  await t.tap(find.text('Agregar cliente'));
  await _red(t);
  await t.tap(find.byKey(const Key('cl_ir_crear')));
  await t.pumpAndSettle();
  await t.enterText(find.byKey(const Key('cl_nombre')), 'Ana');
  await t.pumpAndSettle();
  await t.enterText(find.byKey(const Key('cl_apellido')), 'Gómez');
  await t.pumpAndSettle();
  await t.enterText(find.byKey(const Key('cl_celular')), '315 000 0009');
  await _red(t);
  if (ced.isNotEmpty) {
    await t.enterText(find.byKey(const Key('cl_cedula')), ced);
    await t.pumpAndSettle();
  }
}

void main() {
  setUpAll(_fuentes);
  late _Servidor srv;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    srv = _Servidor();
    ApiClient.instance.httpClientAdapter = srv;
  });

  Future<void> montar(WidgetTester t) async {
    t.view.physicalSize = const Size(1366, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (_, h) => RepaintBoundary(key: _marco, child: h),
      home: const _Pos(),
    ));
    await t.pumpAndSettle();
  }

  testWidgets('sin cédula: el servidor recibe lo justo y el POS carga el cliente', (t) async {
    await montar(t);
    await _llenar(t);
    await t.tap(find.byKey(const Key('cl_crear')));
    await _red(t);

    final post = srv.pedidos.where((p) => p.$1 == 'POST').single;
    expect(post.$2, endsWith('/clientes/'));
    final body = post.$3 as Map;
    expect(body['nombre'], 'Ana');
    expect(body['apellido'], 'Gómez');
    expect(body['telefono'], '3150000009');
    expect(body['tienda'], 1);
    expect(body['activo'], true);
    expect(body.containsKey('cedula_nit'), isFalse);
    expect(body.containsKey('limite_credito'), isFalse);
    expect(body.containsKey('empresa'), isFalse);

    // Se cerró la ventana y la franja del POS muestra al cliente creado.
    expect(find.byType(ClientePosDialog), findsNothing);
    expect(find.text('Ana Gómez'), findsOneWidget);
    expect(find.textContaining('315 000 0009'), findsOneWidget);
    await _foto(t, 'e2e_franja.png');

    // Y la próxima vez se encuentra buscando el celular.
    final hallados = (await t.runAsync(() => ClienteService().getClientesSimple(q: '315 000 0009')))!;
    expect(hallados.single.nombreCompleto, 'Ana Gómez');
    expect(datosCliente(hallados.single), 'Sin cédula · 315 000 0009');
  });

  testWidgets('con cédula y crédito: se envían bien', (t) async {
    srv.respuestaCrear = {..._creadaAna, 'cedula_nit': '52000111', 'limite_credito': '200000.00'};
    await montar(t);
    await _llenar(t, ced: '52000111');
    await t.tap(find.byKey(const Key('cl_mas_datos')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('cl_credito')), '200000');
    await t.pumpAndSettle();
    expect(find.text('315 000 0009 · CC 52000111'), findsOneWidget);
    await t.tap(find.byKey(const Key('cl_crear')));
    await _red(t);
    final body = srv.pedidos.where((p) => p.$1 == 'POST').single.$3 as Map;
    expect(body['cedula_nit'], '52000111');
    expect(body['limite_credito'], 200000.0);
    expect(find.text('Ana Gómez'), findsOneWidget);
  });

  testWidgets('cédula repetida: el aviso del servidor sale y no se cierra', (t) async {
    srv.codigoCrear = 400;
    srv.respuestaCrear = {'cedula_nit': ['Ya existe un cliente con esta cédula/NIT en tu empresa.']};
    await montar(t);
    await _llenar(t, ced: '52000111');
    await t.tap(find.byKey(const Key('cl_crear')));
    await _red(t);
    expect(find.text('Ya existe un cliente con esta cédula/NIT en tu empresa.'), findsOneWidget);
    expect(find.byType(ClientePosDialog), findsOneWidget);
    // Lo escrito sigue ahí para corregir.
    expect(t.widget<TextField>(find.byKey(const Key('cl_celular'))).controller!.text, '315 000 0009');
  });

  testWidgets('servidor viejo (cédula obligatoria en inglés): sale en español', (t) async {
    srv.codigoCrear = 400;
    srv.respuestaCrear = {'cedula_nit': ['This field is required.']};
    await montar(t);
    await _llenar(t);
    await t.tap(find.byKey(const Key('cl_crear')));
    await _red(t);
    expect(find.text('Falta un dato obligatorio. Revisa el nombre y el celular.'), findsOneWidget);
  });
}
