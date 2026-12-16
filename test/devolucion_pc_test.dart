// Devolución en el computador, calendario de fechas pasadas y «Vaciar carrito».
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
import 'package:pos_multitienda_app/models/cuenta_bancaria.dart';
import 'package:pos_multitienda_app/models/producto.dart';
import 'package:pos_multitienda_app/models/venta_model.dart';
import 'package:pos_multitienda_app/screens/devoluciones/movil/devoluciones_reglas.dart';
import 'package:pos_multitienda_app/screens/devoluciones/movil/nueva_devolucion_movil.dart';
import 'package:pos_multitienda_app/screens/devoluciones/pc/nueva_devolucion_pc.dart';
import 'package:pos_multitienda_app/screens/pos/pc/vaciar_carrito_dialog.dart';
import 'package:pos_multitienda_app/screens/separados/calendario_sep.dart';
import 'package:pos_multitienda_app/services/devoluciones_service.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _marco = GlobalKey();
final _hoy = DateTime(2026, 12, 11, 15, 30);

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

VentaResumenModel _v(int id, String fac, String cliente, double total, DateTime f) =>
    VentaResumenModel(id: id, numeroFactura: fac, clienteNombre: cliente, total: total, estado: 'completada', createdAt: f);

ProductoDisponibleModel _pd(int id, String n, double precio, double vendida, {double ya = 0}) => ProductoDisponibleModel(
    productoId: id, productoNombre: n, precioUnitario: precio, cantidadVendida: vendida, yaDevuelta: ya,
    disponible: vendida - ya);

final _v1 = _v(1, 'F-000412', 'María Fernanda López', 59000, DateTime(2026, 12, 11, 14, 5));
final _v2 = _v(2, 'F-000411', 'Consumidor Final', 18000, DateTime(2026, 12, 11, 11, 40));
final _v3 = _v(3, 'F-000398', 'Marco Antonio Ruiz', 70000, DateTime(2026, 12, 4, 10, 15));

final _disp1 = VentaDisponibleModel(ventaId: 1, numeroFactura: 'F-000412', total: 59000, todosDevueltos: false,
    clienteNombre: 'María Fernanda López', clienteId: 1, productos: [
  _pd(100, 'Termo acero 500 ml', 35000, 1),
  _pd(101, 'Billetera cuero café', 12000, 2),
]);
final _disp3 = VentaDisponibleModel(ventaId: 3, numeroFactura: 'F-000398', total: 70000, todosDevueltos: false,
    clienteNombre: 'Marco Antonio Ruiz', aCredito: true, saldoPendiente: 20000, productos: [
  _pd(102, 'Morral impermeable', 70000, 1),
]);

final _gorra = Producto(id: 12, nombre: 'Gorra plana negra', precio: 18000, categoria: 'Accesorios', stockActual: 4, stockMinimo: 0);
final _reloj = Producto(id: 13, nombre: 'Reloj deportivo', precio: 52000, categoria: 'Accesorios', stockActual: 1, stockMinimo: 0);

const _cuentas = [
  CuentaBancaria(id: 1, nombre: 'Bancolombia', tipo: 'ahorros', tipoDisplay: 'Ahorros', numero: '***1234', activo: true, orden: 1),
  CuentaBancaria(id: 2, nombre: 'Nequi', tipo: 'nequi', tipoDisplay: 'Nequi', numero: '***9876', activo: true, orden: 2),
];

// Separado pagado: mismo id que la venta 1, a propósito.
final _sep1 = VentaResumenModel(id: 1, numeroFactura: 'SEP-000001', clienteNombre: 'Carolina Paz', total: 128000,
    estado: 'pagado', createdAt: DateTime(2026, 12, 11, 9, 20), separado: true);
final _dispSep = VentaDisponibleModel(ventaId: 1, numeroFactura: 'SEP-000001', total: 128000, todosDevueltos: false,
    clienteNombre: 'Carolina Paz', clienteId: 9, separado: true, productos: [
  _pd(200, 'Bolso tejido', 64000, 2),
]);

