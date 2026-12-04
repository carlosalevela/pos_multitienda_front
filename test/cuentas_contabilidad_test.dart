// Contabilidad › Cuentas.
//
// - Lee lo que manda el servidor (GET /config/cuentas-extracto/).
// - Comparar con lo que dice la app del banco, filtros y vista previa del
//   saldo inicial.
// - Pantalla en computador y en celular sin desbordes; el extracto y el
//   saldo inicial.
// - Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/models/cuentas_extracto.dart';
import 'package:pos_multitienda_app/screens/contabilidad/cuentas/tab_cuentas.dart';
import 'package:pos_multitienda_app/screens/inventario/widgets/inventario_movil.dart';
import 'package:pos_multitienda_app/services/cuentas_service.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
const _iconos =
    r'C:\dev\flutter_windows_3.35.4-stable\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf';
final _marco = GlobalKey();
final _hoy = DateTime(2026, 12, 3, 19, 15);   // jueves

Future<void> _cargarFuentes() async {
  Future<ByteData> leer(String p) async => ByteData.sublistView(await File(p).readAsBytes());
  const sans = [r'C:\Windows\Fonts\segoeui.ttf', r'C:\Windows\Fonts\seguisb.ttf', r'C:\Windows\Fonts\segoeuib.ttf'];
  if (sans.every((p) => File(p).existsSync())) {
    final f = FontLoader('TestSans');
    for (final p in sans) {
      f.addFont(leer(p));
    }
    await f.load();
    InventarioMovil.fuenteDePrueba = 'TestSans';
  } else {
    InventarioMovil.fuenteDePrueba = 'Roboto';
  }
  if (File(_iconos).existsSync()) {
    await (FontLoader('MaterialIcons')..addFont(leer(_iconos))).load();
  }
}

Future<void> _foto(WidgetTester t, String nombre) async {
  if (_shotDir.isEmpty) return;
  final ro = _marco.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final img = await ro.toImage(pixelRatio: 1.5);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_shotDir${Platform.pathSeparator}$nombre').writeAsBytes(png!.buffer.asUint8List());
  });
}

/// Forma de configuracion/cuentas_views.py.
const _json = '''
{
  "desde": "2026-11-30", "hasta": "2026-12-03", "entro": 2267000.0, "salio": 2463000.0,
  "cuentas": [
    {"id": 1, "nombre": "Nequi Carlos", "tipo": "nequi", "tipo_display": "Nequi", "numero": "312 456 7890",
     "tienda": null, "activo": true,
     "saldo_inicial": {"id": 9, "fecha": "2026-11-01", "monto": 1050000.0, "nota": "extracto",
                       "creado_por": "Carlos A.", "created_at": "2026-11-02T09:00:00-05:00"},
     "habia": 1240000.0, "entro": 221000.0, "salio": 613000.0, "deberia": 848000.0, "movimientos": 8},
    {"id": 2, "nombre": "DaviPlata tienda", "tipo": "daviplata", "tipo_display": "DaviPlata", "numero": "",
     "tienda": "Consentida 27", "activo": true,
     "saldo_inicial": {"id": 7, "fecha": "2026-11-15", "monto": 300000.0, "nota": "", "creado_por": "Carlos A.",
                       "created_at": "2026-11-15T09:00:00-05:00"},
     "habia": 410000.0, "entro": 186000.0, "salio": 0.0, "deberia": 596000.0, "movimientos": 3},
    {"id": 3, "nombre": "Bancolombia ahorros", "tipo": "transferencia", "tipo_display": "Transferencia Bancaria",
     "numero": "··· 4821", "tienda": null, "activo": true,
     "saldo_inicial": {"id": 5, "fecha": "2026-11-01", "monto": 2900000.0, "nota": "", "creado_por": "",
                       "created_at": "2026-11-01T09:00:00-05:00"},
     "habia": 3100000.0, "entro": 540000.0, "salio": 1850000.0, "deberia": 1790000.0, "movimientos": 6},
    {"id": 4, "nombre": "Datáfono Bancolombia", "tipo": "tarjeta", "tipo_display": "Datáfono / Tarjeta",
     "numero": "", "tienda": null, "activo": true, "saldo_inicial": null,
     "habia": null, "entro": 1320000.0, "salio": 0.0, "deberia": null, "movimientos": 21}
  ]
}
''';

