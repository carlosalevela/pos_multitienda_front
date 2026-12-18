// Formatos diarios en el computador (rediseño del 17 dic 2026), al tamaño
// real (1536×660):
//   • Turnos del mes con cuadró / sobró / faltó, filtros y cambio de mes.
//   • El turno elegido: cuadros, cuadre, planilla de 14 conceptos (la misma
//     del papel), nota y por dónde entró la plata.
//   • Si el detalle no llega, lo dice con «Reintentar» (antes armaba el
//     formato con la lista corta y salían números en $0 sin avisar).
//   • «Ver planilla grande» con el formato oficial resaltado.
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:pos_multitienda_app/core/api_client.dart';
import 'package:pos_multitienda_app/models/sesion_historial.dart';
import 'package:pos_multitienda_app/providers/auth_provider.dart';
import 'package:pos_multitienda_app/providers/config_provider.dart';
import 'package:pos_multitienda_app/screens/caja/widgets/registro_movimiento_diario.dart';
import 'package:pos_multitienda_app/screens/formatos/formatos_diarios_screen.dart';
import 'package:pos_multitienda_app/screens/formatos/pc/formato_vista.dart';
import 'package:pos_multitienda_app/screens/formatos/pc/formatos_escritorio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ayuda_pc.dart';

// ── Turnos de prueba (diciembre 2026) ─────────────────────────

Map<String, dynamic> _base(int id, int dia, String quien, {int h1 = 8, int m1 = 0, int h2 = 19, int m2 = 0}) => {
      'id': id, 'estado': 'cerrada', 'empleado_nombre': quien, 'tienda_nombre': 'Consentida Boutique 27',
      'fecha_apertura': DateTime(2026, 12, dia, h1, m1).toIso8601String(),
      'fecha_cierre': DateTime(2026, 12, dia, h2, m2).toIso8601String(),
      'saldo_inicial': '100000.00',
    };

final _turnos = <int, Map<String, dynamic>>{
  // Sobró: efectivo, datáfono, un abono y un gasto.
  114: {
    ..._base(114, 14, 'Ginna Montilla', m1: 1, m2: 22),
    'ventas_efectivo': '30022', 'ventas_tarjeta': '20000', 'ventas_total': '50022', 'num_transacciones': 3,
    'abonos_efectivo': '130000', 'abonos_total': '130000', 'num_abonos': 1,
    'gastos_total': '5000', 'num_gastos': 1,
    'gastos_detalle': [{'categoria': 'mantenimiento', 'monto': '5000', 'metodo_pago': 'efectivo'}],
    'monto_final_sistema': '255022', 'monto_final_real': '260000', 'diferencia': '4978',
    'observaciones': 'hay en caja 150000',
  },
  // Cuadró: transferencias a Nequi y Bancolombia (muchas columnas).
  112: {
    ..._base(112, 13, 'Ginna Montilla', m1: 10, h2: 20, m2: 5),
    'ventas_efectivo': '222700', 'ventas_tarjeta': '104900', 'ventas_transferencia': '84700',
    'ventas_total': '412300', 'num_transacciones': 11,
    'ventas_detalle': [
      {'metodo_pago': 'transferencia', 'total': '44700', 'monto_transferencia': '44700', 'cuenta_tipo': 'nequi', 'productos': [{}]},
      {'metodo_pago': 'transferencia', 'total': '40000', 'monto_transferencia': '40000', 'cuenta_tipo': 'ahorros', 'productos': [{}]},
    ],
    'abonos_transferencia': '40000', 'abonos_total': '40000', 'num_abonos': 1,
    'abonos_detalle': [{'metodo_pago': 'transferencia', 'monto': '40000', 'cuenta_tipo': 'nequi', 'descripcion': 'Abono'}],
    'monto_final_sistema': '322700', 'monto_final_real': '322700', 'diferencia': '0',
  },
  // Cuadró, pero su detalle falla la primera vez.
  110: {
    ..._base(110, 12, 'Leidy Estrada', h1: 9, h2: 19, m2: 40),
    'ventas_efectivo': '88900', 'ventas_total': '88900', 'num_transacciones': 6,
    'monto_final_sistema': '188900', 'monto_final_real': '188900', 'diferencia': '0',
  },
  // Faltó: sin ventas.
  108: {
    ..._base(108, 11, 'Ginna Montilla', m1: 5, m2: 15),
    'ventas_total': '0', 'num_transacciones': 0,
    'monto_final_sistema': '100000', 'monto_final_real': '80000', 'diferencia': '-20000',
    'observaciones': 'faltan 20 mil, no sé de qué',
  },
};

final _pedidos = <RequestOptions>[];
bool _listaFalla = false;
final _detalleFallas = <int>{};

