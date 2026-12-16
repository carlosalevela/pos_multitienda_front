// lib/services/venta_service.dart

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../core/api_client.dart';


class VentaService {

  // ── Helper extractor de errores ────────────────────────

  String _extractError(DioException e, String fallback) {
    final data = e.response?.data;
    if (data == null) return fallback;
    if (data is Map) {
      if (data.containsKey('detail')) return data['detail'].toString();
      if (data.containsKey('error'))  return data['error'].toString();
      // Maneja errores anidados de DRF (ej: {"pagos": "Saldo insuficiente..."})
      final msgs = data.values
          .expand((v) => v is List ? v : [v])
          .join(', ');
      return msgs.isNotEmpty ? msgs : fallback;
    }
    return fallback;
  }


  // ── Crear venta ────────────────────────────────────────

  Future<Map<String, dynamic>> crearVenta({
    required int    tiendaId,
    required String metodoPago,
    required double montoRecibido,
    double          descuento = 0,
    int?            clienteId,
    bool            aCredito  = false,
    required List<Map<String, dynamic>> detalles,
    List<Map<String, dynamic>>          pagos = const [],
    int?            cuentaDestinoId,
    String?         codigoBono,
    String?         observaciones,
  }) async {
    try {
      final response = await ApiClient.instance.post(
        '/ventas/',
        data: {
          'tienda':          tiendaId,
          'metodo_pago':     metodoPago,
          'monto_recibido':  montoRecibido,
          'descuento_total': descuento,
          if (clienteId != null) 'cliente': clienteId,
          if (aCredito) 'a_credito': true,
          'detalles': detalles,
          if (pagos.isNotEmpty) 'pagos': pagos,
          if (cuentaDestinoId != null) 'cuenta_destino': cuentaDestinoId,
          if (codigoBono != null && codigoBono.isNotEmpty) 'codigo_bono': codigoBono,
          if (observaciones != null && observaciones.isNotEmpty) 'observaciones': observaciones,
        },
      );
      return {'success': true, 'data': response.data};
    } on DioException catch (e) {
      // La venta salió pero no llegó la respuesta: pudo quedar guardada.
      final sinRespuesta = e.response == null &&
          e.type != DioExceptionType.connectionTimeout;
      if (sinRespuesta) {
        return {
          'success': false,
          'sin_respuesta': true,
          'error': 'No llegó la respuesta del servidor. Antes de cobrar otra '
              'vez, revisa en Ventas si esta venta quedó guardada.',
        };
      }
      return {'success': false, 'error': _extractError(e, 'Error al registrar la venta')};
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  Future<Map<String, dynamic>> abonarCredito({
    required int    ventaId,
    required double monto,
    String          metodo = 'efectivo',
    int?            cuentaDestino,   // a qué cuenta entró (transferencia o tarjeta)
  }) async {
    try {
      final response = await ApiClient.instance.post(
        '/ventas/$ventaId/abonar-credito/',
        data: {
          'monto': monto,
          'metodo': metodo,
          if (metodo != 'efectivo' && cuentaDestino != null) 'cuenta_destino': cuentaDestino,
        },
      );
      return {'success': true, 'data': response.data};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al registrar el abono')};
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  Future<Map<String, dynamic>> getCreditosCliente(int clienteId) async {
    try {
      final response = await ApiClient.instance.get('/clientes/$clienteId/creditos/');
      return {'success': true, 'data': response.data};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al cargar créditos')};
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }


  // ── Listar ventas ──────────────────────────────────────

  Future<List<Map<String, dynamic>>> listarVentas({
    int?    tiendaId,
    String? fecha,
    int?    sesionId,
    int?    clienteId,
    /// true: si falla lanza el error (para mostrar "no se pudo cargar" en
    /// vez de una lista vacía que parece "sin ventas").
    bool    lanzarError = false,
  }) async {
    try {
      final response = await ApiClient.instance.get(
        '/ventas/lista/',
        queryParameters: {
          if (tiendaId  != null) 'tienda_id':  tiendaId.toString(),
          if (fecha     != null && fecha.isNotEmpty) 'fecha': fecha,
          if (sesionId  != null) 'sesion_id':  sesionId.toString(),
          if (clienteId != null) 'cliente_id': clienteId.toString(),
        },
      );
      final List data = response.data is List
          ? response.data
          : response.data['results'] ?? [];
      return List<Map<String, dynamic>>.from(data);
    } on DioException catch (e) {
      debugPrint('❌ listarVentas error: ${e.response?.data}');
      if (lanzarError) rethrow;
      return [];
    } catch (e) {
      debugPrint('❌ listarVentas error: $e');
      if (lanzarError) rethrow;
      return [];
    }
  }


  // ── Buscar venta por número de orden (para escáner) ──────
  Future<List<Map<String, dynamic>>> buscarPorNumeroOrden(
    String numeroOrden, {
    int? tiendaId,
  }) async {
    try {
      final response = await ApiClient.instance.get(
        '/ventas/lista/',
        queryParameters: {
          'numero_orden': numeroOrden,
          if (tiendaId != null) 'tienda_id': tiendaId.toString(),
        },
      );
      final List data = response.data is List
          ? response.data
          : response.data['results'] ?? [];
      return List<Map<String, dynamic>>.from(data);
    } catch (e) {
      debugPrint('❌ buscarPorNumeroOrden error: $e');
      return [];
    }
  }

  // ── Detalle de venta ───────────────────────────────────

  Future<Map<String, dynamic>?> obtenerVenta(int id) async {
    try {
      final response = await ApiClient.instance.get('/ventas/$id/');
      return Map<String, dynamic>.from(response.data);
    } on DioException catch (e) {
      debugPrint('❌ obtenerVenta error: ${e.response?.data}');
      return null;
    } catch (e) {
      debugPrint('❌ obtenerVenta error: $e');
      return null;
    }
  }

  /// Lo vendido en cada día de un mes (calendario de Reportes):
  /// {fecha: (total, cantidad, descuadre)}. Vacío si no se pudo.
  Future<Map<String, ({double total, int cantidad, double descuadre})>> ventasPorDia(
      DateTime mes, {int? tiendaId}) async {
    try {
      final r = await ApiClient.instance.get('/ventas/por-dia/', queryParameters: {
        'mes': '${mes.year}-${mes.month.toString().padLeft(2, '0')}',
        if (tiendaId != null && tiendaId > 0) 'tienda_id': '$tiendaId',
      });
      final dias = (r.data is Map ? r.data['dias'] : null) as List? ?? const [];
      return {
        for (final d in dias.whereType<Map>())
          '${d['fecha']}': (
            total: double.tryParse('${d['total']}') ?? 0,
            cantidad: int.tryParse('${d['cantidad']}') ?? 0,
            descuadre: double.tryParse('${d['descuadre']}') ?? 0,
          ),
      };
    } catch (e) {
      debugPrint('❌ ventasPorDia error: $e');
      return {};
    }
  }


  // ── Anular venta ───────────────────────────────────────

  Future<Map<String, dynamic>> anularVenta(int id) async {
    try {
      final r = await ApiClient.instance.post('/ventas/$id/anular/');
      return {'success': true, 'data': r.data};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al anular la venta')};
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }


  // ── Disponibilidad para devolución ─────────────────────

  Future<Map<String, dynamic>?> ventaDisponibleDevolucion(int id) async {
    try {
      final r = await ApiClient.instance.get('/ventas/$id/disponible-devolucion/');
      return Map<String, dynamic>.from(r.data);
    } on DioException catch (e) {
      debugPrint('❌ ventaDisponibleDevolucion error: ${e.response?.data}');
      return null;
    } catch (e) {
      debugPrint('❌ ventaDisponibleDevolucion error: $e');
      return null;
    }
  }


  // ── Cartera (cuentas por cobrar) ──────────────────────────

  Future<Map<String, dynamic>> getCartera({int? tiendaId}) async {
    try {
      final r = await ApiClient.instance.get(
        '/ventas/cartera/',
        queryParameters: {
          if (tiendaId != null) 'tienda_id': tiendaId.toString(),
        },
      );
      return {'success': true, 'data': r.data};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al cargar cartera')};
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  // ── Dashboard Admin ────────────────────────────────────

  Future<Map<String, dynamic>> getDashboardAdmin({
    int?   tiendaId,
    String periodo  = 'mensual',
    int?   empresaId,
  }) async {
    try {
      final r = await ApiClient.instance.get(
        '/ventas/dashboard/',
        queryParameters: {
          if (tiendaId  != null) 'tienda_id': tiendaId.toString(),
          if (empresaId != null) 'empresa':   empresaId.toString(),
          'periodo': periodo,
        },
      );
      return {'success': true, 'data': r.data};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al cargar el dashboard')};
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }


  // ── Cambio POS ─────────────────────────────────────────

  /// Procesa un cambio POS completo.
  ///
  /// [sesionCajaId]       → ID de la sesión de caja abierta
  /// [clienteId]          → ID del cliente (opcional)
  /// [detallesDevueltos]  → productos que el cliente trae de vuelta
  ///                        [ { "producto": 5, "cantidad": 1.0 }, ... ]
  /// [productosNuevos]    → carrito de reemplazo
  ///                        [ { "producto": 8, "cantidad": 1.0,
  ///                            "precio_unitario": 50000.0, "descuento": 0.0 }, ... ]
  /// [pagos]              → pagos adicionales en caja (puede ser lista vacía
  ///                        si el valor devuelto cubre el total nuevo)
  ///                        [ { "metodo": "efectivo", "monto": 10000.0 }, ... ]
  /// [observaciones]      → texto libre (opcional)

  Future<Map<String, dynamic>> procesarCambioPOS({
    required int sesionCajaId,
    int?         clienteId,
    required List<Map<String, dynamic>> detallesDevueltos,
    required List<Map<String, dynamic>> productosNuevos,
    List<Map<String, dynamic>>          pagos         = const [],
    String                              observaciones = '',
  }) async {
    try {
      final r = await ApiClient.instance.post(
        '/ventas/cambio-pos/',
        data: {
          'sesion_caja':         sesionCajaId,
          if (clienteId != null) 'cliente': clienteId,
          'detalles_devueltos':  detallesDevueltos,
          'productos_nuevos':    productosNuevos,
          'pagos':               pagos,
          'observaciones':       observaciones,
        },
      );
      return {'success': true, 'data': r.data};
    } on DioException catch (e) {
      debugPrint('❌ procesarCambioPOS error: ${e.response?.data}');
      return {
        'success': false,
        'error': _extractError(e, 'Error al procesar el cambio POS'),
      };
    } catch (e) {
      debugPrint('❌ procesarCambioPOS error: $e');
      return {'success': false, 'error': 'Error inesperado'};
    }
  }
}
