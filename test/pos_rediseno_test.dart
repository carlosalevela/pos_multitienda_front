// POS del cajero rediseñado: ① Vender → ② Cobrar → ③ Venta lista, en el
// computador y en el celular, con el botón MAYOR (por mayor a mano).
// Abre la pantalla de verdad contra un servidor falso.
//
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pos_multitienda_app/core/api_client.dart';
import 'package:pos_multitienda_app/models/item_carrito.dart';
import 'package:pos_multitienda_app/models/producto.dart';
import 'package:pos_multitienda_app/providers/auth_provider.dart';
import 'package:pos_multitienda_app/providers/cliente_provider.dart';
import 'package:pos_multitienda_app/providers/config_provider.dart';
import 'package:pos_multitienda_app/providers/notificaciones_provider.dart';
import 'package:pos_multitienda_app/providers/pos_provider.dart';
import 'package:pos_multitienda_app/screens/pos/pos_carrito_widgets.dart';
import 'package:pos_multitienda_app/screens/pos/pos_estilo.dart';
import 'package:pos_multitienda_app/screens/pos/pos_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotDir = String.fromEnvironment('SHOT_DIR');
final _marco = GlobalKey();

// ── Servidor falso ─────────────────────────────────────────

bool _tiendaMayoreo = true;
final List<Map<String, dynamic>> _ventas = [];

Map<String, dynamic> _p(int id, String nombre, int precio, {int? mayor, int stock = 30, int cat = 1}) => {
      'id': id, 'nombre': nombre, 'codigo_barras': '1000001$id', 'precio_venta': '$precio',
      'precio_compra': '${precio ~/ 2}', 'precio_mayoreo': mayor?.toString(),
      'maneja_mayoreo': _tiendaMayoreo, 'umbral_mayoreo': _tiendaMayoreo ? 6 : null,
      'categoria_nombre': cat == 1 ? 'Aretes' : 'Collares', 'categoria': cat,
      'stock_actual': '$stock', 'stock_minimo': '2', 'activo': true,
    };

List<Map<String, dynamic>> _productos() => [
      _p(1, 'ARETE LARGO PLUMA', 29900, mayor: 24900),
      _p(2, 'ARETE TOPO TRÉBOL', 14900, mayor: 11900),
      _p(3, 'PULSERA TEJIDA AZUL', 19900),
      _p(4, 'COLLAR PERLA CORAZÓN', 44900, mayor: 38900, cat: 2),
      _p(5, 'COLLAR ESTRELLA DORADO', 44900, cat: 2),
      _p(6, 'ARETE ARGOLLA DORADA', 24900, mayor: 21900),
      _p(7, 'TOBILLERA CONCHAS', 18900),
      _p(8, 'ANILLO PLATA CORAZÓN', 39900, cat: 2),
      _p(9, 'PULSERA CUERO NEGRA', 22900),
    ];

/// Con avisos: 1 producto por acabarse y separados vencidos / por vencer.
var _conAvisos = false;

