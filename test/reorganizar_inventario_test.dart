// Reorganizar inventario con la plantilla de Excel: descargar, subir, ver lo
// que va a cambiar y guardar. Con capturas.
//
// Con --dart-define=SHOT_DIR=<carpeta> guarda capturas PNG.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/screens/inventario/reorganizar/reorganizar_inventario.dart';
import 'package:pos_multitienda_app/screens/inventario/widgets/inventario_movil.dart';
import 'package:pos_multitienda_app/services/etiqueta_service.dart' show LoteItem;

const _shotDir = String.fromEnvironment('SHOT_DIR');
const _iconos =
    r'C:\dev\flutter_windows_3.35.4-stable\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf';
final _marco = GlobalKey();

Future<void> _fuentes() async {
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
  if (File(_iconos).existsSync()) await (FontLoader('MaterialIcons')..addFont(leer(_iconos))).load();
}

Future<void> _foto(WidgetTester t, String n) async {
  if (_shotDir.isEmpty) return;
  final ro = _marco.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final img = await ro.toImage(pixelRatio: 1);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_shotDir${Platform.pathSeparator}$n').writeAsBytes(png!.buffer.asUint8List());
  });
}

Future<void> _montar(WidgetTester t, Widget w, {double ancho = 1366, double alto = 900}) async {
  t.view.physicalSize = Size(ancho, alto);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false,
      builder: (_, child) => RepaintBoundary(key: _marco, child: child), home: w));
  await t.pumpAndSettle();
}

Map<String, dynamic> _d(String n, num c, num p, String cod, {bool nuevo = true, bool es = false}) =>
    {'nombre': n, 'cantidad': c, 'precio': p, 'codigo': cod, 'codigo_nuevo': nuevo, 'es_el_producto': es};

/// Como responde el servidor al revisar (aplicar=0).
Map<String, dynamic> _revision({List<String> errores = const []}) => {
      'errores': errores,
      'avisos': [
        'ARETE TOPO (30015205, fila 11) también tiene unidades en otra tienda: allá queda igual; aquí los diseños salen como productos nuevos con código propio.',
        'ANILLOS (Agotados, fila 6): tiene unidades en otra tienda, no se da de baja.',
      ],
      'puede_guardar': errores.isEmpty,
      'totales': {'separados': 3, 'disenos': 4, 'codigos_nuevos': 5, 'con_diferencia': 1, 'encontrados': 1,
                  'baja': 0, 'pedir': 1, 'nuevos': 2},
      'separar': [
        {'id': 41, 'nombre': 'ARETE TOPO', 'codigo': '30015205', 'precio': 44900, 'habia': 5, 'contado': 6,
         'diferencia': 1, 'convierte': true,
         'disenos': [_d('ARETE TOPO PERLA CORAZÓN DORADO', 6, 44900, '30015205', nuevo: false, es: true)]},
        {'id': 54, 'nombre': 'ARETE TOPO', 'codigo': '30015205', 'precio': 44900, 'habia': 2, 'contado': 2,
         'diferencia': 0, 'convierte': false,
         'disenos': [_d('ARETE TOPO TRÉBOL', 2, 44900, '')]},
        {'id': 42, 'nombre': 'COLLAR', 'codigo': '30015205', 'precio': 44900, 'habia': 3, 'contado': 3,
         'diferencia': 0, 'convierte': true,
         'disenos': [_d('COLLAR ESTRELLA', 2, 44900, '', es: true), _d('COLLAR LUNA PLATA', 1, 39900, '')]},
      ],
      'encontrados': [{'id': 60, 'nombre': 'ANILLOS', 'codigo': '30015295', 'precio': 26900, 'cantidad': 3}],
      'baja': [],
      'pedir': [{'id': 70, 'nombre': 'ARETE TOPO', 'codigo': '30015280', 'precio': 51900}],
      'nuevos': [
        {'nombre': 'COLLAR PERLA CORAZÓN DORADO', 'categoria': 'Accesorios', 'costo': 12000, 'precio': 24900,
         'precio_mayor': 21000, 'cantidad': 4, 'codigo': ''},
        {'nombre': 'PULSERA TEJIDA AZUL', 'categoria': '', 'costo': 8000, 'precio': 19900, 'precio_mayor': null,
         'cantidad': 2, 'codigo': ''},
      ],
      'etiquetas': [],
    };

