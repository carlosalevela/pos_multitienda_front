// Clientes en el computador: lista a lo ancho, ventana de cliente nuevo y
// ficha con todo el historial, en el alto real de un computador con zoom
// (1536×640).
//
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:pos_multitienda_app/models/cliente.dart';
import 'package:pos_multitienda_app/models/devolucion_model.dart';
import 'package:pos_multitienda_app/models/separado.dart';
import 'package:pos_multitienda_app/providers/cliente_provider.dart';
import 'package:pos_multitienda_app/screens/clientes/pc/clientes_escritorio.dart';
import 'package:pos_multitienda_app/screens/clientes/pc/historial_cliente.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _marco = GlobalKey();
final _ahora = DateTime(2026, 12, 14, 16, 20);

Future<void> _letras() async {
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
    if (clave.startsWith('assets/') && File(clave).existsSync()) return leer(clave);
    final m = RegExp(r'fonts/([\w-]+)\.ttf$').firstMatch(clave);
    if (m != null && archivos[m.group(1)] != null) return leer(archivos[m.group(1)]!);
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
  // Los íconos SVG se cargan en varias vueltas (lectura real + cuadros).
  for (var i = 0; i < 4; i++) {
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 150)));
    await t.pump(const Duration(milliseconds: 50));
  }
  final ro = _marco.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final img = await ro.toImage(pixelRatio: 1);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_shotDir${Platform.pathSeparator}$n').writeAsBytes(png!.buffer.asUint8List());
  });
}


Cliente _cli(int id, String n, String a, String tel, {double sep = 0, int nSep = 0, String? vence,
        double credito = 0, String creado = '2026-03-02T10:00:00', double total = 0, bool activo = true,
        String? ultima, int numero = 0}) =>
    Cliente.fromJson({
      'id': id, 'nombre': n, 'apellido': a, 'telefono': tel, 'activo': activo, 'created_at': creado,
      'total_acumulado': '$total', 'limite_credito': id == 1 ? '200000' : '0',
      'cedula_nit': id == 1 ? '1061744210' : null, 'email': id == 1 ? 'laura.g@gmail.com' : '',
      'direccion': id == 1 ? 'Cra 7 #12-40, Centro' : '',
      if (id == 1) 'tier_info': {'id': 2, 'nombre': 'Plata', 'descuento_pct': '3', 'color_hex': '#9CA3AF'},
      'compras': {'ultima': ultima, 'numero': numero, 'total_anio': total},
      'saldos': {'separados': '$sep', 'separados_activos': nSep, 'proximo_vencimiento': vence, 'credito': '$credito'},
    });

final _clientes = [
  _cli(1, 'Laura', 'Gustin', '573167528968', sep: 45000, nSep: 1, vence: '2026-12-17', total: 434700,
      ultima: '2026-12-14T11:05:00', numero: 12),
  _cli(2, 'Ana', 'Gómez', '3105550192', sep: 80000, nSep: 1, vence: '2026-12-10'),
  _cli(3, 'Diana', 'Torres', '3004127780', credito: 120000),
  _cli(4, 'Luisa', 'María', '3167525926', total: 230000, ultima: '2026-12-08T10:00:00', numero: 5),
  _cli(5, 'Mónica', 'Paredes', '3167453425', total: 98000, ultima: '2026-10-01T10:00:00', numero: 4),
  _cli(6, 'Marta', 'Ruiz', '3152209031', total: 51000, ultima: '2026-11-20T10:00:00', numero: 2),
  _cli(7, 'Carolina', 'Mejía', '3018894410', creado: '2026-12-14T09:00:00'),
  _cli(8, 'Paola', 'Sánchez', '3126401187', total: 64000, ultima: '2026-12-01T10:00:00', numero: 3),
  _cli(9, 'Julieta', 'Ríos', '3183025521', total: 120000, ultima: '2026-09-01T10:00:00', numero: 2),
  _cli(10, 'Sandra', 'Bello', '3201170043', credito: 32000),
  _cli(11, 'Karen', 'Vélez', '3057426619', total: 40000),
  _cli(12, 'Nancy', 'Ortiz', '3119082254', activo: false),
];

