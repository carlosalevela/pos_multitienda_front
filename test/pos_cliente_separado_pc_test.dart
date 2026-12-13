// POS del computador: elegir/crear cliente, nuevo separado y calendario.
//
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pos_multitienda_app/models/cliente.dart';
import 'package:pos_multitienda_app/models/cuenta_bancaria.dart';
import 'package:pos_multitienda_app/models/item_carrito.dart';
import 'package:pos_multitienda_app/models/producto.dart';
import 'package:pos_multitienda_app/screens/pos/pc/cliente_pos_dialog.dart';
import 'package:pos_multitienda_app/models/separado.dart';
import 'package:pos_multitienda_app/screens/pos/pc/cliente_pos_reglas.dart';
import 'package:pos_multitienda_app/screens/pos/pc/franja_cliente_pos.dart';
import 'package:pos_multitienda_app/services/thermal_printer_service.dart';
import 'package:pos_multitienda_app/screens/separados/calendario_sep.dart';
import 'package:pos_multitienda_app/screens/separados/pc/nuevo_separado_pc.dart';
import 'package:pos_multitienda_app/screens/separados/recibo_separado.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _marco = GlobalKey();
final _hoy = DateTime(2026, 12, 11);

Cliente _c(int id, String nombre, String apellido, String tel,
        {String? ced, int seps = 0, double credito = 0, String? tier}) =>
    Cliente.fromJson({
      'id': id, 'nombre': nombre, 'apellido': apellido, 'telefono': tel, 'cedula_nit': ced,
      if (tier != null) 'tier_info': {'id': 1, 'nombre': tier, 'descuento_pct': 0, 'color_hex': '#006C49'},
      'saldos': {'separados': seps * 10000.0, 'separados_activos': seps, 'proximo_vencimiento': null,
        'credito': credito, 'total': seps * 10000.0 + credito},
    });

final _maria = _c(1, 'María Fernanda', 'López', '573000000001', ced: '1085000111', seps: 1);
final _marco_ = _c(2, 'Marco Antonio', 'Ruiz', '573100000002', ced: '37000222', credito: 45000);
final _marisol = _c(3, 'Marisol', 'Cabrera', '573200000003', tier: 'Cliente frecuente');

Producto _p(int id, String nombre, double precio, double stock, {double minimo = 0, String cat = 'Accesorios'}) =>
    Producto(id: id, nombre: nombre, precio: precio, categoria: cat, stockActual: stock, stockMinimo: minimo);

final _billetera = _p(10, 'Billetera cuero café', 12000, 6);
final _termo = _p(11, 'Termo acero 500 ml', 35000, 2, minimo: 3, cat: 'Hogar');
final _gorra = _p(12, 'Gorra plana negra', 18000, 0);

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
Future<void> _montar(WidgetTester t, Future<void> Function(BuildContext) abrir, {Size tam = const Size(1366, 900)}) async {
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: (_, h) => RepaintBoundary(key: _marco, child: h),
    home: Scaffold(
      backgroundColor: const Color(0xFFF5F7F8),
      body: Builder(builder: (ctx) => Center(
          child: FilledButton(key: const Key('abrir'), onPressed: () => abrir(ctx), child: const Text('Abrir')))),
    ),
  ));
  await t.tap(find.byKey(const Key('abrir')));
  await t.pumpAndSettle();
}

class _Clientes {
  final busquedas = <String>[];
  final creados = <Map<String, dynamic>>[];
  String? errorCrear;
  ServiciosClientePos get svc => ServiciosClientePos(
        buscar: (q) async {
          busquedas.add(q);
          if (q.isEmpty) return [_marco_, _maria, _marisol];
          final n = q.toLowerCase().replaceAll('í', 'i');
          return [_maria, _marco_, _marisol].where((c) {
            final t = '${c.nombreCompleto} ${c.cedulaNit ?? ''} ${c.telefono}'.toLowerCase().replaceAll('í', 'i');
            return n.split(' ').every(t.contains);
          }).toList();
        },
        crear: (d) async {
          if (errorCrear != null) return (cliente: null, error: errorCrear);
          creados.add(d);
          return (cliente: _c(99, d['nombre'] as String, d['apellido'] as String, d['telefono'] as String), error: null);
        },
      );
}