/// Como responde al guardar (aplicar=1).
Map<String, dynamic> _guardado() {
  final r = _revision();
  (r['separar'] as List)[1]['disenos'][0]['codigo'] = '10000011';
  (r['separar'] as List)[2]['disenos'][0]['codigo'] = '10000012';
  (r['separar'] as List)[2]['disenos'][1]['codigo'] = '10000013';
  return {
    ...r,
    'guardado': true,
    'etiquetas': [
      {'id': 128, 'nombre': 'ARETE TOPO TRÉBOL', 'codigo': '10000011', 'precio': 44900, 'cantidad': 2},
      {'id': 42, 'nombre': 'COLLAR ESTRELLA', 'codigo': '10000012', 'precio': 44900, 'cantidad': 2},
      {'id': 130, 'nombre': 'COLLAR LUNA PLATA', 'codigo': '10000013', 'precio': 39900, 'cantidad': 1},
      {'id': 131, 'nombre': 'COLLAR PERLA CORAZÓN DORADO', 'codigo': '10000014', 'precio': 24900, 'cantidad': 4},
      {'id': 132, 'nombre': 'PULSERA TEJIDA AZUL', 'codigo': '10000015', 'precio': 19900, 'cantidad': 2},
    ],
  };
}

Map<String, dynamic> _prod(int id, String n, num precio, Map<String, num> stock,
        {bool dup = false, bool queda = false, String cat = 'BISUTERIA RODIO'}) =>
    {'id': id, 'nombre': n, 'precio': precio, 'empresa': 1, 'categoria': cat, 'stock': stock,
     'total': stock.values.fold<num>(0, (a, b) => a + b), 'duplicado': dup, 'se_queda_codigo': queda};

/// Como responde el servidor a GET reorganizar/.
Map<String, dynamic> _corregir() => {
      'tiendas': [
        {'id': 1, 'nombre': 'Boutique 27', 'es_bodega': false, 'empresa_id': 1},
        {'id': 2, 'nombre': 'CONSENTIDA BOUTIQUE NOVACENTRO', 'es_bodega': false, 'empresa_id': 1},
        {'id': 4, 'nombre': 'Bodega central', 'es_bodega': true, 'empresa_id': 1},
      ],
      'numeros': {'codigos_repetidos': 2, 'productos_en_repetidos': 7, 'duplicados': 2, 'sin_codigo': 0,
                  'sin_existencias': 2, 'codigo_propio': 1},
      'grupos': [
        {'codigo': '30015205', 'repetido': true, 'productos': [
          _prod(41, 'ARETE TOPO', 44900, {'1': 4, '2': 19}, dup: true, queda: true),
          _prod(87, 'ARETE TOPO', 44900, {'2': 21}, dup: true),
          _prod(42, 'COLLAR', 44900, {'1': 2, '2': 1}),
          _prod(63, 'ANILLOS', 44900, {}),
          _prod(77, 'PULSERAS', 44900, {'2': 2}),
        ]},
        {'codigo': '30015100', 'repetido': true, 'productos': [
          _prod(30, 'ARETE TOPO', 19900, {'2': 5}, queda: true),
          _prod(31, 'ANILLOS', 19900, {}),
        ]},
        {'codigo': '10000001', 'repetido': false, 'productos': [_prod(9, 'ARETES PLATA', 1200, {'1': 2})]},
      ],
    };

const _tiendas = [TiendaMovil(1, 'CONSENTIDA BOUTIQUE 27'), TiendaMovil(2, 'NOVACENTRO')];

