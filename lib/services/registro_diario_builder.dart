// lib/services/registro_diario_builder.dart
//
// Constructor UNICO del Registro de Movimiento Diario.
//
// Lo usan los dos lugares que generan este formato, para que el PDF
// sea identico en ambos:
//   - formatos_diarios_screen.dart  (envio manual desde Formatos Diarios)
//   - corte_caja_dialog.dart        (envio automatico al cerrar caja)
//
// Si cambias una fila aqui, cambia en los dos lados a la vez.

import '../models/resumen_cierre.dart';
import '../models/sesion_historial.dart';
import '../screens/caja/widgets/registro_movimiento_diario.dart';

/// Reparte un gasto a su columna segun el metodo con que se pago.
/// Mantiene la regla "efectivo solo si es efectivo": un gasto pagado con
/// datafono o transferencia NO ensucia la columna de EFECTIVO.
MedioPago _columnaGasto(String? metodoPago) => switch (metodoPago) {
      'tarjeta' => MedioPago.datafono,
      'transferencia' => MedioPago.bancolombia,
      _ => MedioPago.efectivo,
    };

/// Columna del formato que le corresponde a una cuenta bancaria, segun su
/// tipo (CuentaBancaria.TIPO_CHOICES en el backend).
MedioPago _columnaCuenta(String? tipoCuenta) => switch (tipoCuenta) {
      'nequi' => MedioPago.nequi,
      'daviplata' => MedioPago.daviplata,
      'tarjeta' => MedioPago.datafono,
      _ => MedioPago.bancolombia,
    };

/// Suma por columna las filas de un detalle que entraron por transferencia.
///
/// [campoMonto] y [campoMetodo] cambian porque cada detalle nombra distinto
/// sus campos: ventas traen 'total', devoluciones traen 'metodo' y
/// 'diferencia'. [signo] permite restar, como las devoluciones que se
/// devuelven al cliente.
Map<MedioPago, double> _transferPorColumna(
  Iterable<Map<String, dynamic>> filas, {
  String campoMonto = 'monto',
  String campoMetodo = 'metodo_pago',
  bool Function(Map<String, dynamic> fila)? donde,
  double Function(Map<String, dynamic> fila)? signo,
}) {
  final out = <MedioPago, double>{};
  for (final f in filas) {
    if (donde != null && !donde(f)) continue;
    final metodo = (f[campoMetodo] ?? f['metodo'] ?? '').toString();
    if (!metodo.contains('transferencia')) continue;
    var monto = double.tryParse(f[campoMonto]?.toString() ?? '0') ?? 0.0;
    if (signo != null) monto *= signo(f);
    if (monto == 0) continue;
    final col = _columnaCuenta(f['cuenta_tipo'] as String?);
    out[col] = (out[col] ?? 0) + monto;
  }
  return out;
}

/// Cuánto de una venta entró por [campo] ('monto_transferencia' o
/// 'monto_tarjeta'). El servidor lo manda por venta; si no viene (versión
/// vieja), se toma el total solo si la venta fue entera por ese medio.
double _parteVenta(Map<String, dynamic> v, String campo, String metodoPuro) {
  final x = v[campo];
  if (x != null) return double.tryParse(x.toString()) ?? 0.0;
  if (v['metodo_pago'] == metodoPuro) {
    return double.tryParse(v['total']?.toString() ?? '0') ?? 0.0;
  }
  return 0.0;
}

/// La venta de un bono no trae productos: va en COMPRA DE BONOS, no aquí.
bool _esVentaDeProductos(Map<String, dynamic> v) =>
    (v['productos'] as List?)?.isNotEmpty ?? true;

