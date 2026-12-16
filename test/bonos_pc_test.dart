// Bonos en el computador (rediseño del 16 dic 2026), al tamaño real que queda
// entre la barra de arriba y el dock (1536×660) y en uno más chico:
//   • Lista: buscar por código, filtros por estado y por origen, «Hoy en esta
//     caja», lo que hay por usar y los que vencen.
//   • Vender: valor, vueltas, transferencia con la cuenta a la que entra.
//   • Bono de otra tienda: tienda, papel, quién autoriza; no cobra nada.
//   • Detalle: saldo, historia y cancelar (solo admin).
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:pos_multitienda_app/core/api_client.dart';
import 'package:pos_multitienda_app/providers/auth_provider.dart';
import 'package:pos_multitienda_app/providers/caja_provider.dart';
import 'package:pos_multitienda_app/providers/config_provider.dart';
import 'package:pos_multitienda_app/screens/bonos/pc/bonos_escritorio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ayuda_pc.dart';

final _pedidos = <RequestOptions>[];
final _hoy = DateTime.now();
String _iso(DateTime d) => d.toIso8601String();
String _dia(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
DateTime _en(int dias) => _hoy.add(Duration(days: dias));

Map<String, dynamic> _bono(String codigo, String? cliente, String metodo, double valor, double saldo, int venceEn,
        {String origen = 'venta', String externa = '', String papel = '', String? factura, Map? ultima,
        int creado = -3, String estado = 'activo', List usos = const []}) =>
    {
      'id': codigo.hashCode & 0xffff, 'codigo': codigo, 'valor_original': '$valor', 'saldo': '$saldo',
      'estado': estado, 'esta_vigente': estado == 'activo', 'fecha_vencimiento': _dia(_en(venceEn)),
      'created_at': _iso(_en(creado)), 'tienda_origen_nombre': 'Consentida Unicentro', 'cliente_nombre': cliente,
      'estado_real': estado, 'origen': origen, 'metodo_pago': metodo, 'factura': factura,
      'num_usos': usos.length, 'ultima_factura': ultima, 'tienda_externa': externa, 'papel_numero': papel,
      'creado_por_nombre': 'Leidy Estrada', 'autorizado_por_nombre': externa.isEmpty ? null : 'Leidy Estrada',
      'cliente_telefono': cliente == null ? '' : '3165550192', 'usos': usos,
    };

final _lista = [
  _bono('BON-2HD8LA', null, 'efectivo', 30000, 18000, 24, factura: 'FAC-000440',
      ultima: {'factura': 'FAC-000455', 'monto': 12000}),
  _bono('BON-7QK2M9', 'Laura Gustin', 'nequi', 50000, 50000, 365, creado: 0, factura: 'FAC-000480'),
  _bono('BON-M0R5TT', 'Diana Torres', 'otra_tienda', 80000, 80000, 196, origen: 'otra_tienda',
      externa: 'Consentida Centro', papel: '0141'),
  _bono('BON-T4TIX3', 'Carolina Paz', 'devolucion', 49000, 49000, 365, origen: 'devolucion', factura: 'DEV-3'),
  _bono('BON-K7VW20', 'Paola Ríos', 'tarjeta', 100000, 40000, 76, ultima: {'factura': 'FAC-000430', 'monto': 60000}),
  _bono('BON-Z9P31C', 'Evelyn Vallejos', 'devolucion', 2000, 2000, 358, origen: 'devolucion'),
  _bono('BON-Q2N8XE', 'Marta Ruiz', 'otra_tienda', 150000, 130000, 106, origen: 'otra_tienda',
      externa: 'Consentida Palmetto', ultima: {'factura': 'FAC-000470', 'monto': 20000}),
  _bono('BON-5FJ3HY', 'Alba Palacios', 'separado', 35000, 35000, 12, origen: 'separado', factura: 'SEP-000012'),
  _bono('BON-R8C1UB', null, 'efectivo', 20000, 20000, 352),
  _bono('BON-W6E4PD', 'Gloria Martínez', 'efectivo', 50000, 15000, 29, ultima: {'factura': 'FAC-000466', 'monto': 35000}),
];

final _resumen = {
  'por_usar': {'total': 1240000, 'cantidad': 18},
  'por_origen': {
    'aqui': {'total': 770000, 'cantidad': 10},
    'favor': {'total': 260000, 'cantidad': 5},
    'otra': {'total': 210000, 'cantidad': 3},
  },
  'otra_tienda': [
    {'tienda': 'Consentida Centro', 'total': 130000, 'cantidad': 4},
    {'tienda': 'Consentida Palmetto', 'total': 80000, 'cantidad': 2},
  ],
  'hoy': {
    'fecha': _dia(_hoy),
    'vendidos': {'total': 25000, 'cantidad': 1, 'por_medio': {'tarjeta': 25000}},
    'otra_tienda': {'total': 25000, 'cantidad': 1},
    'usados': {'total': 25000, 'cantidad': 1, 'facturas': ['FAC-000471']},
  },
  'vendidos': {'total': 350000, 'cantidad': 7, 'por_medio': {}},
  'usados': {'total': 275000, 'cantidad': 9},
  'por_vencer': {'total': 95000, 'cantidad': 3},
  'estados': {'activo': 18, 'redimido': 15, 'vencido': 5, 'cancelado': 3, 'por_vencer': 3},
};

final _detalle = _bono('BON-2HD8LA', null, 'efectivo', 30000, 18000, 24, factura: 'FAC-000440', creado: -340, usos: [
  {'monto_usado': '12000', 'saldo_antes': '30000', 'saldo_despues': '18000', 'created_at': _iso(_en(-300)),
   'tienda_nombre': 'Consentida Unicentro', 'factura': 'FAC-000455'},
]);

bool _yoAutorizo = false;

class _Falso implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? _) async {
    _pedidos.add(o);
    final p = o.path;
    final q = o.queryParameters;
    dynamic cuerpo;
    var estado = 200;
    if (p.contains('/bonos/resumen/')) {
      cuerpo = _resumen;
    } else if (p.contains('/bonos/otras-tiendas/')) {
      cuerpo = [
        {'tienda': 'Consentida Centro', 'cantidad': 4, 'ultima': _iso(_en(-1))},
        {'tienda': 'Consentida Palmetto', 'cantidad': 2, 'ultima': _iso(_en(-14))},
        {'tienda': 'Consentida Chipichape', 'cantidad': 1, 'ultima': _iso(_en(-31))},
      ];
    } else if (p.contains('/bonos/otra-tienda/')) {
      final d = o.data as Map;
      cuerpo = _bono('BON-NEW0T1', null, 'otra_tienda', (d['valor'] as num).toDouble(), (d['valor'] as num).toDouble(), 365,
          origen: 'otra_tienda', externa: '${d['tienda_externa']}', papel: '${d['papel_numero']}', creado: 0);
      estado = 201;
    } else if (p.contains('/bonos/vender/')) {
      final d = o.data as Map;
      cuerpo = {
        ..._bono('BON-NEW0V1', null, '${d['metodo_pago']}', (d['valor'] as num).toDouble(), (d['valor'] as num).toDouble(),
            365, creado: 0, factura: 'FAC-000481'),
        'vuelta': 0.0, 'venta_id': 481, 'numero_factura': 'FAC-000481',
      };
      estado = 201;
    } else if (p.contains('/bonos/validar/')) {
      cuerpo = _detalle;
    } else if (RegExp(r'/bonos/BON-[A-Z0-9]+/$').hasMatch(p)) {
      final codigo = RegExp(r'BON-[A-Z0-9]+').firstMatch(p)!.group(0)!;
      cuerpo = codigo == 'BON-2HD8LA'
          ? _detalle
          : (_lista.firstWhere((b) => b['codigo'] == codigo,
              orElse: () => _bono(codigo, null, 'otra_tienda', 25000, 25000, 365, origen: 'otra_tienda',
                  externa: 'Consentida Centro', papel: '0158', creado: 0)));
    } else if (p.contains('/bonos/')) {
      var l = _lista;
      if (q['estado'] == 'por_vencer') {
        l = [_lista[7], _lista[0], _lista[9]];
      } else if (q['origen'] == 'otra') {
        l = _lista.where((b) => b['origen'] == 'otra_tienda').toList();
      }
      cuerpo = l;
    } else if (p.contains('/devoluciones/autorizadores/')) {
      cuerpo = {
        'politica_plata': 'si', 'yo_autorizo': _yoAutorizo,
        'autorizadores': [
          {'id': 7, 'nombre': 'Leidy Estrada', 'rol': 'supervisor'},
          {'id': 2, 'nombre': 'Maria Moncayo', 'rol': 'admin'},
        ],
      };
    } else if (p.contains('/clientes/simple/')) {
      final buscar = '${q['q'] ?? ''}'.toLowerCase();
      cuerpo = <Map<String, dynamic>>[
        {'id': 11, 'nombre': 'Laura', 'apellido': 'Gustin', 'cedula_nit': '1087442310', 'telefono': '3165550192'},
        {'id': 12, 'nombre': 'Marta', 'apellido': 'Ruiz', 'telefono': '3005550130'},
        {'id': 13, 'nombre': 'Paola', 'apellido': 'Ríos', 'telefono': '3125550177'},
        {'id': 14, 'nombre': 'Nubia', 'apellido': 'Cabrera', 'telefono': '3005550148'},
      ].where((c) => '${c['nombre']} ${c['apellido']}'.toLowerCase().contains(buscar)).toList();
    } else if (p.contains('/config/cuentas/')) {
      cuerpo = [
        {'id': 1, 'nombre': 'Maria Moncayo · Nequi', 'tipo': 'nequi', 'tipo_display': 'Nequi', 'numero': '310 555 0192'},
        {'id': 2, 'nombre': 'Bancolombia ahorros', 'tipo': 'transferencia', 'tipo_display': 'Transferencia', 'numero': '***1234'},
        {'id': 3, 'nombre': 'Tarjeta Consentida Unicentro', 'tipo': 'tarjeta', 'tipo_display': 'Datáfono', 'numero': ''},
      ];
    } else {
      cuerpo = {};
    }
    return ResponseBody.fromString(jsonEncode(cuerpo), estado, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

Future<void> _montar(WidgetTester t, {String rol = 'cajero', VistaBonos vista = VistaBonos.lista,
    Size tam = const Size(1536, 660), String? codigo}) async {
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final auth = AuthProvider()
    ..entrarDePrueba(rol: rol, tiendaId: 1, tiendaNombre: 'Consentida Unicentro', empresaId: '1', nombre: 'Ginna R');
  final config = ConfigProvider();
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: auth),
      ChangeNotifierProvider.value(value: config),
      ChangeNotifierProvider(create: (_) => CajaProvider()),
    ],
    child: RepaintBoundary(
      key: marcoPc,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(body: BonosEscritorio(vistaInicial: vista, codigoInicial: codigo)),
      ),
    ),
  ));
  for (var i = 0; i < 6; i++) {
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));
    await t.pump(const Duration(milliseconds: 350));
  }
}

