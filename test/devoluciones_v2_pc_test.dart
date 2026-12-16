// Devoluciones en el computador (diseño nuevo): mostrador, mesa del cambio
// con la balanza, inventario completo e historial, en el alto real de un
// computador con zoom (1536×640, sin la barra de arriba ni el dock).
//
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/models/cuenta_bancaria.dart';
import 'package:pos_multitienda_app/models/devolucion_model.dart';
import 'package:pos_multitienda_app/models/producto.dart';
import 'package:pos_multitienda_app/models/venta_model.dart';
import 'package:pos_multitienda_app/screens/devoluciones/movil/devoluciones_reglas.dart';
import 'package:pos_multitienda_app/screens/devoluciones/movil/nueva_devolucion_movil.dart' show PedidoDev;
import 'package:pos_multitienda_app/screens/devoluciones/pc/v2/cambio_dev_pc.dart';
import 'package:pos_multitienda_app/screens/devoluciones/pc/v2/dev_v2_comun.dart';
import 'package:pos_multitienda_app/screens/devoluciones/pc/v2/historial_dev_pc.dart';
import 'package:pos_multitienda_app/screens/devoluciones/pc/v2/inventario_dev_pc.dart';
import 'package:pos_multitienda_app/screens/devoluciones/pc/v2/mostrador_dev_pc.dart';
import 'package:pos_multitienda_app/services/devoluciones_service.dart' show ReglasDevolucion;

import 'ayuda_pc.dart';

final _ahora = DateTime(2026, 12, 15, 16, 20); // martes

VentaResumenModel _v(int id, String n, String cliente, double total, DateTime f, List<String> prods, {bool sep = false}) =>
    VentaResumenModel(id: id, numeroFactura: n, clienteNombre: cliente, total: total, estado: 'completada',
        createdAt: f, separado: sep, productos: prods);

final _ventas = [
  _v(63, 'FAC-000063', 'Marta Ruiz', 71400, DateTime(2026, 12, 15, 11, 40), ['Blusa lino · S', 'Collar perla']),
  _v(61, 'FAC-000061', 'Laura Gustin', 89900, DateTime(2026, 12, 15, 11, 2), ['Jean bota recta · 10']),
  _v(58, 'FAC-000058', 'Consumidor Final', 59900, DateTime(2026, 12, 15, 9, 40), ['Blusa lino · M']),
  _v(44, 'FAC-000044', 'Ana Gómez', 38700, DateTime(2026, 12, 14, 10, 15), ['Anillo rodio ×3', 'Aretes plata']),
  _v(39, 'FAC-000039', 'Consumidor Final', 12500, DateTime(2026, 12, 12, 16, 30), ['Anillo rodio']),
  _v(58, 'SEP-000058', 'Carolina Paz', 128000, DateTime(2026, 12, 12, 10, 0), ['Bolso tejido ×2'], sep: true),
  _v(28, 'FAC-000028', 'Paola Ríos', 16500, DateTime(2026, 12, 9, 15, 15), ['Aretes dorados', 'Moño satín', 'Diadema']),
  _v(25, 'FAC-000025', 'Consumidor Final', 29900, DateTime(2026, 12, 8, 18, 40), ['Camiseta básica · L']),
];

DevolucionModel _dev(int id, String tipo, String cliente, String fecha, List<(String, double, double, bool, String)> trae,
    {List<(String, double, double)> lleva = const [], String dif = 'exacto', double difMonto = 0, String metodo = 'efectivo',
    double total = 0, double aBono = 0, String venta = 'FAC-000044', String estado = 'procesada'}) =>
    DevolucionModel.fromJson({
      'id': id, 'venta': 1, 'venta_numero': venta, 'tipo': tipo, 'estado': estado, 'created_at': fecha,
      'cliente_nombre': cliente, 'empleado_nombre': 'Ginna Ruiz', 'tienda_nombre': 'Variedades Morenita',
      'total_devuelto': '${total == 0 ? trae.fold<double>(0, (s, x) => s + x.$3) : total}',
      'metodo_devolucion': metodo, 'a_bono': '$aBono',
      if (tipo == 'cambio') ...{'tipo_diferencia': dif, 'diferencia': '$difMonto', 'metodo_pago_diferencia': metodo,
        'monto_recibido': dif == 'cobrar' ? '20000' : null, 'cambio_entregado': dif == 'cobrar' ? '${20000 - difMonto}' : null},
      'detalles': [
        for (final (i, x) in trae.indexed)
          {'id': id * 10 + i, 'producto': i, 'producto_nombre': x.$1, 'cantidad': '${x.$2}', 'subtotal': '${x.$3}',
           'a_averias': x.$4, 'motivo': x.$5},
      ],
      'reemplazos': [
        for (final (i, x) in lleva.indexed)
          {'id': id * 10 + i, 'producto': 50 + i, 'producto_nombre': x.$1, 'cantidad': '${x.$2}', 'subtotal': '${x.$3}'},
      ],
    });

