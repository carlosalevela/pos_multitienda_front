// lib/providers/auth_provider.dart

import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/biometria_service.dart';
import '../services/documento_service.dart';
import '../core/api_client.dart';
import '../core/dashboard_cache.dart';

class AuthProvider extends ChangeNotifier {
  final AuthService _authService = AuthService();

  AuthProvider() {
    ApiClient.alVencerSesion = _sesionVencida;
  }

  /// El servidor ya no acepta la sesión (venció de verdad): volver al login
  /// con un aviso claro. No quita la huella ni cierra la caja (sigue abierta
  /// en el servidor y se retoma al entrar).
  void _sesionVencida() {
    if (!_isLoggedIn) return;
    clearAllDashboardCaches();
    _isLoading    = false;
    _isLoggedIn   = false;
    _bloqueada    = false;
    _recienEntro  = false;
    _errorMsg     = 'Tu sesión venció. Vuelve a entrar; la caja sigue abierta.';
    notifyListeners();
  }

  bool   _isLoading     = false;
  bool   _isLoggedIn    = false;
  String _nombre        = '';
  String _rol           = '';
  String _errorMsg      = '';
  int    _empleadoId    = 0;
  int    _tiendaId      = 0;
  String _tiendaNombre  = '';
  String _empresaId     = '';
  String _empresaNombre = '';
  String _email         = '';
  /// Sesión guardada pero la app pide la huella para seguir.
  bool   _bloqueada     = false;
  /// Acaba de entrar con contraseña (para ofrecer la huella una vez).
  bool   _recienEntro   = false;

  bool   get isLoading     => _isLoading;
  bool   get isLoggedIn    => _isLoggedIn;
  String get nombre        => _nombre;
  String get rol           => _rol;
  String get errorMsg      => _errorMsg;
  int    get empleadoId    => _empleadoId;
  int    get tiendaId      => _tiendaId;
  String get tiendaNombre  => _tiendaNombre;
  String get empresaId     => _empresaId;
  String get empresaNombre => _empresaNombre;
  String get email         => _email;
  bool   get bloqueada     => _bloqueada;
  

  // ── Helpers de rol ─────────────────────────────────────
  bool get esSuperadmin       => _rol == 'superadmin';
  bool get esAdmin            => _rol == 'admin';
  bool get esSupervisor       => _rol == 'supervisor';
  bool get esCajero           => _rol == 'cajero';
  bool get esAdminOSupervisor => esAdmin || esSupervisor;
  bool get debeElegirEmpresa  => esSuperadmin; 

  // ── Login ──────────────────────────────────────────────

  Future<void> login(String email, String password) async {
    _isLoading = true;
    _errorMsg  = '';
    notifyListeners();

    final result = await _authService.login(email, password);

    if (result['success'] == true) {
      final emp = result['empleado'] as Map<String, dynamic>? ?? {};

      final nombre   = emp['nombre']?.toString()  ?? '';
      final apellido = emp['apellido']?.toString() ?? '';
      _nombre        = '$nombre $apellido'.trim();

      _rol           = emp['rol']?.toString()            ?? '';
      _empleadoId    = emp['id']                         ?? 0;
      // ✅ FIX: parsing seguro — backend puede retornar int o string
      _tiendaId      = int.tryParse(emp['tienda_id']?.toString() ?? '') ?? 0;
      _tiendaNombre  = emp['tienda_nombre']?.toString()  ?? '';
      _empresaId     = emp['empresa_id']?.toString()     ?? '';
      _empresaNombre = emp['empresa_nombre']?.toString() ?? '';
      _email         = emp['email']?.toString() ?? email;
      _bloqueada     = false;
      _recienEntro   = true;
      _isLoggedIn    = true;
      _sincronizarDocumentoService();
    } else {
      _errorMsg = result['error'] ?? 'Error desconocido';
    }

    _isLoading = false;
    notifyListeners();
  }

  // ── Logout ─────────────────────────────────────────────

