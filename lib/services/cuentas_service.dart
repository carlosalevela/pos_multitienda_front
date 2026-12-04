// lib/services/cuentas_service.dart
//
// Contabilidad › Cuentas: extracto de las cuentas, saldo inicial y Excel.
// Todo responde {'success': bool, 'data'|'bytes', 'error'}.

import 'package:dio/dio.dart';

import '../core/api_client.dart';
import '../models/cuentas_extracto.dart';

class CuentasService {
  String _error(DioException e, String fallback) {
    final data = e.response?.data;
    if (data is Map) {
      if (data['error'] != null) return data['error'].toString();
      if (data['detail'] != null) return data['detail'].toString();
    }
    if (e.response?.statusCode == 403) return 'Solo el administrador ve las cuentas.';
    return fallback;
  }

  Map<String, String> _params({
    int? tiendaId,
    String? empresaId,
    required String desde,
    required String hasta,
  }) => {
        if (tiendaId != null) 'tienda_id': '$tiendaId',
        if (tiendaId == null && empresaId != null && empresaId.isNotEmpty) 'empresa': empresaId,
        'desde': desde,
        'hasta': hasta,
      };

  Future<Map<String, dynamic>> extracto({
    int? tiendaId,
    String? empresaId,
    required String desde,
    required String hasta,
  }) async {
    try {
      final r = await ApiClient.instance.get('/config/cuentas-extracto/',
          queryParameters: _params(
              tiendaId: tiendaId, empresaId: empresaId, desde: desde, hasta: hasta));
      return {'success': true, 'data': CuentasDatos.fromJson(r.data as Map<String, dynamic>)};
    } on DioException catch (e) {
      return {'success': false, 'error': _error(e, 'No se pudieron cargar las cuentas')};
    } catch (_) {
      return {'success': false, 'error': 'No se pudieron cargar las cuentas'};
    }
  }

  /// Movimientos de una cuenta en el período.
  Future<Map<String, dynamic>> movimientos({
    required int cuentaId,
    int? tiendaId,
    String? empresaId,
    required String desde,
    required String hasta,
  }) async {
    try {
      final r = await ApiClient.instance.get('/config/cuentas-extracto/',
          queryParameters: {
            ..._params(tiendaId: tiendaId, empresaId: empresaId, desde: desde, hasta: hasta),
            'cuenta_id': '$cuentaId',
          });
      final lista = [
        for (final m in (r.data['movimientos'] as List? ?? const []))
          MovimientoCuenta.fromJson(m as Map<String, dynamic>),
      ];
      return {'success': true, 'data': lista};
    } on DioException catch (e) {
      return {'success': false, 'error': _error(e, 'No se pudo cargar el extracto')};
    } catch (_) {
      return {'success': false, 'error': 'No se pudo cargar el extracto'};
    }
  }

  Future<Map<String, dynamic>> historialSaldos(int cuentaId) async {
    try {
      final r = await ApiClient.instance.get('/config/cuentas-saldo/$cuentaId/');
      return {
        'success': true,
        'data': [
          for (final s in (r.data as List))
            SaldoInicialCuenta.fromJson(s as Map<String, dynamic>),
        ],
      };
    } on DioException catch (e) {
      return {'success': false, 'error': _error(e, 'No se pudo cargar el historial')};
    } catch (_) {
      return {'success': false, 'error': 'No se pudo cargar el historial'};
    }
  }

  Future<Map<String, dynamic>> ponerSaldo(int cuentaId,
      {required String fecha, required double monto, String nota = ''}) async {
    try {
      final r = await ApiClient.instance.post('/config/cuentas-saldo/$cuentaId/',
          data: {'fecha': fecha, 'monto': monto.round(), 'nota': nota});
      return {'success': true, 'data': SaldoInicialCuenta.fromJson(r.data as Map<String, dynamic>)};
    } on DioException catch (e) {
      return {'success': false, 'error': _error(e, 'No se pudo guardar el saldo')};
    } catch (_) {
      return {'success': false, 'error': 'No se pudo guardar el saldo'};
    }
  }

  Future<Map<String, dynamic>> exportar({
    int? tiendaId,
    String? empresaId,
    required String desde,
    required String hasta,
  }) async {
    try {
      final r = await ApiClient.instance.get('/config/cuentas-extracto/exportar/',
          queryParameters: _params(
              tiendaId: tiendaId, empresaId: empresaId, desde: desde, hasta: hasta),
          options: Options(
            responseType: ResponseType.bytes,
            receiveTimeout: const Duration(seconds: 60),
          ));
      return {'success': true, 'bytes': r.data as List<int>};
    } on DioException catch (e) {
      return {'success': false, 'error': _error(e, 'No se pudo exportar')};
    } catch (_) {
      return {'success': false, 'error': 'No se pudo exportar'};
    }
  }
}
