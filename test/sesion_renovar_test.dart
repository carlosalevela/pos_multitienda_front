// La sesión debe durar todo el día: el servidor (simplejwt con rotación)
// cambia la llave de renovación cada vez y anula la anterior.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/core/api_client.dart';
import 'package:pos_multitienda_app/services/auth_service.dart';
import 'package:pos_multitienda_app/services/venta_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Servidor falso que se comporta como simplejwt con
/// ROTATE_REFRESH_TOKENS + BLACKLIST_AFTER_ROTATION.
class _Servidor implements HttpClientAdapter {
  String accesoValido = 'acc-0';
  final Set<String> llavesValidas = {'ref-0'};
  int renovaciones = 0;
  int n = 0;
  bool sinRed = false;
  bool servidorFalla500 = false;

  ResponseBody _json(Object cuerpo, int codigo) =>
      ResponseBody.fromString(jsonEncode(cuerpo), codigo, headers: {
        Headers.contentTypeHeader: ['application/json'],
      });

  @override
  Future<ResponseBody> fetch(
      RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    if (sinRed) {
      throw DioException(
          requestOptions: o, type: DioExceptionType.connectionError);
    }
    // La ruta real del servidor (baseUrl termina en /api).
    if (o.uri.path == '/api/auth/token/refresh/') {
      final llave = (o.data as Map)['refresh'] as String;
      if (!llavesValidas.remove(llave)) {
        return _json({'detail': 'Token is blacklisted'}, 401);
      }
      renovaciones++;
      n++;
      accesoValido = 'acc-$n';
      llavesValidas.add('ref-$n');
      return _json({'access': 'acc-$n', 'refresh': 'ref-$n'}, 200);
    }
    if (o.uri.path.contains('token/refresh')) {
      return _json({'detail': 'No encontrado'}, 404); // ruta que no existe
    }
    final auth = o.headers['Authorization'] as String?;
    if (auth != 'Bearer $accesoValido') {
      return _json({'detail': 'Token expirado'}, 401);
    }
    if (servidorFalla500 && o.path.contains('/falla/')) {
      return _json({'detail': 'error'}, 500);
    }
    return _json({'ok': true}, 200);
  }

  @override
  void close({bool force = false}) {}
}

/// La petición sale pero la respuesta nunca llega (internet lento).
class _SinRespuesta implements HttpClientAdapter {
  _SinRespuesta(this.alEnviar);
  final void Function() alEnviar;

  @override
  Future<ResponseBody> fetch(
      RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    alEnviar();
    throw DioException(
        requestOptions: o, type: DioExceptionType.receiveTimeout);
  }

  @override
  void close({bool force = false}) {}
}

/// Simula que pasaron 8 horas: el acceso guardado ya no sirve.
void _vencerAcceso(_Servidor s) => s.accesoValido = 'acc-nuevo-del-servidor-${s.n}x';

void main() {
  late _Servidor s;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'access_token': 'acc-0',
      'refresh_token': 'ref-0',
      'empresa_id': '1',
    });
    prefs = await SharedPreferences.getInstance();
    s = _Servidor();
    ApiClient.instance.httpClientAdapter = s;
  });

  test('renueva varias veces seguidas en el día (guarda la llave nueva)',
      () async {
    for (var turno = 0; turno < 3; turno++) {
      _vencerAcceso(s);
      final r = await ApiClient.instance.get('/api/ventas/');
      expect(r.statusCode, 200, reason: 'vencimiento #$turno');
    }
    expect(s.renovaciones, 3);
    expect(prefs.getString('refresh_token'), 'ref-3');
    expect(prefs.getString('access_token'), 'acc-3');
  });

  test('muchas pantallas a la vez al vencer: una sola renovación, nadie sale',
      () async {
    _vencerAcceso(s);
    final rs = await Future.wait(List.generate(
        6, (i) => ApiClient.instance.get('/api/cosa$i/')));
    expect(rs.every((r) => r.statusCode == 200), isTrue);
    expect(s.renovaciones, 1);
    expect(prefs.getString('access_token'), isNotNull);
    expect(prefs.getString('refresh_token'), 'ref-1');
  });

  test('un error 500 después de renovar no cierra la sesión', () async {
    _vencerAcceso(s);
    s.servidorFalla500 = true;
    await expectLater(
        ApiClient.instance.get('/api/falla/'), throwsA(isA<DioException>()));
    expect(prefs.getString('access_token'), isNotNull);
    expect(prefs.getString('refresh_token'), isNotNull);
  });

  test('llave rechazada por el servidor sí cierra la sesión y avisa', () async {
    var avisos = 0;
    ApiClient.alVencerSesion = () => avisos++;
    addTearDown(() => ApiClient.alVencerSesion = null);
    _vencerAcceso(s);
    s.llavesValidas.clear();
    await expectLater(
        ApiClient.instance.get('/api/ventas/'), throwsA(isA<DioException>()));
    expect(prefs.getString('access_token'), isNull);
    expect(prefs.getString('refresh_token'), isNull);
    expect(avisos, 1, reason: 'la app vuelve al login en vez de quedarse con errores');
  });

  test('después de 8 horas (acceso vencido) renueva en la ruta real', () async {
    _vencerAcceso(s);
    final r = await ApiClient.instance.get('/caja/activa/');
    expect(r.statusCode, 200);
    expect(s.renovaciones, 1);
  });

  test('al abrir la app sin internet la sesión se conserva', () async {
    s.sinRed = true;
    final valida = await AuthService().verificarTokenBackend();
    expect(valida, isTrue);
    expect(prefs.getString('access_token'), 'acc-0');
  });

  test('una venta sin respuesta no se reenvía (no se duplica)', () async {
    var envios = 0;
    ApiClient.instance.httpClientAdapter = _SinRespuesta(() => envios++);
    final r = await VentaService().crearVenta(
        tiendaId: 1, metodoPago: 'efectivo', montoRecibido: 1000,
        detalles: const []);
    expect(envios, 1);
    expect(r['success'], isFalse);
    expect(r['error'], contains('revisa en Ventas'));
  });

  test('al abrir la app con la sesión anulada, pide entrar de nuevo', () async {
    _vencerAcceso(s);
    s.llavesValidas.clear();
    final valida = await AuthService().verificarTokenBackend();
    expect(valida, isFalse);
  });
}
