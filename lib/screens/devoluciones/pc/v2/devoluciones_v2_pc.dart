// lib/screens/devoluciones/pc/v2/devoluciones_v2_pc.dart
//
// Devoluciones en el computador (diseño nuevo): une el mostrador, la mesa
// del cambio y el historial con el servidor. Carga las ventas y separados
// pagados de la semana, los cambios del mes, las reglas de la tienda, la
// caja y el inventario (una sola vez, cuando se necesita). Registra con lo
// mismo que la ventana anterior (registrarPedidoDev) e imprime si se pidió.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../models/devolucion_model.dart';
import '../../../../models/producto.dart';
import '../../../../models/venta_model.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../providers/config_provider.dart';
import '../../../../providers/devoluciones_provider.dart';
import '../../../../services/barcode_service.dart';
import '../../../../services/caja_service.dart';
import '../../../../services/devolucion_print_service.dart';
import '../../../../services/devoluciones_service.dart';
import '../../../../services/inventario_service.dart';
import '../../../../widgets/common/escaneo_productos.dart';
import '../../../../widgets/tablero_pc.dart';
import '../../movil/devoluciones_reglas.dart';
import '../../movil/nueva_devolucion_movil.dart' show PedidoDev;
import '../../origen_dev.dart';
import '../abrir_devolucion_pc.dart' show mensajeDevolucionCreada, registrarPedidoDev;
import 'cambio_dev_pc.dart';
import 'historial_dev_pc.dart';
import 'mostrador_dev_pc.dart';

enum _Vista { mostrador, cambio, historial }

class DevolucionesV2Pc extends StatefulWidget {
  const DevolucionesV2Pc({super.key});

  @override
  State<DevolucionesV2Pc> createState() => _DevolucionesV2PcState();
}

class _DevolucionesV2PcState extends State<DevolucionesV2Pc> {
  static const _diasVentas = 7;

  _Vista _vista = _Vista.mostrador;
  final _servicio = DevolucionesService();
  final _inventario = InventarioService();
  late final int? _tienda;
  late final OrigenDev _origen;

  List<VentaResumenModel> _ventas = [];
  bool _cargandoVentas = true;
  List<DevolucionModel> _devs = [];
  bool _cargandoDevs = true;
  List<DevolucionModel>? _elegidas;
  DateTime? _desde, _hasta;

  ReglasDevolucion _reglas = const ReglasDevolucion();
  bool? _caja;
  List<Producto>? _catalogo;

