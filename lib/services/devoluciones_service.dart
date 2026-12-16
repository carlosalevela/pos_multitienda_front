import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../core/api_client.dart';
import '../models/devolucion_model.dart';
import '../models/venta_model.dart';

class DevolucionesService {
  String _extractError(DioException e, String fallback) {
    final data = e.response?.data;
    if (data == null) return fallback;

    if (data is Map) {
      if (data.containsKey('error')) return data['error'].toString();
      if (data.containsKey('detail')) return data['detail'].toString();

      final msgs = data.values
          .expand((v) => v is List ? v : [v])
          .join(', ');

      return msgs.isNotEmpty ? msgs : fallback;
    }

    return fallback;
  }

  Future<List<DevolucionModel>> getDevoluciones({
    int? tiendaId,
    String? fecha,
    String? fechaIni,
    String? fechaFin,
    String? estado,
    int? clienteId,
  }) async {
    try {
      final response = await ApiClient.instance.get(
        '/devoluciones/lista/',
        queryParameters: {
          if (tiendaId != null) 'tienda_id': tiendaId.toString(),
          if (fecha != null) 'fecha': fecha,
          if (fechaIni != null) 'fechaIni': fechaIni,
          if (fechaFin != null) 'fechaFin': fechaFin,
          if (estado != null) 'estado': estado,
          if (clienteId != null) 'cliente_id': clienteId.toString(),
        },
      );

      final List data = response.data is List
          ? response.data
          : response.data['results'] ?? [];

      return data.map((e) => DevolucionModel.fromJson(e)).toList();
    } on DioException catch (e) {
      debugPrint('❌ getDevoluciones error: ${e.response?.data}');
      return [];
    } catch (e) {
      debugPrint('❌ getDevoluciones error: $e');
      return [];
    }
  }