/// Lo que entró por transferencia en las ventas [metodos], por columna
/// (Nequi, DaviPlata, Bancolombia) según la cuenta de cada venta. Cuenta
/// también la parte por transferencia de las ventas mixtas, que antes se
/// quedaba por fuera.
Map<MedioPago, double> _ventasTransferPorColumna(
    Iterable<Map<String, dynamic>> ventas, Set<String> metodos) {
  final out = <MedioPago, double>{};
  for (final v in ventas) {
    if (!metodos.contains(v['metodo_pago'])) continue;
    if (!_esVentaDeProductos(v)) continue;
    final monto = _parteVenta(v, 'monto_transferencia',
        v['metodo_pago'] == 'bono_transferencia' ? 'bono_transferencia' : 'transferencia');
    if (monto == 0) continue;
    final col = _columnaCuenta(v['cuenta_tipo'] as String?);
    out[col] = (out[col] ?? 0) + monto;
  }
  return out;
}

Map<MedioPago, double> _sumarMapas(
    Map<MedioPago, double> a, Map<MedioPago, double> b) {
  final out = Map<MedioPago, double>.from(a);
  b.forEach((k, v) => out[k] = (out[k] ?? 0) + v);
  return out;
}

/// Reparte [total] entre Nequi / DaviPlata / Bancolombia usando [observado]
/// como proporcion.
///
/// El total de la fila NUNCA cambia. Si no hay informacion de cuentas, o la
/// proporcion no es creible, todo va a TRANSF. BANCOLOMBIA, que es el
/// comportamiento de siempre.
Map<MedioPago, double> _repartir(
    double total, Map<MedioPago, double> observado) {
  if (total == 0) return {};
  final suma = observado.values.fold<double>(0, (t, v) => t + v);
  if (observado.isEmpty || suma == 0) return {MedioPago.bancolombia: total};

  // Caso normal: el detalle explica exactamente el total de la fila.
  if ((suma - total).abs() < 0.01) return observado;

  // Quedan conceptos sin detalle por cuenta: se escala para conservar el
  // total, pero solo si la proporcion tiene sentido. Asi se evitan repartos
  // absurdos cuando el total es un neto cercano a cero.
  final factor = total / suma;
  if (factor <= 0 || factor > 5) return {MedioPago.bancolombia: total};
  return observado.map((c, m) => MapEntry(c, m * factor));
}

/// Los depositos iniciales de un separado se describen "Abono inicial ...".
/// El formato los lleva a INGRESOS SEPARADOS, no a ABONOS PAGOS CLIENTES.
bool _esAbonoInicial(Map<String, dynamic> a) =>
    (a['descripcion']?.toString() ?? '')
        .toLowerCase()
        .contains('abono inicial');