class _Srv {
  bool conSeparado = false;
  final dias = <DateTime>[];
  final pedidos = <PedidoDev>[];
  String? error;
  ServiciosNuevaDev get svc => ServiciosNuevaDev(
        ventasDelDia: (d) async {
          dias.add(d);
          if (d.day == 11) return [_v2, _v1, if (conSeparado) _sep1];
          if (d.day == 4) return [_v3];
          return [];
        },
        buscarFactura: (n) async => [_v1, _v2, _v3, _sep1].where((v) => v.numeroFactura.contains(n)).toList(),
        disponible: (v) async => v.separado ? (_dispSep, null) : switch (v.id) {
              1 => (_disp1, null),
              3 => (_disp3, null),
              _ => (VentaDisponibleModel(ventaId: 2, numeroFactura: 'F-000411', total: 18000, todosDevueltos: true,
                  productos: const []), null),
            },
        buscarProductos: (q) async => [_gorra, _reloj].where((p) => p.nombre.toLowerCase().contains(q.toLowerCase())).toList(),
        porCodigo: (c) async => c == '7701' ? [_gorra] : [],
        escanear: (_) async => null,
        registrar: (p) async {
          if (error != null) return error;
          pedidos.add(p);
          return null;
        },
      );
}

Future<bool?> _abrir(WidgetTester t, _Srv s, {ReglasDevolucion reglas = const ReglasDevolucion(), bool? caja = true,
    Size tam = const Size(1366, 900), Stream<String>? escaneos}) async {
  bool? res;
  await _montar(t, (ctx) async => res = await abrirNuevaDevolucionPc(ctx, servicios: s.svc, cuentas: _cuentas,
      cajaAbierta: caja, reglas: reglas, hoy: _hoy, escaneos: escaneos), tam: tam);
  return res;
}

Future<void> _tap(WidgetTester t, String k) async {
  await t.ensureVisible(find.byKey(Key(k)));
  await t.pumpAndSettle();
  await t.tap(find.byKey(Key(k)));
  await t.pumpAndSettle();
}

String _boton(WidgetTester t) {
  final f = find.descendant(of: find.byKey(const Key('dv_registrar')), matching: find.byType(Text));
  return t.widget<Text>(f.first).data ?? '';
}

bool _listo(WidgetTester t) => t.widget<FilledButton>(find.byKey(const Key('dv_registrar'))).onPressed != null;

