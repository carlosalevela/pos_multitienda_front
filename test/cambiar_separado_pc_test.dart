// «Cambiar» un separado en el computador: ventana por pasos
// (¿Qué pasó? → Elegir → Revisar y guardar) con su consejo, y el abono
// corregido en el panel del tablero. Alto real: 1536×660.
//
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/models/cuenta_bancaria.dart';
import 'package:pos_multitienda_app/models/producto.dart';
import 'package:pos_multitienda_app/models/separado.dart';
import 'package:pos_multitienda_app/screens/separados/pc/cambiar_separado_pc.dart';
import 'package:pos_multitienda_app/screens/separados/pc/separados_tablero.dart';

import 'ayuda_pc.dart';

final _hoy = DateTime(2026, 12, 18, 10, 30);

Separado _sep({Map<String, dynamic>? corregido, String estado = 'activo'}) => Separado.fromJson({
      'id': 24, 'tienda': 1, 'tienda_nombre': 'Centro', 'cliente': 7, 'cliente_nombre': 'Ana Gómez',
      'cliente_telefono': '3105550192', 'empleado_nombre': 'Viviana López',
      'total': '150000', 'abono_acumulado': '90000', 'saldo_pendiente': '60000',
      'fecha_limite': '2026-12-15', 'estado': estado, 'created_at': '2026-11-18T10:00:00',
      'motivo_cancelacion': '',
      'detalles': [
        {'id': 240, 'producto': 501, 'producto_nombre': 'Chaqueta de jean · M', 'cantidad': '1',
         'precio_unitario': '150000', 'subtotal': '150000'},
      ],
      'abonos': [
        {'id': 241, 'separado': 24, 'monto': '50000', 'metodo_pago': 'efectivo',
         'created_at': '2026-11-18T10:00:00', 'empleado_nombre': 'Viviana López'},
        {'id': 242, 'separado': 24, 'monto': '20000', 'metodo_pago': 'efectivo',
         'created_at': '2026-12-12T12:00:00', 'empleado_nombre': 'Ginna Ruiz', 'corregido': corregido},
        {'id': 243, 'separado': 24, 'monto': '20000', 'metodo_pago': 'bono',
         'created_at': '2026-12-14T12:00:00', 'empleado_nombre': 'Ginna Ruiz'},
      ],
    });

final _cuentas = [
  CuentaBancaria.fromJson({'id': 1, 'nombre': 'Nequi', 'tipo': 'nequi', 'activo': true}),
  CuentaBancaria.fromJson({'id': 2, 'nombre': 'Bancolombia', 'tipo': 'ahorros', 'activo': true}),
  CuentaBancaria.fromJson({'id': 3, 'nombre': 'Datáfono Redeban', 'tipo': 'tarjeta', 'activo': true}),
];

Producto _p(int id, String n, num precio, num stock) =>
    Producto.fromJson({'id': id, 'nombre': n, 'precio_venta': precio, 'stock_actual': stock});

final _catalogo = [
  _p(502, 'Chaqueta de jean · L', 150000, 2),
  _p(503, 'Chaqueta de jean negra · M', 165000, 1),
  _p(504, 'Chaqueta de jean · S', 150000, 0),
  _p(505, 'Chaqueta de jean niña', 80000, 4),
];

final _llamadas = <String>[];

ServiciosCambioSep _servicios() => ServiciosCambioSep(
      pago: ({required abonoId, required metodo, cuentaId, motivo = '', soloVer = false}) async {
        _llamadas.add('pago $abonoId $metodo $cuentaId «$motivo» ${soloVer ? 'ver' : 'guardar'}');
        return {
          'success': true,
          'data': {
            'antes': 'efectivo',
            'despues': 'transferencia · Nequi',
            'turno': {
              'id': 87, 'estado': 'cerrada', 'fecha': '2026-12-12', 'empleado': 'Ginna Ruiz',
              'debia_antes': 342700, 'debia_despues': 322700, 'contado': 322700,
              'diferencia_antes': -20000, 'diferencia_despues': 0,
            },
          },
        };
      },
      producto: ({required detalle, required nuevo, required motivo}) async {
        _llamadas.add('producto ${detalle.id} ${nuevo.id} «$motivo»');
        return null;
      },
      fecha: (f, motivo) async {
        _llamadas.add('fecha ${f.toIso8601String().substring(0, 10)} «$motivo»');
        return null;
      },
      buscarProductos: (q) async => _catalogo,
    );

String? _aviso;

