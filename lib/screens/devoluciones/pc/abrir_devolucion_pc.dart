// lib/screens/devoluciones/pc/abrir_devolucion_pc.dart
//
// Une la ventana de devoluciÃ³n del computador con el servidor: carga la
// caja, las reglas de la tienda y las cuentas; registra con el provider;
// avisa con un mensaje y, si se pidiÃ³, imprime el comprobante.
// Es lo mismo que hace el celular (devoluciones_movil_screen.dart).

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/devolucion_model.dart';
import '../../../models/producto.dart';
import '../../../models/venta_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/config_provider.dart';
import '../../../providers/devoluciones_provider.dart';
import '../../../services/barcode_service.dart';
import '../../../services/caja_service.dart';
import '../../../services/devolucion_print_service.dart';
import '../../../services/devoluciones_service.dart';
import '../../../services/inventario_service.dart';
import '../../../services/venta_service.dart';
import '../../../widgets/common/escaneo_productos.dart';
import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show cf;
import '../../compras/pc/estilo_pc.dart' show EP;
import '../movil/devoluciones_reglas.dart';
import '../movil/nueva_devolucion_movil.dart' show PedidoDev, ServiciosNuevaDev;
import 'nueva_devolucion_pc.dart';

/// Abre la devoluciÃ³n del computador. Devuelve la devoluciÃ³n creada (o null).
Future<DevolucionModel?> abrirDevolucionPc(BuildContext context, {String? factura}) async {
  final auth = context.read<AuthProvider>();
  final prov = context.read<DevolucionesProvider>();
  final config = context.read<ConfigProvider>();
  final int? tienda = auth.tiendaId == 0 ? null : auth.tiendaId;

  bool? caja;
  if (tienda != null) {
    try {
      caja = await CajaService().getSesionActiva(tienda) != null;
    } catch (_) {
      caja = null; // sin red: que decida el servidor
    }
    await config.asegurarCargada(tienda, empresaId: int.tryParse(auth.empresaId));
  }
  final reglas = await DevolucionesService().reglas(tienda ?? 0);
  if (!context.mounted) return null;

  final ventas = VentaService();
  final inventario = InventarioService();
  DevolucionModel? creada;
  var imprimir = true;

  final ok = await abrirNuevaDevolucionPc(
    context,
    cuentas: config.cuentas,
    cajaAbierta: caja,
    reglas: reglas,
    facturaInicial: factura,
    escaneos: BarcodeService.instance.onBarcode,
    servicios: ServiciosNuevaDev(
      ventasDelDia: (d) async => (await ventas.listarVentas(tiendaId: tienda, fecha: fechaApi(d)))
          .map(VentaResumenModel.fromJson)
          .toList(),
      buscarFactura: (n) async => (await ventas.buscarPorNumeroOrden(n, tiendaId: tienda))
          .map(VentaResumenModel.fromJson)
          .toList(),
      disponible: (v) async {
        final raw = await ventas.ventaDisponibleDevolucion(v.id);
        return raw == null
            ? (null, 'No se pudo cargar la venta ${v.numeroFactura}.')
            : (VentaDisponibleModel.fromJson(raw), null);
      },
      buscarProductos: (q) async {
        final r = await inventario.buscarProductoPos(q: q, tiendaId: tienda);
        return r['success'] == true ? (r['data'] as List<Producto>) : <Producto>[];
      },
      porCodigo: (c) => productosPorCodigo(c, tiendaId: tienda),
      escanear: (_) async => null,
      registrar: (p) async {
        imprimir = p.imprimir;
        final r = await _registrar(prov, p);
        if (r.$2 != null) return r.$2;
        creada = r.$1;
        return null;
      },
    ),
  );
  if (!ok || !context.mounted) return creada;
  final d = creada;
  if (d == null) return null;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(mensajeDevolucionCreada(d), style: cf(size: 13, color: Colors.white)),
    backgroundColor: EP.verde,
    behavior: SnackBarBehavior.floating,
    duration: const Duration(seconds: 5),
  ));
  if (imprimir) await DevolucionPrintService.imprimir(context, d);
  return d;
}

String mensajeDevolucionCreada(DevolucionModel d) {
  final bono = d.aBono > 0
      ? ' Saldo a favor ${pesosCO(d.aBono)}${d.bonoCodigo != null ? ' en el bono ${d.bonoCodigo}' : ''}.'
      : '';
  if (d.tipo == 'cambio') return 'Cambio DEV-${d.id} registrado.$bono';
  if (d.aBono > 0 && d.reembolsado <= 0 && d.abonadoCredito <= 0) {
    return 'DEV-${d.id}: no sale plata.$bono';
  }
  if (d.abonadoCredito > 0) {
    return d.reembolsado > 0
        ? 'DEV-${d.id}: ${pesosCO(d.abonadoCredito)} abonaron a su deuda y se le devuelven ${pesosCO(d.reembolsado)}.'
        : 'DEV-${d.id}: los ${pesosCO(d.abonadoCredito)} abonaron a su deuda. No se le entrega plata.';
  }
  return 'DevoluciÃ³n DEV-${d.id} registrada.$bono';
}

/// (devoluciÃ³n creada, error)
Future<(DevolucionModel?, String?)> _registrar(DevolucionesProvider prov, PedidoDev p) async {
  final Map<String, dynamic> r;
  if (p.tipo == TipoOp.cambio) {
    r = await prov.crearCambio(
      ventaId: p.ventaId,
      metodoPago: 'efectivo',
      detalles: p.detalles,
      productosReemplazo: p.reemplazos,
      motivoCambio: p.motivoCambio,
      observaciones: p.observaciones.isEmpty ? null : p.observaciones,
      metodoPagoDiferencia: p.metodo,
      montoRecibido: p.montoRecibido,
      cuentaDestinoId: p.cuentaId,
      destinoDiferencia: p.destinoDiferencia,
      autorizacion: p.autorizacion,
    );
  } else {
    r = await prov.crearDevolucion(
      ventaId: p.ventaId,
      metodoPago: p.metodo ?? 'efectivo',
      detalles: p.detalles,
      observaciones: p.observaciones,
      cuentaDestinoId: p.cuentaId,
      autorizacion: p.autorizacion,
    );
  }
  if (r['success'] != true) return (null, r['error']?.toString() ?? 'No se pudo registrar.');
  final id = (r['data'] is Map) ? (r['data'] as Map)['devolucion_id'] : null;
  if (id is int) {
    final completa = await DevolucionesService().getDevolucion(id);
    if (completa != null) return (completa, null);
  }
  try {
    final raw = r['data'];
    if (raw is Map<String, dynamic>) {
      final src = raw['data'] is Map<String, dynamic> ? raw['data'] as Map<String, dynamic> : raw;
      var d = DevolucionModel.fromJson(src);
      final ab = (raw['abonado_credito'] as num?)?.toDouble();
      if (ab != null && d.abonadoCredito == 0 && ab > 0) {
        d = DevolucionModel.fromJson({...src, 'abonado_credito': ab});
      }
      return (d, null);
    }
  } catch (_) {}
  return (null, null);
}
