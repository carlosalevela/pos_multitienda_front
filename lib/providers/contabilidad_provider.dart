import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../models/contabilidad_models.dart';
import '../models/panel_contabilidad.dart';
import '../services/contabilidad_service.dart';
import '../utils/file_downloader.dart';

class ContabilidadProvider extends ChangeNotifier {
  final ContabilidadService _service = ContabilidadService();

  // ── Datos existentes ──────────────────────────────────
  ResumenDiario?         resumenDiario;
  ResumenMensual?        resumenMensual;
  Map<String, dynamic>?  resumenAnual;
  Map<String, dynamic>?  resumenRango;
  Map<String, dynamic>?  gastosResumenRango;
  List<TopProducto>      topProductos  = [];
  List<Gasto>            gastos        = [];

  List<Map<String, dynamic>> abonosDia    = [];
  List<Map<String, dynamic>> separadosDia = [];
  /// Mejores clientes del día (Dashboard).
  List<TopCliente>           topClientes  = [];
  /// Mejores clientes del período de Finanzas. Antes compartían la lista con
  /// el Dashboard y, al cambiar de tienda, la del mes pisaba la del día.
  List<TopCliente>           topClientesPeriodo = [];

  /// Panel del Dashboard en el celular (día, mes o año).
  PanelContabilidad? panel;
  bool errorPanel = false;

  // ── Datos nuevos (P&L, Comparativo, PE, Flujo Caja) ──
  EstadoResultados?        estadoResultados;
  PuntoEquilibrio?         puntoEquilibrio;
  List<TiendaComparativo>  comparativo          = [];
  Map<String, dynamic>?    comparativoTotales;
  List<VentaEmpleado>      vendedores           = [];
  FlujoCajaResumen?        flujoCaja;
  /// Por qué no cargó el flujo (sin conexión, error del servidor…).
  String?                  errorFlujo;

  bool   _guardando       = false;
  bool   _exportando      = false;
  String _errorMsg        = '';
  String _successMsg      = '';

  // Cada sección lleva su propio turno: si el usuario cambia de tienda o de
  // fecha mientras carga, la respuesta vieja llega tarde y se descarta en
  // vez de pisar a la nueva. Y cada una tiene su propio "cargando".
  final Map<String, int> _turnos  = {};
  final Set<String>      _enCurso = {};

  int _empezar(String k) {
    _enCurso.add(k);
    _errorMsg = '';
    return _turnos[k] = (_turnos[k] ?? 0) + 1;
  }

  bool _vigente(String k, int t) => _turnos[k] == t;

  void _terminar(String k, int t) {
    if (!_vigente(k, t)) return;
    _enCurso.remove(k);
    notifyListeners();
  }

  void _error(String k, int t, String msg, Object e) {
    debugPrint('❌ $k: $e');
    if (_vigente(k, t)) _errorMsg = msg;
  }

  bool get cargandoDiario  => _enCurso.contains('diario');
  bool get cargandoMensual => _enCurso.contains('mensual');
  bool get cargandoAnual   => _enCurso.contains('anual');
  bool get cargandoTop     => _enCurso.contains('top');
  bool get cargandoGastos  => _enCurso.contains('gastos') || _enCurso.contains('gastosRango');
  bool get cargandoPl      => _enCurso.contains('pl');
  bool get cargandoFlujo   => _enCurso.contains('flujo');
  bool get cargandoRango   => _enCurso.contains('rango');
  /// Alguna de las cargas generales (no incluye P&L, flujo ni rango).
  bool get cargando => cargandoDiario || cargandoMensual || cargandoAnual ||
      cargandoTop || cargandoGastos;
  bool   get guardando      => _guardando;
  bool   get exportando     => _exportando;
  String get errorMsg       => _errorMsg;
  String get successMsg     => _successMsg;

  void limpiarMensajes() {
    _errorMsg   = '';
    _successMsg = '';
    notifyListeners();
  }