Future<void> _abrir(WidgetTester t, {bool admin = true, bool supervisor = false, Separado? s}) async {
  t.view.physicalSize = const Size(1536, 660);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  _aviso = null;
  await t.pumpWidget(RepaintBoundary(
    key: marcoPc,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFFECFDF5),
        body: Builder(
          builder: (ctx) => Center(
            child: ElevatedButton(
              key: const Key('abrir'),
              onPressed: () async => _aviso = await mostrarCambiarSeparado(ctx,
                  separado: s ?? _sep(),
                  puedePago: admin,
                  puedeProducto: admin || supervisor,
                  cuentas: _cuentas,
                  servicios: _servicios(),
                  hoy: _hoy),
              child: const Text('Cambiar'),
            ),
          ),
        ),
      ),
    ),
  ));
  await t.tap(find.byKey(const Key('abrir')));
  await t.pumpAndSettle();
}

Future<void> _toca(WidgetTester t, String k) async {
  await t.tap(find.byKey(Key(k)));
  await t.pumpAndSettle();
}

bool _activo(WidgetTester t) => t.widget<InkWell>(find.byKey(const Key('cs_siguiente'))).onTap != null;

void _cabe(WidgetTester t) {
  expect(t.takeException(), isNull);
  for (final k in ['cs_siguiente', 'cs_consejo']) {
    expect(t.getRect(find.byKey(Key(k))).bottom, lessThanOrEqualTo(660), reason: '$k se sale por abajo');
  }
}

