// La barra de abajo del computador (tipo Mac): íconos propios, crecen al pasar
// el mouse y dicen el nombre; «Más» abre el panel con todos los módulos.
//
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pos_multitienda_app/core/api_client.dart';
import 'package:pos_multitienda_app/providers/auth_provider.dart';
import 'package:pos_multitienda_app/providers/pos_provider.dart';
import 'package:pos_multitienda_app/providers/inventario_provider.dart';
import 'package:pos_multitienda_app/providers/reportes_provider.dart';
import 'package:pos_multitienda_app/providers/caja_provider.dart';
import 'package:pos_multitienda_app/providers/contabilidad_provider.dart';
import 'package:pos_multitienda_app/providers/tienda_provider.dart';
import 'package:pos_multitienda_app/providers/cliente_provider.dart';
import 'package:pos_multitienda_app/providers/proveedores_provider.dart';
import 'package:pos_multitienda_app/providers/devoluciones_provider.dart';
import 'package:pos_multitienda_app/providers/empresa_provider.dart';
import 'package:pos_multitienda_app/providers/config_provider.dart';
import 'package:pos_multitienda_app/providers/notificaciones_provider.dart';
import 'package:pos_multitienda_app/screens/admin_inicio/admin_dashboard.dart';
import 'package:pos_multitienda_app/screens/admin_inicio/dock_escritorio.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');

/// Respuesta de ejemplo del inicio (la misma forma que manda el servidor).
Map<String, dynamic> datosInicio() {
  final ahora = DateTime.now();
  String hace(int min) => ahora.subtract(Duration(minutes: min)).toIso8601String();
  return {
    'kpis': {
      'ventas_hoy': 1850000, 'ventas_hoy_variacion_pct': 12.5, 'inventario_bajo_sku': 4,
      'alertas_criticas': 1, 'balance_mensual': 23400000, 'compras_pendientes': 2,
      'ventas_ayer': 1644000, 'ventas_mes': 31200000, 'gastos_mes': 7800000,
    },
    'periodo': 'mensual',
    'ventas_por_tienda': [
      {'tienda_id': 1, 'nombre': 'Consentida 27', 'total': 14600000},
      {'tienda_id': 2, 'nombre': 'Centro', 'total': 10650000},
      {'tienda_id': 3, 'nombre': 'Norte', 'total': 5950000},
    ],
    'desempeno_tiendas': [
      {'tienda_id': 1, 'nombre': 'Consentida 27', 'cajas_activas': 1},
      {'tienda_id': 2, 'nombre': 'Centro', 'cajas_activas': 1},
      {'tienda_id': 3, 'nombre': 'Norte', 'cajas_activas': 0},
      {'tienda_id': 4, 'nombre': 'Outlet Sur', 'cajas_activas': 0},
    ],
    'metodos_pago': [
      {'metodo': 'efectivo', 'total': 14352000, 'count': 120},
      {'metodo': 'tarjeta', 'total': 7488000, 'count': 40},
      {'metodo': 'transferencia', 'total': 6864000, 'count': 33},
      {'metodo': 'credito', 'total': 2496000, 'count': 9},
    ],
    'transacciones_recientes': [
      {'tipo': 'venta', 'numero': 'V-00418', 'tienda': 'Consentida 27', 'monto': 186000, 'created_at': hace(4)},
      {'tipo': 'venta', 'numero': 'V-00417', 'tienda': 'Centro', 'monto': 92500, 'created_at': hace(12)},
      {'tipo': 'devolucion', 'numero': 'DEV-31', 'tienda': 'Consentida 27', 'monto': -45000, 'created_at': hace(25)},
      {'tipo': 'venta', 'numero': 'V-00416', 'tienda': 'Norte', 'monto': 310000, 'created_at': hace(40)},
      {'tipo': 'venta', 'numero': 'V-00415', 'tienda': 'Centro', 'monto': 60000, 'created_at': hace(70)},
    ],
  };
}
final _marco = GlobalKey();
bool _cajaAbierta = true;

