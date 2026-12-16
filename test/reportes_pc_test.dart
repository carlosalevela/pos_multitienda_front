// Reportes en el computador (rediseño del 16 dic 2026), al tamaño real que
// queda entre la barra de arriba y el dock (1536×660) y en más chicos:
//   • Todo lo del día en una sola lista (ventas, abonos, bonos, cambios,
//     gastos y anuladas), con filtros por tipo, por cuenta y buscador.
//   • Efectivo del cajón (caja abierta) o cuadre (día cerrado).
//   • Por dónde entró la plata, aparte de las ventas y qué se vendió más.
//   • Detalle de venta, de abono y el calendario para elegir otra fecha.
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:pos_multitienda_app/core/api_client.dart';
import 'package:pos_multitienda_app/models/contabilidad_models.dart';
import 'package:pos_multitienda_app/models/separado.dart';
import 'package:pos_multitienda_app/providers/auth_provider.dart';
import 'package:pos_multitienda_app/providers/caja_provider.dart';
import 'package:pos_multitienda_app/providers/config_provider.dart';
import 'package:pos_multitienda_app/providers/contabilidad_provider.dart';
import 'package:pos_multitienda_app/providers/reportes_provider.dart';
import 'package:pos_multitienda_app/screens/reportes/pc/datos_reporte.dart';
import 'package:pos_multitienda_app/screens/reportes/pc/detalle_abono_pc.dart';
import 'package:pos_multitienda_app/screens/reportes/pc/detalle_cambio_pc.dart';
import 'package:pos_multitienda_app/screens/reportes/pc/detalle_venta_pc.dart';
import 'package:pos_multitienda_app/screens/reportes/pc/reportes_escritorio.dart';
import 'package:pos_multitienda_app/screens/reportes/reportes_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ayuda_pc.dart';

final _pedidos = <RequestOptions>[];
final _ahora = DateTime.now();
final _hoy = DateTime(_ahora.year, _ahora.month, _ahora.day);
String _a(int h, int m, [int dias = 0]) =>
    DateTime(_hoy.year, _hoy.month, _hoy.day + dias, h, m).toIso8601String();
