import 'package:flutter/material.dart';
import '../models/sesion_caja.dart';
import '../models/resumen_cierre.dart';
import '../models/sesion_historial.dart';        // ← NUEVO
import '../services/caja_service.dart';


class CajaProvider extends ChangeNotifier {
  final CajaService _service = CajaService();

  SesionCaja?           _sesionActiva;
  SesionCaja?           _ultimaSesionCerrada;
  ResumenCierre?        _resumenCierre;
  ResumenCierre?        _ultimoResumenCierre;
  double                _ultimoMontoFinalReal = 0;
  List<SesionHistorial> _historial = [];         // ← CAMBIAR tipo
  bool   _cargando   = false;
  bool   _procesando = false;
  String _errorMsg   = '';
  String _successMsg = '';

  // ── Gastos del turno ──────────────────────────────────
  List<Map<String, dynamic>> _gastosSesion     = [];
  double                     _gastosTotalSesion = 0;
  bool                       _cargandoGastos   = false;

  // ── Cierres anteriores (pantalla del cajero) ──────────
  List<SesionHistorial> _misCierres         = [];
  SesionHistorial?      _ultimoCierreTienda;
  bool                  _cargandoCierres    = false;

  SesionCaja?           get sesionActiva          => _sesionActiva;
  SesionCaja?           get ultimaSesionCerrada   => _ultimaSesionCerrada;
  ResumenCierre?        get resumenCierre         => _resumenCierre;
  ResumenCierre?        get ultimoResumenCierre   => _ultimoResumenCierre;
  double                get ultimoMontoFinalReal  => _ultimoMontoFinalReal;
  List<SesionHistorial> get historial         => _historial;  // ← CAMBIAR tipo
  bool   get cargando         => _cargando;
  bool   get procesando       => _procesando;
  String get errorMsg         => _errorMsg;
  String get successMsg       => _successMsg;
  bool   get cajaAbierta      => _sesionActiva?.abierta ?? false;
  List<Map<String, dynamic>> get gastosSesion     => _gastosSesion;
  double                     get gastosTotalSesion => _gastosTotalSesion;
  bool                       get cargandoGastos   => _cargandoGastos;
  List<SesionHistorial> get misCierres         => _misCierres;
  /// El último turno cerrado en la tienda (de cualquier cajero): de ahí sale
  /// la base sugerida al abrir.
  SesionHistorial?      get ultimoCierreTienda => _ultimoCierreTienda;
  bool                  get cargandoCierres    => _cargandoCierres;


  void limpiarMensajes() {
    _errorMsg   = '';
    _successMsg = '';
    notifyListeners();
  }

  // ── Verificar sesión activa ────────────────────────────

  Future<void> verificarSesion(int tiendaId) async {
    _cargando = true;
    notifyListeners();
    try {
      _sesionActiva = await _service.getSesionActiva(tiendaId);
    } catch (_) {
      // Error de red: conservamos el estado anterior en lugar de asumir
      // que no hay caja abierta, evitando bloquear al cajero por un corte
      // momentáneo de conexión.
    }
    _cargando = false;
    notifyListeners();
  }

  /// Vuelve a pedir la sesión sin poner la pantalla en "cargando": sirve
  /// para que los totales (lo que debe haber, gastos) se pongan al día
  /// después de registrar un gasto o de abrir la caja.
  Future<void> refrescarSesion(int tiendaId) async {
    if (tiendaId <= 0) return;
    try {
      final s = await _service.getSesionActiva(tiendaId);
      if (s != null) {
        _sesionActiva = s;
        notifyListeners();
      }
    } catch (_) {
      // Sin red: se queda lo que había.
    }
  }

  // ── Resumen pre-cierre ─────────────────────────────────

  /// false si no se pudo traer (sin internet, o la caja ya no está abierta).
  /// Antes devolvía true con el resumen vacío y la ventana del cierre se
  /// quedaba en "Cargando…" para siempre.
  Future<bool> cargarResumenCierre() async {
    if (_sesionActiva == null) return false;
    _resumenCierre = null;
    notifyListeners();
    ResumenCierre? r;
    try {
      r = await _service.getResumenCierre(_sesionActiva!.id);
    } catch (_) {
      r = null;
    }
    _resumenCierre = r;
    if (r == null) _errorMsg = 'No se pudo cargar el resumen del turno.';
    notifyListeners();
    return r != null;
  }

  // ── Abrir caja ─────────────────────────────────────────

  Future<bool> abrirCaja({
    required int    tiendaId,
    required double saldoInicial,
  }) async {
    if (_procesando) return false;
    _procesando = true;
    _errorMsg   = '';
    notifyListeners();
    try {
      final result = await _service.abrirCaja(saldoInicial: saldoInicial);

      if (result['success'] == true) {
        final data = result['data'];
        if (data != null) {
          _sesionActiva = SesionCaja.fromJson(data);
          _successMsg   = '✅ Caja abierta correctamente';
          // La respuesta de abrir no trae los totales: sin esto "debe haber"
          // salía en $0 en vez de la base.
          await refrescarSesion(tiendaId);
        } else {
          await verificarSesion(tiendaId);
        }
      } else if (result['ya_abierta'] == true) {
        await verificarSesion(tiendaId);
        if (_sesionActiva != null) _successMsg = 'ℹ️ Caja ya estaba abierta';
      } else {
        _errorMsg = result['error'] ?? 'Error desconocido';
      }
    } catch (e) {
      _errorMsg = 'Error al abrir caja';
      debugPrint('❌ abrirCaja: $e');
    } finally {
      _procesando = false;
      notifyListeners();
    }
    return _sesionActiva != null;
  }