  // ── Helper ────────────────────────────────────────────

  String _fechaStr(DateTime? fecha) {
    final d = fecha ?? DateTime.now();
    return '${d.year}-'
           '${d.month.toString().padLeft(2, '0')}-'
           '${d.day.toString().padLeft(2, '0')}';
  }

  // ── Resumen diario ────────────────────────────────────
  // ✅ FIX: Future.wait con tipos explícitos para evitar casts inseguros

  Future<void> cargarResumenDiario({int? tiendaId, DateTime? fecha}) async {
    final t = _empezar('diario');
    // Se limpia todo lo del día: nada de la tienda o fecha anterior a la vista.
    resumenDiario = null;
    abonosDia     = [];
    separadosDia  = [];
    topClientes   = [];
    notifyListeners();

    final fechaStr = _fechaStr(fecha);
    try {
      final results = await Future.wait([
        _service.getResumenDiario(tiendaId: tiendaId, fecha: fechaStr),
        _service.getAbonosDia(fechaStr, tiendaId),
        _service.getSeparadosDia(fechaStr, tiendaId),
        _service.getTopClientes(tiendaId: tiendaId, fecha: fechaStr),
      ]);
      if (!_vigente('diario', t)) return;
      resumenDiario = results[0] as ResumenDiario?;
      abonosDia     = results[1] as List<Map<String, dynamic>>;
      separadosDia  = results[2] as List<Map<String, dynamic>>;
      topClientes   = results[3] as List<TopCliente>;
    } catch (e) {
      _error('diario', t, 'Error al cargar resumen del día', e);
    } finally {
      _terminar('diario', t);
    }
  }

  // ── Panel del celular ─────────────────────────────────

  bool get cargandoPanel => _enCurso.contains('panel');

  /// [fecha]: cualquier día dentro del período. Limpia lo anterior para que
  /// nunca se vean los datos de otra tienda u otra fecha mientras carga.
  Future<void> cargarPanel({required TipoPanel tipo, required DateTime fecha, DateTime? hasta,
      int? tiendaId}) async {
    final t = _empezar('panel');
    panel = null;
    errorPanel = false;
    notifyListeners();
    try {
      final res = await _service.getPanel(tipo: tipo, fecha: _fechaStr(fecha),
          hasta: hasta == null ? null : _fechaStr(hasta), tiendaId: tiendaId);
      if (_vigente('panel', t)) panel = res;
    } catch (e) {
      debugPrint('❌ panel: $e');
      if (_vigente('panel', t)) errorPanel = true;
    } finally {
      _terminar('panel', t);
    }
  }

  // ── Resumen mensual ───────────────────────────────────

  Future<void> cargarResumenMensual({
    int? tiendaId, int? anio, int? mes,
  }) async {
    final t = _empezar('mensual');
    resumenMensual = null;
    notifyListeners();
    try {
      final res = await _service.getResumenMensual(
        tiendaId: tiendaId, anio: anio, mes: mes,
      );
      if (_vigente('mensual', t)) resumenMensual = res;
    } catch (e) {
      _error('mensual', t, 'Error al cargar resumen mensual', e);
    } finally {
      _terminar('mensual', t);
    }
  }

  // ── Resumen anual ─────────────────────────────────────

  Future<void> cargarResumenAnual({
    int? tiendaId, required int anio,
  }) async {
    final t = _empezar('anual');
    resumenAnual = null;
    notifyListeners();
    try {
      final res = await _service.getResumenAnual(
        tiendaId: tiendaId, anio: anio,
      );
      if (_vigente('anual', t)) resumenAnual = res;
    } catch (e) {
      _error('anual', t, 'Error al cargar resumen anual', e);
    } finally {
      _terminar('anual', t);
    }
  }

  // ── Top productos ─────────────────────────────────────

