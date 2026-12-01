// Contabilidad en el celular: que cada pestaña pida lo correcto, una sola
// vez, con la tienda y las fechas correctas, y que no se pierda lo escogido
// al pasar de una pestaña a otra.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:pos_multitienda_app/core/api_client.dart';
import 'package:pos_multitienda_app/providers/contabilidad_provider.dart';
import 'package:pos_multitienda_app/screens/contabilidad/movil/clientes_conta_movil.dart';
import 'package:pos_multitienda_app/screens/contabilidad/movil/comun_movil.dart';
import 'package:pos_multitienda_app/screens/contabilidad/movil/dashboard_movil.dart';
import 'package:pos_multitienda_app/screens/contabilidad/movil/finanzas_movil.dart';
import 'package:pos_multitienda_app/screens/contabilidad/movil/productos_conta_movil.dart';
import 'package:pos_multitienda_app/screens/contabilidad/movil/tiendas_movil.dart';
import 'package:pos_multitienda_app/screens/contabilidad/movil/ventas_conta_movil.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _hoy = DateTime(2026, 11, 30);
late Map<String, dynamic> _resto, _panel;
late List<dynamic> _ventas;
late Map<String, dynamic> _vendedores;

/// Servidor falso: responde datos reales y anota cada pedido.
class _Falso implements HttpClientAdapter {
  final pedidos = <(String, Map<String, dynamic>)>[];

