// lib/services/biometria_service.dart
//
// Entrar con huella (o cara segura) en el celular Android.
// La huella nunca sale del celular: Android solo responde «sí es el dueño».
// Con eso la app usa la sesión que ya tenía guardada (cifrada, TokenStore).
// La contraseña no se guarda.

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ResultadoHuella {
  ok,
  /// El usuario tocó «Usar contraseña» o cerró la ventana.
  cancelada,
  /// Muchos intentos fallidos: Android la bloqueó un rato.
  bloqueada,
  /// El celular no tiene huellas guardadas o no tiene sensor.
  noDisponible,
  error,
}

class BiometriaService {
  BiometriaService._();
  static BiometriaService instance = BiometriaService._();

  /// Solo para pruebas: reemplazar el servicio.
  @visibleForTesting
  static void usar(BiometriaService s) => instance = s;

  @visibleForTesting
  BiometriaService.paraPruebas();

  final _auth = LocalAuthentication();

  static const _kEmail = 'huella_email';
  static String _kPreguntada(String email) => 'huella_preguntada_${email.toLowerCase()}';

  /// Por ahora solo Android.
  bool get soportaPlataforma => !kIsWeb && Platform.isAndroid;

  /// ¿El celular puede pedir la huella ahora mismo (sensor y huellas guardadas)?
  Future<bool> disponible() async {
    if (!soportaPlataforma) return false;
    try {
      if (!await _auth.isDeviceSupported()) return false;
      if (!await _auth.canCheckBiometrics) return false;
      return (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Abre la ventana de Android.
  Future<ResultadoHuella> pedir() async {
    try {
      final ok = await _auth.authenticate(
        localizedReason: 'Pon tu dedo en el sensor',
        biometricOnly: true,
        persistAcrossBackgrounding: true,
        authMessages: const [
          AndroidAuthMessages(
            signInTitle: 'Entrar a SIS POS',
            signInHint: 'Pon tu dedo en el sensor',
            cancelButton: 'Usar contraseña',
          ),
        ],
      );
      return ok ? ResultadoHuella.ok : ResultadoHuella.cancelada;
    } on LocalAuthException catch (e) {
      return switch (e.code) {
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.systemCanceled ||
        LocalAuthExceptionCode.timeout ||
        LocalAuthExceptionCode.userRequestedFallback =>
          ResultadoHuella.cancelada,
        LocalAuthExceptionCode.temporaryLockout ||
        LocalAuthExceptionCode.biometricLockout =>
          ResultadoHuella.bloqueada,
        LocalAuthExceptionCode.noBiometricsEnrolled ||
        LocalAuthExceptionCode.noBiometricHardware ||
        LocalAuthExceptionCode.noCredentialsSet ||
        LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable =>
          ResultadoHuella.noDisponible,
        _ => ResultadoHuella.error,
      };
    } on PlatformException {
      return ResultadoHuella.error;
    } catch (_) {
      return ResultadoHuella.error;
    }
  }

  // ── Qué eligió el usuario (en este celular) ───────────────

  /// ¿Está activada para este usuario? (una sola cuenta por celular)
  Future<bool> activadaPara(String email) async {
    if (!soportaPlataforma || email.isEmpty) return false;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kEmail)?.toLowerCase() == email.toLowerCase();
  }

  Future<void> activar(String email) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kEmail, email.toLowerCase());
    await prefs.setBool(_kPreguntada(email), true);
  }

  Future<void> desactivar() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kEmail);
  }

  /// Ya se le preguntó (dijo «Ahora no» o la activó): no volver a preguntar.
  Future<bool> yaPreguntada(String email) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kPreguntada(email)) ?? false;
  }

  Future<void> marcarPreguntada(String email) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kPreguntada(email), true);
  }
}