class _Falso implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? cuerpo, Future<void>? _) async {
    final ruta = o.path;
    Object? r = <dynamic>[];
    if (ruta.startsWith('/productos/categorias')) {
      r = [{'id': 1, 'nombre': 'Aretes'}, {'id': 2, 'nombre': 'Collares'}];
    } else if (ruta.startsWith('/productos/')) {
      final q = '${o.queryParameters['q'] ?? ''}'.toLowerCase();
      final cat = o.queryParameters['categoria'];
      r = o.queryParameters['alerta'] != null
          ? (_conAvisos ? _productos().take(1).toList() : <dynamic>[])
          : _productos().where((p) =>
              (q.isEmpty || '${p['nombre']}'.toLowerCase().contains(q)) &&
              (cat == null || '${p['categoria']}' == '$cat')).toList();
    } else if (ruta.startsWith('/config/tienda/')) {
      r = {'habilitar_mayoreo': _tiendaMayoreo, 'umbral_mayoreo': 6, 'metodos_pago': ['efectivo']};
    } else if (ruta.startsWith('/config/impresion/')) {
      r = {'tipo_papel': '80mm', 'nit': '[NIT DE LA TIENDA]', 'direccion': '[DIRECCIÓN]',
           'telefono': '[TELÉFONO]', 'mensaje_pie': '[POLÍTICA DE CAMBIOS DE LA TIENDA]'};
    } else if (ruta.startsWith('/bonos/validar')) {
      r = {'id': 7, 'codigo': '${o.queryParameters['codigo']}', 'valor_original': '100000', 'saldo': '80000',
           'estado': 'activo', 'esta_vigente': true, 'fecha_vencimiento': '2027-03-31', 'estado_real': 'activo'};
    } else if (ruta.startsWith('/config/cuentas/')) {
      r = [
        {'id': 1, 'nombre': 'Nequi de la tienda', 'tipo': 'nequi', 'tipo_display': 'Nequi',
         'numero': '[CELULAR NEQUI]', 'activo': true, 'orden': 1},
        {'id': 2, 'nombre': 'Datáfono de la tienda', 'tipo': 'tarjeta', 'tipo_display': 'Tarjeta',
         'numero': 'Terminal 01', 'activo': true, 'orden': 2},
      ];
    } else if (ruta.startsWith('/clientes/separados/alertas')) {
      r = _conAvisos
          ? {
              'total_alertas': 3,
              'vencidos': [
                {'cliente': 'maria esperanza', 'dias_restantes': -13, 'saldo_pendiente': '1180.0'},
                {'cliente': 'maria esperanza', 'dias_restantes': -14, 'saldo_pendiente': '2500.0'},
              ],
              'por_vencer': [
                {'cliente': 'laura gómez', 'dias_restantes': 2, 'saldo_pendiente': '45000.0'},
              ],
            }
          : {'total_alertas': 0, 'vencidos': [], 'por_vencer': []};
    } else if (ruta == '/ventas/' && o.method == 'POST') {
      final datos = Map<String, dynamic>.from(o.data as Map);
      _ventas.add(datos);
      r = {'id': 500 + _ventas.length, 'numero_factura': 'F-1048${_ventas.length}', ...datos};
    }
    return ResponseBody.fromString(jsonEncode(r), 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

// ── Letras sin internet ───────────────────────────────────

Future<void> _letras() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  Future<ByteData> leer(String p) async => ByteData.sublistView(await File(p).readAsBytes());
  const archivos = {
    'Inter-Regular': r'C:\Windows\Fonts\segoeui.ttf', 'Inter-Medium': r'C:\Windows\Fonts\segoeui.ttf',
    'Inter-SemiBold': r'C:\Windows\Fonts\seguisb.ttf', 'Inter-Bold': r'C:\Windows\Fonts\segoeuib.ttf',
    'Inter-ExtraBold': r'C:\Windows\Fonts\segoeuib.ttf',
    'IBMPlexMono-Regular': r'C:\Windows\Fonts\consola.ttf', 'IBMPlexMono-SemiBold': r'C:\Windows\Fonts\consolab.ttf',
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
    return null;
  });
  for (final (fam, k) in [
    ('Inter_regular', 'Inter-Regular'), ('Inter_500', 'Inter-Medium'), ('Inter_600', 'Inter-SemiBold'),
    ('Inter_700', 'Inter-Bold'), ('Inter_800', 'Inter-ExtraBold'),
    ('IBMPlexMono_regular', 'IBMPlexMono-Regular'), ('IBMPlexMono_600', 'IBMPlexMono-SemiBold'),
  ]) {
    if (File(archivos[k]!).existsSync()) await (FontLoader(fam)..addFont(leer(archivos[k]!))).load();
  }
  const iconos = r'C:\dev\flutter_windows_3.35.4-stable\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf';
  if (File(iconos).existsSync()) await (FontLoader('MaterialIcons')..addFont(leer(iconos))).load();
}

// ── Ayudas ─────────────────────────────────────────────────

Future<void> _foto(WidgetTester t, String n) async {
  if (_shotDir.isEmpty) return;
  await t.pump(const Duration(milliseconds: 400));
  final ro = _marco.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final img = await ro.toImage(pixelRatio: 1);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_shotDir${Platform.pathSeparator}$n').writeAsBytes(png!.buffer.asUint8List());
  });
}

/// Deja que lleguen las respuestas del servidor falso.
Future<void> _esperar(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await t.pump(const Duration(milliseconds: 350));
  }
}