  /// Cerrar sesión del todo: también quita la huella de este celular.
  Future<void> logout() async {
    clearAllDashboardCaches();
    await BiometriaService.instance.desactivar();
    await _authService.logout();
    _isLoading     = false;
    _isLoggedIn    = false;
    _nombre        = '';
    _rol           = '';
    _errorMsg      = '';
    _empleadoId    = 0;
    _tiendaId      = 0;
    _tiendaNombre  = '';
    _empresaId     = '';
    _empresaNombre = '';
    _email         = '';
    _bloqueada     = false;
    _recienEntro   = false;
    notifyListeners();
  }

  // ── Huella ─────────────────────────────────────────────

  /// Bloquea la app (la sesión sigue guardada). Solo si tiene la huella activa.
  Future<void> bloquear() async {
    if (!_isLoggedIn || _bloqueada) return;
    if (!await BiometriaService.instance.activadaPara(_email)) return;
    _bloqueada = true;
    notifyListeners();
  }

  /// La huella respondió que sí.
  void desbloquear() {
    if (!_bloqueada) return;
    _bloqueada = false;
    notifyListeners();
  }

  /// Desde el bloqueo, con la contraseña de este mismo usuario.
  /// Devuelve el error, o null si entró.
  Future<String?> entrarConContrasena(String password) async {
    final r = await _authService.login(_email, password);
    if (r['success'] != true) return r['error']?.toString() ?? 'No se pudo entrar';
    _bloqueada = false;
    notifyListeners();
    return null;
  }

  /// true una sola vez después de entrar con contraseña.
  bool consumirRecienEntro() {
    final r = _recienEntro;
    _recienEntro = false;
    return r;
  }

  // ── Restaurar sesión al abrir el app ───────────────────

  Future<void> checkSession() async {
    final loggedIn = await _authService.isLoggedIn();
    if (!loggedIn) return;

    final valid = await _authService.verificarTokenBackend();
    if (!valid) {
      await _authService.logout();
      return;
    }

    final data = await _authService.getUsuarioLocal();

    _nombre        = data['nombre']?.toString()         ?? '';
    _rol           = data['rol']?.toString()            ?? '';
    _empleadoId    = data['id']                         ?? 0;
    _tiendaId      = int.tryParse(data['tienda_id']?.toString()  ?? '') ?? 0;
    _tiendaNombre  = data['tienda_nombre']?.toString()  ?? '';
    _empresaId     = data['empresa_id']?.toString()     ?? '';
    _empresaNombre = data['empresa_nombre']?.toString() ?? '';
    _email         = data['email']?.toString()          ?? '';
    // Con la huella activa, al abrir la app se pide antes de mostrar nada.
    _bloqueada     = await BiometriaService.instance.activadaPara(_email);

    _isLoggedIn = true;
    _sincronizarDocumentoService();
    notifyListeners();
  }

  /// Solo para pruebas: entrar con un rol sin servidor.
  @visibleForTesting
  void entrarDePrueba({required String rol, int tiendaId = 0, String tiendaNombre = '', String empresaId = '',
      String email = '', bool bloqueada = false, String nombre = ''}) {
    _rol = rol;
    _nombre = nombre;
    _email = email;
    _bloqueada = bloqueada;
    _tiendaId = tiendaId;
    _tiendaNombre = tiendaNombre;
    _empresaId = empresaId;
    _isLoggedIn = true;
    notifyListeners();
  }

  // ── Actualiza la tienda activa desde cualquier pantalla ─────────────────
  /// Llamar cuando el usuario (admin/supervisor) cambia de tienda activa,
  /// por ejemplo al abrir el POS en una tienda específica.
  void actualizarTiendaActiva(String nombre, [int? id]) {
    _tiendaNombre = nombre;
    if (id != null) _tiendaId = id;
    _sincronizarDocumentoService();
    notifyListeners();
  }

  void _sincronizarDocumentoService() {
    final nombre = _tiendaNombre.isNotEmpty ? _tiendaNombre : _empresaNombre;
    if (nombre.isNotEmpty) {
      DocumentoService.instance.setTienda(nombre, id: _tiendaId > 0 ? _tiendaId : null);
    }
  }

  // ── Utilidades ─────────────────────────────────────────

  // ✅ FIX: requerido por LoginScreen para limpiar error antes de reintentar
  void clearError() {
    _errorMsg = '';
    notifyListeners();
  }
}