Map<String, dynamic> sesionCajero() => {
      'sesion_id': 7, 'estado': 'abierta', 'monto_inicial': '200000',
      'fecha_apertura': DateTime.now().subtract(const Duration(hours: 3, minutes: 20)).toIso8601String(),
      'ventas_total': '1240000', 'num_transacciones': 18, 'gastos_total': '35000', 'num_gastos': 2,
      'monto_esperado': '1530000', 'abonos_total': '90000', 'num_abonos': 2,
      'tienda_nombre': 'CONSENTIDA BOUTIQUE 27', 'empleado_nombre': 'Sofía',
    };

List<Map<String, dynamic>> separadosCajero() {
  final hoy = DateTime.now();
  String dia(int d) {
    final f = hoy.add(Duration(days: d));
    return '${f.year}-${f.month.toString().padLeft(2, '0')}-${f.day.toString().padLeft(2, '0')}';
  }

  Map<String, dynamic> sep(int id, String cliente, String prod, double total, double saldo, String? limite,
          {int masProductos = 0}) =>
      {
        'id': id, 'tienda': 1, 'tienda_nombre': 'CONSENTIDA BOUTIQUE 27', 'cliente': id, 'cliente_nombre': cliente,
        'total': total, 'abono_acumulado': total - saldo, 'saldo_pendiente': saldo, 'fecha_limite': limite,
        'estado': 'activo', 'created_at': hoy.subtract(const Duration(days: 20)).toIso8601String(), 'abonos': [],
        'detalles': [
          {'id': id * 10, 'producto': id, 'producto_nombre': prod, 'cantidad': 1, 'precio_unitario': total, 'subtotal': total},
          for (var k = 0; k < masProductos; k++)
            {'id': id * 10 + k + 1, 'producto': 99, 'producto_nombre': 'Bolso', 'cantidad': 1, 'precio_unitario': 1, 'subtotal': 1},
        ],
      };
  return [
    sep(5, 'Marta Ruiz', 'Blusa blanca', 150000, 0, dia(10), masProductos: 1),
    sep(1, 'Ana Gómez', 'Vestido azul talla M', 200000, 80000, dia(-2)),
    sep(3, 'Diana Torres', 'Zapatos negros 37', 180000, 120000, dia(3)),
    sep(2, 'Laura Pérez', 'Chaqueta de jean', 150000, 45000, dia(0)),
    sep(4, 'Carla Ríos', 'Falda plisada', 90000, 30000, dia(25)), // lejos: no sale
  ];
}