Future<PosProvider> _abrir(WidgetTester t, Size tam) async {
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final pos = PosProvider();
  final auth = AuthProvider()..entrarDePrueba(rol: 'cajero', tiendaId: 1, tiendaNombre: 'BOUTIQUE 27');
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: auth),
      ChangeNotifierProvider.value(value: pos),
      ChangeNotifierProvider(create: (_) => ConfigProvider()),
      ChangeNotifierProvider(create: (_) => NotificacionesProvider()),
      ChangeNotifierProvider(create: (_) => ClienteProvider()),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (_, h) => RepaintBoundary(key: _marco, child: h),
      home: const Scaffold(body: PosScreen()),
    ),
  ));
  await _esperar(t);
  // «Todo»: carga los productos.
  await t.tap(find.text('Todo'));
  await _esperar(t);
  return pos;
}

Future<void> _cerrar(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 1));
}

Future<void> _tocar(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.pump(const Duration(milliseconds: 300));
}

Finder _mayorDe(String clave) =>
    find.descendant(of: find.byKey(ValueKey(clave)), matching: find.byType(BotonMayor));

String _estado(WidgetTester t) {
  final w = find.descendant(of: find.byKey(const Key('pos_estado_pago')), matching: find.byType(Text));
  return (t.widget<Text>(w).data ?? '').replaceFirst('✓ ', '');
}