  Future<DevolucionModel?> getDevolucion(int id) async {
    try {
      final response = await ApiClient.instance.get('/devoluciones/$id/');
      return DevolucionModel.fromJson(response.data);
    } on DioException catch (e) {
      debugPrint('❌ getDevolucion error: ${e.response?.data}');
      return null;
    } catch (e) {
      debugPrint('❌ getDevolucion error: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>> crearDevolucion({
    required int ventaId,
    required String metodoPago,
    required List<Map<String, dynamic>> detalles,
    String? observaciones,
    int?    cuentaDestinoId,
    Autorizacion? autorizacion,
  }) async {
    try {
      final response = await ApiClient.instance.post(
        '/devoluciones/',
        data: {
          'venta': ventaId,
          'metodo_devolucion': metodoPago,
          'detalles': detalles,
          if (observaciones != null && observaciones.isNotEmpty)
            'observaciones': observaciones,
          if (cuentaDestinoId != null) 'cuenta_destino': cuentaDestinoId,
          ...?autorizacion?.json,
        },
      );

      return {'success': true, 'data': response.data};
    } on DioException catch (e) {
      return {
        'success': false,
        'error': _extractError(e, 'Error al registrar devolución'),
      };
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  Future<Map<String, dynamic>> crearCambio({
    required int ventaId,
    required String metodoPago,
    required List<Map<String, dynamic>> detalles,
    required List<Map<String, dynamic>> productosReemplazo,
    String? observaciones,
    String? metodoPagoDiferencia,
    double? montoRecibido,
    int?    cuentaDestinoId,
    String  motivoCambio = 'averia',
    /// Lo nuevo vale menos: 'bono' (saldo a favor) o 'plata'.
    String? destinoDiferencia,
    Autorizacion? autorizacion,
  }) async {
    try {
      final response = await ApiClient.instance.post(
        '/devoluciones/cambio/',
        data: {
          'venta': ventaId,
          'metodo_devolucion': metodoPago,
          'detalles': detalles,
          'productos_reemplazo': productosReemplazo,
          'motivo_cambio': motivoCambio,
          if (metodoPagoDiferencia != null && metodoPagoDiferencia.isNotEmpty)
            'metodo_pago_diferencia': metodoPagoDiferencia,
          if (montoRecibido != null) 'monto_recibido': montoRecibido,
          if (observaciones != null && observaciones.isNotEmpty)
            'observaciones': observaciones,
          if (cuentaDestinoId != null) 'cuenta_destino': cuentaDestinoId,
          if (destinoDiferencia != null) 'destino_diferencia': destinoDiferencia,
          ...?autorizacion?.json,
        },
      );

      return {'success': true, 'data': response.data};
    } on DioException catch (e) {
      return {
        'success': false,
        'error': _extractError(e, 'Error al procesar cambio'),
      };
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  // ── Separados pagados ─────────────────────────────────────
  // Un separado pagado no tiene factura: se cambia o devuelve por aquí.

  /// Separados pagados de un día ([fecha] AAAA-MM-DD, el día en que quedaron
  /// pagados) o que coinciden con [q] (número SEP o cliente, todas las fechas).
  /// Misma forma que la lista de ventas. Si falla (servidor viejo), vacío.
  Future<List<VentaResumenModel>> separadosPagados({int? tiendaId, String? fecha, String? q}) async {
    try {
      final r = await ApiClient.instance.get('/devoluciones/separado/pagados/', queryParameters: {
        if (tiendaId != null && tiendaId > 0) 'tienda_id': tiendaId,
        if (fecha != null) 'fecha': fecha,
        if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      });
      final l = r.data is List ? r.data as List : const [];
      return l.map((e) => VentaResumenModel.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (e) {
      debugPrint('❌ separadosPagados: $e');
      return [];
    }
  }

  /// Lo que todavía se puede cambiar de un separado pagado. (datos, error)
  Future<(VentaDisponibleModel?, String?)> separadoDisponible(int separadoId) async {
    try {
      final r = await ApiClient.instance.get('/devoluciones/separado/$separadoId/disponible/');
      return (VentaDisponibleModel.fromJson(Map<String, dynamic>.from(r.data as Map)), null);
    } on DioException catch (e) {
      return (null, _extractError(e, 'No se pudo cargar el separado.'));
    } catch (e) {
      return (null, 'No se pudo cargar el separado.');
    }
  }

  // ── Lo que se llevó en un cambio (DEV-…) ──────────────────
  // Un cambio es como una venta nueva: lo que se llevó se devuelve o se
  // vuelve a cambiar leyendo el DEV como si fuera una factura.

  /// Cambios de un día o que coinciden con [q] (DEV-12 o cliente). Misma
  /// forma que la lista de ventas. Si falla (servidor viejo), vacío.
  Future<List<VentaResumenModel>> cambiosRecientes({int? tiendaId, String? fecha, String? q}) async {
    try {
      final r = await ApiClient.instance.get('/devoluciones/cambio/recientes/', queryParameters: {
        if (tiendaId != null && tiendaId > 0) 'tienda_id': tiendaId,
        if (fecha != null) 'fecha': fecha,
        if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      });
      final l = r.data is List ? r.data as List : const [];
      return l.map((e) => VentaResumenModel.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (e) {
      debugPrint('❌ cambiosRecientes: $e');
      return [];
    }
  }

  /// Lo que todavía se puede devolver de lo que se llevó en un cambio.
  Future<(VentaDisponibleModel?, String?)> cambioDisponible(int devolucionId) async {
    try {
      final r = await ApiClient.instance.get('/devoluciones/cambio/$devolucionId/disponible/');
      return (VentaDisponibleModel.fromJson(Map<String, dynamic>.from(r.data as Map)), null);
    } on DioException catch (e) {
      return (null, _extractError(e, 'No se pudo cargar el cambio DEV-$devolucionId.'));
    } catch (e) {
      return (null, 'No se pudo cargar el cambio DEV-$devolucionId.');
    }
  }

  /// Cambio (con [productosReemplazo]) o devolución (sin) de un separado
  /// pagado, o —con [desdeCambio]— de lo que se llevó en el cambio DEV-[separadoId].
  Future<Map<String, dynamic>> crearCambioSeparado({
    required int separadoId,
    bool desdeCambio = false,
    required List<Map<String, dynamic>> detalles,
    List<Map<String, dynamic>> productosReemplazo = const [],
    String? observaciones,
    String? metodoPagoDiferencia,
    double? montoRecibido,
    int?    cuentaDestinoId,
    String? destinoDiferencia,
    Autorizacion? autorizacion,
  }) async {
    try {
      final response = await ApiClient.instance.post(
        desdeCambio ? '/devoluciones/desde-cambio/' : '/devoluciones/separado/',
        data: {
          desdeCambio ? 'cambio' : 'separado': separadoId,
          'detalles': detalles,
          'productos_reemplazo': productosReemplazo,
          if (metodoPagoDiferencia != null && metodoPagoDiferencia.isNotEmpty)
            'metodo_pago_diferencia': metodoPagoDiferencia,
          if (montoRecibido != null) 'monto_recibido': montoRecibido,
          if (observaciones != null && observaciones.isNotEmpty) 'observaciones': observaciones,
          if (cuentaDestinoId != null) 'cuenta_destino': cuentaDestinoId,
          if (destinoDiferencia != null) 'destino_diferencia': destinoDiferencia,
          ...?autorizacion?.json,
        },
      );
      return {'success': true, 'data': response.data};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al procesar el cambio del separado')};
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  /// Regla de la tienda para devolver plata y quiénes pueden autorizar.
  /// Si falla (servidor viejo), se asume todo permitido como antes.
  Future<ReglasDevolucion> reglas(int tiendaId) async {
    try {
      final r = await ApiClient.instance.get('/devoluciones/autorizadores/',
          queryParameters: {if (tiendaId > 0) 'tienda_id': tiendaId});
      return ReglasDevolucion.fromJson(Map<String, dynamic>.from(r.data as Map));
    } catch (e) {
      debugPrint('❌ reglas devolución: $e');
      return const ReglasDevolucion();
    }
  }

  Future<Map<String, dynamic>> cancelarDevolucion(int id) async {
    try {
      final r = await ApiClient.instance.post('/devoluciones/$id/cancelar/');
      return {
        'success': true,
        'detail': r.data?['detail'] ?? 'Devolución cancelada',
      };
    } on DioException catch (e) {
      return {
        'success': false,
        'error': _extractError(e, 'Error al cancelar devolución'),
      };
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }
}

/// Lo que la tienda permite al devolver o cambiar.
class ReglasDevolucion {
  /// 'si', 'autorizacion' o 'no'.
  final String politicaPlata;
  final bool favorEnBono;
  final bool favorEnPlata;
  final int diasSaldoFavor;
  /// Quien está usando la app puede autorizar (supervisor de la tienda o admin).
  final bool yoAutorizo;
  final List<Autorizador> autorizadores;

  const ReglasDevolucion({
    this.politicaPlata = 'si',
    this.favorEnBono = true,
    this.favorEnPlata = true,
    this.diasSaldoFavor = 365,
    this.yoAutorizo = false,
    this.autorizadores = const [],
  });

  bool get plataPermitida => politicaPlata != 'no';
  /// Hay que pedir motivo (y contraseña si quien la hace no puede autorizar).
  bool get pideAutorizacion => politicaPlata == 'autorizacion';
  bool get pideClave => pideAutorizacion && !yoAutorizo;
  /// En un cambio, la diferencia a favor del cliente se puede devolver en plata.
  bool get diferenciaEnPlata => favorEnPlata && plataPermitida;
  /// Opción B: lo nuevo tiene que valer lo mismo o más.
  bool get exigeIgualOMas => !favorEnBono && !diferenciaEnPlata;

  factory ReglasDevolucion.fromJson(Map<String, dynamic> j) => ReglasDevolucion(
        politicaPlata: j['politica_plata'] as String? ?? 'si',
        favorEnBono: j['favor_en_bono'] as bool? ?? true,
        favorEnPlata: j['favor_en_plata'] as bool? ?? true,
        diasSaldoFavor: j['dias_saldo_favor'] as int? ?? 365,
        yoAutorizo: j['yo_autorizo'] as bool? ?? false,
        autorizadores: [
          for (final a in (j['autorizadores'] as List? ?? []))
            Autorizador.fromJson(Map<String, dynamic>.from(a as Map)),
        ],
      );
}

class Autorizador {
  final int id;
  final String nombre;
  final String rol;
  const Autorizador(this.id, this.nombre, this.rol);
  factory Autorizador.fromJson(Map<String, dynamic> j) =>
      Autorizador(j['id'] as int? ?? 0, j['nombre'] as String? ?? '', j['rol'] as String? ?? '');
  String get rolTexto => rol == 'supervisor' ? 'supervisor' : 'admin';
}

/// Motivo y quién autoriza que salga plata.
class Autorizacion {
  final String motivo;
  final int? autorizaId;
  final String password;
  const Autorizacion({required this.motivo, this.autorizaId, this.password = ''});

  Map<String, dynamic> get json => {
        'motivo_plata': motivo,
        if (autorizaId != null) 'autoriza_id': autorizaId,
        if (password.isNotEmpty) 'autoriza_password': password,
      };
}