/// Servidor falso: responde vacío a todo (aquí solo importa la barra).
class _Falso implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    final p = o.path;
    if (p.contains('/caja/activa/') && !_cajaAbierta) {
      return ResponseBody.fromString('{"detail": "sin caja"}', 404, headers: {
        Headers.contentTypeHeader: ['application/json'],
      });
    }
    final Object cuerpo = p.contains('dashboard')
        ? datosInicio()
        : p.contains('/caja/activa/')
            ? sesionCajero()
            : RegExp(r'/clientes/separados/(\d+)/$').hasMatch(p)
                ? separadosCajero().firstWhere(
                    (x) => '${x['id']}' == RegExp(r'/clientes/separados/(\d+)/$').firstMatch(p)!.group(1))
                : p.endsWith('/clientes/separados/')
                    ? separadosCajero()
                    : p.contains('/caja/historial/')
                        ? [
                            {'id': 7, 'empleado_nombre': 'Sofía Martínez', 'estado': 'cerrada',
                             'saldo_inicial': '300000', 'diferencia': '0',
                             'fecha_apertura': '2026-12-13T08:00:00', 'fecha_cierre': '2026-12-13T20:05:00'},
                          ]
                    : p.contains('/ventas/lista/')
                        ? [
                            {'id': 1, 'total': '120000', 'a_credito': true},
                            {'id': 2, 'total': '50000', 'a_credito': false},
                          ]
                        : <String, dynamic>{};
    return ResponseBody.fromString(jsonEncode(cuerpo), 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

Future<void> _recursos() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  Future<ByteData> leer(String p) async => ByteData.sublistView(await File(p).readAsBytes());
  const archivos = {
    'Inter-Regular': r'C:\Windows\Fonts\segoeui.ttf', 'Inter-Medium': r'C:\Windows\Fonts\segoeui.ttf',
    'Inter-SemiBold': r'C:\Windows\Fonts\seguisb.ttf', 'Inter-Bold': r'C:\Windows\Fonts\segoeuib.ttf',
    'Inter-ExtraBold': r'C:\Windows\Fonts\segoeuib.ttf', 'Inter-Black': r'C:\Windows\Fonts\seguibl.ttf',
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
    // Los íconos de la barra salen del disco, como en la app.
    if (clave.startsWith('assets/') && File(clave).existsSync()) return leer(clave);
    final m = RegExp(r'fonts/([\w-]+)\.ttf$').firstMatch(clave);
    if (m != null && archivos[m.group(1)] != null) return leer(archivos[m.group(1)]!);
    return null;
  });
  for (final (fam, k) in [
    ('Inter_regular', 'Inter-Regular'), ('Inter_500', 'Inter-Medium'), ('Inter_600', 'Inter-SemiBold'),
    ('Inter_700', 'Inter-Bold'), ('Inter_800', 'Inter-ExtraBold'), ('Inter_900', 'Inter-Black'),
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

Future<void> _montar(WidgetTester t, {required String rol, Size tam = const Size(1440, 900)}) async {
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final auth = AuthProvider()..entrarDePrueba(rol: rol, tiendaId: 1, tiendaNombre: 'CONSENTIDA BOUTIQUE 27', nombre: 'Sofía Martínez');
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: auth),
      ChangeNotifierProvider(create: (_) => PosProvider()),
      ChangeNotifierProvider(create: (_) => InventarioProvider()),
      ChangeNotifierProvider(create: (_) => ReportesProvider()),
      ChangeNotifierProvider(create: (_) => CajaProvider()),
      ChangeNotifierProvider(create: (_) => ContabilidadProvider()),
      ChangeNotifierProvider(create: (_) => TiendaProvider()),
      ChangeNotifierProvider(create: (_) => ClienteProvider()),
      ChangeNotifierProvider(create: (_) => ProveedoresProvider()),
      ChangeNotifierProvider(create: (_) => DevolucionesProvider()),
      ChangeNotifierProvider(create: (_) => EmpresaProvider()),
      ChangeNotifierProvider(create: (_) => ConfigProvider()),
      ChangeNotifierProvider(create: (_) => NotificacionesProvider()),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (_, h) => RepaintBoundary(key: _marco, child: h!),
      home: AdminDashboard(userName: 'Sofía Martínez', userRole: rol == 'cajero' ? 'Cajero' : 'Administrativo Central',
          branch: 'CONSENTIDA BOUTIQUE 27'),
    ),
  ));
  await t.pump(const Duration(seconds: 1));
  await _iconos(t);
}

/// Que carguen los íconos SVG (se leen y decodifican fuera del reloj falso).
Future<void> _iconos(WidgetTester t) async {
  for (var k = 0; k < 6; k++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
    await t.pump();
  }
}

Future<TestGesture> _mouse(WidgetTester t, Finder f) async {
  final g = await t.createGesture(kind: PointerDeviceKind.mouse);
  await g.addPointer(location: Offset.zero);
  addTearDown(g.removePointer);
  await g.moveTo(t.getCenter(f));
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
  return g;
}