const _movsJson = '''
[
  {"fecha": "2026-11-30T10:12:00-05:00", "tipo": "venta", "titulo": "Venta", "referencia": "FAC-000391",
   "detalle": "", "empleado": "Andrea R.", "tienda": "Consentida 27", "monto": 45000.0, "saldo": 1285000.0},
  {"fecha": "2026-11-30T15:40:00-05:00", "tipo": "abono_separado", "titulo": "Abono de separado",
   "referencia": "SEP-31", "detalle": "Laura M.", "empleado": "Andrea R.", "tienda": "Consentida 27",
   "monto": 30000.0, "saldo": 1315000.0},
  {"fecha": "2026-12-01T09:05:00-05:00", "tipo": "proveedor", "titulo": "Pago a proveedor",
   "referencia": "OC-0021", "detalle": "Textiles Andina", "empleado": "Carlos A.", "tienda": "Consentida 27",
   "monto": -480000.0, "saldo": 835000.0},
  {"fecha": "2026-12-01T17:22:00-05:00", "tipo": "venta", "titulo": "Venta", "referencia": "FAC-000398",
   "detalle": "parte por cuenta de \$37.000", "empleado": "Leidy E.", "tienda": "Morenita",
   "monto": 14000.0, "saldo": 849000.0},
  {"fecha": "2026-12-02T11:30:00-05:00", "tipo": "cambio_cobro", "titulo": "Cambio · cobró la diferencia",
   "referencia": "DEV-214", "detalle": "de FAC-000380", "empleado": "Leidy E.", "tienda": "Morenita",
   "monto": 12000.0, "saldo": 861000.0},
  {"fecha": "2026-12-02T18:00:00-05:00", "tipo": "gasto", "titulo": "Gasto", "referencia": "Internet",
   "detalle": "Claro", "empleado": "Carlos A.", "tienda": "Consentida 27", "monto": -95000.0, "saldo": 766000.0},
  {"fecha": "2026-12-03T12:15:00-05:00", "tipo": "devolucion", "titulo": "Devolución · devolvió la plata",
   "referencia": "DEV-216", "detalle": "de FAC-000405", "empleado": "Andrea R.", "tienda": "Consentida 27",
   "monto": -38000.0, "saldo": 728000.0},
  {"fecha": "2026-12-03T16:48:00-05:00", "tipo": "venta", "titulo": "Venta", "referencia": "FAC-000410",
   "detalle": "", "empleado": "Andrea R.", "tienda": "Consentida 27", "monto": 120000.0, "saldo": 848000.0}
]
''';

CuentasDatos _datos() => CuentasDatos.fromJson(jsonDecode(_json) as Map<String, dynamic>);
List<MovimientoCuenta> _movs() => [
      for (final m in jsonDecode(_movsJson) as List) MovimientoCuenta.fromJson(m as Map<String, dynamic>),
    ];

class _Falso extends CuentasService {
  final pedidos = <String>[];
  final saldos = <Map<String, dynamic>>[];

  @override
  Future<Map<String, dynamic>> extracto({int? tiendaId, String? empresaId,
      required String desde, required String hasta}) async {
    pedidos.add('extracto $desde $hasta t=$tiendaId');
    return {'success': true, 'data': _datos()};
  }

  @override
  Future<Map<String, dynamic>> movimientos({required int cuentaId, int? tiendaId, String? empresaId,
      required String desde, required String hasta}) async {
    pedidos.add('movs $cuentaId');
    return {'success': true, 'data': cuentaId == 1 ? _movs() : <MovimientoCuenta>[]};
  }

  @override
  Future<Map<String, dynamic>> historialSaldos(int cuentaId) async =>
      {'success': true, 'data': <SaldoInicialCuenta>[]};

  @override
  Future<Map<String, dynamic>> ponerSaldo(int cuentaId,
      {required String fecha, required double monto, String nota = ''}) async {
    saldos.add({'cuenta': cuentaId, 'fecha': fecha, 'monto': monto, 'nota': nota});
    return {'success': true, 'data': SaldoInicialCuenta(id: 1, fecha: DateTime.parse(fecha), monto: monto)};
  }
}