  Future<void> cargarTopProductos({
    int? tiendaId, DateTime? fechaIni, DateTime? fechaFin,
  }) async {
    final t = _empezar('top');
    topProductos = [];
    notifyListeners();
    try {
      final res = await _service.getTopProductos(
        tiendaId: tiendaId,
        fechaIni: fechaIni != null ? _fechaStr(fechaIni) : null,
        fechaFin: fechaFin != null ? _fechaStr(fechaFin) : null,
      );
      if (_vigente('top', t)) topProductos = res;
    } catch (e) {
      _error('top', t, 'Error al cargar top productos', e);
    } finally {
      _terminar('top', t);
    }
  }

  // ── Gastos ────────────────────────────────────────────

  Future<void> cargarGastos({
    int?    tiendaId,
    String? fecha,
    String? fechaIni,
    String? fechaFin,
    String? categoria,
    String? visibilidad,
  }) async {
    final t = _empezar('gastos');
    notifyListeners();
    try {
      final res = await _service.getGastos(
        tiendaId:    tiendaId,
        fecha:       fecha,
        fechaIni:    fechaIni,
        fechaFin:    fechaFin,
        categoria:   categoria,
        visibilidad: visibilidad,
      );
      if (_vigente('gastos', t)) gastos = res;
    } catch (e) {
      _error('gastos', t, 'Error al cargar gastos', e);
    } finally {
      _terminar('gastos', t);
    }
  }

  // ── Resumen por rango (semana / personalizado) ───────

  Future<void> cargarResumenRango({
    required String fechaIni,
    required String fechaFin,
    int? tiendaId,
  }) async {
    final t = _empezar('rango');
    resumenRango = null;
    notifyListeners();
    try {
      final res = await _service.getResumenRango(
        fechaIni: fechaIni,
        fechaFin: fechaFin,
        tiendaId: tiendaId,
      );
      if (_vigente('rango', t)) resumenRango = res;
    } catch (e) {
      _error('rango', t, 'Error al cargar resumen del período', e);
    } finally {
      _terminar('rango', t);
    }
  }

  // ── Resumen gastos por rango ──────────────────────────

  Future<void> cargarGastosResumenRango({
    required DateTime fechaIni,
    required DateTime fechaFin,
    int?    tiendaId,
    String? categoria,
  }) async {
    final t = _empezar('gastosRango');
    notifyListeners();
    try {
      final res = await _service.getGastosResumenRango(
        fechaIni:  _fechaStr(fechaIni),
        fechaFin:  _fechaStr(fechaFin),
        tiendaId:  tiendaId,
        categoria: categoria,
      );
      if (_vigente('gastosRango', t)) gastosResumenRango = res;
    } catch (e) {
      _error('gastosRango', t, 'Error al cargar resumen de gastos', e);
    } finally {
      _terminar('gastosRango', t);
    }
  }

  // ── Crear gasto ───────────────────────────────────────

  Future<bool> crearGasto(Map<String, dynamic> data, {
    int?    tiendaId,
    String? fecha,
  }) async {
    if (_guardando) return false;
    _guardando = true;
    _errorMsg  = '';
    notifyListeners();

    final result   = await _service.crearGasto(data);
    _guardando     = false;

    // ✅ FIX: comparación explícita == true (null-safe)
    if (result['success'] == true) {
      _successMsg = '✅ Gasto registrado correctamente';
      await cargarGastos(tiendaId: tiendaId, fecha: fecha);
    } else {
      _errorMsg = result['error'] ?? 'Error desconocido';
    }

    notifyListeners();
    return result['success'] == true;
  }

  // ── Eliminar gasto ────────────────────────────────────

  Future<bool> eliminarGasto(int id, {int? tiendaId}) async {
    final result = await _service.eliminarGasto(id);

    if (result['success'] == true) {
      gastos.removeWhere((g) => g.id == id);
      _successMsg = '🗑️ Gasto eliminado';
      notifyListeners();
      return true;
    }

    _errorMsg = result['error'] ?? 'No se pudo eliminar el gasto';
    notifyListeners();
    return false;
  }