final _devs = [
  _dev(41, 'cambio', 'Laura Gustin', '2026-12-15T11:20:00', [('Jean talla 8', 1, 89900, false, 'Talla')],
      lleva: [('Jean talla 10', 1, 89900)]),
  _dev(40, 'devolucion', 'Consumidor Final', '2026-12-15T10:05:00', [('Blusa lino · M', 1, 59900, false, 'No le gustó')],
      venta: 'FAC-000058'),
  _dev(42, 'cambio', 'Paola Ríos', '2026-12-15T09:12:00', [('Aretes dorados', 1, 8000, false, 'No le gustó')],
      lleva: [('Aretes plata', 1, 12000)], dif: 'cobrar', difMonto: 4000),
  _dev(39, 'cambio', 'Ana Gómez', '2026-12-14T10:22:00', [('Anillo rodio', 1, 12500, true, 'Avería o daño')],
      lleva: [('Anillo rodio', 2, 25000), ('Aretes plata', 1, 1200)], dif: 'cobrar', difMonto: 13700),
  _dev(38, 'cambio', 'Consumidor Final', '2026-12-14T10:20:00', [('Anillo rodio', 1, 12500, true, 'Avería o daño')],
      lleva: [('Anillo rodio', 1, 12500)]),
  _dev(37, 'devolucion', 'Diana Torres', '2026-12-12T14:00:00', [('Vestido largo floral', 1, 95000, false, 'No le gustó')],
      metodo: 'saldo_favor', aBono: 95000, venta: 'SEP-000025'),
  _dev(36, 'cambio', 'Carolina Paz', '2026-12-03T17:30:00', [('Vestido corto · S', 1, 59000, false, 'Talla')],
      lleva: [('Vestido corto · M', 1, 59000)]),
];

ProductoDisponibleModel _pd(int id, String n, double precio, double vendida, {double ya = 0}) => ProductoDisponibleModel(
    productoId: id, productoNombre: n, precioUnitario: precio, cantidadVendida: vendida, yaDevuelta: ya,
    disponible: vendida - ya);

final _dispAna = VentaDisponibleModel(ventaId: 44, numeroFactura: 'FAC-000044', total: 38700, todosDevueltos: false,
    clienteNombre: 'Ana Gómez', clienteId: 3, productos: [
  _pd(1, 'Anillo rodio', 12500, 3),
  _pd(2, 'Aretes plata', 1200, 1),
]);
final _dispCf = VentaDisponibleModel(ventaId: 58, numeroFactura: 'FAC-000058', total: 59900, todosDevueltos: false,
    clienteNombre: 'Consumidor Final', productos: [_pd(7, 'Blusa lino · M', 59900, 1)]);

Producto _p(int id, String n, double precio, double stock, {String cat = 'Accesorios', int catId = 1}) =>
    Producto(id: id, nombre: n, precio: precio, categoria: cat, categoriaId: catId, stockActual: stock, stockMinimo: 0);

final _catalogo = [
  _p(1, 'Anillo rodio', 12500, 8),
  _p(2, 'Aretes plata', 1200, 14),
  _p(3, 'Anillo dorado', 12500, 6),
  _p(4, 'Anillo turquesa', 12500, 5),
  _p(5, 'Anillo luna', 12900, 6),
  _p(6, 'Anillo plata 925', 13000, 4),
  _p(8, 'Anillo perla', 14500, 0),
  _p(7, 'Blusa lino · M', 59900, 3, cat: 'Blusas', catId: 2),
  _p(9, 'Blusa lino · S', 59900, 3, cat: 'Blusas', catId: 2),
  _p(10, 'Blusa lino · L', 59900, 2, cat: 'Blusas', catId: 2),
  _p(11, 'Vestido corto', 59000, 6, cat: 'Vestidos', catId: 3),
  _p(12, 'Blusa bordada', 58000, 5, cat: 'Blusas', catId: 2),
  _p(13, 'Jean skinny', 104900, 7, cat: 'Jeans', catId: 4),
];

