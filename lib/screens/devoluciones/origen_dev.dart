// lib/screens/devoluciones/origen_dev.dart
//
// De dónde sale lo que se devuelve: una factura, un separado pagado o lo
// que se llevó en un cambio (DEV-…), que es como una venta nueva.
// Un separado pagado no tiene factura (la plata entró como abonos), así que
// Devoluciones lo busca aparte y lo muestra en la misma lista que las ventas,
// con su número SEP-…. Lo usan el computador y el celular.

import '../../models/venta_model.dart';
import '../../services/devoluciones_service.dart';
import '../../services/venta_service.dart';
import 'movil/devoluciones_reglas.dart' show TipoOp;
import 'movil/nueva_devolucion_movil.dart' show PedidoDev;

class OrigenDev {
  final VentaService ventas;
  final DevolucionesService devoluciones;
  final int? tiendaId;
  OrigenDev({VentaService? ventas, DevolucionesService? devoluciones, this.tiendaId})
      : ventas = ventas ?? VentaService(),
        devoluciones = devoluciones ?? DevolucionesService();

  static final _sep = RegExp(r'^\s*sep', caseSensitive: false);
  static final _dev = RegExp(r'^\s*dev', caseSensitive: false);

  /// Ventas del día, separados que quedaron pagados ese día y cambios.
  Future<List<VentaResumenModel>> delDia(DateTime d, String fecha) async {
    final r = await Future.wait([
      ventas.listarVentas(tiendaId: tiendaId, fecha: fecha)
          .then((l) => l.map(VentaResumenModel.fromJson).toList()),
      devoluciones.separadosPagados(tiendaId: tiendaId, fecha: fecha),
      devoluciones.cambiosRecientes(tiendaId: tiendaId, fecha: fecha),
    ]);
    return [...r[0], ...r[1], ...r[2]];
  }

  /// Ventas y separados pagados de los últimos [dias] días (más nuevos
  /// primero), sin las anuladas. Si un día falla, sigue con los demás.
  Future<List<VentaResumenModel>> recientes(DateTime hoy, {int dias = 7}) async {
    final d0 = DateTime(hoy.year, hoy.month, hoy.day);
    final r = await Future.wait([
      for (var i = 0; i < dias; i++)
        () {
          final d = d0.subtract(Duration(days: i));
          final f = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
          return delDia(d, f).catchError((_) => <VentaResumenModel>[]);
        }(),
    ]);
    return [for (final l in r) ...l].where((v) => v.estado != 'anulada').toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  /// Por número: «SEP-58» busca solo separados y «DEV-12» solo cambios; lo
  /// demás, facturas primero y, si no hay ninguna, separados y cambios (por
  /// número o cliente).
  Future<List<VentaResumenModel>> buscar(String n) async {
    if (_sep.hasMatch(n)) return devoluciones.separadosPagados(tiendaId: tiendaId, q: n);
    if (_dev.hasMatch(n)) return devoluciones.cambiosRecientes(tiendaId: tiendaId, q: n);
    final v = (await ventas.buscarPorNumeroOrden(n, tiendaId: tiendaId)).map(VentaResumenModel.fromJson).toList();
    if (v.isNotEmpty) return v;
    final r = await Future.wait([
      devoluciones.separadosPagados(tiendaId: tiendaId, q: n),
      devoluciones.cambiosRecientes(tiendaId: tiendaId, q: n),
    ]);
    return [...r[0], ...r[1]];
  }

  Future<(VentaDisponibleModel?, String?)> disponible(VentaResumenModel v) async {
    if (v.cambio) return devoluciones.cambioDisponible(v.id);
    if (v.separado) return devoluciones.separadoDisponible(v.id);
    final raw = await ventas.ventaDisponibleDevolucion(v.id);
    return raw == null
        ? (null, 'No se pudo cargar la venta ${v.numeroFactura}.')
        : (VentaDisponibleModel.fromJson(raw), null);
  }

  /// Registra el cambio o la devolución de un separado pagado o de lo que
  /// se llevó en un cambio ([PedidoDev.cambio]).
  Future<Map<String, dynamic>> registrarSeparado(PedidoDev p) => devoluciones.crearCambioSeparado(
        separadoId: p.ventaId,
        desdeCambio: p.cambio,
        detalles: p.detalles,
        productosReemplazo: p.tipo == TipoOp.cambio ? p.reemplazos : const [],
        observaciones: p.observaciones,
        metodoPagoDiferencia: p.metodo == 'saldo_favor' || p.metodo == 'nota_credito' ? null : p.metodo,
        montoRecibido: p.montoRecibido,
        cuentaDestinoId: p.cuentaId,
        destinoDiferencia: p.destinoDiferencia ??
            (p.tipo == TipoOp.devolucion ? (p.metodo == 'saldo_favor' || p.metodo == 'nota_credito' ? 'bono' : 'plata') : null),
        autorizacion: p.autorizacion,
      );
}