void main() {
  setUpAll(letrasPc);
  setUp(_llamadas.clear);

  testWidgets('paso 1: tres opciones con quién puede, consejo y Siguiente apagado', (t) async {
    await _abrir(t);
    expect(find.text('Cambiar el separado #24'), findsOneWidget);
    for (final k in ['pago', 'producto', 'fecha']) {
      expect(find.byKey(Key('cs_opcion_$k')), findsOneWidget);
    }
    expect(find.text('SOLO ADMIN'), findsOneWidget);
    expect(find.textContaining('Cancelar separado'), findsOneWidget);
    expect(_activo(t), isFalse);
    _cabe(t);
    await fotoPc(t, 'cambiar_paso1.png');
  });

  testWidgets('cajero: no puede tocar el pago, sí el producto y la fecha', (t) async {
    await _abrir(t, admin: false, supervisor: true);
    expect(find.text('Solo el administrador'), findsOneWidget);
    expect(find.text('TODOS'), findsNWidgets(2));
    await _toca(t, 'cs_opcion_pago');
    expect(find.byKey(const Key('cs_metodo_efectivo')), findsNothing);
    await _toca(t, 'cs_opcion_producto');
    expect(find.byKey(const Key('cs_buscar')), findsOneWidget);
    await _toca(t, 'cs_atras');
    await _toca(t, 'cs_opcion_fecha');
    expect(find.byKey(const Key('cs_dias_15')), findsOneWidget);
  });

  testWidgets('pago: elegir abono, Nequi, ver cómo queda el turno y guardar con motivo', (t) async {
    await _abrir(t);
    await _toca(t, 'cs_opcion_pago');
    // El de bono no sale; el último pago va elegido.
    expect(find.byKey(const Key('cs_abono_243')), findsNothing);
    expect(find.byKey(const Key('cs_abono_241')), findsOneWidget);
    expect(find.text('Separó · 18 nov'), findsOneWidget);
    // Mismo método: no deja seguir.
    await _toca(t, 'cs_metodo_efectivo');
    expect(_activo(t), isFalse);
    await _toca(t, 'cs_metodo_tarjeta');
    // Solo una tarjeta: queda elegida sola.
    expect(find.byKey(const Key('cs_cuenta_3')), findsOneWidget);
    expect(find.byKey(const Key('cs_cuenta_1')), findsNothing);
    expect(_activo(t), isTrue);
    await _toca(t, 'cs_metodo_transferencia');
    expect(_activo(t), isFalse, reason: 'dos cuentas: hay que elegir una');
    await _toca(t, 'cs_cuenta_1');
    expect(_activo(t), isTrue);
    _cabe(t);
    await fotoPc(t, 'cambiar_pago_paso2.png');

    await _toca(t, 'cs_siguiente');
    expect(_llamadas, ['pago 242 transferencia 1 «» ver']);
    expect(find.text('Faltó \$20.000'), findsOneWidget);
    expect(find.text('Cuadró'), findsOneWidget);
    expect(t.widget<Text>(find.byKey(const Key('cs_ahora'))).data, 'transferencia · Nequi');
    expect(_activo(t), isFalse, reason: 'el motivo es obligatorio');
    await t.tap(find.text('Pagó por Nequi'));
    await t.pumpAndSettle();
    expect(_activo(t), isTrue);
    _cabe(t);
    await fotoPc(t, 'cambiar_pago_paso3.png');

    await _toca(t, 'cs_siguiente');
    expect(_llamadas.last, 'pago 242 transferencia 1 «Pagó por Nequi» guardar');
    expect(find.byType(CambiarSeparadoPc), findsNothing);
    expect(_aviso, contains('turno #87 quedó: Cuadró'));
  });

  testWidgets('producto: los sin unidades o más baratos que lo pagado salen apagados', (t) async {
    await _abrir(t, admin: false, supervisor: true);
    await _toca(t, 'cs_opcion_producto');
    expect(find.text('sin unidades'), findsWidgets);
    expect(find.text('vale menos de lo que ya pagó'), findsOneWidget);
    await _toca(t, 'cs_prod_504');
    await _toca(t, 'cs_prod_505');
    expect(_activo(t), isFalse);
    await _toca(t, 'cs_prod_503');
    expect(_activo(t), isTrue);
    _cabe(t);
    await fotoPc(t, 'cambiar_producto_paso2.png');

    await _toca(t, 'cs_siguiente');
    expect(find.text('\$150.000 → \$165.000'), findsOneWidget);
    expect(find.text('\$75.000'), findsOneWidget); // le faltará
    expect(_activo(t), isTrue, reason: 'el motivo es opcional');
    _cabe(t);
    await fotoPc(t, 'cambiar_producto_paso3.png');
    await _toca(t, 'cs_siguiente');
    expect(_llamadas, ['producto 240 503 «»']);
    expect(_aviso, contains('Chaqueta de jean negra · M'));
  });

  testWidgets('fecha: +15 días, revisar y guardar; Atrás vuelve sin perder lo elegido', (t) async {
    await _abrir(t, admin: false);
    await _toca(t, 'cs_opcion_fecha');
    expect(find.textContaining('venció el 15 dic'), findsOneWidget);
    await _toca(t, 'cs_dias_15');
    _cabe(t);
    await fotoPc(t, 'cambiar_fecha_paso2.png');
    await _toca(t, 'cs_siguiente');
    expect(find.text('Sábado 2 de enero'), findsOneWidget);
    expect(find.text('venció hace 3 días'), findsOneWidget);
    await _toca(t, 'cs_atras');
    await _toca(t, 'cs_siguiente');
    await t.tap(find.text('Pidió más tiempo'));
    await t.pumpAndSettle();
    _cabe(t);
    await fotoPc(t, 'cambiar_fecha_paso3.png');
    await _toca(t, 'cs_siguiente');
    expect(_llamadas, ['fecha 2027-01-02 «Pidió más tiempo»']);
  });

  testWidgets('separado pagado: solo se puede corregir el pago', (t) async {
    await _abrir(t, s: _sep(estado: 'pagado'));
    expect(find.text('Ya está pagado'), findsNWidgets(2));
    await _toca(t, 'cs_opcion_pago');
    expect(find.byKey(const Key('cs_metodo_tarjeta')), findsOneWidget);
  });

  for (final ancho in [1536.0, 1180.0])
  testWidgets('tablero ${ancho.toInt()}: botón Cambiar y el abono corregido tachado con quién lo hizo', (t) async {
    t.view.physicalSize = Size(ancho, 660);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final cambiados = <int>[];
    final s = _sep(corregido: {
      'id': 1, 'tipo': 'pago', 'antes': 'efectivo', 'despues': 'transferencia · Nequi',
      'motivo': 'Pagó por Nequi', 'abono': 242, 'sesion': 87, 'por': 'Carlos Alegría',
      'fecha': '2026-12-17T15:00:00',
    });
    await t.pumpWidget(RepaintBoundary(
      key: marcoPc,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: const Color(0xFFECFDF5),
          body: SeparadosTablero(
            separados: [s],
            cargando: false,
            ahora: _hoy,
            onRefrescar: () async {},
            onAbonar: (_) {},
            onDetalle: (_) {},
            onRecordar: (_) {},
            onImprimir: (_) {},
            onCambiar: (s) => cambiados.add(s.id),
          ),
        ),
      ),
    ));
    await t.pump();
    await t.tap(find.byKey(const Key('sep_fila_24')));
    await t.pump();
    expect(find.byKey(const Key('sep_corregido_242')), findsOneWidget);
    expect(find.text('CORREGIDO · Carlos'), findsOneWidget);
    expect(find.text('transferencia · Nequi'), findsOneWidget);
    expect(t.getRect(find.byKey(const Key('sep_panel_cambiar'))).bottom, lessThanOrEqualTo(660));
    expect(t.getRect(find.byKey(const Key('sep_panel_abonar'))).width, greaterThanOrEqualTo(170), reason: 'Abonar apretado');
    expect(t.takeException(), isNull);
    await fotoPc(t, 'cambiar_tablero_${ancho.toInt()}.png');
    await t.tap(find.byKey(const Key('sep_panel_cambiar')));
    expect(cambiados, [24]);
  });
}