Future<void> _montar(WidgetTester t, Widget w, {Size tam = const Size(1536, 640)}) async {
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(RepaintBoundary(
    key: marcoPc,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(backgroundColor: const Color(0xFFECFDF5), body: w),
    ),
  ));
  await t.pump(const Duration(milliseconds: 600));
}

Widget _cambio(VentaDisponibleModel disp, VentaResumenModel v, List<PedidoDev> pedidos,
        {ReglasDevolucion reglas = const ReglasDevolucion(), bool? caja = true, List<CuentaBancaria> cuentas = const []}) =>
    CambioDevPc(
      venta: v,
      disp: disp,
      reglas: reglas,
      cajaAbierta: caja,
      cuentas: cuentas,
      ahora: _ahora,
      tienda: 'Variedades Morenita',
      catalogo: () async => _catalogo,
      buscarProductos: (q) async => _catalogo.where((p) => p.nombre.toLowerCase().contains(q.toLowerCase())).toList(),
      registrar: (p) async {
        pedidos.add(p);
        return null;
      },
      onVolver: () {},
    );

void main() {
  setUpAll(letrasPc);

  testWidgets('mostrador: recibos de la semana, hoy y ayer, buscar y abrir', (t) async {
    final abiertas = <String>[];
    final buscadas = <String>[];
    var historial = 0;
    await _montar(t, MostradorDevPc(
      ventas: _ventas,
      cargando: false,
      recientes: _devs,
      ahora: _ahora,
      onAbrir: (v) async {
        abiertas.add(v.clave);
        return v.id == 39 ? 'FAC-000039 ya se cambió o devolvió completa.' : null;
      },
      onBuscar: (q) async {
        buscadas.add(q);
        return [];
      },
      onHistorial: () => historial++,
    ));
    await fotoPc(t, 'dev2_mostrador.png');

    expect(find.text('¿Qué viene a cambiar o devolver?'), findsOneWidget);
    expect(find.text('separado'), findsOneWidget);
    expect(find.text('Hoy en el mostrador'), findsOneWidget);
    expect(find.text('Cambio · Laura Gustin'), findsOneWidget);
    expect(find.text('− \$59.900'), findsOneWidget); // salió hoy (devolución) y en la fila
    expect(find.text('compró hoy'), findsNWidgets(3));
    expect(find.text('pagado hace 3 días'), findsOneWidget);
    expect(find.text('y 1 más'), findsNothing);
    expect(find.text('  y 1 más'), findsOneWidget);

    // Buscar por producto filtra los recibos.
    await t.enterText(find.byKey(const Key('dvm_buscar')), 'anillo');
    await t.pump();
    expect(find.byKey(const Key('dvm_v44')), findsOneWidget);
    expect(find.byKey(const Key('dvm_v63')), findsNothing);
    await fotoPc(t, 'dev2_mostrador_busca.png');

    // Abrir una que ya se devolvió: avisa.
    await t.tap(find.byKey(const Key('dvm_v39')));
    await t.pump();
    expect(find.text('FAC-000039 ya se cambió o devolvió completa.'), findsOneWidget);

    // Algo que no está en la semana: Enter busca en todas las fechas.
    await t.enterText(find.byKey(const Key('dvm_buscar')), 'FAC-000012');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    expect(buscadas, ['FAC-000012']);
    expect(find.byKey(const Key('dvm_aviso')), findsOneWidget);

    // El separado se abre con su clave.
    await t.tap(find.byKey(const Key('dvm_limpiar')));
    await t.pump();
    await t.tap(find.byKey(const Key('dvm_s58')));
    await t.pump();
    expect(abiertas, ['v39', 's58']);

    await t.tap(find.byKey(const Key('dvm_ver_historial')));
    expect(historial, 1);
  });

  testWidgets('cambio: trae un anillo dañado y se lleva dos más aretes; paga la diferencia', (t) async {
    final pedidos = <PedidoDev>[];
    await _montar(t, _cambio(_dispAna, _ventas[3], pedidos));
    expect(find.text('Marca en el recibo lo que trae el cliente'), findsOneWidget);
    await fotoPc(t, 'dev2_cambio_vacio.png');

    await t.tap(find.byKey(const Key('dvc_marcar_1')));
    await t.pump();
    expect(find.text('devuelve 1 de 3'), findsOneWidget);
    expect(find.text('¿Por qué lo trae? Elige un motivo'), findsOneWidget);
    await t.tap(find.byKey(const Key('dvc_motivo_Avería o daño')));
    await t.pump();

    // Sin nada que se lleve es una devolución de $12.500.
    expect(find.byKey(const Key('dvc_no_lleva')), findsOneWidget);
    expect(find.text('Elige qué hacer con los \$12.500'), findsOneWidget);

    // Se lleva dos anillos (sugerencia a su precio) y unos aretes (buscados).
    await t.ensureVisible(find.byKey(const Key('dvc_sug_3')));
    await t.pump();
    await t.tap(find.byKey(const Key('dvc_sug_3')));
    await t.pump();
    await t.ensureVisible(find.byKey(const Key('dvc_lleva_3_mas')));
    await t.pump();
    await t.tap(find.byKey(const Key('dvc_lleva_3_mas')));
    await t.pump();
    await t.enterText(find.byKey(const Key('dvc_buscar_prod')), 'aretes');
    await t.pump(const Duration(milliseconds: 300));
    await t.pump();
    await t.tap(find.byKey(const Key('dvc_res_2')));
    await t.pump(const Duration(milliseconds: 600));

    expect(find.byKey(const Key('dvc_paga')), findsOneWidget);
    expect(find.text('Ana te paga'), findsOneWidget);
    expect(find.text('Cobrar \$13.700 y cambiar'), findsOneWidget);
    // Paga con $20.000: vueltas $6.300.
    await t.ensureVisible(find.byKey(const Key('dvc_billete_1')));
    await t.pump();
    await t.tap(find.byKey(const Key('dvc_billete_1')));
    await t.pump();
    expect(find.text('\$6.300'), findsOneWidget);
    await t.enterText(find.byKey(const Key('dvc_nota')), 'Se le partió el broche al segundo día.');
    await t.pump();
    await fotoPc(t, 'dev2_cambio_paga.png');

    await t.tap(find.byKey(const Key('dvc_registrar')));
    await t.pump();
    final p = pedidos.single;
    expect(p.tipo, TipoOp.cambio);
    expect(p.ventaId, 44);
    expect(p.separado, isFalse);
    expect(p.detalles, [
      {'producto': 1, 'cantidad': 1.0, 'precio_unitario': 12500.0, 'estado': 'danado', 'motivo': 'Avería o daño'},
    ]);
    expect(p.reemplazos, [
      {'producto': 3, 'cantidad': 2.0},
      {'producto': 2, 'cantidad': 1.0},
    ]);
    expect(p.metodo, 'efectivo');
    expect(p.montoRecibido, 20000);
    expect(p.motivoCambio, 'averia');
    expect(p.observaciones, 'Se le partió el broche al segundo día.');
  });

  testWidgets('devolución: no se lleva nada; se devuelve en plata o en bono', (t) async {
    final pedidos = <PedidoDev>[];
    await _montar(t, _cambio(_dispCf, _ventas[2], pedidos));
    // Un solo producto y una unidad: ya viene marcado.
    expect(find.text('devuelve 1 de 1'), findsOneWidget);
    await t.tap(find.byKey(const Key('dvc_motivo_No le gustó')));
    await t.pump();
    expect(find.text('Elige qué hacer con los \$59.900'), findsOneWidget);
    await t.tap(find.byKey(const Key('dvc_destino_plata')));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Le devuelves'), findsOneWidget);
    expect(find.text('Devolver \$59.900'), findsOneWidget);
    expect(find.text('Esta tienda sí devuelve plata.', skipOffstage: false), findsOneWidget);
    await fotoPc(t, 'dev2_devolver.png');

    // Está bien: vuelve a la vitrina.
    expect(find.byKey(const Key('dvc_bien_7')), findsOneWidget);

    await t.tap(find.byKey(const Key('dvc_destino_bono')));
    await t.pump();
    expect(find.text('Dejar \$59.900 en un bono'), findsOneWidget);
    await t.tap(find.byKey(const Key('dvc_registrar')));
    await t.pump();
    final p = pedidos.single;
    expect(p.tipo, TipoOp.devolucion);
    expect(p.metodo, 'saldo_favor');
    expect(p.detalles.single['estado'], 'bueno');
    expect(p.detalles.single['motivo'], 'No le gustó');
  });

  testWidgets('tienda que no devuelve plata ni deja bono: pide un cambio', (t) async {
    final pedidos = <PedidoDev>[];
    await _montar(t, _cambio(_dispCf, _ventas[2], pedidos,
        reglas: const ReglasDevolucion(politicaPlata: 'no', favorEnBono: false, favorEnPlata: false)));
    await t.tap(find.byKey(const Key('dvc_motivo_Talla')));
    await t.pump();
    expect(find.text('En esta tienda no se devuelve plata. Escoge algo para que se lleve.'), findsOneWidget);
    expect(find.text('En esta tienda no se devuelve plata. Haz un cambio'), findsOneWidget);
    await t.tap(find.byKey(const Key('dvc_registrar')));
    expect(pedidos, isEmpty);
  });

  testWidgets('caja cerrada: cobra por transferencia', (t) async {
    final pedidos = <PedidoDev>[];
    await _montar(t, _cambio(_dispCf, _ventas[2], pedidos, caja: false));
    await t.tap(find.byKey(const Key('dvc_motivo_Talla')));
    await t.pump();
    await t.enterText(find.byKey(const Key('dvc_buscar_prod')), 'jean');
    await t.pump(const Duration(milliseconds: 300));
    await t.pump();
    await t.tap(find.byKey(const Key('dvc_res_13')));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Cobrar \$45.000 y cambiar'), findsOneWidget);
    await t.tap(find.byKey(const Key('dvc_registrar')));
    await t.pump();
    expect(pedidos.single.metodo, 'transferencia');
    expect(pedidos.single.montoRecibido, 45000);
  });

  testWidgets('transferencia y tarjeta muestran sus cuentas, aunque haya una sola', (t) async {
    const cuentas = [
      CuentaBancaria(id: 1, nombre: 'Bancolombia', tipo: 'ahorros', tipoDisplay: 'Ahorros', numero: '***1234', activo: true, orden: 1),
      CuentaBancaria(id: 2, nombre: 'Nequi', tipo: 'nequi', tipoDisplay: 'Nequi', numero: '3105550192', activo: true, orden: 2),
      CuentaBancaria(id: 3, nombre: 'Datáfono Redeban', tipo: 'tarjeta', tipoDisplay: 'Tarjeta', numero: '', activo: true, orden: 3),
    ];
    final pedidos = <PedidoDev>[];
    await _montar(t, _cambio(_dispCf, _ventas[2], pedidos, cuentas: cuentas));
    await t.tap(find.byKey(const Key('dvc_motivo_Talla')));
    await t.pump();
    await t.enterText(find.byKey(const Key('dvc_buscar_prod')), 'jean');
    await t.pump(const Duration(milliseconds: 300));
    await t.pump();
    await t.tap(find.byKey(const Key('dvc_res_13')));
    await t.pump(const Duration(milliseconds: 600));
    await t.tap(find.byKey(const Key('dvc_metodo_transferencia')));
    await t.pump();
    expect(find.text('¿A QUÉ CUENTA ENTRA?'), findsOneWidget);
    expect(find.byKey(const Key('dvc_cuenta_1')), findsOneWidget);
    expect(find.byKey(const Key('dvc_cuenta_2')), findsOneWidget);
    expect(find.byKey(const Key('dvc_cuenta_3')), findsNothing);
    expect(find.text('¿A qué cuenta? Elige una'), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('dvc_cuenta_2')));
    await t.pump();
    await t.tap(find.byKey(const Key('dvc_cuenta_2')));
    await t.pump();
    await fotoPc(t, 'dev2_cuentas.png');
    // Tarjeta: un solo datáfono, se ve y queda elegido.
    await t.tap(find.byKey(const Key('dvc_metodo_tarjeta')));
    await t.pump();
    expect(find.text('¿EN QUÉ DATÁFONO?'), findsOneWidget);
    expect(find.byKey(const Key('dvc_cuenta_3')), findsOneWidget);
    await t.tap(find.byKey(const Key('dvc_registrar')));
    await t.pump();
    expect(pedidos.single.metodo, 'tarjeta');
    expect(pedidos.single.cuentaId, 3);
  });

  testWidgets('inventario completo: filtra, agrega y vuelve con lo que se lleva', (t) async {
    List<LineaLleva>? r;
    await _montar(t, Builder(
      builder: (c) => Center(
        child: FilledButton(
          onPressed: () async => r = await abrirInventarioDevPc(c,
              catalogo: _catalogo, lleva: [LineaLleva(_catalogo[0], cantidad: 2)], trae: 12500,
              cliente: 'Ana Gómez', tienda: 'Variedades Morenita'),
          child: const Text('abrir'),
        ),
      ),
    ));
    await t.tap(find.text('abrir'));
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.byKey(const Key('dvi_cat_Accesorios')));
    await t.pump();
    // Agotado oculto; los del mismo precio primero.
    expect(find.byKey(const Key('dvi_prod_8')), findsNothing);
    expect(find.text('mismo precio'), findsWidgets);
    await t.tap(find.byKey(const Key('dvi_agregar_2')));
    await t.pump();
    expect(find.text('Ana paga'), findsOneWidget);
    expect(find.text('\$13.700'), findsOneWidget);
    await fotoPc(t, 'dev2_inventario.png');
    await t.tap(find.byKey(const Key('dvi_listo')));
    await t.pump(const Duration(milliseconds: 400));
    expect(r!.map((x) => (x.producto.id, x.cantidad)).toList(), [(1, 2.0), (2, 1.0)]);
  });

  test('filtrar inventario: por código exacto y por cercanía al precio', () {
    final l = filtrarInventario(_catalogo, precio: 12500);
    expect(l.first.precio, 12500);
    expect(l.any((p) => p.stockActual <= 0), isFalse);
    expect(filtrarInventario(_catalogo, ocultarAgotados: false, q: 'perla').single.id, 8);
  });

  test('sugeridos a su precio: misma categoría y con unidades', () {
    final trae = [LineaTrae(_pd(1, 'Anillo rodio', 12500, 3), cantidad: 1)];
    final s = sugeridosAsuPrecio(_catalogo, trae, []);
    expect(s.length, 4);
    expect(s.every((p) => p.categoria == 'Accesorios' && p.stockActual > 0), isTrue);
    expect(s.first.precio, 12500);
  });

  test('motivo de una devolución vieja (texto libre)', () {
    expect(motivoDe(_dev(1, 'devolucion', 'x', '2026-12-01T10:00:00', [('a', 1, 1, false, 'le quedó grande, talla')])), 'Talla');
    expect(motivoDe(_dev(1, 'devolucion', 'x', '2026-12-01T10:00:00', [('a', 1, 1, true, '')])), 'Avería o daño');
  });

  testWidgets('historial: el mes por días, comprobante y por qué devuelven', (t) async {
    final impresas = <int>[];
    await _montar(t, HistorialDevPc(
      devs: _devs,
      cargando: false,
      ahora: _ahora,
      tienda: 'Variedades Morenita',
      puedeCancelar: true,
      onCancelar: (_) async => true,
      onVolver: () {},
      onImprimir: (d) async => impresas.add(d.id),
      onElegirFechas: (_, _) async {},
      abrirId: 39,
    ));
    // Se abrió desde «ayer»: queda en el mes y con DEV-39 a la derecha.
    expect(find.byKey(const Key('dvh_comprobante_39')), findsOneWidget);
    expect(find.text('HOY · MARTES 15'), findsOneWidget);
    expect(find.text('AYER · LUNES 14'), findsOneWidget);
    expect(find.text('+ \$13.700'), findsOneWidget);
    expect(find.text('bono \$95.000'), findsOneWidget);
    await fotoPc(t, 'dev2_historial.png');

    await t.tap(find.byKey(const Key('dvh_imprimir')));
    await t.pump();
    expect(impresas, [39]);

    await t.tap(find.byKey(const Key('dvh_rango_hoy')));
    await t.pump();
    expect(find.text('AYER · LUNES 14'), findsNothing);
    expect(find.byKey(const Key('dvh_fila_41')), findsOneWidget);

    await t.tap(find.byKey(const Key('dvh_rango_mes')));
    await t.pump();
    await t.enterText(find.byKey(const Key('dvh_buscar')), 'vestido');
    await t.pump();
    expect(find.byKey(const Key('dvh_fila_37')), findsOneWidget);
    expect(find.byKey(const Key('dvh_fila_36')), findsOneWidget);
    expect(find.byKey(const Key('dvh_fila_41')), findsNothing);
  });

  testWidgets('pantallas más bajitas y angostas no se desbordan', (t) async {
    final pedidos = <PedidoDev>[];
    await _montar(t, _cambio(_dispAna, _ventas[3], pedidos), tam: const Size(1180, 540));
    await t.tap(find.byKey(const Key('dvc_marcar_1')));
    await t.pump();
    await t.tap(find.byKey(const Key('dvc_motivo_Talla')));
    await t.pump();
    await t.ensureVisible(find.byKey(const Key('dvc_sug_3')));
    await t.pump();
    await t.tap(find.byKey(const Key('dvc_sug_3')));
    await t.pump(const Duration(milliseconds: 600));
    await fotoPc(t, 'dev2_cambio_1180.png');
    await _montar(t, MostradorDevPc(
      ventas: _ventas, cargando: false, recientes: _devs, ahora: _ahora,
      onAbrir: (_) async => null, onBuscar: (_) async => [], onHistorial: () {},
    ), tam: const Size(1180, 540));
    await fotoPc(t, 'dev2_mostrador_1180.png');
    await _montar(t, HistorialDevPc(
      devs: _devs, cargando: false, ahora: _ahora, onVolver: () {}, onImprimir: (_) async {},
      onElegirFechas: (_, _) async {},
    ), tam: const Size(1180, 540));
    expect(t.takeException(), isNull);
  });

  testWidgets('lo que se llevó en un cambio se devuelve como una factura (DEV-…)', (t) async {
    // El mostrador muestra el cambio con su tarjeta azul y lo abre con su clave.
    final abiertas = <String>[];
    final cambioV = VentaResumenModel(id: 41, numeroFactura: 'DEV-41', clienteNombre: 'Laura Gustin', total: 89900,
        estado: 'completada', createdAt: DateTime(2026, 12, 15, 11, 20), cambio: true, origen: 'FAC-000061',
        productos: const ['Jean talla 10']);
    await _montar(t, MostradorDevPc(
      ventas: [cambioV, ..._ventas],
      cargando: false,
      recientes: _devs,
      ahora: _ahora,
      onAbrir: (v) async {
        abiertas.add(v.clave);
        return null;
      },
      onBuscar: (_) async => [],
      onHistorial: () {},
    ));
    expect(find.byKey(const Key('dvm_c41')), findsOneWidget);
    expect(find.text('cambio'), findsOneWidget);
    expect(find.text('se lo llevó hoy'), findsOneWidget);
    await fotoPc(t, 'dev2_mostrador_cambio.png');
    await t.tap(find.byKey(const Key('dvm_c41')));
    await t.pump();
    expect(abiertas, ['c41']);

    // En la mesa: dice de dónde viene y el pedido va marcado como cambio.
    final pedidos = <PedidoDev>[];
    final disp = VentaDisponibleModel(ventaId: 41, numeroFactura: 'DEV-41', total: 89900, todosDevueltos: false,
        clienteNombre: 'Laura Gustin', clienteId: 9, cambio: true, origen: 'FAC-000061',
        productos: [_pd(70, 'Jean talla 10', 89900, 1)]);
    await _montar(t, _cambio(disp, cambioV, pedidos));
    expect(find.text('Cambio de FAC-000061'), findsOneWidget);
    expect(find.textContaining('DEV-41'), findsWidgets);
    expect(find.text('Se lo llevó en un cambio: lo que trae vale lo que costó en ese cambio.', skipOffstage: false), findsOneWidget);
    await t.tap(find.byKey(const Key('dvc_motivo_No le gustó')));
    await t.pump();
    await t.tap(find.byKey(const Key('dvc_destino_plata')));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Devolver \$89.900'), findsOneWidget);
    await fotoPc(t, 'dev2_devolver_cambio.png');
    await t.tap(find.byKey(const Key('dvc_registrar')));
    await t.pump();
    final p = pedidos.single;
    expect(p.cambio, isTrue);
    expect(p.separado, isFalse);
    expect(p.ventaId, 41);
    expect(p.tipo, TipoOp.devolucion);
    expect(t.takeException(), isNull);
  });
}