void main() {
  setUpAll(() async {
    await _recursos();
    await initializeDateFormatting('es');
    await initializeDateFormatting('es_CO');
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient.instance.httpClientAdapter = _Falso();
  });

  test('la barra quita lo que el rol no ve y limpia los separadores', () {
    expect(itemsDock({'dashboard', 'cash', 'inventory', 'compras', 'clientes', 'separados', 'devoluciones', 'contabilidad'}),
        ['dashboard', 'cash', 'inventory', 'compras', 'clientes', 'separados', 'devoluciones', '|', 'contabilidad']);
    expect(itemsDock({'dashboard', 'cash'}), ['dashboard', 'cash']);
    expect(baseDock(1440, 10, 2), 52);
    expect(baseDock(700, 10, 2), lessThan(52));
  });

  testWidgets('admin: sin barra lateral, la barra de abajo crece y dice el nombre', (t) async {
    await _montar(t, rol: 'admin');
    expect(find.text('OPERACIONES'), findsNothing); // la barra lateral ya no está
    for (final s in ['dashboard', 'cash', 'inventory', 'compras', 'clientes', 'contabilidad']) {
      expect(find.byKey(Key('dock_$s')), findsOneWidget, reason: s);
    }
    expect(find.byKey(const Key('dock_pos')), findsNothing); // vender es del cajero
    expect(find.byKey(const Key('dock_mas')), findsOneWidget);
    await _foto(t, 'dock_admin.png');

    final antes = t.getSize(find.byKey(const Key('dock_inventory'))).width;
    await _mouse(t, find.byKey(const Key('dock_inventory')));
    expect(find.byKey(const Key('dock_nombre')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('dock_inventory')), matching: find.text('Inventario')), findsOneWidget);
    expect(t.getSize(find.byKey(const Key('dock_inventory'))).width, greaterThan(antes * 1.4));
    await _foto(t, 'dock_admin_mouse.png');
    expect(t.takeException(), isNull);
  });

  testWidgets('admin: «Más» abre el panel, busca y lleva al módulo', (t) async {
    await _montar(t, rol: 'admin');
    await t.tap(find.byKey(const Key('dock_mas')));
    await t.pump(const Duration(milliseconds: 500));
    await _iconos(t);
    expect(find.byKey(const Key('panel_mas')), findsOneWidget);
    for (final s in ['empleados', 'empresas', 'configuracion', 'gastos', 'etiquetas']) {
      expect(find.byKey(Key('mas_$s')), findsOneWidget, reason: s);
    }
    expect(find.text('ADMINISTRACIÓN'), findsOneWidget);
    await _foto(t, 'dock_admin_mas.png');

    await t.enterText(find.byKey(const Key('panel_mas_buscar')), 'etiq');
    await t.pump();
    expect(find.byKey(const Key('mas_etiquetas')), findsOneWidget);
    expect(find.byKey(const Key('mas_empleados')), findsNothing);

    await t.tap(find.byKey(const Key('mas_etiquetas')));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('panel_mas')), findsNothing);
  });

  testWidgets('cajero: Vender en la barra y nada de compras ni contabilidad', (t) async {
    await _montar(t, rol: 'cajero');
    expect(find.byKey(const Key('dock_pos')), findsOneWidget);
    expect(find.byKey(const Key('dock_reports')), findsOneWidget);
    expect(find.byKey(const Key('dock_compras')), findsNothing);
    expect(find.byKey(const Key('dock_contabilidad')), findsNothing);
    await _foto(t, 'dock_cajero.png');
  });

  testWidgets('tablet: la barra cabe sin salirse', (t) async {
    await _montar(t, rol: 'supervisor', tam: const Size(800, 1100));
    final barra = t.getRect(find.byType(BarraDock));
    expect(barra.left, greaterThanOrEqualTo(0));
    expect(barra.right, lessThanOrEqualTo(800));
    await _mouse(t, find.byKey(const Key('dock_clientes')));
    final crecida = t.getRect(find.byType(BarraDock));
    expect(crecida.left, greaterThanOrEqualTo(0));
    expect(crecida.right, lessThanOrEqualTo(800));
    await _foto(t, 'dock_tablet.png');
  });

  testWidgets('admin: el inicio nuevo con cifras, para revisar y tarjetas de abajo', (t) async {
    await _montar(t, rol: 'admin');
    expect(find.byKey(const Key('inicio_saludo')), findsOneWidget);
    expect(find.text('\$1.850.000'), findsWidgets);
    expect(find.textContaining('▲ 12,5 % más que ayer', findRichText: true), findsOneWidget);
    expect(find.text('\$23.400.000'), findsOneWidget);
    expect(find.text('\$7.800.000'), findsOneWidget); // gastos del mes
    // Lo propio del administrador: tiendas con su caja y sus herramientas (solo las de su rol).
    expect(find.textContaining('CAJA ABIERTA'), findsWidgets);
    expect(find.byKey(const Key('herramienta_empleados')), findsOneWidget);
    expect(find.byKey(const Key('herramienta_reports')), findsNothing); // el admin no tiene Reportes
    expect(find.byKey(const Key('inicio_boton_principal')), findsOneWidget);
    expect(find.text('1 producto sin stock'), findsOneWidget);
    expect(find.text('4 productos con poco stock'), findsOneWidget);
    expect(find.text('2 pedidos por recibir'), findsOneWidget);
    expect(find.text('Outlet Sur', skipOffstage: false), findsOneWidget); // tienda sin ventas también sale
    expect(find.text('Fiado'), findsOneWidget);
    expect(find.text('Devolución'), findsOneWidget);
    expect(find.textContaining('PERSPECTIVA'), findsNothing); // el bloque verde viejo ya no está
    await _foto(t, 'inicio_admin.png');

    await t.tap(find.byKey(const Key('revisar_pedidos')));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('inicio_saludo')), findsNothing); // ya está en Compras
    expect(t.takeException(), isNull);
    // Compras carga cosas y deja relojes: que terminen, desmontar y dejar pasar el tiempo.
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await t.pump(const Duration(seconds: 2));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(minutes: 5));
  });

  testWidgets('admin: el inicio cabe en una laptop de 1280 × 720 y en tablet', (t) async {
    await _montar(t, rol: 'admin', tam: const Size(1280, 720));
    expect(t.takeException(), isNull);
    await _foto(t, 'inicio_laptop.png');
    await _montar(t, rol: 'admin', tam: const Size(800, 1100));
    expect(t.takeException(), isNull);
    await _foto(t, 'inicio_tablet.png');
  });

  testWidgets('cajero con caja abierta: turno, cifras, separados que necesitan algo y atajos', (t) async {
    _cajaAbierta = true;
    await _montar(t, rol: 'cajero');
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump(const Duration(milliseconds: 500));
    await _iconos(t);
    expect(find.textContaining(', Sofía 👋'), findsOneWidget);
    expect(find.textContaining('llevas 3 h 20 min de turno'), findsOneWidget);
    expect(find.text('\$1.240.000'), findsOneWidget);
    expect(find.textContaining('18 ventas · promedio'), findsOneWidget);
    expect(find.text('\$1.530.000'), findsOneWidget);
    expect(find.text('Fiado hoy'), findsOneWidget);
    expect(find.text('\$120.000'), findsWidgets);
    // Orden: vencido, vence hoy, vence en 3 días, listo; el de 25 días no sale.
    final ys = [for (final id in [1, 2, 3, 5]) t.getTopLeft(find.byKey(Key('sep_$id'))).dy];
    expect(ys, orderedEquals([...ys]..sort()));
    expect(find.byKey(const Key('sep_4')), findsNothing);
    expect(find.text('VENCIDO'), findsOneWidget);
    expect(find.text('VENCE EN 3 DÍAS'), findsOneWidget);
    expect(find.textContaining('Blusa blanca + 1 más · ya pagó todo', findRichText: true), findsOneWidget);
    expect(find.text('Entregar'), findsOneWidget);
    expect(find.text('Ver los 5 →'), findsOneWidget);
    await _foto(t, 'inicio_cajero.png');

    await t.tap(find.byKey(const Key('sep_1_accion')));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('cajero_saludo')), findsNothing); // ya está en Separados
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await t.pump(const Duration(seconds: 2));
    await _iconos(t);
    expect(find.text('SEP-1'), findsOneWidget); // se abrió justo el de Ana
    await _foto(t, 'inicio_cajero_abonar.png');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(minutes: 5));
  });

  testWidgets('cajero con caja cerrada: la abre desde el inicio', (t) async {
    _cajaAbierta = false;
    addTearDown(() => _cajaAbierta = true);
    await _montar(t, rol: 'cajero');
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump(const Duration(milliseconds: 500));
    await _iconos(t);
    expect(find.byKey(const Key('cajero_caja_cerrada')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('cajero_caja_cerrada')), matching: find.text('Caja cerrada')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('barra_cielo')), matching: find.text('Caja cerrada')), findsOneWidget);
    expect(find.byKey(const Key('caja_abrir')), findsOneWidget); // se abre aquí mismo
    expect(find.byKey(const Key('cajero_nueva_venta')), findsNothing);
    expect(find.byKey(const Key('cajero_separados')), findsOneWidget);
    await _foto(t, 'inicio_cajero_cerrada.png');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(minutes: 5));
  });
}