class _Falso implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<List<int>>? _, Future<void>? __) async {
    _pedidos.add(o);
    final p = o.path;
    var estado = 200;
    Object cuerpo = [];
    final det = RegExp(r'/caja/historial/(\d+)/$').firstMatch(p);
    if (det != null) {
      final id = int.parse(det.group(1)!);
      if (_detalleFallas.remove(id)) {
        estado = 500;
        cuerpo = {'detail': 'caído'};
      } else {
        cuerpo = _turnos[id]!;
      }
    } else if (p.contains('/caja/historial/')) {
      if (_listaFalla) {
        estado = 500;
        cuerpo = {'detail': 'caído'};
      } else {
        final desde = o.queryParameters['desde']?.toString() ?? '';
        // Como el servidor: la lista sin lo contado ni la nota.
        final filas = desde.startsWith('2026-12')
            ? _turnos.values.map((t) => {...t}..remove('monto_final_real')..remove('observaciones')).toList()
            : <Map<String, dynamic>>[];
        cuerpo = {'results': filas, 'count': filas.length};
      }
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

Future<void> _montar(WidgetTester t, {Size tam = const Size(1536, 660), Widget? hijo}) async {
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final auth = AuthProvider()
    ..entrarDePrueba(rol: 'cajero', tiendaId: 1, tiendaNombre: 'Consentida Boutique 27', empresaId: '1', nombre: 'Ginna Montilla');
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: auth),
      ChangeNotifierProvider(create: (_) => ConfigProvider()),
    ],
    child: RepaintBoundary(
      key: marcoPc,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(body: hijo ?? FormatosEscritorio(mesInicial: DateTime(2026, 12))),
      ),
    ),
  ));
  await _esperar(t, 8);
}

Future<void> _foto(WidgetTester t, String n) async {
  await t.pump(const Duration(milliseconds: 500));
  await fotoPc(t, n);
}

Future<void> _tocar(WidgetTester t, Finder f) async {
  await t.tap(f);
  await _esperar(t);
}

String _texto(WidgetTester t, String k) => t.widget<Text>(find.byKey(Key(k))).data!;