Future<_Falso> _montar(WidgetTester t, Size tam, {int? tiendaId}) async {
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final falso = _Falso();
  await t.pumpWidget(MaterialApp(
    locale: const Locale('es', 'CO'),
    supportedLocales: const [Locale('es', 'CO')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (_, child) => RepaintBoundary(key: _marco, child: child),
    home: Scaffold(
      backgroundColor: const Color(0xFFF2F4F6),
      body: Padding(
        padding: EdgeInsets.all(tam.width >= 760 ? 24 : 0),
        child: TabCuentas(tiendaId: tiendaId, service: falso, reloj: () => _hoy),
      ),
    ),
  ));
  await t.pumpAndSettle();
  return falso;
}

void main() {
  setUpAll(_cargarFuentes);

  group('datos', () {
    test('lee el resumen y los movimientos', () {
      final d = _datos();
      expect(d.cuentas, hasLength(4));
      expect(d.cuenta(1)!.deberia, 848000);
      expect(d.cuenta(1)!.saldoInicial!.creadoPor, 'Carlos A.');
      expect(d.cuenta(4)!.tieneSaldo, isFalse);
      expect(d.cuenta(4)!.etiquetaTipo, 'DATÁFONO');
      expect(d.cuenta(2)!.tienda, 'Consentida 27');
      final m = _movs();
      expect(m.first.entra, isTrue);
      expect(m[2].monto, -480000);
    });

    test('filtro de entradas y salidas', () {
      final m = _movs();
      expect(filtrarMovs(m, FiltroMovs.todo), hasLength(8));
      expect(filtrarMovs(m, FiltroMovs.entradas), hasLength(5));
      expect(filtrarMovs(m, FiltroMovs.salidas).map((x) => x.referencia), ['OC-0021', 'Internet', 'DEV-216']);
    });

    test('comparar con lo que dice la app del banco', () {
      expect(comparar(848000, 848000).texto, 'Cuadra');
      expect(comparar(848000, 842000), (texto: 'Faltan \$6.000', signo: -1));
      expect(comparar(848000, 850500), (texto: 'Sobran \$2.500', signo: 1));
    });

    test('vista previa del saldo inicial', () {
      final m = _movs();
      final desde = DateTime(2026, 11, 30);
      // Desde el lunes: todo lo del período.
      expect(deberiaConSaldo(dia: desde, monto: 1000000, desdePeriodo: desde, movs: m), 1000000 - 392000);
      // Desde el 2 dic: solo lo de ese día en adelante (12.000 − 95.000 − 38.000 + 120.000).
      expect(deberiaConSaldo(dia: DateTime(2026, 12, 2), monto: 500000, desdePeriodo: desde, movs: m), 499000);
      // Antes del período no se sabe sin preguntarle al servidor.
      expect(deberiaConSaldo(dia: DateTime(2026, 11, 1), monto: 1, desdePeriodo: desde, movs: m), isNull);
    });

    test('formatos', () {
      expect(plataCuenta(848000), '\$848.000');
      expect(plataSigno(-613000), '−\$613.000');
      expect(plataSigno(221000), '+\$221.000');
      expect(horaCuenta(DateTime(2026, 12, 3, 16, 48)), '4:48 p. m.');
      expect(horaCuenta(DateTime(2026, 12, 3, 0, 5)), '12:05 a. m.');
      expect(grupoDiaCuenta(DateTime(2026, 12, 3, 9), _hoy), 'HOY · 3 DIC');
      expect(grupoDiaCuenta(DateTime(2026, 12, 2, 9), _hoy), 'AYER · 2 DIC');
      expect(grupoDiaCuenta(DateTime(2026, 12, 1, 9), _hoy), 'MAR 1 DIC');
    });
  });

  group('computador', () {
    for (final ancho in [800.0, 1100.0, 1440.0]) {
      testWidgets('sin desbordes a $ancho px', (t) async {
        await _montar(t, Size(ancho, 1000));
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('tarjetas, extracto con saldo corrido y comparar', (t) async {
      final falso = await _montar(t, const Size(1280, 1500));
      expect(falso.pedidos.first, 'extracto 2026-11-30 2026-12-03 t=null');
      expect(falso.pedidos, contains('movs 1'));
      expect(find.text('+\$2.267.000'), findsOneWidget);
      expect(find.text('−\$2.463.000'), findsOneWidget);
      expect(find.text('Extracto · Nequi Carlos'), findsOneWidget);
      expect(find.text('Había al empezar el período'), findsOneWidget);
      expect(find.text('−480.000'), findsOneWidget);
      expect(find.text('1.315.000'), findsNothing);   // el saldo va con $
      expect(find.text('\$1.315.000'), findsOneWidget);
      expect(find.textContaining('Sin saldo inicial: no se sabe'), findsOneWidget);
      // Con todas las tiendas, se ve la tienda del movimiento.
      expect(find.textContaining('Morenita'), findsWidgets);
      await t.enterText(find.byType(TextField), '842000');
      await t.pump();
      expect(find.text('Faltan \$6.000'), findsOneWidget);
      await _foto(t, 'cuentas_pc.png');

      // Solo salidas: sin saldo corrido (no tendría sentido).
      await t.tap(find.text('Salidas'));
      await t.pump();
      expect(find.text('+45.000'), findsNothing);
      expect(find.text('−95.000'), findsOneWidget);
      expect(find.text('Había al empezar el período'), findsNothing);
    });

    testWidgets('otra cuenta y período', (t) async {
      final falso = await _montar(t, const Size(1280, 1100), tiendaId: 3);
      await t.tap(find.text('DaviPlata tienda'));
      await t.pumpAndSettle();
      expect(falso.pedidos.last, 'movs 2');
      expect(find.text('Extracto · DaviPlata tienda'), findsOneWidget);
      expect(find.text('Esta cuenta no se movió en el período.'), findsOneWidget);
      await t.tap(find.text('Este mes'));
      await t.pumpAndSettle();
      expect(falso.pedidos.where((p) => p.startsWith('extracto')).last, 'extracto 2026-12-01 2026-12-03 t=3');
      await t.tap(find.text('Hoy'));
      await t.pumpAndSettle();
      expect(falso.pedidos.where((p) => p.startsWith('extracto')).last, 'extracto 2026-12-03 2026-12-03 t=3');
    });

    testWidgets('poner el saldo inicial del datáfono', (t) async {
      final falso = await _montar(t, const Size(1280, 1100));
      await t.tap(find.textContaining('Sin saldo inicial: no se sabe', findRichText: true));
      await t.pumpAndSettle();
      expect(find.text('Saldo inicial · Datáfono Bancolombia'), findsOneWidget);
      final campos = find.descendant(of: find.byType(SaldoInicialForm), matching: find.byType(TextField));
      await t.enterText(campos.first, '2380000');
      await t.pump();
      // Desde el lunes (inicio del período): 2.380.000 + 1.320.000 que entraron.
      expect(find.textContaining('\$3.700.000'), findsOneWidget);
      await _foto(t, 'cuentas_saldo_inicial.png');
      await t.tap(find.text('Guardar saldo'));
      await t.pumpAndSettle();
      expect(falso.saldos.single, {'cuenta': 4, 'fecha': '2026-11-30', 'monto': 2380000.0, 'nota': ''});
      expect(find.text('Saldo inicial guardado'), findsOneWidget);
    });
  });

  group('celular', () {
    for (final ancho in [360.0, 390.0, 430.0]) {
      testWidgets('sin desbordes a $ancho px', (t) async {
        await _montar(t, Size(ancho, 844));
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('tarjetas y extracto de una cuenta', (t) async {
      final falso = await _montar(t, const Size(390, 900));
      expect(falso.pedidos.where((p) => p.startsWith('movs')), isEmpty);   // aún no
      expect(find.text('\$848.000'), findsOneWidget);
      expect(find.textContaining('Sin saldo inicial.'), findsOneWidget);
      await _foto(t, 'cuentas_movil.png');

      await t.tap(find.text('Nequi Carlos'));
      await t.pumpAndSettle();
      expect(falso.pedidos.last, 'movs 1');
      expect(find.text('HOY · 3 DIC'), findsOneWidget);
      expect(find.text('AYER · 2 DIC'), findsOneWidget);
      expect(find.text('Había el 30 nov'), findsOneWidget);
      await t.enterText(find.byType(TextField), '848000');
      await t.pump();
      expect(find.text('Cuadra'), findsOneWidget);
      expect(t.takeException(), isNull);
      await _foto(t, 'cuentas_movil_extracto.png');
      await t.tap(find.text('Entradas'));
      await t.pump();
      expect(find.text('−\$480.000'), findsNothing);
      expect(find.text('+\$120.000'), findsOneWidget);
    });
  });
}