  VentaResumenModel? _venta;
  VentaDisponibleModel? _disp;
  int? _abrirId;

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthProvider>();
    _tienda = auth.tiendaId == 0 ? null : auth.tiendaId;
    _origen = OrigenDev(tiendaId: _tienda);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _cargarTodo();
      _prepararTienda();
    });
  }

  DateTime get _ahora => DateTime.now();

  Future<void> _cargarTodo() => Future.wait([_cargarVentas(), _cargarDevs()]);

  Future<void> _cargarVentas() async {
    setState(() => _cargandoVentas = true);
    List<VentaResumenModel> l;
    try {
      l = await _origen.recientes(_ahora, dias: _diasVentas);
    } catch (_) {
      l = [];
    }
    if (!mounted) return;
    setState(() {
      _ventas = l;
      _cargandoVentas = false;
    });
  }

  /// Desde lo más antiguo que se muestra: ayer, el lunes o el 1 del mes.
  Future<void> _cargarDevs() async {
    setState(() => _cargandoDevs = true);
    final hoy = DateTime(_ahora.year, _ahora.month, _ahora.day);
    final ini = [
      hoy.subtract(const Duration(days: 1)),
      fechasDeRango(RangoDevs.semana, hoy).$1,
      fechasDeRango(RangoDevs.mes, hoy).$1,
    ].reduce((a, b) => a.isBefore(b) ? a : b);
    final l = await _servicio.getDevoluciones(tiendaId: _tienda, fechaIni: fechaApi(ini), fechaFin: fechaApi(hoy));
    if (!mounted) return;
    setState(() {
      _devs = l;
      _cargandoDevs = false;
    });
  }

  Future<void> _cargarElegidas(DateTime desde, DateTime hasta) async {
    setState(() {
      _desde = desde;
      _hasta = hasta;
      _cargandoDevs = true;
    });
    final l = await _servicio.getDevoluciones(tiendaId: _tienda, fechaIni: fechaApi(desde), fechaFin: fechaApi(hasta));
    if (!mounted) return;
    setState(() {
      _elegidas = l;
      _cargandoDevs = false;
    });
  }

  /// Caja, reglas y cuentas de la tienda (lo que hace falta para cobrar).
  Future<void> _prepararTienda() async {
    final auth = context.read<AuthProvider>();
    final config = context.read<ConfigProvider>();
    if (_tienda != null) {
      try {
        _caja = await CajaService().getSesionActiva(_tienda) != null;
      } catch (_) {
        _caja = null; // sin red: que decida el servidor
      }
      await config.asegurarCargada(_tienda, empresaId: int.tryParse(auth.empresaId));
    }
    final r = await _servicio.reglas(_tienda ?? 0);
    if (mounted) setState(() => _reglas = r);
  }

  Future<List<Producto>> _cargarCatalogo() async {
    if (_catalogo != null) return _catalogo!;
    final r = await _inventario.getProductos(tiendaId: _tienda);
    final l = r['success'] == true ? (r['data'] as List<Producto>) : <Producto>[];
    if (l.isNotEmpty) _catalogo = l;
    return l;
  }

  Future<String?> _abrir(VentaResumenModel v) async {
    final (disp, error) = await _origen.disponible(v);
    if (!mounted) return null;
    if (disp == null) return error ?? 'No se pudo cargar ${v.numeroFactura}.';
    if (disp.todosDevueltos || disp.productos.isEmpty) {
      return '${v.numeroFactura} ya se cambió o devolvió completa.';
    }
    setState(() {
      _venta = v;
      _disp = disp;
      _vista = _Vista.cambio;
    });
    return null;
  }

  Future<String?> _registrar(PedidoDev p) async {
    final prov = context.read<DevolucionesProvider>();
    final r = await registrarPedidoDev(prov, p, _origen);
    if (r.$2 != null) return r.$2;
    if (!mounted) return null;
    final d = r.$1;
    setState(() {
      _vista = _Vista.mostrador;
      _venta = null;
      _disp = null;
    });
    if (d != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(mensajeDevolucionCreada(d), style: fT(13, FontWeight.w600, Colors.white)),
        backgroundColor: TPc.verde,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
      ));
      if (p.imprimir) await DevolucionPrintService.imprimir(context, d);
    }
    _cargarTodo();
    return null;
  }

  Future<bool> _cancelar(DevolucionModel d) async {
    final prov = context.read<DevolucionesProvider>();
    final ok = await prov.cancelarDevolucion(d.id);
    if (!mounted) return ok;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok ? 'DEV-${d.id} cancelada. El inventario volvió a como estaba.' : prov.error ?? 'No se pudo cancelar.',
          style: fT(13, FontWeight.w600, Colors.white)),
      backgroundColor: ok ? TPc.verde : TPc.rojo,
      behavior: SnackBarBehavior.floating,
    ));
    if (ok) {
      await _cargarDevs();
      if (_desde != null) await _cargarElegidas(_desde!, _hasta ?? _desde!);
    }
    return ok;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final escaneos = BarcodeService.instance.onBarcode;
    return switch (_vista) {
      _Vista.mostrador => MostradorDevPc(
          key: const Key('dv2_mostrador'),
          ventas: _ventas,
          cargando: _cargandoVentas,
          recientes: _devs,
          ahora: _ahora,
          diasVentas: _diasVentas,
          onAbrir: _abrir,
          onBuscar: _origen.buscar,
          onRefrescar: _cargarTodo,
          escaneos: escaneos,
          onHistorial: () => setState(() {
            _abrirId = null;
            _vista = _Vista.historial;
          }),
          onVerDevolucion: (d) => setState(() {
            _abrirId = d.id;
            _vista = _Vista.historial;
          }),
        ),
      _Vista.cambio => CambioDevPc(
          key: ValueKey('dv2_cambio_${_venta!.clave}'),
          venta: _venta!,
          disp: _disp!,
          reglas: _reglas,
          cuentas: context.watch<ConfigProvider>().cuentas,
          cajaAbierta: _caja,
          ahora: _ahora,
          tienda: auth.tiendaNombre,
          catalogo: _cargarCatalogo,
          buscarProductos: (q) async {
            final r = await _inventario.buscarProductoPos(q: q, tiendaId: _tienda);
            return r['success'] == true ? (r['data'] as List<Producto>) : <Producto>[];
          },
          porCodigo: (c) => productosPorCodigo(c, tiendaId: _tienda),
          registrar: _registrar,
          escaneos: escaneos,
          onVolver: () => setState(() {
            _vista = _Vista.mostrador;
            _venta = null;
            _disp = null;
          }),
        ),
      _Vista.historial => HistorialDevPc(
          key: ValueKey('dv2_historial_$_abrirId'),
          devs: _devs,
          elegidas: _elegidas,
          desde: _desde,
          hasta: _hasta,
          cargando: _cargandoDevs,
          ahora: _ahora,
          tienda: auth.tiendaNombre,
          abrirId: _abrirId,
          puedeCancelar: auth.esAdminOSupervisor,
          onCancelar: _cancelar,
          onElegirFechas: _cargarElegidas,
          onImprimir: (d) async {
            final completa = await _servicio.getDevolucion(d.id) ?? d;
            if (context.mounted) await DevolucionPrintService.imprimir(context, completa, esCopia: true);
          },
          onVolver: () => setState(() => _vista = _Vista.mostrador),
        ),
    };
  }
}
