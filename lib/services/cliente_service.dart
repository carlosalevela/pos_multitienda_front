import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../models/cliente.dart';
import '../models/separado.dart';
import '../models/pago_abono.dart';
import '../core/api_client.dart';

class ClienteService {

  // ── Helper extractor de errores ────────────────────────────
  String _extractError(DioException e, String fallback) {
    final data = e.response?.data;
    if (data == null) return fallback;
    if (data is Map) {
      if (data.containsKey('error'))  return data['error'].toString();
      if (data.containsKey('detail')) return data['detail'].toString();
      final msgs = data.values
          .expand((v) => v is List ? v : [v])
          .join(', ');
      return msgs.isNotEmpty ? msgs : fallback;
    }
    return fallback;
  }

  // ── Helper para parsear lista o paginado ───────────────────
  List _parseList(dynamic data) =>
      data is List ? data : (data['results'] as List? ?? []);


  // ══════════════════════════════════════════════════════════
  // CLIENTES
  // ══════════════════════════════════════════════════════════

  /// [estado]: 'activos' (por defecto en el servidor), 'inactivos' o 'todos'.
  Future<List<Cliente>> getClientes({String? q, int? tiendaId, String? estado}) async {
  try {
    final params = {
      if (q        != null && q.isNotEmpty) 'q':         q,
      if (tiendaId != null)                 'tienda_id': tiendaId,
      if (estado   != null)                 'estado':    estado,
    };
    debugPrint('🔍 getClientes params: $params');
    final r = await ApiClient.instance.get(
      '/clientes/',
      queryParameters: params,
    );
    return _parseList(r.data)
        .map((e) => Cliente.fromJson(e as Map<String, dynamic>))
        .toList();
  } on DioException catch (e) {
    debugPrint('❌ getClientes: ${e.response?.data}');
    rethrow;
  }
}