  int cuantos(String parte) => pedidos.where((p) => p.$1.contains(parte)).length;
  (String, Map<String, dynamic>) ultimo(String parte) => pedidos.lastWhere((p) => p.$1.contains(parte));

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    pedidos.add((o.path, Map<String, dynamic>.from(o.queryParameters)));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final p = o.path;
    final Object cuerpo = p.contains('reportes/panel') ? _panel['${o.queryParameters['tipo']}'] ?? _panel['dia']
        : p.contains('ventas/lista') ? _ventas
        : p.contains('ventas-por-empleado') ? _vendedores
        : p.contains('estado-resultados') ? _resto['estado']
        : p.contains('punto-equilibrio') ? _resto['pe']
        : p.contains('flujo-caja') ? _resto['flujo']
        : p.contains('/cuentas/') ? _resto['cuentas']
        : p.contains('rentabilidad') ? _resto['rentab']
        : p.contains('comparativo') ? _resto['comparativo']
        : p.contains('top-clientes') ? _resto['top']
        : p.contains('cartera') ? _resto['cartera']
        : <String, dynamic>{};
    return ResponseBody.fromString(jsonEncode(cuerpo), 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

/// Las 6 pestañas como en la pantalla del celular (admin).
class _Pantalla extends StatefulWidget {
  final ValueNotifier<int?> tienda;
  final ContabilidadProvider cont;
  const _Pantalla(this.tienda, this.cont);
  @override
  State<_Pantalla> createState() => _PantallaState();
}

class _PantallaState extends State<_Pantalla> with SingleTickerProviderStateMixin {
  late final tabs = TabController(length: 6, vsync: this);
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int?>(
        valueListenable: widget.tienda,
        builder: (_, t, _) => ListenableBuilder(
          listenable: widget.cont,
          builder: (_, _) => Column(children: [
            TabBar(controller: tabs, isScrollable: true, tabs: const [
              Tab(text: 'Dashboard'), Tab(text: 'Ventas'), Tab(text: 'Finanzas'),
              Tab(text: 'Clientes'), Tab(text: 'Productos'), Tab(text: 'Tiendas')]),
            Expanded(child: TabBarView(controller: tabs, children: [
              for (final v in [
                DashboardMovil(cont: widget.cont, fmt: NumberFormat('#,##0', 'es_CO'), tiendaId: t, hoy: _hoy),
                VentasContaMovil(tiendaId: t, puedeAnular: true, hoy: _hoy),
                FinanzasMovil(tiendaId: t, tiendas: const [{'id': 1, 'nombre': 'Consentida 27'}, {'id': 3, 'nombre': 'Morenita'}], hoy: _hoy),
                ClientesContaMovil(tiendaId: t, hoy: _hoy),
                ProductosContaMovil(tiendaId: t, hoy: _hoy),
                TiendasMovil(hoy: _hoy),
              ])
                MantenerVivo(child: v),
            ])),
          ]),
        ),
      );
}

void main() {
  late _Falso falso;
  setUpAll(() async {
    _resto = jsonDecode(await File('test/fixtures_conta_resto.json').readAsString()) as Map<String, dynamic>;
    _panel = jsonDecode(await File('test/fixtures_panel_contabilidad.json').readAsString()) as Map<String, dynamic>;
    _ventas = jsonDecode(await File('test/fixtures_ventas_dia.json').readAsString()) as List<dynamic>;
    _vendedores = jsonDecode(await File('test/fixtures_vendedores_mes.json').readAsString()) as Map<String, dynamic>;
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    falso = _Falso();
    ApiClient.instance.httpClientAdapter = falso;
  });

  Future<ValueNotifier<int?>> montar(WidgetTester t) async {
    t.view.physicalSize = const Size(390 * 2, 844 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final tienda = ValueNotifier<int?>(1);
    await t.pumpWidget(MaterialApp(
      locale: const Locale('es', 'CO'),
      supportedLocales: const [Locale('es', 'CO')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(body: _Pantalla(tienda, ContabilidadProvider())),
    ));
    await t.pumpAndSettle();
    return tienda;
  }

  Future<void> irA(WidgetTester t, String pestana) async {
    final tab = find.descendant(of: find.byType(TabBar), matching: find.text(pestana));
    await t.ensureVisible(tab);   // la barra de pestañas se desplaza
    await t.pumpAndSettle();
    await t.tap(tab);
    await t.pumpAndSettle();
  }

  testWidgets('al abrir solo carga el Dashboard, una vez, con la tienda escogida', (t) async {
    await montar(t);
    expect(falso.cuantos('reportes/panel'), 1);
    expect(falso.ultimo('reportes/panel').$2, containsPair('tienda_id', 1));
    // Las demás pestañas no piden nada hasta que se abren.
    expect(falso.cuantos('estado-resultados'), 0);
    expect(falso.cuantos('rentabilidad'), 0);
    expect(falso.cuantos('comparativo'), 0);
  });

  testWidgets('cada pestaña pide lo suyo una vez, con tienda y fechas correctas', (t) async {
    await montar(t);
    await irA(t, 'Ventas');
    expect(falso.cuantos('ventas/lista'), 1);
    expect(falso.ultimo('ventas/lista').$2, allOf(containsPair('tienda_id', '1'), containsPair('fecha', '2026-11-30')));

    await irA(t, 'Finanzas');
    for (final r in ['estado-resultados', 'punto-equilibrio', 'flujo-caja']) {
      expect(falso.cuantos(r), 1, reason: r);
      expect(falso.ultimo(r).$2, allOf(containsPair('tienda_id', '1'),
          containsPair('fecha_ini', '2026-11-01'), containsPair('fecha_fin', '2026-11-30')), reason: r);
    }
    expect(falso.ultimo('/cuentas/').$1, contains('/cuentas/1/'));

    await irA(t, 'Clientes');
    expect(falso.cuantos('top-clientes'), 1);
    expect(falso.cuantos('cartera'), 0);   // solo cuando se abre Cartera

    await irA(t, 'Productos');
    expect(falso.cuantos('rentabilidad'), 1);
    expect(falso.ultimo('rentabilidad').$2, containsPair('tienda_id', '1'));

    await irA(t, 'Tiendas');
    expect(falso.cuantos('comparativo'), 1);
    expect(falso.ultimo('comparativo').$2.containsKey('tienda_id'), isFalse);   // todas las tiendas
  });

  testWidgets('volver a una pestaña no recarga ni pierde el período escogido', (t) async {
    await montar(t);
    await irA(t, 'Finanzas');
    await t.tap(find.text('Año'));
    await t.pumpAndSettle();
    expect(falso.ultimo('estado-resultados').$2, containsPair('fecha_ini', '2026-01-01'));
    final antes = falso.pedidos.length;
    await irA(t, 'Tiendas');
    await irA(t, 'Finanzas');
    expect(find.text('2026'), findsOneWidget);   // sigue en el año
    expect(falso.cuantos('estado-resultados'), 2);   // no volvió a pedir
    expect(falso.pedidos.length, antes + 1);   // solo Tiendas pidió (comparativo)
  });

  testWidgets('cambiar de tienda: todo lo abierto se recarga con la nueva, sin datos viejos', (t) async {
    final tienda = await montar(t);
    await irA(t, 'Clientes');   // carga los mejores clientes de la tienda 1
    tienda.value = 3;
    await t.pumpAndSettle();
    expect(falso.ultimo('reportes/panel').$2, containsPair('tienda_id', 3));
    expect(falso.ultimo('top-clientes').$2, containsPair('tienda_id', '3'));
    // Cartera no se había abierto: al abrirla pide la tienda nueva.
    await t.tap(find.text('Cartera'));
    await t.pumpAndSettle();
    expect(falso.cuantos('cartera'), 1);
    expect(falso.ultimo('cartera').$2, containsPair('tienda_id', '3'));
  });

  testWidgets('cambiar de tienda después de ver la cartera no deja la cartera vieja', (t) async {
    final tienda = await montar(t);
    await irA(t, 'Clientes');
    await t.tap(find.text('Cartera'));
    await t.pumpAndSettle();
    await t.tap(find.text('Mejores clientes'));
    await t.pumpAndSettle();
    tienda.value = 3;
    await t.pumpAndSettle();
    await t.tap(find.text('Cartera'));
    await t.pumpAndSettle();
    expect(falso.ultimo('cartera').$2, containsPair('tienda_id', '3'));
  });
}