void main() {
  setUpAll(_fuentes);

  testWidgets('la venta: lista del día, filtro, ya devuelta, otro día y todas las fechas', (t) async {
    final s = _Srv();
    await _abrir(t, s);
    expect(s.dias.single, DateTime(2026, 12, 11));
    expect(find.text('F-000412'), findsOneWidget);
    expect(find.text('2 ventas'), findsOneWidget);
    await _foto(t, 'dv_1_venta.png');

    // La que ya se devolvió completa avisa y queda marcada.
    await _tap(t, 'dv_venta_2');
    expect(find.text('La factura F-000411 ya se devolvió completa.'), findsOneWidget);
    expect(find.text('Ya se devolvió todo'), findsOneWidget);

    // Otro día con el calendario de fechas pasadas.
    await _tap(t, 'dv_otro_dia');
    expect(find.byType(CalendarioSep), findsOneWidget);
    expect(find.byKey(const Key('cal_atajo_hoy')), findsOneWidget);
    expect(t.widget<IconButton>(find.byKey(const Key('cal_adelante'))).onPressed, isNull, reason: 'no hay meses futuros');
    await _foto(t, 'dv_2_calendario_pasado.png');
    await t.tap(find.byKey(const Key('cal_dia_12_12')));
    await t.pumpAndSettle();
    expect(find.byType(CalendarioSep), findsOneWidget, reason: 'mañana no se puede');
    await t.tap(find.byKey(const Key('cal_dia_12_4')));
    await t.pumpAndSettle();
    expect(find.byType(CalendarioSep), findsNothing);
    expect(s.dias.last, DateTime(2026, 12, 4));
    expect(find.text('Vie 4 dic'), findsOneWidget, reason: 'el chip dice el día elegido');
    expect(find.text('F-000398'), findsOneWidget);

    // Lo escrito que no está en el día: buscar en todas las fechas.
    await t.enterText(find.byKey(const Key('dv_buscar_venta')), '412');
    await t.pumpAndSettle();
    expect(find.text('Ninguna venta de este día con «412».'), findsOneWidget);
    await _tap(t, 'dv_buscar_todas');
    expect(find.text('Devolución o cambio · F-000412'), findsOneWidget);
    await _tap(t, 'dv_otra_venta');
    expect(find.byKey(const Key('dv_buscar_venta')), findsOneWidget);
  });

  testWidgets('teclado y lector: flechas + Enter, y el ticket escaneado', (t) async {
    final s = _Srv();
    final scan = StreamController<String>.broadcast();
    addTearDown(scan.close);
    await _abrir(t, s, escaneos: scan.stream);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pump();
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(find.text('Devolución o cambio · F-000412'), findsOneWidget, reason: 'la más reciente va primero');
    await _tap(t, 'dv_otra_venta');
    scan.add('F-000398');
    await t.pumpAndSettle();
    expect(find.text('Devolución o cambio · F-000398'), findsOneWidget);
    // Un solo producto de una unidad: ya viene marcado, y era a crédito.
    expect(find.byKey(const Key('dv_aviso_deuda')), findsOneWidget);
  });

  testWidgets('devolución con plata y autorización: motivo, quién autoriza y contraseña', (t) async {
    final s = _Srv();
    await _abrir(t, s, reglas: const ReglasDevolucion(politicaPlata: 'autorizacion',
        autorizadores: [Autorizador(7, 'Laura Gómez', 'supervisor'), Autorizador(8, 'Andrés Paz', 'admin')]));
    await _tap(t, 'dv_venta_1');
    expect(_boton(t), 'Marca qué trae el cliente');
    await _tap(t, 'dv_mas_101');
    await _tap(t, 'dv_mas_101');
    expect(find.text('2'), findsWidgets);
    expect(t.widget<OutlinedButton>(find.byKey(const Key('dv_mas_101'))).onPressed, isNull, reason: 'no más de lo vendido');
    await _tap(t, 'dv_bien_101');
    expect(find.text('\$24.000'), findsWidgets);
    expect(_listo(t), isFalse);
    expect(_boton(t), 'Elige qué hacer con los \$24.000');
    await _tap(t, 'dv_destino_plata');
    expect(find.byKey(const Key('dv_autorizacion')), findsOneWidget);
    expect(find.text('PIDE AUTORIZACIÓN'), findsOneWidget);
    expect(_boton(t), 'Escribe por qué se devuelve la plata');
    await _tap(t, 'dv_motivo_0');
    expect(_boton(t), 'Elige quién autoriza');
    await _tap(t, 'dv_autoriza_7');
    expect(_boton(t), 'Falta la contraseña de quien autoriza');
    await t.enterText(find.byKey(const Key('dv_clave')), 'secreta');
    await t.pumpAndSettle();
    expect(_boton(t), 'Registrar devolución · entrega \$24.000');
    await _foto(t, 'dv_3_devolucion_autorizacion.png');
    await _tap(t, 'dv_registrar');
    final p = s.pedidos.single;
    expect(p.tipo, TipoOp.devolucion);
    expect(p.metodo, 'efectivo');
    expect(p.cuentaId, isNull);
    expect(p.detalles.single, containsPair('estado', 'bueno'));
    expect(p.detalles.single, containsPair('cantidad', 2.0));
    expect(p.autorizacion!.motivo, motivosPlata.first);
    expect(p.autorizacion!.autorizaId, 7);
    expect(p.autorizacion!.password, 'secreta');
    expect(find.byType(NuevaDevolucionPc), findsNothing, reason: 'se cierra al registrar');
  });

  testWidgets('devolución a bono: no sale plata ni pide autorización', (t) async {
    final s = _Srv();
    await _abrir(t, s, reglas: const ReglasDevolucion(politicaPlata: 'autorizacion'));
    await _tap(t, 'dv_venta_1');
    await _tap(t, 'dv_mas_100');
    await _tap(t, 'dv_destino_bono');
    expect(find.byKey(const Key('dv_autorizacion')), findsNothing);
    expect(find.text('No sale plata: queda en el bono'), findsOneWidget);
    await _tap(t, 'dv_imprimir_false');
    await _tap(t, 'dv_registrar');
    final p = s.pedidos.single;
    expect(p.metodo, 'saldo_favor');
    expect(p.autorizacion, isNull);
    expect(p.imprimir, isFalse);
    expect(p.detalles.single, containsPair('estado', 'danado'));
  });

  testWidgets('cambio que cobra: busca, entregó, vueltas y transferencia a una cuenta', (t) async {
    final s = _Srv();
    await _abrir(t, s);
    await _tap(t, 'dv_venta_1');
    await _tap(t, 'dv_mas_101');
    await _tap(t, 'dv_bien_101');
    await _tap(t, 'dv_tipo_cambio');
    expect(_boton(t), contains('Agrega lo que se lleva'));
    await t.enterText(find.byKey(const Key('dv_buscar_prod')), 'reloj');
    await t.pump(const Duration(milliseconds: 300));
    await t.pumpAndSettle();
    await _tap(t, 'dv_res_13');
    expect(find.byKey(const Key('dv_lleva_13')), findsOneWidget);
    expect(t.widget<Text>(find.byKey(const Key('dv_diferencia'))).data, '\$40.000');
    expect(t.widget<OutlinedButton>(find.byKey(const Key('dv_lleva_mas_13'))).onPressed, isNull, reason: 'solo queda 1');
    // Arranca con lo justo; con un billete de 50 mil, vueltas de 10 mil.
    expect(t.widget<Text>(find.byKey(const Key('dv_vueltas'))).data, '\$0');
    await _tap(t, 'dv_billete_50000');
    expect(t.widget<Text>(find.byKey(const Key('dv_vueltas'))).data, '\$10.000');
    expect(_boton(t), 'Hacer el cambio · cobra \$40.000');
    await _foto(t, 'dv_4_cambio_cobra.png');
    // Por transferencia hay que elegir la cuenta.
    await _tap(t, 'dv_metodo_transferencia');
    expect(_boton(t), '¿A qué cuenta? Elige una');
    await _tap(t, 'dv_cuenta_2');
    await _tap(t, 'dv_registrar');
    final p = s.pedidos.single;
    expect(p.tipo, TipoOp.cambio);
    expect(p.metodo, 'transferencia');
    expect(p.cuentaId, 2);
    expect(p.montoRecibido, 40000);
    expect(p.motivoCambio, 'gusto');
    expect(p.reemplazos.single, {'producto': 13, 'cantidad': 1.0});
    expect(p.destinoDiferencia, isNull);
  });

  testWidgets('separado pagado: sale en la lista del día y el cambio va marcado como separado', (t) async {
    final s = _Srv()..conSeparado = true;
    await _abrir(t, s);
    expect(find.text('2 ventas · 1 separado pagado'), findsOneWidget);
    expect(find.text('SEP-000001'), findsOneWidget);
    expect(find.text('Separado pagado'), findsOneWidget);
    await _foto(t, 'dv_sep_1_lista.png');
    await _tap(t, 'dv_sep_1');
    expect(find.textContaining('SEP-000001'), findsWidgets);
    expect(find.textContaining('separado pagado de \$128.000'), findsOneWidget);
    await _tap(t, 'dv_mas_200');
    await _tap(t, 'dv_bien_200');
    await _tap(t, 'dv_tipo_cambio');
    for (final (q, k) in [('reloj', 'dv_res_13'), ('gorra', 'dv_res_12')]) {
      await t.enterText(find.byKey(const Key('dv_buscar_prod')), q);
      await t.pump(const Duration(milliseconds: 300));
      await t.pumpAndSettle();
      await _tap(t, k);
    }
    expect(t.widget<Text>(find.byKey(const Key('dv_diferencia'))).data, '\$6.000');
    await _tap(t, 'dv_billete_10000');
    expect(t.widget<Text>(find.byKey(const Key('dv_vueltas'))).data, '\$4.000');
    await _foto(t, 'dv_sep_2_cambio.png');
    await _tap(t, 'dv_registrar');
    final p = s.pedidos.single;
    expect(p.separado, isTrue);
    expect(p.ventaId, 1);
    expect(p.tipo, TipoOp.cambio);
    expect(p.metodo, 'efectivo');
    expect(p.montoRecibido, 10000);
    expect(p.detalles.single['producto'], 200);
    expect(p.reemplazos.length, 2);
  });

  testWidgets('cambio por algo más barato: le sobra y elige bono; escaneo agrega', (t) async {
    final s = _Srv();
    final scan = StreamController<String>.broadcast();
    addTearDown(scan.close);
    await _abrir(t, s, escaneos: scan.stream);
    await _tap(t, 'dv_venta_1');
    await _tap(t, 'dv_mas_100');
    await _tap(t, 'dv_tipo_cambio');
    scan.add('7701');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('dv_lleva_12')), findsOneWidget);
    expect(find.text('Le sobran \$17.000: ¿qué hacemos?'.toUpperCase()), findsOneWidget);
    await _tap(t, 'dv_destino_bono');
    await _tap(t, 'dv_registrar');
    final p = s.pedidos.single;
    expect(p.destinoDiferencia, 'bono');
    expect(p.metodo, isNull);
    expect(p.motivoCambio, 'averia');
  });

  testWidgets('tienda solo de cambios y sin caja; venta a crédito; error del servidor', (t) async {
    final s = _Srv()..error = 'El servidor no respondió.';
    await _abrir(t, s, caja: false,
        reglas: const ReglasDevolucion(politicaPlata: 'no', favorEnBono: false, favorEnPlata: false));
    await _tap(t, 'dv_venta_1');
    expect(find.text('En esta tienda no se devuelve plata ni se deja saldo a favor: solo cambios.'), findsOneWidget);
    await _tap(t, 'dv_mas_100');
    await t.enterText(find.byKey(const Key('dv_buscar_prod')), 'gorra');
    await t.pump(const Duration(milliseconds: 300));
    await t.pumpAndSettle();
    await _tap(t, 'dv_res_12');
    expect(find.byKey(const Key('dv_aviso_igual')), findsOneWidget);
    expect(_listo(t), isFalse);
    await t.enterText(find.byKey(const Key('dv_buscar_prod')), 'reloj');
    await t.pump(const Duration(milliseconds: 300));
    await t.pumpAndSettle();
    await _tap(t, 'dv_res_13');
    // Cobra 35.000 y no hay caja: arranca en transferencia, efectivo bloqueado.
    expect(find.text('No hay caja abierta: el efectivo no se puede usar.'), findsOneWidget);
    await _tap(t, 'dv_metodo_efectivo');
    expect(find.text('Hacer el cambio · cobra \$35.000').evaluate().isEmpty, isTrue);
    await _tap(t, 'dv_cuenta_1');
    expect(_boton(t), 'Hacer el cambio · cobra \$35.000');
    await _tap(t, 'dv_registrar');
    expect(find.text('El servidor no respondió.'), findsOneWidget);
    expect(find.byType(NuevaDevolucionPc), findsOneWidget);
  });

  testWidgets('venta a crédito: abona a la deuda; pantalla angosta en una columna', (t) async {
    final s = _Srv();
    await _abrir(t, s, tam: const Size(800, 900));
    await _tap(t, 'dv_otro_dia');
    await t.tap(find.byKey(const Key('cal_dia_12_4')));
    await t.pumpAndSettle();
    await _tap(t, 'dv_venta_3');
    expect(find.byKey(const Key('dv_aviso_deuda')), findsOneWidget);
    expect(find.textContaining('20.000 se abonan a lo que debe'), findsOneWidget);
    await _tap(t, 'dv_destino_plata');
    expect(_boton(t), 'Registrar devolución · entrega \$50.000');
    await _foto(t, 'dv_5_credito_angosta.png');
    expect(t.takeException(), isNull);
  });

  testWidgets('vaciar carrito: lista corta, total y dejar en espera', (t) async {
    AccionVaciar? r = AccionVaciar.vaciar;
    await _montar(t, (ctx) async => r = await confirmarVaciarCarrito(ctx, total: 112000, cliente: 'María López', lineas: const [
          LineaVaciar(nombre: 'Termo acero 500 ml', cantidad: 1, subtotal: 35000),
          LineaVaciar(nombre: 'Billetera cuero café', cantidad: 2, subtotal: 24000),
          LineaVaciar(nombre: 'Gorra plana negra', cantidad: 1, subtotal: 18000),
          LineaVaciar(nombre: 'Morral impermeable', cantidad: 1, subtotal: 35000),
        ]));
    expect(find.text('¿Vaciar el carrito?'), findsOneWidget);
    expect(find.text('y 1 producto más'), findsOneWidget);
    expect(find.text('5 unidades · María López'), findsOneWidget);
    expect(find.text('Morral impermeable'), findsNothing);
    await _foto(t, 'vc_1_vaciar.png');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(r, isNull, reason: 'Esc cancela');
    await t.tap(find.byKey(const Key('abrir')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('vc_espera')));
    await t.pumpAndSettle();
    expect(r, AccionVaciar.espera);
  });
}