Future<void> _esperar(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));
    await t.pump(const Duration(milliseconds: 350));
  }
}

/// Espera a que se apague el brillo del último toque y toma la foto.
Future<void> _foto(WidgetTester t, String n) async {
  await t.pump(const Duration(seconds: 1));
  await fotoPc(t, n);
}

RequestOptions? _ultimo(String ruta) => _pedidos.lastWhere((o) => o.path.contains(ruta), orElse: () => RequestOptions());

void main() {
  setUpAll(() async {
    await letrasPc();
    // Letra de máquina (códigos y recibo) como en Windows.
    const consolas = r'C:\Windows\Fonts\consola.ttf';
    if (File(consolas).existsSync()) {
      await (FontLoader('monospace')..addFont(File(consolas).readAsBytes().then(ByteData.sublistView))).load();
    }
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient.instance.httpClientAdapter = _Falso();
    _pedidos.clear();
    _yoAutorizo = false;
  });

  testWidgets('lista: por usar, hoy en esta caja, origen y vencen', (t) async {
    await _montar(t);
    await _foto(t, 'bonos_lista.png');
    expect(find.text('Bonos de regalo'), findsOneWidget);
    expect(find.byKey(const Key('por_usar_total')), findsOneWidget);
    expect(find.text(r'$1.240.000'), findsOneWidget);
    expect(find.text('Otra tienda'), findsWidgets); // chip y pastilla
    expect(find.text('De Consentida Centro · papel 0141'), findsOneWidget);
    expect(find.text('Usó \$12.000 en FAC-000455'), findsOneWidget);
    expect((t.widget(find.byKey(const Key('hoy_vendidos'))) as Text).data, r'+$25.000');
    expect((t.widget(find.byKey(const Key('hoy_otra'))) as Text).data, r'$25.000');
    expect(find.text('Vencen en 30 días · \$95.000'), findsOneWidget);
    // La cajera ve solo su tienda; «hoy» es de su tienda.
    final res = _ultimo('/bonos/resumen/')!;
    expect(res.queryParameters['tienda_id'], '1');
    expect(res.queryParameters['hoy_tienda_id'], '1');

    await t.tap(find.byKey(const Key('origen_otra')));
    await _esperar(t);
    expect(_ultimo('/bonos/')!.queryParameters['origen'], 'otra');
    expect(find.text('BON-2HD8LA'), findsNothing);
    expect(find.text('BON-M0R5TT'), findsOneWidget);
  });

  testWidgets('buscar un código muestra cuánto le queda y abre el detalle', (t) async {
    await _montar(t, rol: 'admin');
    expect(_ultimo('/bonos/resumen/')!.queryParameters.containsKey('tienda_id'), isFalse); // admin: todas
    await t.enterText(find.byKey(const Key('bono_buscar')), 'BON-2HD8LA');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await _esperar(t);
    expect(find.byKey(const Key('bono_buscado')), findsOneWidget);
    expect(find.text('le quedan de \$30.000'), findsOneWidget);
    await _foto(t, 'bonos_buscado.png');
    await t.tap(find.byKey(const Key('bono_buscado')));
    await _esperar(t);
    expect(find.byKey(const Key('detalle_saldo')), findsOneWidget);
    expect(find.text('Se vendió'), findsOneWidget);
    expect(find.text('Lo usó en una compra'), findsOneWidget);
    expect(find.text('Vence pronto'), findsOneWidget);
    expect(find.byKey(const Key('detalle_cancelar')), findsOneWidget); // admin
    await _foto(t, 'bonos_detalle.png');
  });

  testWidgets('detalle de la cajera: sin cancelar; uno de otra tienda dice quién autorizó', (t) async {
    await _montar(t, vista: VistaBonos.detalle, codigo: 'BON-M0R5TT');
    expect(find.byKey(const Key('detalle_cancelar')), findsNothing);
    expect(find.text('Se registró de otra tienda'), findsOneWidget);
    expect(find.text('Ya lo pagó allá (aquí no entró plata)'), findsOneWidget);
    await _foto(t, 'bonos_detalle_otra.png');
  });

  testWidgets('vender: vueltas en efectivo y la cuenta de la transferencia', (t) async {
    await _montar(t, vista: VistaBonos.vender);
    await t.tap(find.byKey(const Key('valor_50000')));
    await t.pump();
    await t.tap(find.byKey(const Key('billete_100000')));
    await t.pump();
    expect((t.widget(find.byKey(const Key('vender_vueltas'))) as Text).data, r'$50.000');
    await t.tap(find.byKey(const Key('cli_11')));
    await t.pump();
    await _foto(t, 'bonos_vender_efectivo.png');

    await t.tap(find.byKey(const Key('metodo_transferencia')));
    await t.pump();
    expect(find.text('¿A QUÉ CUENTA ENTRA?'), findsOneWidget);
    expect(find.text('Tarjeta Consentida Unicentro'), findsNothing);
    await t.tap(find.byKey(const Key('vender_imprimir'))); // sin imprimir en la prueba
    await t.pump();
    await t.tap(find.byKey(const Key('vender_cobrar')));
    await t.pump();
    expect(find.byKey(const Key('vender_error')), findsOneWidget); // falta la cuenta
    await t.tap(find.byKey(const Key('cuenta_1')));
    await t.pump();
    await _foto(t, 'bonos_vender_transferencia.png');
    await t.tap(find.byKey(const Key('vender_cobrar')));
    await _esperar(t);
    final d = _ultimo('/bonos/vender/')!.data as Map;
    expect(d['valor'], 50000);
    expect(d['metodo_pago'], 'transferencia');
    expect(d['cuenta_destino'], 1);
    expect(d['cliente_id'], 11);
    expect(find.byKey(const Key('detalle_saldo')), findsOneWidget); // abre el bono nuevo
  });

  testWidgets('bono de otra tienda: no cobra, pide quién autoriza y su clave', (t) async {
    await _montar(t, vista: VistaBonos.otra);
    expect(find.byKey(const Key('tienda_Consentida Centro')), findsOneWidget);
    await t.enterText(find.byKey(const Key('otra_valor')), '25000');
    await t.enterText(find.byKey(const Key('otra_papel')), '0158');
    await t.pump();
    expect((t.widget(find.byKey(const Key('otra_preview_valor'))) as Text).data, r'$25.000');
    await t.tap(find.byKey(const Key('otra_registrar')));
    await t.pump();
    expect(find.text('Elige quién autoriza.'), findsOneWidget);
    await t.tap(find.byKey(const Key('otra_autoriza')));
    await t.pumpAndSettle();
    await t.tap(find.text('Leidy Estrada · supervisor').last);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('otra_registrar')));
    await t.pump();
    expect(find.text('Falta la clave de quien autoriza.'), findsOneWidget);
    await t.enterText(find.byKey(const Key('otra_clave')), '1234');
    await t.enterText(find.byKey(const Key('bono_buscar_cliente')), 'nubia');
    await _esperar(t);
    await t.tap(find.byKey(const Key('cli_14')));
    await t.pump();
    await _foto(t, 'bonos_otra_tienda.png');
    await t.tap(find.byKey(const Key('otra_registrar')));
    await _esperar(t);
    final d = _ultimo('/bonos/otra-tienda/')!.data as Map;
    expect(d['tienda_externa'], 'Consentida Centro');
    expect(d['valor'], 25000);
    expect(d['papel_numero'], '0158');
    expect(d['autoriza_id'], 7);
    expect(d['autoriza_password'], '1234');
    expect(d['cliente_id'], 14);
    expect(_pedidos.where((o) => o.path.contains('/bonos/vender/')), isEmpty); // no cobra
  });

  testWidgets('la supervisora autoriza ella misma; escribir otra tienda', (t) async {
    _yoAutorizo = true;
    await _montar(t, rol: 'supervisor', vista: VistaBonos.otra);
    expect(find.byKey(const Key('otra_clave')), findsNothing);
    expect(find.textContaining('Lo autorizas tú'), findsOneWidget);
    await t.tap(find.byKey(const Key('otra_escribir')));
    await t.pump();
    await t.enterText(find.byKey(const Key('otra_tienda_nombre')), 'Consentida Jardín Plaza');
    await t.enterText(find.byKey(const Key('otra_valor')), '40000');
    await t.pump();
    await t.tap(find.byKey(const Key('otra_registrar')));
    await _esperar(t);
    final d = _ultimo('/bonos/otra-tienda/')!.data as Map;
    expect(d['tienda_externa'], 'Consentida Jardín Plaza');
    expect(d.containsKey('autoriza_password'), isFalse);
  });

  for (final tam in const [Size(1280, 600), Size(1024, 560)]) {
    testWidgets('sin desbordes a ${tam.width.round()}×${tam.height.round()}', (t) async {
      for (final v in VistaBonos.values) {
        await _montar(t, vista: v, tam: tam, codigo: 'BON-2HD8LA');
        expect(t.takeException(), isNull, reason: '$v');
        await _foto(t, 'bonos_${v.name}_${tam.width.round()}.png');
      }
    });
  }
}