void main() {
  setUpAll(_fuentes);

  testWidgets('computador: descargar, subir, revisar y guardar', (t) async {
    final subidas = <(int, String, bool)>[];
    final guardados = <String>[];
    int? descargada;
    await _montar(t, ReorganizarInventarioScreen(
      tiendas: _tiendas,
      tiendaInicial: 1,
      pestana: 1,
      cargar: () async => {'success': true, 'data': _corregir()},
      accion: (_, _) async => {'success': true, 'data': <String, dynamic>{}},
      descargar: (tienda) async {
        descargada = tienda;
        return {'success': true, 'bytes': [1, 2, 3]};
      },
      guardarArchivo: (bytes, nombre) async {
        guardados.add(nombre);
        return r'C:\Users\Tienda\Downloads\' + nombre;
      },
      elegirArchivo: () async => (bytes: [9, 9], nombre: 'plantilla_llena.xlsx'),
      subir: (tienda, bytes, nombre, aplicar, unir) async {
        subidas.add((tienda, nombre, aplicar));
        return {'success': true, 'data': aplicar ? _guardado() : _revision()};
      },
    ));
    expect(find.textContaining('Cuando subas la plantilla llena'), findsOneWidget);
    await _foto(t, 'reorganizar_pc_inicio.png');

    await t.tap(find.text('NOVACENTRO'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('descargar')));
    await t.pumpAndSettle();
    expect(descargada, 2);
    expect(guardados.single, 'plantilla_inventario_novacentro.xlsx');
    expect(find.textContaining('Plantilla guardada'), findsOneWidget);
    // Que se vaya el aviso de abajo (tapa la barra de guardar).
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    await t.tap(find.text('CONSENTIDA BOUTIQUE 27'));
    await t.pumpAndSettle();

    await t.tap(find.byKey(const Key('subir')));
    await t.pumpAndSettle();
    expect(subidas.single, (1, 'plantilla_llena.xlsx', false));
    expect(find.text('Lo que va a cambiar en CONSENTIDA BOUTIQUE 27'), findsOneWidget);
    expect(find.text('3 productos → 4 diseños'), findsOneWidget);
    expect(find.text('Sobran 1'), findsOneWidget);
    expect(find.text('se queda con 30015205'), findsOneWidget);
    expect(find.text('código nuevo'), findsNWidgets(3));
    expect(find.textContaining('allá queda igual; aquí queda en 0'), findsOneWidget);
    await _foto(t, 'reorganizar_pc_revision.png');

    await t.tap(find.byKey(const Key('guardar')));
    await t.pumpAndSettle();
    expect(find.textContaining('5 productos quedan con código nuevo'), findsOneWidget);
    await t.tap(find.byKey(const Key('confirmar_guardar')));
    await t.pumpAndSettle();
    expect(subidas.last.$3, isTrue);
    // El recuadro y el aviso de abajo.
    expect(find.text('Listo: se guardaron los cambios en CONSENTIDA BOUTIQUE 27.'), findsWidgets);
    expect(find.text('Ponles etiqueta nueva: 5 productos, 11 etiquetas'), findsOneWidget);
    expect(find.text('código nuevo 10000013'), findsOneWidget);
    expect(find.byKey(const Key('guardar')), findsNothing, reason: 'ya se guardó');
    await _foto(t, 'reorganizar_pc_guardado.png');
  });

  testWidgets('con errores no deja guardar y dice qué corregir', (t) async {
    await _montar(t, ReorganizarInventarioScreen(
      tiendas: _tiendas,
      tiendaInicial: 1,
      pestana: 1,
      cargar: () async => {'success': true, 'data': _corregir()},
      accion: (_, _) async => {'success': true, 'data': <String, dynamic>{}},
      descargar: (_) async => {'success': true, 'bytes': <int>[]},
      guardarArchivo: (_, n) async => n,
      elegirArchivo: () async => (bytes: [1], nombre: 'p.xlsx'),
      subir: (_, _, _, _, _) async => {'success': true, 'data': _revision(errores: [
        'Separar por diseño, fila 20 (COLLAR): falta la cantidad.',
        'Productos nuevos, fila 7 (ARETE): falta el precio de venta.',
      ])},
    ));
    await t.tap(find.byKey(const Key('subir')));
    await t.pumpAndSettle();
    expect(find.text('Corrige esto en el Excel y vuelve a subirla (2)'), findsOneWidget);
    expect(find.textContaining('fila 20 (COLLAR): falta la cantidad'), findsOneWidget);
    expect(t.widget<FilledButton>(find.byKey(const Key('guardar'))).onPressed, isNull);
    expect(find.textContaining('Hay 2 errores'), findsOneWidget);
    await _foto(t, 'reorganizar_pc_errores.png');
  });

  testWidgets('plantilla de otra tienda: lo dice', (t) async {
    await _montar(t, ReorganizarInventarioScreen(
      tiendas: _tiendas,
      tiendaInicial: 1,
      pestana: 1,
      cargar: () async => {'success': true, 'data': _corregir()},
      accion: (_, _) async => {'success': true, 'data': <String, dynamic>{}},
      descargar: (_) async => {'success': true, 'bytes': <int>[]},
      guardarArchivo: (_, n) async => n,
      elegirArchivo: () async => (bytes: [1], nombre: 'p.xlsx'),
      subir: (_, _, _, _, _) async => {'success': false,
          'error': 'Esta plantilla es de NOVACENTRO, no de CONSENTIDA BOUTIQUE 27. Súbela en esa tienda.'},
    ));
    await t.tap(find.byKey(const Key('subir')));
    await t.pumpAndSettle();
    expect(find.textContaining('Esta plantilla es de NOVACENTRO'), findsOneWidget);
    expect(find.byKey(const Key('guardar')), findsNothing);
  });

  testWidgets('celular: todo en una columna, sin desbordes', (t) async {
    await _montar(t, ReorganizarInventarioScreen(
      tiendas: _tiendas,
      tiendaInicial: 1,
      pestana: 1,
      cargar: () async => {'success': true, 'data': _corregir()},
      accion: (_, _) async => {'success': true, 'data': <String, dynamic>{}},
      descargar: (_) async => {'success': true, 'bytes': <int>[]},
      guardarArchivo: (_, n) async => n,
      elegirArchivo: () async => (bytes: [1], nombre: 'plantilla_inventario_consentida_boutique_27_llena.xlsx'),
      subir: (_, _, _, _, _) async => {'success': true, 'data': _revision()},
    ), ancho: 390, alto: 2200);
    expect(t.takeException(), isNull);
    await t.tap(find.byKey(const Key('subir')));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Separar por diseño (3)'), findsOneWidget);
    await _foto(t, 'reorganizar_movil.png');
  });

  testWidgets('un nuevo que se parece a uno que ya existe: hay que decidir antes de guardar', (t) async {
    final unidos = <Map<String, int>>[];
    Map<String, dynamic> conParecido() {
      final r = _revision();
      final n = r['nuevos'] as List;
      n[0] = <String, Object?>{...(n[0] as Map).cast<String, Object?>(), 'fila': 5, 'parecidos': [
        {'id': 90, 'nombre': 'Collar perla corazón dorado', 'codigo': '30015111', 'precio': 24900,
         'categoria': 'Accesorios', 'parecido': 0.97, 'en_tienda': 3, 'en_otras': 5},
      ]};
      n[1] = <String, Object?>{...(n[1] as Map).cast<String, Object?>(), 'fila': 6, 'parecidos': []};
      return r;
    }
    await _montar(t, ReorganizarInventarioScreen(
      tiendas: _tiendas,
      tiendaInicial: 1,
      pestana: 1,
      cargar: () async => {'success': true, 'data': _corregir()},
      accion: (_, _) async => {'success': true, 'data': <String, dynamic>{}},
      descargar: (_) async => {'success': true, 'bytes': <int>[]},
      guardarArchivo: (_, n) async => n,
      elegirArchivo: () async => (bytes: [9], nombre: 'plantilla_llena.xlsx'),
      subir: (_, _, _, aplicar, unir) async {
        if (aplicar) unidos.add(unir);
        return {'success': true, 'data': aplicar ? _guardado() : conParecido()};
      },
    ));
    await t.tap(find.byKey(const Key('subir')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('nuevo_parecido_5')), findsOneWidget);
    expect(find.textContaining('Falta decidir 1 producto'), findsOneWidget);
    expect(t.widget<FilledButton>(find.byKey(const Key('guardar'))).onPressed, isNull);
    expect(find.textContaining('3 und aquí · 5 en otras'), findsOneWidget);
    await _foto(t, 'reorganizar_parecido.png');

    await t.ensureVisible(find.byKey(const Key('unir_5_90')));
    await t.pumpAndSettle();
    await _foto(t, 'reorganizar_parecido_tarjeta.png');
    await t.tap(find.byKey(const Key('unir_5_90')));
    await t.pumpAndSettle();
    expect(find.text('1 se suman a uno que ya tienes'), findsOneWidget);
    expect(find.text('4 con código nuevo'), findsOneWidget, reason: 'eran 5, uno ya tiene código');
    await t.tap(find.byKey(const Key('guardar')));
    await t.pumpAndSettle();
    expect(find.textContaining('Se crean 1 productos nuevos'), findsOneWidget);
    expect(find.textContaining('1 producto de la hoja nueva es uno que ya tienes'), findsOneWidget);
    await t.tap(find.byKey(const Key('confirmar_guardar')));
    await t.pumpAndSettle();
    expect(unidos.single, {'5': 90});
  });

  group('Corregir aquí', () {
    Future<List<(String, Map<String, dynamic>)>> abrir(WidgetTester t, {double ancho = 1366, double alto = 1000,
        Map<String, dynamic> Function(String ruta)? respuesta,
        Future<String?> Function(List<LoteItem>)? imprimir}) async {
      final hechas = <(String, Map<String, dynamic>)>[];
      await _montar(t, ReorganizarInventarioScreen(
        tiendas: _tiendas,
        tiendaInicial: 1,
        imprimir: imprimir ?? (_) async => null,
        rollo: () async => 'SAT TT448-2 · 3 por fila',
        descargar: (_) async => {'success': true, 'bytes': <int>[]},
        guardarArchivo: (_, n) async => n,
        elegirArchivo: () async => null,
        subir: (_, _, _, _, _) async => {'success': true, 'data': _revision()},
        cargar: () async => {'success': true, 'data': _corregir()},
        accion: (ruta, cuerpo) async {
          hechas.add((ruta, cuerpo));
          return {'success': true, 'data': respuesta?.call(ruta) ?? {'ok': true, 'etiquetas': []}};
        },
      ), ancho: ancho, alto: alto);
      return hechas;
    }

    testWidgets('números, filtros y la lista por código', (t) async {
      await abrir(t);
      expect(find.text('Códigos repetidos'), findsOneWidget);
      expect(find.text('7 productos comparten código'), findsOneWidget);
      expect(find.text('5 productos con este código'), findsOneWidget);
      expect(find.text('ARETES PLATA'), findsNothing, reason: 'tiene código propio: no está en «repetidos»');
      await t.tap(find.text('30015205'));
      await t.pumpAndSettle();
      expect(find.text('Boutique 27: 4'), findsOneWidget);
      expect(find.text('se queda con el código'), findsOneWidget);
      expect(find.byKey(const Key('propio_41')), findsNothing, reason: 'el que se queda con el código');
      expect(find.byKey(const Key('unir_41')), findsOneWidget);
      expect(find.byKey(const Key('baja_63')), findsOneWidget);
      await _foto(t, 'corregir_pc.png');

      await t.tap(find.byKey(const Key('filtro_propio')));
      await t.pumpAndSettle();
      expect(find.text('ARETES PLATA'), findsOneWidget);
      await t.tap(find.byKey(const Key('filtro_sinExistencias')));
      await t.pumpAndSettle();
      expect(find.text('COLLAR'), findsNothing);
      expect(find.text('ANILLOS'), findsNWidgets(2));
    });

    testWidgets('separar por diseño: por tienda, y va a etiquetas', (t) async {
      final hechas = await abrir(t, respuesta: (r) => {'ok': true, 'etiquetas': [
        {'id': 42, 'nombre': 'COLLAR ESTRELLA DORADO', 'codigo': '10000011', 'precio': 44900, 'cantidad': 2},
        {'id': 143, 'nombre': 'COLLAR LUNA', 'codigo': '10000012', 'precio': 39900, 'cantidad': 1},
      ]});
      await t.tap(find.text('30015205'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('separar_42')));
      await t.pumpAndSettle();
      expect(find.text('Separar «COLLAR \$44.900» por diseño'), findsOneWidget);
      await t.enterText(find.byKey(const Key('diseno_0')), 'Estrella');
      await t.enterText(find.byKey(const Key('color_0')), 'dorado');
      await t.enterText(find.byKey(const Key('cant_0_1')), '2');
      await t.enterText(find.byKey(const Key('diseno_1')), 'Luna');
      await t.enterText(find.byKey(const Key('cant_1_2')), '1');
      await t.enterText(find.byKey(const Key('precio_1')), '39900');
      await t.pumpAndSettle();
      expect(find.textContaining('COLLAR ESTRELLA DORADO', findRichText: true), findsOneWidget);
      expect(find.text('✓ Cuadra'), findsOneWidget);
      await _foto(t, 'corregir_separar.png');
      await t.tap(find.byKey(const Key('separar_listo')));
      await t.pumpAndSettle();
      final (ruta, cuerpo) = hechas.single;
      expect(ruta, 'separar');
      expect(cuerpo['producto'], 42);
      expect(cuerpo['disenos'], [
        {'diseno': 'Estrella', 'color': 'dorado', 'cantidades': {'1': 2}},
        {'diseno': 'Luna', 'color': '', 'precio': 39900, 'cantidades': {'2': 1}},
      ]);
      expect(find.text('Etiquetas por imprimir · 3'), findsOneWidget);
    });

    testWidgets('separar: si dos diseños no se diferencian, no deja', (t) async {
      final hechas = await abrir(t);
      await t.tap(find.text('30015205'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('separar_42')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('diseno_0')), 'Estrella');
      await t.enterText(find.byKey(const Key('cant_1_1')), '1');
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('separar_listo')));
      await t.pumpAndSettle();
      expect(find.text('Diseño 2: escribe el diseño o el color para diferenciarlo.'), findsOneWidget);
      expect(hechas, isEmpty);
    });

    testWidgets('código propio a todos menos el que se lo queda, y unir', (t) async {
      final hechas = await abrir(t);
      await t.tap(find.byKey(const Key('todos_30015205')));
      await t.pumpAndSettle();
      expect(find.textContaining('ARETE TOPO se queda con el código de hoy.'), findsOneWidget);
      await t.tap(find.byKey(const Key('confirmar')));
      await t.pumpAndSettle();
      expect(hechas.last.$1, 'codigo-propio');
      expect(hechas.last.$2, {'productos': [87, 42, 63, 77]});

      await t.tap(find.text('30015205'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('unir_87')));
      await t.pumpAndSettle();
      expect(find.textContaining('Queda uno solo con las 44 unidades'), findsOneWidget);
      await _foto(t, 'corregir_unir.png');
      await t.tap(find.byKey(const Key('confirmar_unir')));
      await t.pumpAndSettle();
      expect(hechas.last.$1, 'unir');
      expect(hechas.last.$2, {'conservar': 41, 'unir': [87]}, reason: 'por defecto se queda el de más unidades');
    });

    testWidgets('celular: sin desbordes', (t) async {
      await abrir(t, ancho: 390, alto: 1600);
      await t.tap(find.text('30015205'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await _foto(t, 'corregir_movil.png');
      await t.tap(find.byKey(const Key('separar_42')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await _foto(t, 'corregir_separar_movil.png');
    });
    testWidgets('etiquetas por imprimir: por tienda, se ajustan y se imprimen', (t) async {
      final impresas = <List<LoteItem>>[];
      String? fallo = 'No se pudo imprimir: la impresora no responde';
      await abrir(t, alto: 900,
        imprimir: (items) async {
          if (fallo != null) { final f = fallo; fallo = null; return f; }
          impresas.add(items);
          return null;
        },
        respuesta: (ruta) => {'ok': true, 'etiquetas': [
          {'id': 87, 'nombre': 'ARETE TOPO', 'codigo': '10000021', 'precio': 44900, 'cantidad': 21, 'por_tienda': {'2': 21}},
          {'id': 42, 'nombre': 'COLLAR', 'codigo': '10000022', 'precio': 44900, 'cantidad': 3, 'por_tienda': {'1': 2, '2': 1}},
          {'id': 77, 'nombre': 'PULSERAS', 'codigo': '10000023', 'precio': 44900, 'cantidad': 2, 'por_tienda': {'2': 2}},
        ]});
      await t.tap(find.byKey(const Key('todos_30015205')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('confirmar')));
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
      expect(find.text('Etiquetas por imprimir · 26'), findsOneWidget);

      await t.tap(find.byKey(const Key('etiquetas_por_imprimir')));
      await t.pumpAndSettle();
      // En la tienda 1 solo hay 2 collares.
      expect(t.widget<Text>(find.byKey(const Key('cant_etq_42'))).data, '2');
      expect(t.widget<Text>(find.byKey(const Key('cant_etq_87'))).data, '0');
      expect(find.text('Imprimir 2 etiquetas'), findsOneWidget);
      expect(find.textContaining('SAT TT448-2 · 3 por fila'), findsOneWidget);

      await t.tap(find.byKey(const Key('tienda_etq_2')));
      await t.pumpAndSettle();
      expect(find.text('Imprimir 24 etiquetas'), findsOneWidget);
      await t.tap(find.byKey(const Key('menos_87')));
      await t.tap(find.byKey(const Key('mas_77')));
      await t.pumpAndSettle();
      expect(find.text('Imprimir 24 etiquetas'), findsOneWidget);
      await _foto(t, 'etiquetas_por_imprimir.png');

      // Si la impresora falla, lo dice y no se cierra.
      await t.tap(find.byKey(const Key('imprimir_etiquetas')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('error_imprimir')), findsOneWidget);
      expect(impresas, isEmpty);

      await t.tap(find.byKey(const Key('imprimir_etiquetas')));
      await t.pumpAndSettle();
      expect(impresas, hasLength(1));
      expect([for (final i in impresas.single) (i.producto['codigo_barras'], i.cantidad)],
          [('10000021', 20), ('10000022', 1), ('10000023', 3)]);
      expect(impresas.single.first.producto['precio_venta'], 44900);
      expect(find.text('Se mandaron 24 etiquetas a la impresora.'), findsOneWidget);
      expect(find.text('Etiquetas impresas ✓'), findsOneWidget);
    });
  });
}