/// Arma el formato a partir del detalle completo de una sesion.
///
/// [full] debe venir del endpoint de detalle (getDetalleSesion), que es
/// el que trae todos los campos (bonos, ingresos de separados, netos de
/// cambios). El endpoint de lista devuelve solo lo basico.
RegistroMovimientoData construirRegistroDiario(
  SesionHistorial full, {
  String? observaciones,
}) {
  DateTime fecha;
  try {
    fecha = DateTime.parse(full.fechaApertura.replaceAll(' ', 'T')).toLocal();
  } catch (_) {
    fecha = DateTime.now();
  }

  final diferencia = full.montoFinalReal - full.montoFinalSistema;
  final sobrante = diferencia > 0 ? diferencia : 0.0;
  final faltante = diferencia < 0 ? diferencia.abs() : 0.0;

  final efVentas =
      full.ventasEfectivo + full.ventasMixtoEfectivo - full.compraBonasEfectivo;

  // neto devoluciones: cobros - devueltos - devoluciones puras
  // (positivo = entro dinero)
  final devEfNeto =
      full.cambiosCobrarEf - full.cambiosDevEf - full.devolucionesDirectasEf;

  // Incluye la parte por datáfono / transferencia de las ventas mixtas:
  // antes solo contaban las ventas pagadas enteras por ese medio y los
  // reportes no coincidían.
  final dtTotal = full.ventasTarjeta +
      full.ventasMixtoTarjeta +
      full.abonosTarjeta +
      full.ingresosSepTarjeta -
      full.compraBonaTarjeta;
  final trTotal = full.ventasTransferencia +
      full.ventasMixtoTransferencia +
      full.abonosTransferencia +
      full.ingresosSepTransferencia -
      full.compraBonasTransferencia;

  final nVentas = full.numTransacciones - full.numCompraBonos;

  // [ventasBono] es TODO lo que se pagó con bono (ventas solo con bono y la
  // parte con bono de «bono + diferencia»). En BONOS REDIMIDOS va solo lo de
  // las ventas pagadas enteras con bono: la otra parte ya sale en
  // BONOS + DIFERENCIA y antes se contaba dos veces (turno #114).
  final bonoPuro = (full.ventasBono - full.ventasBonoDifBonoParte).clamp(0.0, double.infinity);
  int contar(String campo, String puro) => full.ventasDetalle
      .where((v) => (v['metodo_pago'] == puro || v['metodo_pago'] == 'mixto') &&
          _esVentaDeProductos(v) &&
          _parteVenta(v, campo, puro) > 0)
      .length;
  final dtCount = contar('monto_tarjeta', 'tarjeta');
  final trCount = contar('monto_transferencia', 'transferencia');

  // -- Gastos repartidos por metodo de pago --------------
  final gastosPorMedio = <MedioPago, double>{};
  for (final g in full.gastosDetalle) {
    final monto = double.tryParse(g['monto']?.toString() ?? '0') ?? 0.0;
    if (monto == 0) continue;
    final col = _columnaGasto(g['metodo_pago'] as String?);
    gastosPorMedio[col] = (gastosPorMedio[col] ?? 0) + monto;
  }
  // Si el detalle no vino, cae al total (todo a efectivo) para no perder el dato.
  if (gastosPorMedio.isEmpty && full.gastosTotal > 0) {
    gastosPorMedio[MedioPago.efectivo] = full.gastosTotal;
  }
  final gastosEfectivo = gastosPorMedio[MedioPago.efectivo] ?? 0.0;

  return RegistroMovimientoData(
    almacen: full.tiendaNombre.toUpperCase(),
    fecha: fecha,
    encargado: full.empleadoNombre.toUpperCase(),
    // Header: todo lo que genero dinero real este turno
    // (excluye bonos redimidos puros, que no entran plata nueva)
    numeroVentas: (full.numTransacciones - full.ventasBonoNum) +
        full.numIngresosSep +
        full.numAbonos,
    totalVentas: (full.ventasTotal - full.ventasBono) +
        full.ingresosSepEfectivo +
        full.ingresosSepTarjeta +
        full.ingresosSepTransferencia +
        full.abonosEfectivo +
        full.abonosCreditoEfectivo +
        full.abonosTarjeta +
        full.abonosTransferencia,
    realizo: full.empleadoNombre,
    observaciones: observaciones ?? full.observaciones,
    filas: [
      FilaRegistro(
          signo: '+',
          concepto: 'VENTAS EN CAJA',
          cantidad: nVentas,
          montos: efVentas > 0 ? {MedioPago.efectivo: efVentas} : {}),
      FilaRegistro(
          signo: '+',
          concepto: 'INGRESOS SEPARADOS',
          cantidad: full.numIngresosSep,
          montos: {
            if (full.ingresosSepEfectivo > 0)
              MedioPago.efectivo: full.ingresosSepEfectivo,
            if (full.ingresosSepTarjeta > 0)
              MedioPago.datafono: full.ingresosSepTarjeta,
            ..._repartir(
                full.ingresosSepTransferencia,
                _transferPorColumna(full.abonosDetalle,
                    donde: _esAbonoInicial)),
          }),
      FilaRegistro(
          signo: '+',
          concepto: 'ABONOS PAGOS CLIENTES',
          cantidad: full.numAbonos,
          montos: {
            if ((full.abonosEfectivo + full.abonosCreditoEfectivo) > 0)
              MedioPago.efectivo:
                  full.abonosEfectivo + full.abonosCreditoEfectivo,
            if (full.abonosTarjeta > 0) MedioPago.datafono: full.abonosTarjeta,
            ..._repartir(
                full.abonosTransferencia,
                _transferPorColumna(full.abonosDetalle,
                    donde: (a) => !_esAbonoInicial(a))),
          }),
      FilaRegistro(
          signo: '+',
          concepto: 'DEVOLUCIONES',
          cantidad: full.numDevoluciones,
          montos: {
            if (devEfNeto != 0) MedioPago.efectivo: devEfNeto,
            if (full.netoCambiosTarjeta != 0)
              MedioPago.datafono: full.netoCambiosTarjeta,
            ..._repartir(
                full.netoCambiosTransferencia,
                _transferPorColumna(full.devolucionesDetalle,
                    campoMonto: 'diferencia',
                    campoMetodo: 'metodo',
                    signo: (d) =>
                        d['tipo_diferencia'] == 'devolver' ? -1.0 : 1.0)),
          }),
      FilaRegistro(
          signo: '+',
          concepto: 'COMPRA DE BONOS',
          cantidad: full.numCompraBonos,
          montos: {
            if (full.compraBonasEfectivo > 0)
              MedioPago.efectivo: full.compraBonasEfectivo,
            if (full.compraBonaTarjeta > 0)
              MedioPago.datafono: full.compraBonaTarjeta,
            ..._repartir(full.compraBonasTransferencia,
                _transferPorColumna(full.compraBonosDetalle)),
          }),
      FilaRegistro(
          signo: '+',
          concepto: 'DATÁFONO',
          cantidad: dtCount,
          montos: dtTotal > 0 ? {MedioPago.datafono: dtTotal} : {}),
      FilaRegistro(
          signo: '+',
          concepto: 'TRANSFERENCIAS',
          cantidad: trCount,
          montos: _repartir(
              trTotal,
              _sumarMapas(
                _ventasTransferPorColumna(full.ventasDetalle, {'transferencia', 'mixto'}),
                _transferPorColumna(full.abonosDetalle),
              ))),
      FilaRegistro(
          signo: '+',
          concepto: 'BONOS REDIMIDOS',
          cantidad: full.ventasBonoNum,
          montos: bonoPuro > 0 ? {MedioPago.bono: bonoPuro} : {}),
      FilaRegistro(
          signo: '+',
          concepto: 'BONOS + DIFERENCIA',
          cantidad: full.ventasBonoDifNum,
          montos: {
            if (full.ventasBonoEfectivo > 0)
              MedioPago.efectivo: full.ventasBonoEfectivo,
            if (full.ventasBonoTarjeta > 0)
              MedioPago.datafono: full.ventasBonoTarjeta,
            ..._repartir(
                full.ventasBonoTransferencia,
                _ventasTransferPorColumna(full.ventasDetalle, {'bono_transferencia'})),
            if (full.ventasBonoDifBonoParte > 0)
              MedioPago.bono: full.ventasBonoDifBonoParte,
          }),
      FilaRegistro(
          signo: '+',
          concepto: 'TOTAL EFECTIVO',
          cantidad: full.numTransacciones,
          // montoFinalSistema ya desconto SOLO los gastos en efectivo,
          // asi que aqui se devuelve exactamente ese mismo monto.
          montos: {
            MedioPago.efectivo:
                full.montoFinalSistema + gastosEfectivo - full.saldoInicial
          }),
      FilaRegistro(
          signo: '−',
          concepto: 'GASTOS',
          cantidad: full.numGastos,
          montos: gastosPorMedio),
      FilaRegistro(
          signo: '+',
          concepto: 'SOBRANTES',
          cantidad: sobrante > 0 ? 1 : 0,
          montos: sobrante > 0 ? {MedioPago.efectivo: sobrante} : {}),
      FilaRegistro(
          signo: '−',
          concepto: 'FALTANTE',
          cantidad: faltante > 0 ? 1 : 0,
          montos: faltante > 0 ? {MedioPago.efectivo: faltante} : {}),
    ],
    totalEntregado: FilaRegistro(
      signo: '+',
      concepto: 'TOTAL EFECTIVO ENTREGADO',
      cantidad: full.numTransacciones,
      montos: {MedioPago.efectivo: full.montoFinalReal - full.saldoInicial},
    ),
  );
}