void main() {
  setUpAll(_fuentes);

  group('reglas', () {
    test('etiquetas y datos del cliente', () {
      expect(etiquetasCliente(_maria).map((e) => e.texto), ['1 separado abierto']);
      expect(etiquetasCliente(_marco_).map((e) => e.texto), ['Debe \$45.000']);
      expect(etiquetasCliente(_marisol).map((e) => e.texto), ['Cliente frecuente']);
      expect(datosCliente(_maria), 'CC 1085000111 · 300 000 0001');
      expect(datosCliente(_marisol), 'Sin cédula · 320 000 0003');
    });

    test('lo buscado arranca el cliente nuevo', () {
      expect(inicioClienteNuevo('maría lópez'), (nombre: 'María López', celular: ''));
      expect(inicioClienteNuevo('310 000 0002'), (nombre: '', celular: '3100000002'));
      expect(inicioClienteNuevo('1085'), (nombre: '', celular: ''));
      expect(problemaClienteNuevo('', '3100000002'), 'Falta el nombre');
      expect(problemaClienteNuevo('Ana', ''), 'Falta el celular');
      expect(problemaClienteNuevo('Ana', '12345'), startsWith('El celular debe'));
      expect(problemaClienteNuevo('Ana', '573100000002'), isNull);
      expect(duenoDelCelular('310 000 0002', [_maria, _marco_])?.id, 2);
    });

    test('qué falta para separar', () {
      String? f(List<ItemCarrito> l, {double abono = 0, String metodo = 'efectivo', bool? caja, bool cuenta = false}) =>
          problemaSepPc(lineas: l, fecha: _hoy.add(const Duration(days: 30)), hoy: _hoy, abono: abono,
              metodo: metodo, cajaAbierta: caja, faltaCuenta: cuenta);
      expect(f([]), 'Agrega al menos un producto');
      expect(f([ItemCarrito(producto: _gorra)]), 'Gorra plana negra no tiene stock');
      expect(f([ItemCarrito(producto: _termo, cantidad: 3)]), 'De Termo acero 500 ml solo quedan 2');
      expect(f([ItemCarrito(producto: _termo)]), 'Falta el abono inicial');
      expect(f([ItemCarrito(producto: _termo)], abono: 40000), startsWith('El abono no puede pasar del total'));
      expect(f([ItemCarrito(producto: _termo)], abono: 10000, caja: false), startsWith('No hay caja abierta'));
      expect(f([ItemCarrito(producto: _termo)], abono: 10000, metodo: 'transferencia', cuenta: true),
          '¿A qué cuenta entró? Elige una');
      expect(f([ItemCarrito(producto: _termo)], abono: 10000), isNull);
      expect(enCuantosDias(DateTime(2026, 12, 18), _hoy), 'en 7 días');
      expect(enCuantosDias(DateTime(2026, 12, 12), _hoy), 'mañana');
    });
  });

  test('recibo térmico: copia del cliente y del comercio', () async {
    final sep = Separado.fromJson({
      'id': 42, 'tienda': 1, 'tienda_nombre': 'Tienda Centro', 'cliente': 1, 'cliente_nombre': 'Sebastian Ortiz',
      'cliente_cedula_nit': '1085626040', 'cliente_telefono': '573000000001', 'empleado_nombre': 'Empleado Uno',
      'total': 12000, 'abono_acumulado': 5000, 'saldo_pendiente': 7000, 'fecha_limite': '2026-12-26',
      'estado': 'activo', 'created_at': '2026-12-11T10:24:00',
      'detalles': [{'id': 1, 'producto': 10, 'producto_nombre': 'Billetera', 'cantidad': 1, 'precio_unitario': 12000, 'subtotal': 12000}],
      'abonos': [{'id': 1, 'separado': 42, 'monto': 5000, 'metodo_pago': 'efectivo', 'created_at': '2026-12-11T10:24:00'}],
    });
    Future<String> texto(String? copia) async =>
        latin1.decode(await ThermalPrinterService.buildSeparadoRecibo(sep, empresaNombre: 'Tienda Centro', copia: copia),
            allowInvalid: true);
    final cliente = await texto('cliente');
    final comercio = await texto('comercio');
    final siempre = await texto(null);
    expect(cliente, contains('COPIA CLIENTE'));
    expect(cliente, contains('Recoja y pague antes del'));
    expect(cliente, contains('Conserve este comprobante'));
    expect(cliente, isNot(contains('Firma del cliente')));
    expect(comercio, contains('COPIA COMERCIO'));
    expect(comercio, contains('Cel: 300 000 0001'));
    expect(comercio, contains('Firma del cliente'));
    expect(comercio, contains('Acepto la fecha limite de este separado'));
    expect(comercio, isNot(contains('Conserve este comprobante')));
    expect(siempre, isNot(contains('COPIA')), reason: 'las reimpresiones quedan como antes');
  });

  testWidgets('franja del cliente en el carrito', (t) async {
    expect(nombreBonito('SEBASTIAN ORTIZ'), 'Sebastian Ortiz');
    expect(nombreBonito('María López'), 'María López');
    var agregar = 0, quitar = 0;
    Cliente? cliente;
    late StateSetter refrescar;
    t.view.physicalSize = const Size(900, 500);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (_, h) => RepaintBoundary(key: _marco, child: h),
      home: Scaffold(backgroundColor: const Color(0xFFF5F7F8), body: Center(child: SizedBox(width: 430,
        child: StatefulBuilder(builder: (_, set) {
          refrescar = set;
          return Container(color: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14),
            child: FranjaClientePos(cliente: cliente, separados: cliente == null ? 0 : 1,
                onAgregar: () => agregar++, onQuitar: () => quitar++));
        })))),
    ));
    expect(find.text('Agregar cliente'), findsOneWidget);
    await t.tap(find.byKey(const Key('pos_cliente')));
    expect(agregar, 1);
    refrescar(() => cliente = _c(7, 'SEBASTIAN', 'ORTIZ', '573000000001', credito: 45000, tier: 'Oro'));
    await t.pumpAndSettle();
    expect(find.text('Sebastian Ortiz'), findsOneWidget);
    expect(find.text('1 separado abierto'), findsOneWidget);
    expect(find.text('Debe \$45.000'), findsOneWidget);
    expect(find.text('300 000 0001'), findsOneWidget);
    await _foto(t, 'franja_cliente.png');
    await t.tap(find.byKey(const Key('pos_cambiar_cliente')));
    await t.tap(find.byKey(const Key('pos_quitar_cliente')));
    expect((agregar, quitar), (2, 1));
  });

  testWidgets('elegir cliente: recientes, buscar, teclado y Enter', (t) async {
    final s = _Clientes();
    Cliente? elegido;
    await _montar(t, (ctx) async => elegido = await elegirClientePos(ctx, s.svc));
    expect(s.busquedas, ['']);
    expect(find.text('Últimos clientes atendidos'), findsOneWidget);
    expect(find.text('Debe \$45.000'), findsOneWidget);
    expect(find.text('1 separado abierto'), findsOneWidget);
    expect(find.text('Elegir a Marco'), findsOneWidget);

    await t.enterText(find.byKey(const Key('cl_buscar')), 'mar');
    await t.pump(const Duration(milliseconds: 300));
    await t.pumpAndSettle();
    expect(find.text('3 clientes con «mar»'), findsOneWidget);
    await _foto(t, 'cl_1_buscar.png');

    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pumpAndSettle();
    expect(find.text('Elegir a Marco'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pumpAndSettle();
    expect(find.text('Elegir a María'), findsOneWidget);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(elegido?.id, 1);
    expect(find.byType(ClientePosDialog), findsNothing);
  });

  testWidgets('crear cliente: llega lo buscado, avisa celular repetido y crea', (t) async {
    final s = _Clientes();
    Cliente? elegido;
    await _montar(t, (ctx) async => elegido = await elegirClientePos(ctx, s.svc));
    await t.enterText(find.byKey(const Key('cl_buscar')), 'ana gómez');
    await t.pump(const Duration(milliseconds: 300));
    await t.pumpAndSettle();
    expect(find.text('Nadie con «ana gómez»'), findsOneWidget);
    await t.tap(find.byKey(const Key('cl_ir_crear')));
    await t.pumpAndSettle();
    expect(find.text('Cliente nuevo'), findsOneWidget);
    expect(t.widget<TextField>(find.byKey(const Key('cl_nombre'))).controller!.text, 'Ana Gómez');
    expect(find.text('Falta el celular'), findsOneWidget);

    // Un celular que ya tiene Marco.
    await t.enterText(find.byKey(const Key('cl_celular')), '3100000002');
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('cl_aviso_dueno')), findsOneWidget);
    expect(find.text('Cambia el celular o elige a Marco'), findsOneWidget);
    await _foto(t, 'cl_2_repetido.png');

    await t.tap(find.byKey(const Key('cl_celular')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('cl_celular')), '315 000 0009');
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('cl_aviso_dueno')), findsNothing);
    await t.tap(find.byKey(const Key('cl_mas_datos')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('cl_cedula')), '52000111');
    await t.pumpAndSettle();
    await _foto(t, 'cl_3_nuevo.png');

    s.errorCrear = 'Ya existe un cliente con esa cédula.';
    await t.tap(find.byKey(const Key('cl_crear')));
    await t.pumpAndSettle();
    expect(find.text('Ya existe un cliente con esa cédula.'), findsOneWidget);

    s.errorCrear = null;
    await t.tap(find.byKey(const Key('cl_crear')));
    await t.pumpAndSettle();
    expect(s.creados.single['nombre'], 'Ana Gómez');
    expect(s.creados.single['telefono'], '3150000009');
    expect(s.creados.single['cedula_nit'], '52000111');
    expect(s.creados.single.containsKey('limite_credito'), isFalse);
    expect(elegido?.id, 99);
  });

  testWidgets('crear cliente sin cédula: tips, «Así queda» y lo que se envía', (t) async {
    final s = _Clientes();
    Cliente? elegido;
    await _montar(t, (ctx) async => elegido = await elegirClientePos(ctx, s.svc));
    await t.tap(find.byKey(const Key('cl_ir_crear')));
    await t.pumpAndSettle();
    // Computador: panel de tips al lado; el tip del nombre debajo del campo.
    expect(find.byKey(const Key('cl_panel_tips')), findsOneWidget);
    expect(find.textContaining('¿A nombre de quién lo dejo?'), findsOneWidget);
    expect(find.text('Escribe el nombre y el celular para crearlo'), findsOneWidget);
    expect(find.text('Falta el nombre'), findsOneWidget);

    await t.enterText(find.byKey(const Key('cl_nombre')), 'Ana');
    await t.enterText(find.byKey(const Key('cl_apellido')), 'Gómez');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('cl_celular')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('cl_celular')), '315 000 0009');
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('cl_tip_celular')), findsOneWidget);
    // La cédula se ve sin abrir nada y dice que es opcional.
    await t.tap(find.byKey(const Key('cl_cedula')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('cl_tip_cedula')), findsOneWidget);
    expect(find.byKey(const Key('cl_tip_celular')), findsNothing);
    expect(find.text('Ana Gómez'), findsOneWidget);
    expect(find.text('315 000 0009 · Sin cédula'), findsOneWidget);
    expect(find.text('Crear y elegir'), findsOneWidget);
    await _foto(t, 'cl_4_sin_cedula.png');

    // El servidor viejo pedía la cédula en inglés: se muestra en español.
    s.errorCrear = 'This field is required.';
    await t.tap(find.byKey(const Key('cl_crear')));
    await t.pumpAndSettle();
    expect(find.text('Falta un dato obligatorio. Revisa el nombre y el celular.'), findsOneWidget);

    s.errorCrear = null;
    await t.tap(find.byKey(const Key('cl_crear')));
    await t.pumpAndSettle();
    final d = s.creados.single;
    expect(d['nombre'], 'Ana');
    expect(d['apellido'], 'Gómez');
    expect(d['telefono'], '3150000009');
    expect(d.containsKey('cedula_nit'), isFalse);
    expect(elegido?.id, 99);
  });

  testWidgets('crear cliente en pantalla angosta: sin panel, con el tip del campo', (t) async {
    final s = _Clientes();
    await _montar(t, (ctx) async => elegirClientePos(ctx, s.svc), tam: const Size(420, 860));
    expect(t.takeException(), isNull); // la lista de buscar cabe en el celular
    await t.tap(find.byKey(const Key('cl_ir_crear')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('cl_panel_tips')), findsNothing);
    expect(find.textContaining('¿A nombre de quién lo dejo?'), findsOneWidget);
    await t.enterText(find.byKey(const Key('cl_nombre')), 'Ana');
    await t.tap(find.byKey(const Key('cl_cedula')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('cl_tip_cedula')), findsOneWidget);
    expect(t.takeException(), isNull);
    await _foto(t, 'cl_5_angosta.png');
  });

  test('errores del servidor en palabras del cajero', () {
    expect(errorClienteLegible(null), startsWith('No se pudo crear el cliente'));
    expect(errorClienteLegible('This field is required.'), 'Falta un dato obligatorio. Revisa el nombre y el celular.');
    expect(errorClienteLegible('Ya existe un cliente con esta cédula/NIT en tu empresa.'),
        'Ya existe un cliente con esta cédula/NIT en tu empresa.');
  });

  testWidgets('crear cliente: «Elegir a Marco» desde el aviso', (t) async {
    final s = _Clientes();
    Cliente? elegido;
    await _montar(t, (ctx) async => elegido = await elegirClientePos(ctx, s.svc));
    await t.enterText(find.byKey(const Key('cl_buscar')), '310 000 0002');
    await t.pump(const Duration(milliseconds: 300));
    await t.pumpAndSettle();
    // Marco sale en la búsqueda por celular; igual se prueba el camino de crear.
    await t.tap(find.byKey(const Key('cl_ir_crear')));
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(find.byKey(const Key('cl_celular'))).controller!.text, '3100000002');
    expect(find.byKey(const Key('cl_aviso_dueno')), findsOneWidget);
    await t.tap(find.byKey(const Key('cl_elegir_dueno')));
    await t.pumpAndSettle();
    expect(elegido?.id, 2);
  });

  testWidgets('nuevo separado: productos, plazo, abono, cuenta y crear', (t) async {
    final escaneos = StreamController<String>.broadcast();
    addTearDown(escaneos.close);
    PedidoSepPc? pedido;
    var ok = false;
    String? errorCrear = 'Sin conexión con el servidor.';
    final cuentas = [
      CuentaBancaria.fromJson({'id': 5, 'nombre': 'Bancolombia', 'tipo': 'ahorros', 'tipo_display': 'Ahorros', 'numero': '', 'activo': true, 'orden': 0}),
      CuentaBancaria.fromJson({'id': 6, 'nombre': 'Nequi', 'tipo': 'nequi', 'tipo_display': 'Nequi', 'numero': '', 'activo': true, 'orden': 1}),
    ];
    final carrito = [ItemCarrito(producto: _billetera), ItemCarrito(producto: _termo, cantidad: 2)];
    await _montar(t, (ctx) async {
      ok = await abrirNuevoSeparadoPc(ctx, cliente: _maria, carrito: carrito, cuentas: cuentas, cajaAbierta: true,
          escaneos: escaneos.stream, hoy: _hoy,
          servicios: ServiciosSepPc(
            buscarProductos: (q) async => [_billetera, _termo, _gorra]
                .where((p) => p.nombre.toLowerCase().contains(q.toLowerCase())).toList(),
            porCodigo: (c) async => c == '770100' ? [_billetera] : [],
            cambiarCliente: (_) async => _marco_,
            crear: (p) async {
              pedido = p;
              return errorCrear;
            },
          ));
    });
    expect(find.byKey(const Key('sp_linea_10')), findsOneWidget);
    expect(find.byKey(const Key('sp_linea_11')), findsOneWidget);
    expect(t.widget<Text>(find.byKey(const Key('sp_total'))).data, '\$82.000');
    expect(find.text('Falta el abono inicial'), findsOneWidget);
    expect(find.textContaining('domingo 10 de enero'), findsOneWidget, reason: '30 días por defecto');
    expect(find.textContaining('quedan 2', findRichText: true), findsOneWidget);

    // Stock: el termo ya está en 2 de 2.
    expect(t.widget<OutlinedButton>(find.byKey(const Key('sp_mas_11'))).onPressed, isNull);
    // Escanear la billetera la suma.
    escaneos.add('770100');
    await t.pumpAndSettle();
    expect(t.widget<Text>(find.byKey(const Key('sp_cant_10'))).data, '2');
    escaneos.add('000');
    await t.pumpAndSettle();
    expect(find.text('Ningún producto con el código «000».'), findsOneWidget);
    await t.tap(find.byKey(const Key('sp_menos_10')));
    await t.pumpAndSettle();

    // Buscar uno sin stock: no se puede agregar.
    await t.enterText(find.byKey(const Key('sp_buscar')), 'gorra');
    await t.pump(const Duration(milliseconds: 300));
    await t.pumpAndSettle();
    expect(find.text('Sin stock'), findsOneWidget);
    await t.tap(find.byKey(const Key('sp_res_12')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('sp_linea_12')), findsNothing);
    await t.enterText(find.byKey(const Key('sp_buscar')), '');
    await t.pumpAndSettle();

    // Plazo y abono.
    await t.tap(find.byKey(const Key('sp_plazo_15')));
    await t.pumpAndSettle();
    expect(find.textContaining('sábado 26 de diciembre'), findsOneWidget);
    await t.tap(find.byKey(const Key('sp_abono_16400')));
    await t.pumpAndSettle();
    expect(find.text('Separar · abona \$16.400'), findsOneWidget);
    await t.enterText(find.byKey(const Key('sp_abono')), '20000');
    await t.pumpAndSettle();
    expect(t.widget<Text>(find.byKey(const Key('sp_queda'))).data, '\$62.000');
    await t.tap(find.byKey(const Key('sp_copias_clienteYComercio')));
    await t.pumpAndSettle();
    await _foto(t, 'sp_1_listo.png');

    // Transferencia con dos cuentas: pide cuál.
    await t.tap(find.byKey(const Key('sp_metodo_transferencia')));
    await t.pumpAndSettle();
    expect(find.text('¿A qué cuenta entró? Elige una'), findsOneWidget);
    await t.tap(find.byKey(const Key('sp_cuenta_6')));
    await t.pumpAndSettle();

    // Cambiar cliente.
    await t.tap(find.byKey(const Key('sp_cambiar_cliente')));
    await t.pumpAndSettle();
    expect(t.widget<Text>(find.byKey(const Key('sp_cliente'))).data, 'Marco Antonio Ruiz');

    // Error del servidor: se queda abierto y lo muestra.
    await t.tap(find.byKey(const Key('sp_separar')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('sp_error')), findsOneWidget);
    expect(ok, isFalse);

    errorCrear = null;
    await t.tap(find.byKey(const Key('sp_copias_clienteYComercio')));
    await t.tap(find.byKey(const Key('sp_separar')));
    await t.pumpAndSettle();
    expect(ok, isTrue);
    final d = pedido!.datos(3);
    expect(d['cliente'], 2);
    expect(d['fecha_limite'], '2026-12-26');
    expect(d['abono_inicial'], 20000);
    expect(d['metodo_pago'], 'transferencia');
    expect(d['cuenta_destino'], 6);
    expect(pedido!.copias, CopiasSep.clienteYComercio);
    expect((d['detalles'] as List).map((x) => (x['producto'], x['cantidad'], x['precio_unitario'])),
        [(10, 1, 12000.0), (11, 2, 35000.0)]);
    expect(carrito.first.cantidad, 1, reason: 'el carrito del POS no se toca');
  });

  testWidgets('nuevo separado: otra fecha con el calendario verde', (t) async {
    await _montar(t, (ctx) => abrirNuevoSeparadoPc(ctx, cliente: _maria, carrito: [ItemCarrito(producto: _billetera)],
        cajaAbierta: false, hoy: _hoy,
        servicios: ServiciosSepPc(buscarProductos: (_) async => [], porCodigo: (_) async => [],
            cambiarCliente: (_) async => null, crear: (_) async => null)));
    // Sin caja: arranca en transferencia y el efectivo queda bloqueado.
    expect(find.text('No hay caja abierta: el efectivo no se puede recibir.'), findsOneWidget);
    await t.tap(find.byKey(const Key('sp_otra_fecha')));
    await t.pumpAndSettle();
    expect(find.byType(CalendarioSep), findsOneWidget);
    expect(find.text('Enero 2027'), findsOneWidget, reason: 'abre en el mes de la fecha elegida');
    await t.tap(find.byKey(const Key('cal_atras')));
    await t.pumpAndSettle();
    expect(find.text('Diciembre 2026'), findsOneWidget);
    expect(t.widget<IconButton>(find.byKey(const Key('cal_atras'))).onPressed, isNull, reason: 'no hay meses pasados');
    await _foto(t, 'sp_2_calendario.png');
    // Un día pasado no hace nada.
    await t.tap(find.byKey(const Key('cal_dia_12_9')));
    await t.pumpAndSettle();
    expect(find.byType(CalendarioSep), findsOneWidget);
    await t.tap(find.byKey(const Key('cal_dia_12_18')));
    await t.pumpAndSettle();
    expect(find.byType(CalendarioSep), findsNothing, reason: 'un clic y se cierra');
    expect(find.textContaining('viernes 18 de diciembre'), findsOneWidget);
    expect(find.textContaining('en 7 días'), findsOneWidget);
  });

  testWidgets('nuevo separado en pantalla angosta: una sola columna', (t) async {
    await _montar(t, (ctx) => abrirNuevoSeparadoPc(ctx, cliente: _maria, carrito: [ItemCarrito(producto: _billetera)],
        hoy: _hoy,
        servicios: ServiciosSepPc(buscarProductos: (_) async => [], porCodigo: (_) async => [],
            cambiarCliente: (_) async => null, crear: (_) async => null)), tam: const Size(760, 900));
    expect(t.takeException(), isNull);
    expect(find.byKey(const Key('sp_abono')), findsOneWidget);
    await _foto(t, 'sp_3_angosta.png');
  });
}