  Future<List<Cliente>> getClientesSimple({String? q}) async {
    try {
      final r = await ApiClient.instance.get(
        '/clientes/simple/',
        queryParameters: {if (q != null && q.isNotEmpty) 'q': q},
      );
      return _parseList(r.data)
          .map((e) => Cliente.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      debugPrint('❌ getClientesSimple: ${e.response?.data}');
      rethrow;
    }
  }

  /// GET /api/clientes/{pk}/resumen/ — retorna separados_activos, deuda_total, etc.
  Future<Map<String, dynamic>> getClienteResumen(int pk) async {
    try {
      final r = await ApiClient.instance.get('/clientes/$pk/resumen/');
      return r.data as Map<String, dynamic>;
    } on DioException catch (e) {
      debugPrint('❌ getClienteResumen: ${e.response?.data}');
      return {'separados_activos': 0, 'deuda_total': 0.0};
    } catch (_) {
      return {'separados_activos': 0, 'deuda_total': 0.0};
    }
  }

  Future<Cliente?> getCliente(int id) async {
    try {
      final r = await ApiClient.instance.get('/clientes/$id/');
      return Cliente.fromJson(r.data as Map<String, dynamic>);
    } on DioException catch (e) {
      debugPrint('❌ getCliente: ${e.response?.data}');
      return null;
    }
  }

  Future<Map<String, dynamic>> crearCliente(
      Map<String, dynamic> data) async {
    try {
      data.remove('empresa');
      final r = await ApiClient.instance.post('/clientes/', data: data);
      return {
        'success': true,
        'data': Cliente.fromJson(r.data as Map<String, dynamic>),
      };
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al crear cliente')};
    } catch (_) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  Future<Map<String, dynamic>> editarCliente(
      int id, Map<String, dynamic> data) async {
    try {
      data.remove('empresa');
      final r = await ApiClient.instance.patch('/clientes/$id/', data: data);
      return {
        'success': true,
        'data': Cliente.fromJson(r.data as Map<String, dynamic>),
      };
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al editar cliente')};
    } catch (_) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  Future<Map<String, dynamic>> desactivarCliente(int id) async {
    try {
      final r = await ApiClient.instance.delete('/clientes/$id/');
      return {
        'success': true,
        'detail': r.data?['detail'] ?? 'Cliente desactivado',
      };
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al desactivar cliente')};
    } catch (_) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  Future<Map<String, dynamic>> activarCliente(int id) async {
    try {
      final r = await ApiClient.instance.patch(
        '/clientes/$id/',
        data: {'activo': true},
      );
      return {
        'success': true,
        'data': Cliente.fromJson(r.data as Map<String, dynamic>),
      };
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al activar cliente')};
    } catch (_) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }


  // ══════════════════════════════════════════════════════════
  // SEPARADOS
  // ══════════════════════════════════════════════════════════

  Future<List<Separado>> getSeparados({
    int?          tiendaId,
    String?       estado,
    List<String>? estados,   // ← Opción B: múltiples estados
    int?          clienteId,
  }) async {
    // ✅ Validación: no usar ambos a la vez
    assert(
      !(estado != null && estados != null),
      'Usa "estado" o "estados", no ambos simultáneamente.',
    );
    try {
      final r = await ApiClient.instance.get(
        '/clientes/separados/',
        queryParameters: {
          if (tiendaId  != null) 'tienda_id':  tiendaId,
          if (estado    != null) 'estado':      estado,
          if (estados   != null) 'estado__in':  estados.join(','), // ← csv para Django
          if (clienteId != null) 'cliente_id':  clienteId,
        },
      );
      return _parseList(r.data)
          .map((e) => Separado.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      debugPrint('❌ getSeparados: ${e.response?.data}');
      rethrow;
    }
  }

  Future<Separado?> getSeparado(int id) async {
    try {
      final r = await ApiClient.instance.get('/clientes/separados/$id/');
      return Separado.fromJson(r.data as Map<String, dynamic>);
    } on DioException catch (e) {
      debugPrint('❌ getSeparado: ${e.response?.data}');
      return null;
    }
  }

  Future<Map<String, dynamic>> crearSeparado(
      Map<String, dynamic> data) async {
    try {
      final r = await ApiClient.instance.post(
          '/clientes/separados/', data: data);
      return {
        'success': true,
        'data': Separado.fromJson(r.data as Map<String, dynamic>),
      };
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al crear separado')};
    } catch (_) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  /// Registra un abono. Si [pagos] trae lineas, se envia como pago mixto
  /// y el backend crea un MovimientoCaja por metodo; si no, se manda el
  /// formato de un solo pago de siempre.
  Future<Map<String, dynamic>> abonarSeparado(
      int id, double monto, String metodoPago,
      {int? cuentaDestinoId, List<PagoAbono>? pagos}) async {
    try {
      final esMixto = pagos != null && pagos.isNotEmpty;
      final r = await ApiClient.instance.post(
        '/clientes/separados/$id/abonar/',
        data: esMixto
            ? {'pagos': pagos.map((p) => p.toJson()).toList()}
            : {
                'monto':       monto.toStringAsFixed(2),
                'metodo_pago': metodoPago,
                if (cuentaDestinoId != null) 'cuenta_destino': cuentaDestinoId,
              },
      );
      return {'success': true, 'data': r.data};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al registrar abono')};
    } catch (_) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  Future<Map<String, dynamic>> cancelarSeparado(int id, {String? motivo}) async {
    try {
      final r = await ApiClient.instance.post(
          '/clientes/separados/$id/cancelar/',
          data: {if (motivo != null && motivo.trim().isNotEmpty) 'motivo': motivo.trim()});
      return {
        'success': true,
        'detail': r.data?['detail'] ?? 'Separado cancelado',
        'bono_codigo': r.data?['bono_codigo'],
        'bono_saldo':  r.data?['bono_saldo'],
        'bono_vence':  r.data?['bono_vence'],
      };
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al cancelar separado')};
    } catch (_) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  /// El cliente recogió lo que ya pagó.
  Future<Map<String, dynamic>> entregarSeparado(int id) async {
    try {
      final r = await ApiClient.instance.post('/clientes/separados/$id/entregar/');
      return {'success': true, 'data': Separado.fromJson(r.data as Map<String, dynamic>)};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'No se pudo marcar como entregado')};
    } catch (_) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  /// Le da más días a un separado activo (nueva fecha límite).
  Future<Map<String, dynamic>> cambiarFechaLimite(int id, DateTime fecha, {String motivo = ''}) async {
    try {
      final f = '${fecha.year}-${fecha.month.toString().padLeft(2, '0')}-${fecha.day.toString().padLeft(2, '0')}';
      final r = await ApiClient.instance.post('/clientes/separados/$id/fecha-limite/',
          data: {'fecha_limite': f, if (motivo.trim().isNotEmpty) 'motivo': motivo.trim()});
      return {'success': true, 'data': Separado.fromJson(r.data as Map<String, dynamic>)};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'No se pudo cambiar la fecha')};
    } catch (_) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  Future<Map<String, dynamic>> cambiarProductoSeparado({
    required int    separadoId,
    required int    detalleId,
    required int    nuevoProductoId,
    required double nuevaCantidad,
    required double nuevoPrecio,
    String motivo = '',
  }) async {
    try {
      final r = await ApiClient.instance.post(
        '/clientes/separados/$separadoId/cambiar-producto/',
        data: {
          'detalle_id':           detalleId,
          'nuevo_producto_id':    nuevoProductoId,
          'nueva_cantidad':       nuevaCantidad.toStringAsFixed(2),
          'nuevo_precio_unitario': nuevoPrecio.toStringAsFixed(2),
          if (motivo.trim().isNotEmpty) 'motivo': motivo.trim(),
        },
      );
      return {'success': true, 'data': r.data as Map<String, dynamic>};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al cambiar producto')};
    } catch (_) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  /// Corrige cómo se pagó un abono (solo admin). Con [soloVer] no guarda:
  /// devuelve cómo quedaría el turno de caja ('turno').
  Future<Map<String, dynamic>> cambiarPagoAbono({
    required int separadoId,
    required int abonoId,
    required String metodo,
    int? cuentaId,
    String motivo = '',
    bool soloVer = false,
  }) async {
    try {
      final r = await ApiClient.instance.post(
        '/clientes/separados/$separadoId/abonos/$abonoId/cambiar-pago/',
        data: {
          'metodo_pago': metodo,
          if (metodo != 'efectivo' && cuentaId != null) 'cuenta_destino': cuentaId,
          if (motivo.trim().isNotEmpty) 'motivo': motivo.trim(),
          if (soloVer) 'solo_ver': true,
        },
      );
      return {'success': true, 'data': Map<String, dynamic>.from(r.data as Map)};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'No se pudo cambiar el pago')};
    } catch (_) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  Future<Map<String, dynamic>> getAlertasSeparados({int? tiendaId}) async {
    try {
      final r = await ApiClient.instance.get(
        '/clientes/separados/alertas/',
        queryParameters: {if (tiendaId != null) 'tienda_id': tiendaId},
      );
      return Map<String, dynamic>.from(r.data as Map);
    } on DioException catch (e) {
      debugPrint('❌ getAlertasSeparados: ${e.response?.data}');
      return {'vencidos': [], 'por_vencer': [], 'total_alertas': 0};
    } catch (_) {
      return {'vencidos': [], 'por_vencer': [], 'total_alertas': 0};
    }
  }

  Future<Map<String, dynamic>> getAbonosPorFecha({
    required String fecha,
    int? tiendaId,
  }) async {
    try {
      final r = await ApiClient.instance.get(
        '/clientes/separados/abonos/',
        queryParameters: {
          'fecha': fecha,
          if (tiendaId != null) 'tienda_id': tiendaId,
        },
      );
      return Map<String, dynamic>.from(r.data as Map);
    } on DioException catch (e) {
      debugPrint('❌ getAbonosPorFecha: ${e.response?.data}');
      return {'abonos': [], 'total': 0.0};
    } catch (_) {
      return {'abonos': [], 'total': 0.0};
    }
  }

  /// Con [separadoIds] se envía solo a esos (vencidos incluidos); sin
  /// ellos, a los que vencen en los próximos [dias].
  Future<Map<String, dynamic>> enviarRecordatoriosSeparados({
    int dias = 3,
    int? tiendaId,
    List<int>? separadoIds,
  }) async {
    try {
      final r = await ApiClient.instance.post(
        '/clientes/separados/recordatorios/',
        queryParameters: {
          'dias': dias,
          if (tiendaId != null) 'tienda_id': tiendaId,
        },
        data: {if (separadoIds != null) 'separado_ids': separadoIds},
      );
      return {'success': true, 'data': r.data};
    } on DioException catch (e) {
      final msg = (e.response?.data is Map)
          ? (e.response!.data['error'] ?? 'Error enviando recordatorios')
          : 'Error enviando recordatorios';
      return {'success': false, 'error': msg};
    } catch (_) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }
}