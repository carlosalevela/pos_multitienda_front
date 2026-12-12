// lib/core/token_store.dart
//
// Dónde se guardan las llaves de la sesión (acceso y renovación).
// En Android van cifradas (flutter_secure_storage); en el computador y en la
// web siguen en SharedPreferences, como antes.
// La primera vez en Android mueve las llaves viejas de SharedPreferences al
// almacén cifrado. Si el almacén cifrado falla (pasa en algunos celulares),
// se usa SharedPreferences para que nadie pierda la sesión.

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lo mínimo del almacén cifrado (se cambia en las pruebas).
abstract class AlmacenCifrado {
  Future<String?> leer(String clave);
  Future<void> escribir(String clave, String valor);
  Future<void> borrar(String clave);
}

class _AlmacenAndroid implements AlmacenCifrado {
  static const _s = FlutterSecureStorage(aOptions: AndroidOptions());
  @override
  Future<String?> leer(String clave) => _s.read(key: clave);
  @override
  Future<void> escribir(String clave, String valor) => _s.write(key: clave, value: valor);
  @override
  Future<void> borrar(String clave) => _s.delete(key: clave);
}

class TokenStore {
  TokenStore._();
  static final TokenStore instance = TokenStore._();

  static const claveAcceso = 'access_token';
  static const claveRenovacion = 'refresh_token';

  AlmacenCifrado? _cifrado = (!kIsWeb && Platform.isAndroid) ? _AlmacenAndroid() : null;
  final Map<String, String?> _cache = {};
  Future<void>? _migracion;

  /// Solo para pruebas: usar otro almacén cifrado (null = sin cifrar).
  @visibleForTesting
  void usarAlmacen(AlmacenCifrado? a) {
    _cifrado = a;
    _cache.clear();
    _migracion = null;
  }

  Future<String?> get acceso => _leer(claveAcceso);
  Future<String?> get renovacion => _leer(claveRenovacion);

  Future<void> guardar({required String acceso, String? renovacion}) async {
    await _escribir(claveAcceso, acceso);
    if (renovacion != null) await _escribir(claveRenovacion, renovacion);
  }

  Future<void> borrar() async {
    _cache
      ..[claveAcceso] = null
      ..[claveRenovacion] = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(claveAcceso);
    await prefs.remove(claveRenovacion);
    final c = _cifrado;
    if (c == null) return;
    for (final k in [claveAcceso, claveRenovacion]) {
      try {
        await c.borrar(k);
      } catch (_) {}
    }
  }

  // ── Por dentro ────────────────────────────────────────────

  Future<String?> _leer(String k) async {
    final prefs = await SharedPreferences.getInstance();
    final c = _cifrado;
    // Sin cifrar: SharedPreferences ya está en memoria, no hace falta caché.
    if (c == null) return prefs.getString(k);
    if (_cache.containsKey(k)) return _cache[k];
    await (_migracion ??= _migrar(c, prefs));
    String? v;
    try {
      v = await c.leer(k);
    } catch (_) {}
    v ??= prefs.getString(k);
    _cache[k] = v;
    return v;
  }

  Future<void> _escribir(String k, String v) async {
    final prefs = await SharedPreferences.getInstance();
    final c = _cifrado;
    if (c != null) {
      _cache[k] = v;
      try {
        await c.escribir(k, v);
        await prefs.remove(k);
        return;
      } catch (_) {
        // Que no quede una llave vieja cifrada por encima de la nueva.
        try {
          await c.borrar(k);
        } catch (_) {}
      }
    }
    await prefs.setString(k, v);
  }

  /// Llaves que quedaron en SharedPreferences (versiones anteriores) → cifradas.
  Future<void> _migrar(AlmacenCifrado c, SharedPreferences prefs) async {
    for (final k in [claveAcceso, claveRenovacion]) {
      final viejo = prefs.getString(k);
      if (viejo == null || viejo.isEmpty) continue;
      try {
        await c.escribir(k, viejo);
        await prefs.remove(k);
      } catch (_) {
        // Se queda en SharedPreferences; _leer la encuentra ahí.
      }
    }
  }
}
