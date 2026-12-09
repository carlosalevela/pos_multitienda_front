import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'constants.dart';

/// Resultado de intentar renovar la sesión.
enum _Renovacion { lista, rechazada, sinRed }

class ApiClient {
  // ✅ instancia única — se configura UNA sola vez
  static final Dio _dio = _buildDio();

  static Dio get instance => _dio;

  /// Si varias pantallas piden datos justo cuando vence el acceso, todas
  /// esperan la misma renovación. Antes cada una renovaba con la misma llave:
  /// la primera lo lograba y el servidor rechazaba a las demás (la llave ya
  /// estaba usada), y eso cerraba la sesión.
  static Future<_Renovacion>? _renovando;

  static Dio _buildDio() {
    final dio = Dio(
      BaseOptions(
        baseUrl:        Constants.baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 45),
        headers: {
          'Content-Type': 'application/json',
          'Accept':        'application/json',
          // Cloudflare bloquea user-agents no-browser (Dart/X.X); usamos uno de Chrome
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
        },
      ),
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        // ── Inyectar token ──────────────────────────────
        onRequest: (options, handler) async {
          try {
            final prefs = await SharedPreferences.getInstance()
                .timeout(const Duration(seconds: 3));
            final token = prefs.getString('access_token');
            if (token != null) {
              options.headers['Authorization'] = 'Bearer $token';
            }
          } catch (_) {
            // Si SharedPreferences falla o tarda, omitir el token
            // pero SIEMPRE continuar — sin esto el request queda colgado
          }
          return handler.next(options);
        },

        // ── Retry automático para errores de red ────────
        onError: (error, handler) async {
          final isNetworkError =
              error.type == DioExceptionType.connectionTimeout ||
              error.type == DioExceptionType.receiveTimeout  ||
              error.type == DioExceptionType.sendTimeout     ||
              error.type == DioExceptionType.connectionError;

          final retries = error.requestOptions.extra['_retries'] as int? ?? 0;

          // No reintentar en endpoints de autenticación — falla rápido para dar feedback inmediato
          final isAuthEndpoint = error.requestOptions.path.contains('/auth/');

          // Una venta, un abono o un pago (POST/PUT/PATCH/DELETE) solo se
          // reintenta si nunca llegó a salir. Si salió y no llegó la respuesta,
          // el servidor pudo guardarla: reenviarla la duplicaría.
          final esConsulta = error.requestOptions.method.toUpperCase() == 'GET';
          final nuncaSalio = error.type == DioExceptionType.connectionTimeout;

          if (isNetworkError && (esConsulta || nuncaSalio) &&
              retries < 3 && !isAuthEndpoint) {
            // Espera exponencial: 1s, 2s, 4s
            await Future.delayed(Duration(seconds: 1 << retries));
            final opts = error.requestOptions;
            opts.extra['_retries'] = retries + 1;
            // Re-inyectar token antes de reintentar
            final prefs = await SharedPreferences.getInstance();
            final token = prefs.getString('access_token');
            if (token != null) opts.headers['Authorization'] = 'Bearer $token';
            try {
              final response = await dio.fetch(opts);
              return handler.resolve(response);
            } on DioException catch (e) {
              return handler.next(e);
            }
          }

          // ── Refresh automático al 401 ───────────────
          final opts = error.requestOptions;
          final esLogin = opts.path.contains('/auth/login');
          if (error.response?.statusCode == 401 &&
              !esLogin &&
              opts.extra['_renovado'] != true) {
            final prefs = await SharedPreferences.getInstance();
            final enviado = (opts.headers['Authorization'] as String?)
                ?.replaceFirst('Bearer ', '');
            final actual = prefs.getString('access_token');

            // Si otra petición ya renovó mientras esta iba, basta reintentar
            // con el acceso nuevo.
            final yaRenovado =
                actual != null && enviado != null && actual != enviado;
            final r = yaRenovado ? _Renovacion.lista : await _tryRefreshToken();

            if (r == _Renovacion.lista) {
              final nuevo = prefs.getString('access_token');
              opts.headers['Authorization'] = 'Bearer $nuevo';
              opts.extra['_renovado'] = true;
              try {
                final response = await dio.fetch(opts);
                return handler.resolve(response);
              } on DioException catch (e) {
                // Un error normal (400, 500, sin red) NO cierra la sesión.
                if (e.response?.statusCode == 401) await _clearSession();
                return handler.next(e);
              }
            }
            // Solo se cierra la sesión si el servidor rechazó la llave.
            // Sin internet o con el servidor caído, la sesión se conserva.
            if (r == _Renovacion.rechazada) await _clearSession();
          }
          return handler.next(error);
        },
      ),
    );

    return dio;
  }

  // ── Renovar access_token con el refresh_token ───────────
  static Future<_Renovacion> _tryRefreshToken() {
    return _renovando ??= _renovar().whenComplete(() => _renovando = null);
  }

  static Future<_Renovacion> _renovar() async {
    final prefs = await SharedPreferences.getInstance();
    final refreshToken = prefs.getString('refresh_token');
    if (refreshToken == null || refreshToken.isEmpty) {
      return _Renovacion.rechazada;
    }

    try {
      // ✅ usa Dio aparte sin interceptores para evitar loop infinito
      final tempDio = Dio(BaseOptions(
        baseUrl:        Constants.baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
        headers:        Map<String, dynamic>.from(_dio.options.headers),
      ))..httpClientAdapter = _dio.httpClientAdapter;
      final response = await tempDio.post(
        '/api/token/refresh/',
        data: {'refresh': refreshToken},
      );
      final newAccess = response.data['access'] as String?;
      if (newAccess == null) return _Renovacion.rechazada;

      await prefs.setString('access_token', newAccess);
      // El servidor cambia la llave de renovación cada vez y anula la vieja:
      // hay que guardar la nueva o la próxima renovación falla.
      final newRefresh = response.data['refresh'] as String?;
      if (newRefresh != null && newRefresh.isNotEmpty) {
        await prefs.setString('refresh_token', newRefresh);
      }
      return _Renovacion.lista;
    } on DioException catch (e) {
      final c = e.response?.statusCode;
      if (c == 400 || c == 401) return _Renovacion.rechazada;
      return _Renovacion.sinRed;
    } catch (_) {
      return _Renovacion.sinRed;
    }
  }

  // ── Limpiar sesión al expirar ────────────────────────────
  static Future<void> _clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('access_token');
    await prefs.remove('refresh_token');
    await prefs.remove('empresa_id');       // ✅ limpiar empresa también
    await prefs.remove('empresa_nombre');
    await prefs.remove('usuario');
  }
}