/// Arma una SesionHistorial desde el resumen del cierre (antes de cerrar, o
/// si el detalle del servidor no llega). Así el registro diario del paso 4,
/// el de la tarjeta de caja cerrada y el de Formatos Diarios salen del MISMO
/// constructor. Antes cada pantalla tenía su copia: no repartían las ventas
/// mixtas y mandaban toda transferencia a Bancolombia.
SesionHistorial sesionDesdeResumen(
  ResumenCierre r, {
  required double montoFinal,
  String observaciones = '',
  List<Map<String, dynamic>> cuentasResumen = const [],
  double? baseQueda,
}) {
  final v = r.ventas, a = r.abonos, d = r.devoluciones, cb = r.compraBonos;
  return SesionHistorial(
    id: r.sesionId,
    empleadoNombre: r.empleadoNombre,
    tiendaNombre: r.tiendaNombre,
    fechaApertura: r.fechaApertura,
    fechaCierre: DateTime.now().toIso8601String(),
    estado: 'cerrada',
    observaciones: observaciones,
    baseQueda: baseQueda,
    saldoInicial: r.montoInicial,
    ventasEfectivo: v.efectivo,
    ventasTarjeta: v.tarjeta,
    ventasTransferencia: v.transferencia,
    ventasMixto: v.mixto,
    ventasMixtoEfectivo: v.mixtoEfectivo,
    ventasMixtoTarjeta: v.mixtoTarjeta,
    ventasMixtoTransferencia: v.mixtoTransferencia,
    ventasBono: v.bono + v.bonoDifBonoParte,
    ventasBonoNum: v.bonoNum,
    ventasBonoEfectivo: v.bonoEfectivo,
    ventasBonoTarjeta: v.bonoTarjeta,
    ventasBonoTransferencia: v.bonoTransferencia,
    ventasBonoDifBonoParte: v.bonoDifBonoParte,
    ventasBonoDifNum: v.bonoDifNum,
    ventasTotal: v.total,
    gastosTotal: r.gastos.total,
    numGastos: r.gastos.cantidad,
    gastosDetalle: [
      for (final g in r.gastos.detalle)
        {'categoria': g.categoria, 'descripcion': '', 'monto': g.monto, 'metodo_pago': g.metodoPago},
    ],
    abonosEfectivo: a.efectivo,
    abonosTarjeta: a.tarjeta,
    abonosTransferencia: a.transferencia,
    abonosTotal: a.total,
    abonosCreditoEfectivo: a.creditoEfectivo,
    numAbonos: a.cantidad,
    ingresosSepEfectivo: a.ingresosSepEfectivo,
    ingresosSepTarjeta: a.ingresosSepTarjeta,
    ingresosSepTransferencia: a.ingresosSepTransferencia,
    numIngresosSep: a.numIngresosSep,
    cancelacionesEfectivo: a.cancelacionesEfectivo,
    ingresosManual: a.ingresosManual,
    abonosDetalle: a.detalle,
    devolucionesEfectivo: d.netoEfectivo,
    devolucionesDirectasEf: d.efectivo,
    cambiosCobrarEf: d.cambiosCobrar,
    cambiosDevEf: d.cambiosDevolver,
    cambiosCobrarTar: d.cambiosCobrarTar,
    cambiosDevTar: d.cambiosDevTar,
    cambiosCobrarTra: d.cambiosCobrarTra,
    cambiosDevTra: d.cambiosDevTra,
    numDevoluciones: d.cantidad,
    numCambiosProducto: d.cambiosProducto,
    devolucionesDetalle: d.detalle,
    compraBonasEfectivo: cb.efectivo,
    compraBonaTarjeta: cb.tarjeta,
    compraBonasTransferencia: cb.transferencia,
    compraBonasTotal: cb.total,
    numCompraBonos: cb.cantidad,
    ventasDetalle: r.ventasDetalle,
    cuentasResumen: cuentasResumen,
    montoFinalSistema: r.montoEsperadoCaja,
    montoFinalReal: montoFinal,
    diferencia: montoFinal - r.montoEsperadoCaja,
    numTransacciones: v.numTransacciones,
  );
}