void main() {
  setUpAll(_letras);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient.instance.httpClientAdapter = _Falso();
    PosScreen.efectosDeCaja = false;
    _ventas.clear();
    _tiendaMayoreo = true;
  });

  test('por mayor a mano: solo ese producto, y solo si la tienda maneja mayoreo', () {
    Producto prod(bool maneja) => Producto.fromJson({..._p(1, 'X', 29900, mayor: 24900), 'maneja_mayoreo': maneja});
    final it = ItemCarrito(producto: prod(true), cantidad: 2);
    expect(it.aplicaMayoreo, isFalse);
    it.mayoreoManual = true;
    expect(it.precioUnitario, 24900);
    expect(it.esMayoreoManual, isTrue);
    expect(it.ahorroMayoreo, 10000);
    it.cantidad = 6;
    expect(it.mayoreoAutomatico, isTrue);
    expect(it.esMayoreoManual, isFalse, reason: 'al llegar al mínimo ya es automático');

    final sin = ItemCarrito(producto: prod(false), cantidad: 2)..mayoreoManual = true;
    expect(sin.puedeMayoreo, isFalse);
    expect(sin.precioUnitario, 29900, reason: 'tienda sin mayoreo: nunca por mayor');
  });

  testWidgets('avisos de la campana: centrados, con nombres bonitos y montos en pesos', (t) async {
    _conAvisos = true;
    addTearDown(() => _conAvisos = false);
    await _abrir(t, const Size(1440, 900));
    await t.pump(const Duration(milliseconds: 300));
    await _tocar(t, find.byKey(const Key('pos_campana')));
    final panel = find.byKey(const Key('avisos_panel'));
    expect(panel, findsOneWidget);
    final c = t.getRect(panel).center;
    expect((c.dx - 720).abs(), lessThan(2), reason: 'centrado a lo ancho');
    expect((c.dy - 450).abs(), lessThan(2), reason: 'centrado a lo alto');
    expect(find.text('Se están acabando'), findsOneWidget);
    expect(find.text('1 producto necesita reposición'), findsOneWidget);
    expect(find.text('Maria Esperanza'), findsNWidgets(2));
    expect(find.text('Venció hace 13 días'), findsOneWidget);
    expect(find.text('\$1.180'), findsOneWidget);
    expect(find.text('Laura Gómez'), findsOneWidget);
    expect(find.text('Vence en 2 días'), findsOneWidget);
    await _foto(t, 'pos_avisos.png');
    await _tocar(t, find.byKey(const Key('avisos_cerrar')));
    expect(panel, findsNothing);
  });

  test('nombreBonito e iniciales', () {
    expect(nombreBonito('  maria   esperazna '), 'Maria Esperazna');
    expect(iniciales('Maria Esperazna'), 'ME');
    expect(iniciales(''), '?');
  });

  testWidgets('computador bajo (zoom de Windows): Cobrar se compacta y todo cabe sin desplazar', (t) async {
    await _abrir(t, const Size(1536, 640));
    for (final n in ['ARETE LARGO PLUMA', 'ARETE TOPO TRÉBOL', 'PULSERA TEJIDA AZUL', 'COLLAR PERLA CORAZÓN']) {
      await t.tap(find.text(n).first);
      await t.pump();
    }
    await t.pump(const Duration(milliseconds: 300));
    await _tocar(t, find.byKey(const Key('pos_cobrar')));
    await t.enterText(find.byKey(const Key('pos_recibe')), '200000');
    await t.pump();
    await _foto(t, 'pos_pc_8_cobrar_bajo.png');
    // Los billetes y el botón se ven completos dentro de la pantalla.
    for (final k in ['pos_exacto', 'pos_confirmar']) {
      final r = t.getRect(find.byKey(Key(k)));
      expect(r.bottom, lessThanOrEqualTo(640), reason: '$k se sale por abajo');
    }
    final billete = t.getRect(find.byKey(const Key('pos_exacto')));
    final tarjeta = t.getRect(find.byKey(const Key('pos_confirmar')));
    expect(billete.bottom, lessThan(tarjeta.top), reason: 'los billetes no quedan tapados');
    // Los 4 productos se ven en «Lo que lleva».
    for (final n in ['ARETE LARGO PLUMA', 'COLLAR PERLA CORAZÓN']) {
      final r = t.getRect(find.text(n).last);
      expect(r.bottom, lessThan(640 - 200), reason: '$n debe verse en la lista');
    }

    // Transferencia, tarjeta y dos formas también caben sin desplazar.
    for (final (m, foto) in [('transferencia', 'pos_pc_10_transf_bajo.png'), ('tarjeta', 'pos_pc_11_tarjeta_bajo.png'),
        ('mixto', 'pos_pc_12_mixto_bajo.png')]) {
      await _tocar(t, find.byKey(Key('metodo_$m')));
      if (m == 'mixto') {
        await t.enterText(find.byKey(const Key('pos_mixto_efectivo')), '50000');
        await t.pump();
      }
      await _foto(t, foto);
      final v = find.byKey(const Key('pos_verificado'));
      if (v.evaluate().isNotEmpty) {
        expect(t.getRect(v).bottom, lessThan(t.getRect(find.byKey(const Key('pos_confirmar'))).top - 22),
            reason: '«Ya vi el comprobante» se corta en $m');
      }
    }

    // Bono en 3 pasos: código, el bono y lo que falta.
    await _tocar(t, find.byKey(const Key('metodo_bono')));
    await t.enterText(find.byKey(const Key('pos_bono_codigo')), 'BON-123456');
    await t.pump();
    await _tocar(t, find.byKey(const Key('pos_bono_validar')));
    await _esperar(t);
    expect(find.byKey(const Key('pos_bono_tarjeta')), findsOneWidget);
    expect(find.text('✓ Validado'), findsOneWidget);
    expect(find.text('Vence el 31/03/2027'), findsOneWidget);
    expect(find.byKey(const Key('pos_bono_falta')), findsOneWidget);
    await _tocar(t, find.byKey(const Key('bono_otro_efectivo')));
    await _foto(t, 'pos_pc_13_bono_bajo.png');
    expect(t.getRect(find.byKey(const Key('pos_bono_efectivo'))).bottom,
        lessThan(t.getRect(find.byKey(const Key('pos_confirmar'))).top), reason: 'el campo del bono se tapa');
    await _tocar(t, find.byKey(const Key('metodo_efectivo')));

    // Venta guardada también cabe; si pagó exacto, en grande va el valor de la venta (no «$0»).
    await _tocar(t, find.byKey(const Key('pos_exacto')));
    await _tocar(t, find.byKey(const Key('pos_confirmar')));
    await _esperar(t);
    expect(find.text('Venta de'), findsOneWidget);
    expect(find.text('🎯 Pagó exacto'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('venta_banda')), matching: find.text('\$0')), findsNothing);
    // «Nueva venta» queda pegado debajo de la lista, no al fondo.
    expect(t.getRect(find.byKey(const Key('venta_nueva'))).top - t.getRect(find.byKey(const Key('venta_llevo'))).bottom,
        lessThan(20));
    await _foto(t, 'pos_pc_9_lista_bajo.png');
    for (final k in ['venta_nueva', 'venta_whatsapp']) {
      expect(t.getRect(find.byKey(Key(k))).bottom, lessThanOrEqualTo(640), reason: '$k se sale por abajo');
    }
  });

  testWidgets('computador: vender, MAYOR a mano, cobrar en efectivo y venta lista', (t) async {
    final pos = await _abrir(t, const Size(1440, 900));

    for (final (n, veces) in [('ARETE LARGO PLUMA', 2), ('ARETE TOPO TRÉBOL', 6),
        ('PULSERA TEJIDA AZUL', 1), ('COLLAR PERLA CORAZÓN', 1)]) {
      for (var i = 0; i < veces; i++) {
        await t.tap(find.text(n).first);
        await t.pump();
      }
    }
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Lo que lleva el cliente'), findsOneWidget);
    expect(find.textContaining('por mayor (llegó a 6)'), findsOneWidget);
    expect(find.text('Nuevo'), findsOneWidget);

    // MAYOR a mano en la pluma (lleva 2, el mínimo es 6).
    await _tocar(t, _mayorDe('fila_1'));
    expect(find.textContaining('por mayor a mano'), findsOneWidget);
    // La pulsera no tiene precio por mayor: no tiene botón.
    expect(_mayorDe('fila_3'), findsNothing);
    expect(pos.total, 186000);
    expect(pos.ahorroMayoreo, 28000);
    expect(find.text('Cobrar \$186.000'), findsOneWidget);
    await _foto(t, 'pos_pc_1_vender.png');

    // ② Cobrar
    await _tocar(t, find.byKey(const Key('pos_cobrar')));
    expect(find.textContaining('¿Cómo paga?'), findsOneWidget);
    expect(_estado(t), 'Escribe cuánto recibe');
    expect(t.widget<PosToque>(find.byKey(const Key('pos_confirmar'))).onTap, isNull);
    await _foto(t, 'pos_pc_2_cobrar.png');

    await t.enterText(find.byKey(const Key('pos_recibe')), '150000');
    await t.pump();
    expect(_estado(t), 'Falta \$36.000');
    expect(find.text('⚠️ Falta'), findsOneWidget);
    await t.enterText(find.byKey(const Key('pos_recibe')), '200000');
    await t.pump();
    expect(find.text('200.000'), findsOneWidget, reason: 'se escribe con puntos de miles');
    expect(_estado(t), 'Devuelve \$14.000');
    await _foto(t, 'pos_pc_3_efectivo.png');

    // «Le pagó con»: los billetes sugeridos llenan lo que recibe.
    await _tocar(t, find.byKey(const Key('pos_billete_190000')));
    expect(find.text('190.000'), findsOneWidget);
    expect(_estado(t), 'Devuelve \$4.000');
    await _tocar(t, find.byKey(const Key('pos_exacto')));
    expect(_estado(t), 'Pagó exacto');
    await t.enterText(find.byKey(const Key('pos_recibe')), '200000');
    await t.pump();
    expect(_estado(t), 'Devuelve \$14.000');

    // Transferencia: la única cuenta que no es datáfono se elige sola.
    await _tocar(t, find.byKey(const Key('metodo_transferencia')));
    expect(find.text('Dile al cliente que envíe'), findsOneWidget);
    expect(t.widget<Text>(find.byKey(const Key('pos_dile_monto'))).data, '\$186.000');
    expect(find.text('Nequi de la tienda', findRichText: true), findsWidgets);
    expect(_estado(t), 'Revisa el comprobante');
    await _foto(t, 'pos_pc_4_transferencia.png');

    // De vuelta a efectivo: lo escrito sigue ahí.
    await _tocar(t, find.byKey(const Key('metodo_efectivo')));
    expect(_estado(t), 'Devuelve \$14.000');
    await _tocar(t, find.byKey(const Key('pos_confirmar')));
    await _esperar(t);

    expect(_ventas, hasLength(1));
    final v = _ventas.single;
    expect(v['metodo_pago'], 'efectivo');
    expect(v['monto_recibido'], 200000);
    final det = {for (final d in (v['detalles'] as List)) d['producto']: d};
    expect(det[1]['mayoreo_manual'], isTrue);
    expect(det[1]['precio_unitario'], '24900.0');
    expect(det[2].containsKey('mayoreo_manual'), isFalse, reason: 'el trébol llegó solo al mínimo');
    expect(det[2]['precio_unitario'], '11900.0');

    // ③ Venta lista
    expect(find.textContaining('Venta guardada'), findsOneWidget);
    expect(find.text('Devuelve al cliente'), findsOneWidget);
    expect(t.getRect(find.byKey(const Key('venta_nueva'))).top - t.getRect(find.byKey(const Key('venta_llevo'))).bottom,
        lessThan(20), reason: 'sin hueco entre la lista y «Nueva venta»');
    expect(find.text('\$14.000'), findsWidgets);
    expect(find.byKey(const Key('recibo_vista')), findsOneWidget);
    await _foto(t, 'pos_pc_5_lista.png');

    await _tocar(t, find.byKey(const Key('venta_whatsapp')));
    expect(find.byKey(const Key('venta_tel')), findsOneWidget);

    await _tocar(t, find.byKey(const Key('venta_nueva')));
    expect(find.text('Todavía no hay productos'), findsOneWidget);
    expect(pos.carrito, isEmpty);
    await _cerrar(t);
  });

  testWidgets('computador: todo con el teclado (F2, Esc, Enter) aunque el foco no esté en un campo', (t) async {
    final pos = await _abrir(t, const Size(1440, 900));
    await t.tap(find.text('PULSERA TEJIDA AZUL').first);
    await t.pump();
    // Como al hacer clic afuera: nadie tiene el foco.
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pump();

    await t.sendKeyEvent(LogicalKeyboardKey.f2);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('¿Cómo paga?'), findsOneWidget, reason: 'F2 lleva a Cobrar');

    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('¿Cómo paga?'), findsNothing, reason: 'Esc vuelve a Vender');

    await t.sendKeyEvent(LogicalKeyboardKey.f2);
    await t.pump(const Duration(milliseconds: 300));
    await t.enterText(find.byKey(const Key('pos_recibe')), '${pos.total.toInt()}');
    await t.pump();
    await t.testTextInput.receiveAction(TextInputAction.done); // Enter en «Recibe»
    await _esperar(t);
    expect(_ventas, hasLength(1));
    expect(find.textContaining('Venta guardada'), findsOneWidget);

    // Enter en el teléfono del WhatsApp no empieza otra venta.
    await _tocar(t, find.byKey(const Key('venta_whatsapp')));
    await t.tap(find.byKey(const Key('venta_tel')));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Venta guardada'), findsOneWidget);

    // Fuera del campo, Enter sí: venta nueva.
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Venta guardada'), findsNothing);
    expect(find.text('Todavía no hay productos'), findsOneWidget);

    // Y F2 en «Venta lista» también.
    await t.tap(find.text('PULSERA TEJIDA AZUL').first);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.f2);
    await t.pump(const Duration(milliseconds: 300));
    await t.enterText(find.byKey(const Key('pos_recibe')), '${pos.total.toInt()}');
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.f2); // F2 confirma
    await _esperar(t);
    expect(find.textContaining('Venta guardada'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.f2);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Todavía no hay productos'), findsOneWidget);
    await _cerrar(t);
  });

  testWidgets('computador: muchos productos → «Ver los N productos» con la lista editable', (t) async {
    final pos = await _abrir(t, const Size(1366, 768));
    for (final n in ['ARETE LARGO PLUMA', 'ARETE TOPO TRÉBOL', 'PULSERA TEJIDA AZUL', 'COLLAR PERLA CORAZÓN',
        'COLLAR ESTRELLA DORADO', 'ARETE ARGOLLA DORADA', 'TOBILLERA CONCHAS', 'ANILLO PLATA CORAZÓN',
        'PULSERA CUERO NEGRA']) {
      await t.ensureVisible(find.text(n).first);
      await t.pump();
      await t.tap(find.text(n).first);
      await t.pump();
    }
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('pos_ver_todos')), findsOneWidget);
    expect(find.textContaining('Ver los 9 productos'), findsOneWidget);
    await _foto(t, 'pos_pc_6_muchos.png');

    await _tocar(t, find.byKey(const Key('pos_ver_todos')));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Buscar en la lista'), findsOneWidget);
    await _foto(t, 'pos_pc_7_ventana.png');
    // Por mayor a mano desde la ventana.
    // Buscar en la ventana: solo queda la argolla (tiene precio por mayor).
    await t.enterText(find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)), 'argolla');
    await t.pump();
    final enVentana = find.descendant(of: find.byType(Dialog), matching: find.byType(BotonMayor));
    expect(enVentana, findsOneWidget);
    // La tobillera no tiene precio por mayor: hueco, sin botón.
    await t.enterText(find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)), 'tobillera');
    await t.pump();
    expect(enVentana, findsNothing);
    await t.enterText(find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)), 'argolla');
    await t.pump();
    await t.tap(enVentana);
    await t.pump();
    expect(pos.carrito.where((i) => i.esMayoreoManual), hasLength(1));
    await t.tap(find.text('Listo'));
    await t.pump(const Duration(milliseconds: 400));
    await _cerrar(t);
  });

  testWidgets('computador: «Nueva cuenta» deja la actual en espera y se puede volver (también con F4)', (t) async {
    final pos = await _abrir(t, const Size(1440, 900));
    await t.tap(find.text('PULSERA TEJIDA AZUL').first);
    await t.pump();
    expect(find.text('✓ 1 en la cuenta'), findsOneWidget, reason: 'la tarjeta queda marcada');
    await _tocar(t, find.byKey(const Key('pos_nueva_cuenta')));
    expect(pos.carrito, isEmpty);
    expect(pos.ticketsParkados, hasLength(1));
    expect(find.textContaining('En espera · \$19.900'), findsOneWidget);
    // Otra cuenta con F4.
    await t.tap(find.text('ARETE LARGO PLUMA').first);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.f4);
    await t.pump();
    expect(pos.ticketsParkados, hasLength(2));
    // Volver a la primera.
    await _tocar(t, find.byKey(const Key('pos_cuenta_espera_0')));
    expect(pos.carrito.single.producto.nombre, 'PULSERA TEJIDA AZUL');
    expect(pos.ticketsParkados, hasLength(1));
  });

  testWidgets('tienda sin mayoreo: no aparece nada de por mayor', (t) async {
    _tiendaMayoreo = false;
    await _abrir(t, const Size(1440, 900));
    await t.tap(find.text('ARETE LARGO PLUMA').first);
    await t.pump();
    await t.tap(find.text('ARETE TOPO TRÉBOL').first);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byType(BotonMayor), findsNothing);
    expect(find.textContaining('por mayor'), findsNothing);
    await _cerrar(t);
  });

  testWidgets('celular: vender, ver lista con MAYOR, cobrar por transferencia', (t) async {
    final pos = await _abrir(t, const Size(390, 844));
    await _tocar(t, find.byKey(const Key('agregar_1')));
    await _tocar(t, find.byKey(const Key('agregar_3')));
    await _tocar(t, find.byKey(const Key('agregar_1')));
    expect(find.text('Cobrar \$79.700'), findsOneWidget);
    await _foto(t, 'pos_movil_1_vender.png');

    await _tocar(t, find.byKey(const Key('pos_ver_lista')));
    expect(find.text('Lo que lleva'), findsOneWidget);
    await _tocar(t, _mayorDe('filam_1'));
    expect(pos.total, 24900 * 2 + 19900);
    await _foto(t, 'pos_movil_2_lista.png');

    await _tocar(t, find.byKey(const Key('pos_cobrar')));
    await _tocar(t, find.byKey(const Key('metodo_transferencia')));
    expect(_estado(t), 'Revisa el comprobante');
    await _foto(t, 'pos_movil_3_cobrar.png');
    await _tocar(t, find.byKey(const Key('pos_verificado')));
    expect(_estado(t), 'Pago revisado');
    await _tocar(t, find.byKey(const Key('pos_confirmar')));
    await _esperar(t);

    expect(_ventas.single['metodo_pago'], 'transferencia');
    expect(_ventas.single['cuenta_destino'], 1);
    expect(find.textContaining('Venta guardada'), findsOneWidget);
    expect(find.text('Total cobrado'), findsOneWidget);
    await _foto(t, 'pos_movil_4_lista.png');
    await _tocar(t, find.byKey(const Key('venta_ver_recibo')));
    expect(find.byKey(const Key('recibo_vista')), findsOneWidget);
    await _foto(t, 'pos_movil_5_recibo.png');
    await _cerrar(t);
  });
}
