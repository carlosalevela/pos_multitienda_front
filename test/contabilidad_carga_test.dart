// Contabilidad: al cambiar de tienda rápido, la respuesta vieja (que llega
// tarde) no puede pisar los datos de la tienda nueva.

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/core/api_client.dart';
import 'package:pos_multitienda_app/providers/contabilidad_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Servidor falso: la tienda 1 responde lento, la 2 rápido.
class _Falso implements HttpClientAdapter {
  final pedidos = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    final tienda = o.queryParameters['tienda_id']?.toString() ?? '0';
    pedidos.add('${o.path}?tienda=$tienda');
    await Future.delayed(Duration(milliseconds: tienda == '1' ? 300 : 20));
    final total = tienda == '1' ? 100000 : 222000;
    Object cuerpo;
    if (o.path.contains('reportes/diario') || o.path.contains('reportes/mensual')) {
      cuerpo = {'total_ventas': total, 'num_ventas': 1};
    } else if (o.path.contains('reportes/top-clientes')) {
      cuerpo = [{'cliente_id': 1, 'nombre': 'Cliente tienda $tienda', 'total_periodo': total, 'num_compras': 1}];
    } else {
      cuerpo = [];
    }
    return ResponseBody.fromString(jsonEncode(cuerpo), 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _Falso falso;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    falso = _Falso();
    ApiClient.instance.httpClientAdapter = falso;
  });

  test('día: cambiar de tienda mientras carga muestra la tienda nueva', () async {
    final c = ContabilidadProvider();
    final a = c.cargarResumenDiario(tiendaId: 1);           // lenta
    await Future.delayed(const Duration(milliseconds: 5));
    final b = c.cargarResumenDiario(tiendaId: 2);           // rápida
    await Future.wait([a, b]);
    expect(c.resumenDiario!.totalVentas, 222000);
    expect(c.cargandoDiario, isFalse);
  });

  test('mes: igual, y no queda el mes de la otra tienda mientras carga', () async {
    final c = ContabilidadProvider();
    await c.cargarResumenMensual(tiendaId: 2, anio: 2026, mes: 11);
    expect(c.resumenMensual!.totalVentas, 222000);
    final a = c.cargarResumenMensual(tiendaId: 1, anio: 2026, mes: 11);
    expect(c.resumenMensual, isNull);                        // limpio, no el viejo
    expect(c.cargandoMensual, isTrue);
    await Future.delayed(const Duration(milliseconds: 5));
    final b = c.cargarResumenMensual(tiendaId: 2, anio: 2026, mes: 11);
    await Future.wait([a, b]);
    expect(c.resumenMensual!.totalVentas, 222000);
  });

  test('los clientes del día y los del período de Finanzas no se pisan', () async {
    final c = ContabilidadProvider();
    await Future.wait([
      c.cargarResumenDiario(tiendaId: 2),
      c.cargarPL(fechaIni: '2026-11-01', fechaFin: '2026-11-30', tiendaId: 1),
    ]);
    expect(c.topClientes.single.nombre, 'Cliente tienda 2');
    expect(c.topClientesPeriodo.single.nombre, 'Cliente tienda 1');
  });
}