void main() {
  setUpAll(letrasPc);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient.instance.httpClientAdapter = _Falso();
    _pedidos.clear();
    _listaFalla = false;
    _detalleFallas.clear();
  });

  test('la vista del turno: columnas con movimiento y por dónde entró la plata', () {
    final v = VistaTurno.de(SesionHistorial.fromJson(_turnos[112]!));
    expect(v.columnas, [MedioPago.efectivo, MedioPago.datafono, MedioPago.bancolombia, MedioPago.nequi]);
    expect(v.filas.length, 14);
    expect(v.filas.last.concepto, 'TOTAL EFECTIVO ENTREGADO');
    expect(v.filas.firstWhere((f) => f.concepto == 'GASTOS').vacia, isTrue);
    final entro = {for (final e in v.entro) e.medio: e.valor};
    expect(entro, {
      MedioPago.efectivo: 222700, MedioPago.datafono: 104900, MedioPago.nequi: 84700, MedioPago.bancolombia: 40000,
    });
    expect(v.cuadre, Cuadre.cuadro);

    final s = VistaTurno.de(SesionHistorial.fromJson(_turnos[114]!));
    expect(s.cuadre, Cuadre.sobro);
    expect(s.entroTotal, 180022);
    expect(s.gastoPrincipal, 'mantenimiento');
    expect(plataCorta(1200000), r'$1,2 M');
    expect(horasTurno(SesionHistorial.fromJson(_turnos[114]!)), '8:01 – 7:22 p. m.');
  });

  testWidgets('el mes, la lista y el turno que sobró', (t) async {
    await _montar(t);
    // Pidió el mes entero al servidor.
    final lista = _pedidos.firstWhere((o) => o.path.endsWith('/caja/historial/'));
    expect(lista.queryParameters['desde'], '2026-12-01');
    expect(lista.queryParameters['hasta'], '2026-12-31');
    expect(lista.queryParameters['mis_sesiones'], 'true');

    expect(_texto(t, 'fmt_mes'), 'Diciembre 2026');
    expect(find.text('Sobró \$4.978'), findsOneWidget);
    expect(find.text('Faltó \$20.000'), findsOneWidget);
    expect(find.text('8:01 – 7:22 p. m. · 3 ventas'), findsOneWidget);
    expect(find.textContaining('sin ventas'), findsWidgets);

    // Abre el más nuevo, con el detalle (lo contado y la nota).
    expect(_texto(t, 'fmt_titulo'), 'Lunes 14 de diciembre');
    expect(_texto(t, 'fmt_cuadre_valor'), '+\$4.978');
    expect(find.text('SOBRÓ'), findsOneWidget);
    expect(find.text('\$255.022'), findsOneWidget);
    expect(find.text('\$260.000'), findsOneWidget);
    expect(_texto(t, 'fmt_vendieron'), '\$50.022');
    expect(_texto(t, 'fmt_gastos'), '−\$5.000');
    expect(find.text('1 · mantenimiento'), findsOneWidget);
    expect(_texto(t, 'fmt_entro_total'), '\$180.022');
    expect(find.text('«hay en caja 150000»'), findsOneWidget);
    // Los 14 conceptos, como en el papel.
    expect(find.byKey(const Key('fmt_fila_VENTAS EN CAJA')), findsOneWidget);
    expect(find.byKey(const Key('fmt_fila_BONOS + DIFERENCIA')), findsOneWidget);
    expect(find.byKey(const Key('fmt_fila_TOTAL EFECTIVO ENTREGADO')), findsOneWidget);
    expect(find.text('\$160.000'), findsWidgets);
    // Nada se sale de la pantalla.
    expect(t.getRect(find.byKey(const Key('fmt_fila_TOTAL EFECTIVO ENTREGADO'))).bottom, lessThan(660));
    await _foto(t, 'formatos_1_sobro.png');
  });

  testWidgets('un turno que cuadró con transferencias: más columnas', (t) async {
    await _montar(t);
    await _tocar(t, find.byKey(const Key('fmt_turno_112')));
    expect(_texto(t, 'fmt_titulo'), 'Domingo 13 de diciembre');
    expect(find.text('CUADRÓ EXACTO'), findsOneWidget);
    expect(_texto(t, 'fmt_cuadre_valor'), r'$0');
    expect(find.text('NEQUI'), findsOneWidget);
    expect(find.text('BANCOL.'), findsOneWidget);
    expect(find.text('Sin nota'), findsOneWidget);
    expect(_texto(t, 'fmt_entro_total'), '\$452.300');
    expect(find.textContaining('Columnas sin movimiento: Davivienda, Daviplata, Bono.'), findsOneWidget);
    await _foto(t, 'formatos_2_cuadro.png');
  });

  testWidgets('filtro «Faltó» y su turno', (t) async {
    await _montar(t);
    await _tocar(t, find.byKey(const Key('fmt_filtro_falto')));
    expect(find.byKey(const Key('fmt_turno_108')), findsOneWidget);
    expect(find.byKey(const Key('fmt_turno_114')), findsNothing);
    await _tocar(t, find.byKey(const Key('fmt_turno_108')));
    expect(_texto(t, 'fmt_cuadre_valor'), '−\$20.000');
    expect(find.text('FALTÓ'), findsOneWidget);
    expect(find.text('«faltan 20 mil, no sé de qué»'), findsOneWidget);
    expect(find.text('Este turno no entró plata'), findsOneWidget);
    await _foto(t, 'formatos_3_falto.png');
  });

  testWidgets('si el detalle no llega, lo dice y deja reintentar', (t) async {
    _detalleFallas.add(110);
    await _montar(t);
    await _tocar(t, find.byKey(const Key('fmt_turno_110')));
    expect(find.text('No se pudo cargar este formato'), findsOneWidget);
    // No muestra números a medias.
    expect(find.byKey(const Key('fmt_cuadre_valor')), findsNothing);
    await _foto(t, 'formatos_4_sin_detalle.png');
    await _tocar(t, find.byKey(const Key('fmt_detalle_reintentar')));
    expect(_texto(t, 'fmt_titulo'), 'Sábado 12 de diciembre');
    expect(_texto(t, 'fmt_vendieron'), '\$88.900');
  });

  testWidgets('ver planilla grande: el formato oficial resaltado', (t) async {
    await _montar(t);
    await _tocar(t, find.byKey(const Key('fmt_grande')));
    expect(find.text('Registro de movimiento diario'), findsOneWidget);
    final hoja = t.widget<RegistroMovimientoDiario>(find.byType(RegistroMovimientoDiario));
    expect(hoja.resaltar, isTrue);
    expect(find.byKey(const Key('fmt_grande_whatsapp')), findsOneWidget);
    expect(find.byKey(const Key('fmt_grande_guardar')), findsOneWidget);
    expect(find.byKey(const Key('fmt_grande_imprimir')), findsOneWidget);
    await _foto(t, 'formatos_5_grande.png');
    await _tocar(t, find.byKey(const Key('fmt_grande_cerrar')));
    expect(find.byType(RegistroMovimientoDiario), findsNothing);
  });

  testWidgets('mes anterior sin turnos y la lista caída', (t) async {
    await _montar(t);
    await _tocar(t, find.byKey(const Key('fmt_mes_ant')));
    expect(_texto(t, 'fmt_mes'), 'Noviembre 2026');
    expect(find.text('Sin turnos cerrados en noviembre'), findsOneWidget);
    expect(_pedidos.last.queryParameters['desde'], '2026-11-01');

    _listaFalla = true;
    await _tocar(t, find.byKey(const Key('fmt_mes_sig')));
    expect(find.text('No se pudieron cargar los turnos'), findsOneWidget);
    _listaFalla = false;
    await _tocar(t, find.byKey(const Key('fmt_reintentar')));
    expect(find.byKey(const Key('fmt_turno_114')), findsOneWidget);
  });

  testWidgets('en el computador Formatos diarios abre la pantalla nueva; angosto, la lista', (t) async {
    await _montar(t, hijo: const FormatosDiariosScreen());
    expect(find.byType(FormatosEscritorio), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await _montar(t, tam: const Size(800, 700), hijo: const FormatosDiariosScreen());
    expect(find.byType(FormatosEscritorio), findsNothing);
  });
}