String _dia(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

Map<String, dynamic> _det(String n, String cat, num cant, num precio, {num desc = 0}) => {
      'producto_nombre': n, 'categoria_nombre': cat, 'cantidad': '$cant', 'precio_unitario': '$precio',
      'descuento': '$desc', 'subtotal': '${cant * precio - desc}',
    };

Map<String, dynamic> _venta(int id, String hora, String cliente, String metodo, num total,
        {String cuenta = '', List<Map<String, dynamic>> detalles = const [], List pagos = const [],
        num recibido = 0, num vuelto = 0, String estado = 'completada', Map? bono, Map? bonoInfo,
        num descuento = 0, String obs = '', String tel = ''}) =>
    {
      'id': id, 'numero_factura': 'FAC-000$id', 'created_at': hora, 'cliente_nombre': cliente,
      'cliente_telefono': tel, 'empleado_nombre': 'Ginna R', 'tienda_nombre': 'Consentida Unicentro',
      'metodo_pago': metodo, 'total': '$total', 'subtotal': '${total + descuento}', 'descuento_total': '$descuento',
      'cuenta_destino_nombre': cuenta.isEmpty ? null : cuenta, 'detalles': detalles, 'pagos': pagos,
      'monto_recibido': '${recibido == 0 ? total : recibido}', 'vuelto': '$vuelto', 'estado': estado,
      'bono_vendido': bono, 'bono_info': bonoInfo, 'observaciones': obs,
    };

final _ventas = [
  _venta(498, _a(13, 24), 'Laura Gustin', 'transferencia', 71400, cuenta: 'Nequi · Maria Moncayo', tel: '3165550192',
      detalles: [_det('Blusa lino · S', 'Ropa', 1, 59900), _det('Collar perla', 'Bisutería', 1, 11500)]),
  _venta(497, _a(13, 2), 'Consumidor Final', 'efectivo', 24000, recibido: 50000, vuelto: 26000,
      detalles: [_det('Aretes plata', 'Bisutería', 2, 12000)]),
  _venta(496, _a(12, 47), 'Marta Ruiz', 'tarjeta', 89900, cuenta: 'Datáfono Unicentro',
      detalles: [_det('Jean bota recta · 10', 'Ropa', 1, 89900)]),
  _venta(495, _a(12, 30), 'Consumidor Final', 'efectivo', 12500, detalles: [_det('Anillo rodio', 'Bisutería', 1, 12500)]),
  _venta(494, _a(12, 10), 'Paola Ríos', 'bono_efectivo', 59000, recibido: 20000, vuelto: 1000, descuento: 10000,
      pagos: [{'metodo': 'bono', 'monto': '40000'}, {'metodo': 'efectivo', 'monto': '19000'}],
      bonoInfo: {'codigo': 'BON-M0R5TT', 'monto_usado': '40000', 'saldo_despues': '10000'},
      detalles: [_det('Vestido corto · M', 'Ropa', 1, 45000), _det('Aretes plata', 'Bisutería', 2, 12000, desc: 10000)]),
  _venta(499, _a(11, 58), 'Andrea Mejía', 'transferencia', 50000, cuenta: 'Nequi · Maria Moncayo',
      bono: {'codigo': 'BON-K2P9QA'}),
  _venta(493, _a(11, 52), 'Consumidor Final', 'efectivo', 35000, estado: 'anulada', obs: 'Se cobró dos veces',
      detalles: [_det('Bolso playero', 'Bolsos', 1, 35000)]),
  _venta(492, _a(11, 40), 'Diana Torres', 'transferencia', 128000, cuenta: 'Bancolombia ahorros',
      detalles: [_det('Bolso tejido', 'Bolsos', 1, 128000)]),
  _venta(491, _a(11, 5), 'Consumidor Final', 'efectivo', 16500, recibido: 20000, vuelto: 3500,
      detalles: [_det('Moño satín', 'Accesorios', 1, 8500), _det('Diadema', 'Accesorios', 1, 8000)]),
  _venta(490, _a(10, 31), 'Gloria Martínez', 'tarjeta', 58000, cuenta: 'Datáfono Unicentro',
      detalles: [_det('Blusa bordada', 'Ropa', 1, 58000)]),
  _venta(489, _a(9, 58), 'Consumidor Final', 'efectivo', 29900, detalles: [_det('Camiseta básica · L', 'Ropa', 1, 29900)]),
];

Map<String, dynamic> _abono(int id, int sep, String hora, String cliente, String metodo, num monto, {String cuenta = ''}) => {
      'id': id, 'separado_id': sep, 'created_at': hora, 'cliente_nombre': cliente, 'metodo_pago': metodo,
      'monto': '$monto', 'cuenta_nombre': cuenta.isEmpty ? null : cuenta, 'empleado_nombre': 'Ginna R',
    };

final _abonos = [
  _abono(501, 23, _a(13, 10), 'Carolina Paz', 'efectivo', 50000),
  _abono(502, 21, _a(10, 15), 'Gloria Martínez', 'efectivo', 70000),
  _abono(503, 19, _a(9, 40), 'Sandra Benavides', 'transferencia', 60000, cuenta: 'Nequi · Maria Moncayo'),
];

final _devs = [
  {
    'id': 12, 'tipo': 'cambio', 'tipo_diferencia': 'cobrar', 'diferencia': '4000', 'estado': 'procesada',
    'metodo_pago_diferencia': 'efectivo', 'venta_numero': 'FAC-000480', 'cliente_nombre': 'Sofía Lara',
    'created_at': _a(11, 45), 'total_devuelto': '45000', 'empleado_nombre': 'Ginna R',
    'monto_recibido': '5000', 'cambio_entregado': '1000',
    'detalles': [
      {'producto_nombre': 'Blusa lino · S', 'cantidad': '1', 'precio_unitario': '45000', 'subtotal': '45000', 'motivo': 'talla'},
    ],
    'reemplazos': [
      {'producto_nombre': 'Blusa lino · M', 'cantidad': '1', 'precio_unitario': '49000', 'subtotal': '49000'},
    ],
  },
];

final _gastos = [
  {
    'id': 31, 'tienda': 1, 'empleado_nombre': 'Ginna R', 'categoria': 'Almuerzo', 'descripcion': 'Almuerzo del turno',
    'monto': '15000', 'metodo_pago': 'efectivo', 'created_at': _a(12, 20),
  },
];

final _separado23 = {
  'id': 23, 'tienda': 1, 'tienda_nombre': 'Consentida Unicentro', 'cliente': 4, 'cliente_nombre': 'Carolina Paz',
  'cliente_telefono': '', 'total': '140000', 'abono_acumulado': '80000', 'saldo_pendiente': '60000',
  'estado': 'activo', 'created_at': _a(15, 0, -30),
  'detalles': [
    {'id': 1, 'producto': 1, 'producto_nombre': 'Vestido largo', 'cantidad': '1', 'precio_unitario': '90000', 'subtotal': '90000'},
    {'id': 2, 'producto': 2, 'producto_nombre': 'Bolso tejido', 'cantidad': '1', 'precio_unitario': '50000', 'subtotal': '50000'},
  ],
  'abonos': [
    {'id': 400, 'separado': 23, 'monto': '30000', 'metodo_pago': 'efectivo', 'created_at': _a(15, 0, -30), 'empleado_nombre': 'Leidy Estrada'},
    {'id': 501, 'separado': 23, 'monto': '50000', 'metodo_pago': 'efectivo', 'created_at': _a(13, 10), 'empleado_nombre': 'Ginna R'},
  ],
};

Map<String, dynamic> _sesion({required bool abierta}) => {
      'id': 114, 'estado': abierta ? 'abierta' : 'cerrada', 'monto_inicial': '100000',
      'fecha_apertura': _a(8, 5), 'fecha_cierre': abierta ? null : _a(20, 2),
      'empleado_nombre': 'Ginna R', 'tienda_nombre': 'Consentida Unicentro',
      'monto_esperado': '310900', 'monto_final_real': abierta ? null : '346500',
      'observaciones': abierta ? '' : 'hay en caja 310900',
      'desglose_efectivo': {
        'ventas': {'efectivo': 101900},
        'gastos': {'efectivo': 15000, 'otros': 0},
        'esperado': {'base': 100000, 'ventas': 101900, 'abonos': 120000, 'cambios': 4000, 'gastos': 15000},
      },
    };

bool _abierta = true;

class _Falso implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? _) async {
    _pedidos.add(o);
    final p = o.path;
    dynamic cuerpo;
    var estado = 200;
    final idVenta = RegExp(r'/ventas/(\d+)/$').firstMatch(p);
    final idSep = RegExp(r'/clientes/separados/(\d+)/$').firstMatch(p);
    if (p.contains('/ventas/lista/')) {
      cuerpo = _ventas;
    } else if (p.contains('/ventas/por-dia/')) {
      final ayer = _hoy.subtract(const Duration(days: 1));
      final antier = _hoy.subtract(const Duration(days: 2));
      cuerpo = {
        'dias': [
          if (antier.month == _hoy.month) {'fecha': _dia(antier), 'total': 575000, 'cantidad': 14, 'descuadre': 0},
          if (ayer.month == _hoy.month) {'fecha': _dia(ayer), 'total': 914200, 'cantidad': 21, 'descuadre': 35600},
          {'fecha': _dia(_hoy), 'total': 489200, 'cantidad': 9, 'descuadre': 0},
        ],
      };
    } else if (idVenta != null) {
      cuerpo = _ventas.firstWhere((v) => v['id'] == int.parse(idVenta.group(1)!));
    } else if (p.contains('/clientes/separados/abonos/')) {
      cuerpo = _abonos;
    } else if (idSep != null) {
      cuerpo = _separado23;
    } else if (p.contains('/devoluciones/lista/')) {
      cuerpo = _devs;
    } else if (p.contains('/contabilidad/gastos/')) {
      cuerpo = _gastos;
    } else if (p.contains('/caja/activa/')) {
      if (_abierta) {
        cuerpo = _sesion(abierta: true);
      } else {
        estado = 404;
        cuerpo = {'detail': 'no hay'};
      }
    } else if (RegExp(r'/caja/historial/\d+/$').hasMatch(p)) {
      // El detalle del turno: trae lo que contaron y la nota.
      cuerpo = {..._sesion(abierta: false), 'monto_final_sistema': '310900', 'diferencia': '35600'};
    } else if (p.contains('/caja/historial/')) {
      // La lista (como el servidor): sin lo contado ni la nota.
      final fila = {..._sesion(abierta: false), 'diferencia': '35600'}
        ..remove('monto_final_real')
        ..remove('observaciones');
      cuerpo = {'results': _abierta ? [] : [fila], 'count': _abierta ? 0 : 1};
    } else if (p.contains('/bonos/resumen/')) {
      cuerpo = {
        'otra_tienda': [
          {'tienda': 'Consentida Centro', 'total': 25000, 'cantidad': 1},
        ],
      };
    } else if (p.contains('/caja/')) {
      cuerpo = {'gastos': [], 'total': 0};
    } else {
      cuerpo = [];
    }
    return ResponseBody.fromString(jsonEncode(cuerpo), estado, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

Future<void> _esperar(WidgetTester t, [int vueltas = 6]) async {
  for (var i = 0; i < vueltas; i++) {
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));
    await t.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _montar(WidgetTester t, {Size tam = const Size(1536, 660), String rol = 'cajero'}) async {
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final auth = AuthProvider()
    ..entrarDePrueba(rol: rol, tiendaId: 1, tiendaNombre: 'Consentida Unicentro', empresaId: '1', nombre: 'Ginna R');
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: auth),
      ChangeNotifierProvider(create: (_) => ConfigProvider()),
      ChangeNotifierProvider(create: (_) => CajaProvider()),
      ChangeNotifierProvider(create: (_) => ReportesProvider()),
      ChangeNotifierProvider(create: (_) => ContabilidadProvider()),
    ],
    child: RepaintBoundary(
      key: marcoPc,
      child: const MaterialApp(debugShowCheckedModeBanner: false, home: ReportesScreen()),
    ),
  ));
  await _esperar(t, 8);
}