  // ── Cerrar caja ────────────────────────────────────────

  Future<bool> cerrarCaja({
    required double montoFinalReal,
    String observaciones = '',
    double? baseQueda,
  }) async {
    if (_procesando) return false;
    if (_sesionActiva == null) return false;

    _procesando = true;
    _errorMsg   = '';
    notifyListeners();
    bool exito = false;
    try {
      final result = await _service.cerrarCaja(
        _sesionActiva!.id,
        montoFinalReal: montoFinalReal,
        observaciones:  observaciones,
        baseQueda:      baseQueda,
      );

      // Si se cayó internet justo después de cerrar, al reintentar el
      // servidor dice que ya está cerrada: eso también es un cierre hecho.
      final yaCerrada = result['success'] != true &&
          (result['error']?.toString() ?? '').toLowerCase().contains('ya está cerrada');
      if (result['success'] == true || yaCerrada) {
        _ultimaSesionCerrada = _sesionActiva;
        _ultimoResumenCierre = _resumenCierre;
        _ultimoMontoFinalReal = montoFinalReal;
        _sesionActiva  = null;
        _resumenCierre = null;
        _successMsg    = '✅ Caja cerrada correctamente';
        exito          = true;
      } else {
        _errorMsg = result['error'] ?? 'Error desconocido';
      }
    } catch (e) {
      _errorMsg = 'Error al cerrar caja';
      debugPrint('❌ cerrarCaja: $e');
    } finally {
      _procesando = false;
      notifyListeners();
    }
    return exito;
  }

  // ── Historial de sesiones ──────────────────────────────

  Future<void> cargarHistorial({
    int?    tiendaId,
    String? estado,
    String? fecha,
  }) async {
    _cargando = true;
    notifyListeners();

    try {
      final r = await _service.getHistorialSesiones(
        tiendaId: tiendaId,
        estado:   estado ?? 'cerrada',
        fecha:    fecha,
      );
      _historial = (r['items'] as List<Map<String, dynamic>>)
          .map((e) => SesionHistorial.fromJson(e))
          .toList();
    } catch (e) {
      _historial = [];
      _errorMsg  = 'Error al cargar historial';
    }

    _cargando = false;
    notifyListeners();
  }

  // ── Cierres anteriores del cajero y de la tienda ───────

  Future<void> cargarMisCierres(int tiendaId) async {
    _cargandoCierres = true;
    notifyListeners();
    try {
      final mios = await _service.getHistorialSesiones(
          tiendaId: tiendaId > 0 ? tiendaId : null,
          misSesiones: true, limit: 4);
      _misCierres = (mios['items'] as List<Map<String, dynamic>>)
          .map(SesionHistorial.fromJson).toList();
      final tienda = await _service.getHistorialSesiones(
          tiendaId: tiendaId > 0 ? tiendaId : null, limit: 1);
      final items = tienda['items'] as List<Map<String, dynamic>>;
      _ultimoCierreTienda = items.isEmpty ? null : SesionHistorial.fromJson(items.first);
    } catch (e) {
      debugPrint('❌ cargarMisCierres: $e');
    } finally {
      _cargandoCierres = false;
      notifyListeners();
    }
  }

  // ── Limpiar historial ──────────────────────────────────

  void limpiarHistorial() {
    _historial = [];
    notifyListeners();
  }

  // ── Gastos del turno activo ────────────────────────────

  Future<void> cargarGastosSesion(int sesionId) async {
    _cargandoGastos = true;
    notifyListeners();
    try {
      final result = await _service.getGastosSesion(sesionId);
      if (result['success'] == true) {
        final data = result['data'];
        _gastosSesion      = List<Map<String, dynamic>>.from(data['gastos'] ?? []);
        _gastosTotalSesion = double.tryParse(
            data['resumen']?['total']?.toString() ?? '0') ?? 0;
      } else {
        _gastosSesion      = [];
        _gastosTotalSesion = 0;
      }
    } catch (e) {
      _gastosSesion      = [];
      _gastosTotalSesion = 0;
      debugPrint('❌ cargarGastosSesion: $e');
    } finally {
      _cargandoGastos = false;
      notifyListeners();
    }
  }

  Future<bool> registrarGasto({
    required int    sesionId,
    required int    tiendaId,
    required String categoria,
    required String descripcion,
    required double monto,
    required String metodoPago,
    int?            cuentaId,
  }) async {
    if (_procesando) return false;
    _procesando = true;
    notifyListeners();
    bool exito = false;
    try {
      final result = await _service.registrarGasto(
        sesionId:    sesionId,
        tiendaId:    tiendaId,
        categoria:   categoria,
        descripcion: descripcion,
        monto:       monto,
        metodoPago:  metodoPago,
        cuentaId:    cuentaId,
      );

      if (result['success'] == true) {
        _successMsg = '✅ Gasto registrado';
        exito       = true;
        await cargarGastosSesion(sesionId);
        // Lo que debe haber en el cajón baja con el gasto.
        await refrescarSesion(tiendaId);
      } else {
        _errorMsg = result['error'] ?? 'Error al registrar gasto';
      }
    } catch (e) {
      _errorMsg = 'Error al registrar gasto';
      debugPrint('❌ registrarGasto: $e');
    } finally {
      _procesando = false;
      notifyListeners();
    }
    return exito;
  }
}