  // ── P&L: Estado de Resultados + PE + Comparativo + Empleados ─

  Future<void> cargarPL({
    required String fechaIni,
    required String fechaFin,
    int? tiendaId,
  }) async {
    final t = _empezar('pl');
    notifyListeners();
    try {
      final results = await Future.wait([
        _service.getEstadoResultados(fechaIni: fechaIni, fechaFin: fechaFin, tiendaId: tiendaId),
        _service.getPuntoEquilibrio(fechaIni: fechaIni, fechaFin: fechaFin, tiendaId: tiendaId),
        _service.getComparativoTiendas(fechaIni: fechaIni, fechaFin: fechaFin),
        _service.getVentasPorEmpleado(fechaIni: fechaIni, fechaFin: fechaFin, tiendaId: tiendaId),
        _service.getTopClientes(fechaIni: fechaIni, fechaFin: fechaFin, tiendaId: tiendaId),
      ]);
      if (!_vigente('pl', t)) return;

      estadoResultados   = results[0] as EstadoResultados?;
      puntoEquilibrio    = results[1] as PuntoEquilibrio?;

      final compData     = results[2] as Map<String, dynamic>?;
      comparativo        = compData != null
          ? (compData['tiendas'] as List<dynamic>)
              .map((e) => TiendaComparativo.fromJson(e as Map<String, dynamic>))
              .toList()
          : [];
      comparativoTotales = compData?['totales'] as Map<String, dynamic>?;

      final empData = results[3] as Map<String, dynamic>?;
      vendedores    = empData != null
          ? (empData['empleados'] as List<dynamic>)
              .map((e) => VentaEmpleado.fromJson(e as Map<String, dynamic>))
              .toList()
          : [];
      topClientesPeriodo = results[4] as List<TopCliente>;
    } catch (e) {
      _error('pl', t, 'Error al cargar análisis P&L', e);
    } finally {
      _terminar('pl', t);
    }
  }

  // ── Flujo de Caja ─────────────────────────────────────

  Future<void> cargarFlujoCaja({
    required String fechaIni,
    required String fechaFin,
    int? tiendaId,
  }) async {
    final t = _empezar('flujo');
    errorFlujo = null;
    notifyListeners();
    try {
      final res = await _service.getFlujoCaja(
        fechaIni: fechaIni, fechaFin: fechaFin, tiendaId: tiendaId,
      );
      if (_vigente('flujo', t)) flujoCaja = res;
    } catch (e) {
      _error('flujo', t, 'Error al cargar flujo de caja', e);
      if (_vigente('flujo', t)) {
        flujoCaja = null;
        errorFlujo = e is DioException && e.response == null
            ? 'Sin conexión con el servidor.'
            : e is DioException
                ? 'El servidor no pudo armar el flujo (${e.response?.statusCode}).'
                : 'No se pudo cargar el flujo de caja.';
      }
    } finally {
      _terminar('flujo', t);
    }
  }

  // ── Exportar Excel ────────────────────────────────────

  Future<String?> exportarExcel({
    required String tipo,
    required String fechaIni,
    required String fechaFin,
    int? tiendaId,
  }) async {
    _exportando = true;
    _errorMsg   = '';
    notifyListeners();

    final bytes = await _service.exportarExcel(
      tipo:     tipo,
      fechaIni: fechaIni,
      fechaFin: fechaFin,
      tiendaId: tiendaId,
    );

    _exportando = false;

    if (bytes == null) {
      _errorMsg = 'No se pudo descargar el archivo';
      notifyListeners();
      return null;
    }

    try {
      final nombre = '${tipo}_${fechaIni}_$fechaFin.xlsx';
      final ruta   = await guardarArchivoExcel(bytes, nombre);
      _successMsg  = 'Archivo guardado: $ruta';
      notifyListeners();
      return ruta;
    } catch (e) {
      _errorMsg = 'Error al guardar: $e';
      notifyListeners();
      return null;
    }
  }
}