Map<String, dynamic> _venta(int id, String fecha, String metodo, List<(String, String, double)> prods,
        {bool credito = false, String estado = 'completada'}) =>
    {
      'id': id, 'numero_factura': 'FAC-000$id', 'created_at': fecha, 'metodo_pago': metodo,
      'a_credito': credito, 'estado': estado, 'empleado_nombre': 'Viviana López',
      'total': '${prods.fold(0.0, (s, p) => s + p.$3)}',
      'detalles': [
        for (final p in prods)
          {'producto_nombre': p.$1, 'categoria_nombre': p.$2, 'cantidad': '1', 'subtotal': '${p.$3}'},
      ],
    };

HistorialCliente _historial() => HistorialCliente(
      ventas: [
        _venta(64, '2026-12-14T11:05:00', 'efectivo', [('Blusa lino blanca · M', 'Blusas', 59900), ('Aretes plata gota', 'Accesorios', 30000)]),
        _venta(58, '2026-12-02T15:00:00', 'efectivo', [('Jean bota recta', 'Jeans', 129900)]),
        _venta(41, '2026-11-03T12:00:00', 'transferencia', [('Pijama', 'Pijamas', 49900), ('Medias', 'Medias', 15000)]),
        _venta(30, '2026-10-20T12:00:00', 'efectivo', [('Blusa coral', 'Blusas', 45000), ('Jean skinny', 'Jeans', 99000)]),
        _venta(12, '2025-08-01T12:00:00', 'efectivo', [('Blusa azul', 'Blusas', 39000)], estado: 'anulada'),
      ],
      separados: [
        Separado.fromJson({
          'id': 7, 'tienda': 1, 'cliente': 1, 'total': '150000', 'abono_acumulado': '105000',
          'saldo_pendiente': '45000', 'fecha_limite': '2026-12-17', 'estado': 'activo',
          'created_at': '2026-11-18T10:00:00', 'empleado_nombre': 'Viviana',
          'detalles': [{'id': 1, 'producto': 1, 'producto_nombre': 'Chaqueta de jean', 'cantidad': '1', 'subtotal': '150000'}],
          'abonos': [
            {'id': 1, 'separado': 7, 'monto': '70000', 'metodo_pago': 'efectivo', 'created_at': '2026-11-18T10:00:00'},
            {'id': 2, 'separado': 7, 'monto': '35000', 'metodo_pago': 'efectivo', 'created_at': '2026-12-09T17:00:00'},
          ],
        }),
      ],
      devoluciones: [
        DevolucionModel.fromJson({
          'id': 3, 'venta': 41, 'venta_numero': 'FAC-00041', 'tipo': 'cambio', 'estado': 'procesada',
          'created_at': '2026-11-25T10:00:00', 'diferencia': '0', 'tipo_diferencia': 'exacto',
          'empleado_nombre': 'Viviana',
          'detalles': [{'id': 1, 'producto': 2, 'producto_nombre': 'Blusa talla S', 'cantidad': '1', 'subtotal': '45000'}],
          'reemplazos': [{'id': 1, 'producto': 3, 'producto_nombre': 'Blusa talla M', 'cantidad': '1', 'subtotal': '45000'}],
        }),
      ],
    );

Future<void> _abrir(WidgetTester t, {String? venderle}) async {
  t.view.physicalSize = const Size(1536, 640);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final buscador = TextEditingController();
  await t.pumpWidget(ChangeNotifierProvider(
    create: (_) => ClienteProvider()..clientes = List.of(_clientes),
    child: RepaintBoundary(
      key: _marco,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: const Color(0xFFECFDF5),
          body: ClientesEscritorio(
            clientes: _clientes,
            cargando: false,
            buscador: buscador,
            onBuscar: (_) {},
            tiendaNombre: 'Variedades Morenita',
            tiendaId: 1,
            esAdmin: true,
            ahora: _ahora,
            onRefrescar: () async {},
            onVenderle: (c) => _vendidos.add(c.nombreCompleto),
            onDesactivar: (_) async => true,
            cargarHistorial: (id) async => _historial(),
          ),
        ),
      ),
    ),
  ));
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