Future<void> _foto(WidgetTester t, String n) async {
  await t.pump(const Duration(seconds: 1));
  await fotoPc(t, n);
}

/// Cierra la pantalla (para que el reloj de 30 s no quede vivo).
Future<void> _desmontar(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 1));
}

ReporteDia _diaDePrueba() => ReporteDia.armar(
      ventas: _ventas,
      abonos: _abonos,
      devoluciones: _devs,
      gastos: _gastos.map(Gasto.fromJson).toList(),
      otraTienda: 25000,
      otraTiendaCant: 1,
    );

void main() {
  setUpAll(() async {
    await letrasPc();
    const consolas = r'C:\Windows\Fonts\consola.ttf';
    if (File(consolas).existsSync()) {
      await (FontLoader('monospace')..addFont(File(consolas).readAsBytes().then(ByteData.sublistView))).load();
    }
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient.instance.httpClientAdapter = _Falso();
    _pedidos.clear();
    _abierta = true;
  });

  group('Datos del día', () {
    test('totales, cuentas y categorías', () {
      final d = _diaDePrueba();
      expect(d.vendido, 489200, reason: 'sin la anulada ni la compra del bono');
      expect(d.numVentas, 9);
      expect(d.numAnuladas, 1);
      expect(d.abonosTotal, 180000);
      expect(d.bonosVendidos, 50000);
      expect(d.gastosTotal, 15000);
      expect(d.pagadoConBonos, 40000);
      expect(d.cambiosNeto, 4000);
      final c = {for (final x in d.cuentas) x.nombre: x};
      expect(c['Efectivo']!.total, 225900);
      expect(c['Efectivo']!.detalle, '5 ventas, 2 abonos y 1 cambio');
      expect(c['Nequi · Maria Moncayo']!.total, 181400);
      expect(c['Nequi · Maria Moncayo']!.detalle, '1 venta, 1 abono y 1 bono vendido');
      expect(c['Datáfono Unicentro']!.total, 147900);
      expect(c['Bancolombia ahorros']!.total, 128000);
      expect(d.totalEntro, 683200);
      expect(d.cuentas.first.nombre, 'Efectivo');
      final cats = d.categorias();
      expect(cats.map((x) => x.nombre).toList(), ['Ropa', 'Bolsos', 'Otras (2)']);
      expect(cats.fold(0.0, (s, x) => s + x.total), 489200);
      expect(cats.first.unidades, 5);
    });

    test('la lista: tipos, textos y filtros', () {
      final d = _diaDePrueba();
      expect(d.movimientos.length, 16);
      expect(d.movimientos.first.numero, 'FAC-000498', reason: 'lo último primero');
      expect(d.cuantos(TipoMov.venta), 9);
      expect(d.cuantos(TipoMov.abono), 3);
      expect(d.cuantos(TipoMov.bono), 1);
      expect(d.cuantos(TipoMov.cambio), 1);
      expect(d.cuantos(TipoMov.gasto), 1);
      expect(d.cuantos(TipoMov.anulada), 1);
      final bono = d.movimientos.firstWhere((m) => m.numero == 'FAC-000494');
      expect(bono.pagoTitulo, 'Bono + efectivo');
      expect(bono.pagoSub, r'BON-M0R5TT $40.000 · ef. $19.000');
      final vendido = d.movimientos.firstWhere((m) => m.tipo == TipoMov.bono);
      expect(vendido.numero, 'BON-K2P9QA');
      final gasto = d.movimientos.firstWhere((m) => m.tipo == TipoMov.gasto);
      expect(gasto.valor, -15000);
      final cambio = d.movimientos.firstWhere((m) => m.tipo == TipoMov.cambio);
      expect((cambio.numero, cambio.valor, cambio.conMas), ('DEV-12', 4000, true));
      expect(d.movimientos.firstWhere((m) => m.numero == 'FAC-000497').pagoSub, r'Recibió $50.000');
      // Filtrar por cuenta: Nequi tiene una venta, un bono vendido y un abono.
      expect(d.filtrar(cuenta: 'Nequi · Maria Moncayo').map((m) => m.numero).toList(),
          ['FAC-000498', 'BON-K2P9QA', 'SEP-19']);
      // La venta con bono + efectivo cuenta en efectivo (no en el bono).
      expect(d.filtrar(cuenta: 'Efectivo').any((m) => m.numero == 'FAC-000494'), isTrue);
      expect(d.filtrar(texto: 'paola').single.numero, 'FAC-000494');
      expect(d.filtrar(tipo: TipoMov.abono, texto: 'sep-2').length, 2);
    });

    test('día vacío no revienta', () {
      final d = ReporteDia.armar(ventas: const []);
      expect((d.vendido, d.porVenta, d.totalEntro, d.categorias().length), (0, 0, 0, 0));
    });
  });

  group('Pantalla', () {
    testWidgets('caja abierta: efectivo, lista completa y filtros', (t) async {
      await _montar(t);
      expect(t.takeException(), isNull);
      expect(find.byType(ReportesEscritorio), findsOneWidget);
      expect(find.byKey(const Key('rep_efectivo')), findsOneWidget);
      expect(find.text(r'$310.900'), findsWidgets);
      expect(find.text(r'$489.200'), findsOneWidget);
      expect(find.text(r'$683.200'), findsOneWidget);
      expect(find.text('Abierta'), findsOneWidget);
      expect(find.text('Qué se vendió más hoy'), findsOneWidget);
      expect(find.byKey(const Key('rep_fila_FAC-000498')), findsOneWidget);
      expect(find.textContaining('Bono de otra tienda', findRichText: true), findsOneWidget);
      expect(find.text(r'$25.000'), findsOneWidget);
      await _foto(t, 'reportes_1_abierta.png');

      // Filtro por tipo.
      await t.tap(find.byKey(const Key('rep_filtro_abono')));
      await t.pump();
      expect(find.byKey(const Key('rep_fila_SEP-23')), findsOneWidget);
      expect(find.byKey(const Key('rep_fila_FAC-000498')), findsNothing);
      // Tocar «Cambios» en «Aparte de las ventas» también filtra.
      await t.tap(find.byKey(const Key('rep_aparte_Cambios')));
      await t.pump();
      expect(find.byKey(const Key('rep_fila_DEV-12')), findsOneWidget);
      expect(find.byKey(const Key('rep_fila_SEP-23')), findsNothing);

      // Filtro por cuenta (con «Todo»).
      await t.tap(find.byKey(const Key('rep_filtro_todo')));
      await t.tap(find.byKey(const Key('rep_cuenta_Nequi · Maria Moncayo')));
      await t.pump();
      expect(find.byKey(const Key('rep_chip_cuenta')), findsOneWidget);
      expect(find.byKey(const Key('rep_fila_BON-K2P9QA')), findsOneWidget);
      expect(find.byKey(const Key('rep_fila_FAC-000497')), findsNothing);
      await _foto(t, 'reportes_2_filtro_cuenta.png');
      await t.tap(find.byKey(const Key('rep_quitar_cuenta')));
      await t.pump();
      expect(find.byKey(const Key('rep_fila_FAC-000497')), findsOneWidget);

      // Buscador.
      await t.enterText(find.byKey(const Key('rep_buscar')), 'diana');
      await t.pump();
      expect(find.byKey(const Key('rep_fila_FAC-000492')), findsOneWidget);
      expect(find.byKey(const Key('rep_fila_FAC-000498')), findsNothing);
      await t.enterText(find.byKey(const Key('rep_buscar')), 'zzz');
      await t.pump();
      expect(find.text('Nada con ese filtro'), findsOneWidget);
      await _desmontar(t);
    });

    testWidgets('tocar una venta abre su detalle', (t) async {
      await _montar(t);
      await t.tap(find.byKey(const Key('rep_fila_FAC-000494')));
      await _esperar(t, 4);
      expect(find.byType(DetalleVentaPc), findsOneWidget);
      expect(_pedidos.any((o) => o.path.endsWith('/ventas/494/')), isTrue);
      expect(find.text('Bono BON-M0R5TT'), findsOneWidget);
      expect(find.text(r'le quedan $10.000'), findsOneWidget);
      expect(find.text(r'$69.000 en productos − $10.000 de descuento'), findsOneWidget);
      expect(find.text('Vuelta'), findsOneWidget);
      expect(t.takeException(), isNull);
      await _foto(t, 'reportes_3_detalle_venta.png');
      await t.tap(find.byKey(const Key('rep_cerrar')));
      await _esperar(t, 3);
      expect(find.byType(DetalleVentaPc), findsNothing);

      // La anulada se abre sin botones de reimprimir.
      await t.tap(find.byKey(const Key('rep_fila_FAC-000493')));
      await _esperar(t, 4);
      expect(find.text('Anulada'), findsWidgets);
      expect(find.byKey(const Key('rep_det_reimprimir')), findsNothing);
      await _desmontar(t);
    });

    testWidgets('tocar un cambio abre su detalle', (t) async {
      await _montar(t);
      await t.tap(find.byKey(const Key('rep_fila_DEV-12')));
      await _esperar(t, 4);
      expect(find.byType(DetalleCambioPc), findsOneWidget);
      expect(find.text('Cambio de producto'), findsOneWidget);
      expect(find.textContaining('Blusa lino · S', findRichText: true), findsWidgets);
      expect(find.textContaining('Blusa lino · M', findRichText: true), findsWidgets);
      expect(find.text('PAGÓ LA DIFERENCIA'), findsOneWidget);
      expect(find.text(r'+$4.000'), findsWidgets);
      expect(find.text(r'Le pagaron $5.000 · vuelta $1.000'), findsOneWidget);
      expect(find.text('COMPROBANTE DE CAMBIO'), findsOneWidget);
      for (final k in ['rep_cambio_reimprimir', 'rep_cambio_pdf', 'rep_cambio_whatsapp']) {
        expect(find.byKey(Key(k)), findsOneWidget);
      }
      expect(t.takeException(), isNull);
      await _foto(t, 'reportes_8_detalle_cambio.png');
      await _desmontar(t);
    });

    testWidgets('tocar un abono abre su detalle con todos los abonos', (t) async {
      await _montar(t);
      await t.tap(find.byKey(const Key('rep_fila_SEP-23')));
      await _esperar(t, 4);
      expect(find.byType(DetalleAbonoPc), findsOneWidget);
      expect(find.text(r'Le falta $60.000'), findsOneWidget);
      expect(find.text('este'), findsOneWidget);
      expect(find.text('RECIBO DE ABONO'), findsOneWidget);
      expect(t.takeException(), isNull);
      await _foto(t, 'reportes_4_detalle_abono.png');
      await _desmontar(t);
    });

    testWidgets('día cerrado: cuadre con lo que sobra y la nota', (t) async {
      _abierta = false;
      await _montar(t);
      expect(t.takeException(), isNull);
      expect(find.byKey(const Key('rep_cuadre')), findsOneWidget);
      expect(find.text('Sobran'), findsOneWidget);
      expect(find.text(r'+$35.600'), findsOneWidget);
      expect(find.textContaining('hay en caja 310900'), findsWidgets);
      expect(find.byKey(const Key('rep_como_cerro')), findsOneWidget);
      expect(find.textContaining('Cerrada'), findsOneWidget);
      await _foto(t, 'reportes_5_cerrado.png');
      await _desmontar(t);
    });

    testWidgets('otra fecha: calendario y luego carga ese día', (t) async {
      await _montar(t);
      await t.tap(find.byKey(const Key('rep_otra_fecha')));
      await _esperar(t, 4);
      expect(_pedidos.any((o) => o.path.contains('/ventas/por-dia/')), isTrue);
      expect(find.text('¿Qué día quieres ver?'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.tap(find.byKey(const Key('fecha_atajo_Ayer')));
      await t.pump();
      final ayer = _hoy.subtract(const Duration(days: 1));
      if (ayer.month == _hoy.month) {
        expect(find.byKey(Key('fecha_descuadre_${ayer.day}')), findsOneWidget);
        expect(find.textContaining(r'sobran +$35.600'), findsOneWidget);
      }
      await _foto(t, 'reportes_6_calendario.png');
      _pedidos.clear();
      await t.tap(find.byKey(const Key('fecha_ver')));
      await _esperar(t, 4);
      final pedido = _pedidos.firstWhere((o) => o.path.contains('/ventas/lista/'));
      expect(pedido.queryParameters['fecha'], _dia(ayer));
      expect(find.text('Ayer'), findsOneWidget);
      await _desmontar(t);
    });

    for (final tam in const [Size(1280, 600), Size(1100, 560)]) {
      testWidgets('cabe sin desbordarse en ${tam.width.toInt()}×${tam.height.toInt()}', (t) async {
        for (final abierta in [true, false]) {
          _abierta = abierta;
          await _montar(t, tam: tam);
          expect(t.takeException(), isNull, reason: 'abierta=$abierta');
          expect(find.byType(ReportesEscritorio), findsOneWidget);
          await _foto(t, 'reportes_7_${tam.width.toInt()}_${abierta ? 'abierta' : 'cerrada'}.png');
          await _desmontar(t);
        }
      });
    }

    testWidgets('supervisor sin caja: dice que no hay caja', (t) async {
      _abierta = false;
      ApiClient.instance.httpClientAdapter = _SinCaja();
      await _montar(t, rol: 'supervisor');
      expect(find.text('Reporte del día'), findsOneWidget);
      expect(find.byKey(const Key('rep_sin_caja')), findsOneWidget);
      expect(t.takeException(), isNull);
      await _desmontar(t);
    });
  });

  group('Ventanas', () {
    Future<void> montarSolo(WidgetTester t, Widget w, {Size tam = const Size(1536, 660)}) async {
      t.view.physicalSize = tam;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(RepaintBoundary(
        key: marcoPc,
        child: MaterialApp(debugShowCheckedModeBanner: false, home: Scaffold(body: w)),
      ));
      await _esperar(t, 3);
    }

    testWidgets('WhatsApp de una venta: pide el celular si no tiene', (t) async {
      String? tel, msg;
      var imprimio = false;
      await montarSolo(
          t,
          DetalleVentaPc(
            detalle: _ventas[4],
            whatsapp: (a, b) async {
              tel = a;
              msg = b;
            },
            imprimir: (_, _) async => imprimio = true,
          ));
      await t.tap(find.byKey(const Key('rep_det_whatsapp')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('rep_celular')), '300 123 4567');
      await t.tap(find.byKey(const Key('rep_celular_ok')));
      await t.pumpAndSettle();
      expect(tel, '300 123 4567');
      expect(msg, contains('Hola Paola'));
      expect(msg, contains('Venta #FAC-000494'));
      expect(msg, contains(r'2 x Aretes plata  $14.000'));
      expect(msg, contains(r'Descuento: −$10.000'));
      expect(msg, contains(r'Total: $59.000'));
      expect(msg, contains('Pago: Bono + efectivo'));
      await t.tap(find.byKey(const Key('rep_det_reimprimir')));
      await t.pump();
      expect(imprimio, isTrue);
    });

    testWidgets('WhatsApp de una venta: usa el celular guardado', (t) async {
      String? tel;
      await montarSolo(t, DetalleVentaPc(detalle: _ventas[0], whatsapp: (a, b) async => tel = a));
      await t.tap(find.byKey(const Key('rep_det_whatsapp')));
      await t.pumpAndSettle();
      expect(tel, '3165550192');
      expect(find.text('Nequi · Maria Moncayo'), findsNothing, reason: 'en el detalle dice «a Nequi…»');
      expect(find.text('a Nequi · Maria Moncayo'), findsOneWidget);
    });

    testWidgets('WhatsApp de un abono dice cuánto lleva y cuánto falta', (t) async {
      String? msg;
      var reimprimio = false;
      final sep = Separado.fromJson({..._separado23, 'cliente_telefono': '3005550148'});
      await montarSolo(
          t,
          DetalleAbonoPc(
            fila: _abonos[0],
            separado: sep,
            whatsapp: (a, b) async => msg = b,
            onReimprimir: () => reimprimio = true,
          ));
      expect(t.takeException(), isNull);
      await t.tap(find.byKey(const Key('rep_abono_whatsapp')));
      await t.pumpAndSettle();
      expect(msg, contains(r'abono de $50.000 a tu separado SEP-23'));
      expect(msg, contains(r'Ya llevas $80.000 de $140.000'));
      expect(msg, contains(r'Te falta $60.000'));
      await t.tap(find.byKey(const Key('rep_abono_reimprimir')));
      expect(reimprimio, isTrue);
    });

    testWidgets('devolución de plata: cuánto salió y reimprimir', (t) async {
      var imprimio = false, pdf = false;
      String? tel, msg;
      await montarSolo(
          t,
          DetalleCambioPc(
            dev: {
              'id': 169, 'tipo': 'devolucion', 'total_devuelto': '12500', 'metodo_devolucion': 'efectivo',
              'cliente_telefono': '3001112233', 'tienda_nombre': 'Consentida Boutique 27',
              'venta_numero': 'SEP-23', 'cliente_nombre': 'maria esperazna', 'created_at': _a(18, 44),
              'motivo_plata': 'No le quedó', 'autorizado_por_nombre': 'Ana A',
              'detalles': [
                {'producto_nombre': 'Jean bota recta', 'cantidad': '1', 'precio_unitario': '12500', 'subtotal': '12500', 'a_averias': true},
              ],
            },
            imprimir: (_, _) async => imprimio = true,
            pdf: (_, _) async => pdf = true,
            whatsapp: (a, b) async {
              tel = a;
              msg = b;
            },
          ));
      expect(find.text('Devolución'), findsWidgets);
      expect(find.text('LE DEVOLVIMOS'), findsOneWidget);
      expect(find.text(r'−$12.500'), findsOneWidget);
      expect(find.text('SE LLEVÓ A CAMBIO'), findsNothing);
      expect(find.text('a averías'), findsOneWidget);
      expect(find.text('EN BONO'), findsNothing, reason: 'sin bono no se muestra');
      expect(find.text('Lo autorizó Ana A'), findsOneWidget);
      expect(find.text('COMPROBANTE DE DEVOLUCION'), findsOneWidget);
      expect(t.takeException(), isNull);
      await _foto(t, 'reportes_9_devolucion.png');
      await t.tap(find.byKey(const Key('rep_cambio_reimprimir')));
      await t.tap(find.byKey(const Key('rep_cambio_pdf')));
      await t.tap(find.byKey(const Key('rep_cambio_whatsapp')));
      await t.pumpAndSettle();
      expect((imprimio, pdf), (true, true));
      expect(tel, '3001112233', reason: 'usa el celular guardado, no lo pide');
      expect(msg, contains('Hola maria, este es el comprobante de tu devolución DEV-169 en Consentida Boutique 27'));
      expect(msg, contains(r'1 x Jean bota recta  $12.500'));
      expect(msg, contains(r'Le devolvimos: −$12.500 (efectivo)'));
    });

    testWidgets('abono sin separado cargado: avisa y no deja imprimir', (t) async {
      await montarSolo(t, DetalleAbonoPc(fila: _abonos[0], separado: null, onReimprimir: () {}));
      expect(find.text('No se pudo cargar el separado. Revisa la conexión.'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}

/// Supervisor sin caja ese día: no hay activa ni cerrada.
class _SinCaja extends _Falso {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? f) {
    if (o.path.contains('/caja/historial/')) {
      return Future.value(ResponseBody.fromString(jsonEncode({'results': [], 'count': 0}), 200, headers: {
        Headers.contentTypeHeader: ['application/json'],
      }));
    }
    return super.fetch(o, s, f);
  }
}