final _vendidos = <String>[];

void main() {
  setUpAll(_letras);

  test('el historial junta compras, separados, abonos y cambios del más nuevo al más viejo', () {
    final e = eventosDe(_historial(), _ahora);
    expect(e.map((x) => x.titulo).toList(), [
      'Compra', 'Abono al separado', 'Compra', 'Cambio', 'Separó', 'Abono al separado', 'Compra', 'Compra',
      'Compra anulada',
    ]);
    expect(e.first.detalle, startsWith('11:05'));
    expect(e.first.detalle, endsWith('2 productos'));
    expect(e.first.pie, ['Pagó en efectivo', 'FAC-00064 · la atendió Viviana']);
    expect(e[1].monto, r'+ $35.000');
    expect(e[3].detalle, '25 nov · Blusa talla S por Blusa talla M');
    expect(e[4].detalle, '18 nov · Chaqueta de jean · vence 17 dic');
    expect(e.last.anulado, isTrue);
    final h = _historial();
    expect(h.debeTotal, 45000);
    expect(h.totalComprado, 89900 + 129900 + 64900 + 144000);
    expect(h.gustos, ['blusas', 'jeans']);
    expect(h.metodoFavorito, 'efectivo');
    expect(h.atiendeMas, 'Viviana');
  });

  testWidgets('tablero: cifras, lista por grupos, los que más compran y nuevos por mes', (t) async {
    await _abrir(t);
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await t.pump();
    expect(find.text('Todos'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('cli_franja')), matching: find.text(r'$277.000')), findsOneWidget);
    expect(find.text('entre 4 clientes'), findsOneWidget);
    expect(find.text('de 12 registrados'), findsOneWidget);
    expect(find.text('▲ 1 más que en noviembre'), findsOneWidget);
    // Compraron este mes: Laura, Luisa y Paola de 11 activos.
    expect(find.text('27 % de tus clientes'), findsOneWidget);
    // Grupos: te deben (4), compraron (Luisa y Paola), hace rato no vienen
    // (Mónica, Julieta y Karen, que nunca compró) y los demás.
    expect(t.getRect(find.byKey(const Key('cli_grupo_deben'))).top,
        lessThan(t.getRect(find.byKey(const Key('cli_grupo_compraron'))).top));
    // Los que más compran este año: Laura primero.
    expect(t.getRect(find.byKey(const Key('cli_top_1'))).top,
        lessThan(t.getRect(find.byKey(const Key('cli_top_4'))).top));
    expect(find.text('Este mes llegaron 1 · el promedio es 0'), findsOneWidget);
    // La inactiva no sale en Todos, pero hay chip de Inactivos.
    expect(find.byKey(const Key('cli_12')), findsNothing);
    expect(find.byKey(const Key('cli_filtro_inactivos')), findsOneWidget);
    expect(find.text('separado · vence en 3 días'), findsOneWidget);
    expect(t.takeException(), isNull);
    for (final k in ['cli_buscar', 'cli_nuevo', 'cli_franja', 'cli_1', 'cli_top', 'cli_nuevos_mes']) {
      expect(t.getRect(find.byKey(Key(k))).bottom, lessThanOrEqualTo(640), reason: '$k se sale por abajo');
    }
    await _foto(t, 'clientes_lista.png');
    final lista = find.descendant(of: find.byKey(const Key('cli_rejilla')), matching: find.byType(Scrollable));
    await t.scrollUntilVisible(find.byKey(const Key('cli_grupo_demas')), 200, scrollable: lista);
    for (final g in ['dormidos', 'demas']) {
      expect(find.byKey(Key('cli_grupo_$g')), findsOneWidget, reason: g);
    }
    expect(find.byKey(const Key('cli_escribir_11')), findsOneWidget);
    expect(find.text('hace 74 días'), findsOneWidget);
    expect(find.text('se registró hoy'), findsNWidgets(2));
    await _foto(t, 'clientes_lista_abajo.png');
    await t.drag(lista, const Offset(0, 2000));
    await t.pumpAndSettle();

    await t.tap(find.byKey(const Key('cli_ver_deben')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('cli_4')), findsNothing);
    // Los que más deben primero.
    expect(t.getRect(find.byKey(const Key('cli_3'))).top,
        lessThan(t.getRect(find.byKey(const Key('cli_2'))).top));
    await _foto(t, 'clientes_deben.png');
  });

  testWidgets('cliente nuevo: ventana con vista en vivo, avisa celular repetido y pide lo obligatorio', (t) async {
    await _abrir(t);
    await t.tap(find.byKey(const Key('cli_nuevo')));
    await t.pumpAndSettle();
    expect(find.text('Cliente nuevo'), findsWidgets);
    await t.tap(find.byKey(const Key('nuevo_guardar')));
    await t.pumpAndSettle();
    expect(find.text('Escribe el nombre'), findsOneWidget);
    expect(find.text('Escribe el celular'), findsOneWidget);

    await t.enterText(find.byKey(const Key('nuevo_nombre')), 'Carolina');
    await t.enterText(find.byKey(const Key('nuevo_apellido')), 'Mejía');
    await t.enterText(find.byKey(const Key('nuevo_celular')), '301 889 4411');
    await t.pump();
    expect(find.text('Escribe el nombre'), findsNothing);
    expect(find.text('Escribe el celular'), findsNothing);
    expect(find.descendant(of: find.byKey(const Key('nuevo_vista')), matching: find.text('CM')), findsOneWidget);
    expect(find.text('✓ No hay otro cliente con este número'), findsOneWidget);
    await t.enterText(find.byKey(const Key('nuevo_celular')), '301 889 4410');
    await t.pump();
    expect(find.text('Ojo: ya está Carolina Mejía con este número'), findsOneWidget);
    await t.tap(find.byKey(const Key('nuevo_mas')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('nuevo_cupo')), findsOneWidget);
    expect(t.takeException(), isNull);
    await _foto(t, 'clientes_nuevo.png');
  });

  testWidgets('ficha: datos, todo el historial por mes, lo que debe y cómo compra', (t) async {
    await _abrir(t);
    await t.tap(find.byKey(const Key('cli_1')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Todo su historial'), findsOneWidget);
    expect(find.text('HOY · LUNES 14 DE DICIEMBRE'), findsOneWidget);
    expect(find.text('DICIEMBRE'), findsOneWidget);
    expect(find.text('NOVIEMBRE'), findsOneWidget);
    // Lo más reciente se ve abierto.
    expect(find.text('1 × Aretes plata gota'), findsOneWidget);
    expect(find.text('PLATA · 3%'), findsOneWidget);
    expect(find.text(r'Fía hasta $200.000'), findsOneWidget);
    expect(find.text('1.061.744.210'), findsOneWidget);
    expect(find.text('VENCE EN 3 DÍAS'), findsOneWidget);
    expect(find.text('Viviana'), findsOneWidget);
    expect(find.text('Fiado: no debe nada.'), findsOneWidget);
    expect(find.text('HA COMPRADO'), findsOneWidget);
    expect(find.text('en 4 compras'), findsOneWidget);
    expect(find.text('hoy'), findsOneWidget);
    expect(find.text('Compra en promedio'), findsOneWidget);
    expect(find.text(r'compró $89.900'), findsOneWidget);
    expect(find.text(r'$428.700'), findsOneWidget);
    expect(find.text('Todo 8'), findsOneWidget); // este año (sin la anulada de 2025)
    expect(t.takeException(), isNull);
    for (final k in ['ficha_datos', 'ficha_hist', 'ficha_debe', 'ficha_venderle']) {
      expect(t.getRect(find.byKey(Key(k))).bottom, lessThanOrEqualTo(640), reason: '$k se sale por abajo');
    }
    await _foto(t, 'clientes_ficha.png');

    await t.tap(find.byKey(const Key('hist_abonos')));
    await t.pump();
    expect(find.text('Abono al separado'), findsNWidgets(2));
    expect(find.text('Compra'), findsNothing);

    await t.tap(find.byKey(const Key('ficha_venderle')));
    expect(_vendidos, ['Laura Gustin']);

    await t.tap(find.byKey(const Key('ficha_volver')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('cli_rejilla')), findsOneWidget);
  });
}
