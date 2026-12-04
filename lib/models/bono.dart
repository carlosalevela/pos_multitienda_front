/// Una compra pagada (en parte) con el bono.
class UsoBono {
  final double montoUsado, saldoAntes, saldoDespues;
  final String? tiendaNombre, factura;
  final String createdAt;
  const UsoBono({required this.montoUsado, required this.saldoAntes, required this.saldoDespues,
      required this.createdAt, this.tiendaNombre, this.factura});

  factory UsoBono.fromJson(Map<String, dynamic> j) => UsoBono(
        montoUsado:   double.tryParse('${j['monto_usado'] ?? 0}') ?? 0,
        saldoAntes:   double.tryParse('${j['saldo_antes'] ?? 0}') ?? 0,
        saldoDespues: double.tryParse('${j['saldo_despues'] ?? 0}') ?? 0,
        createdAt:    '${j['created_at'] ?? ''}',
        tiendaNombre: j['tienda_nombre'] as String?,
        factura:      j['factura'] as String?,
      );
}

class Bono {
  final int    id;
  final String codigo;
  final double valorOriginal;
  final double saldo;
  final String estado;
  final bool   estaVigente;
  final String fechaVencimiento;
  final String createdAt;
  final String? tiendaOrigenNombre;
  final String? clienteNombre;
  /// Como se ve: un "activo" con la fecha pasada es "vencido".
  final String estadoReal;
  /// 'venta' (se vendió en la caja), 'separado' (saldo a favor de un
  /// separado cancelado) o 'devolucion' (saldo a favor de una devolución
  /// o de un cambio por algo más barato).
  final String origen;

  /// No se vendió: es plata del cliente que quedó a su favor.
  bool get esSaldoFavor => origen == 'separado' || origen == 'devolucion';

  /// De dónde salió el saldo a favor.
  String get origenSaldoFavor =>
      origen == 'devolucion' ? 'devolución o cambio' : 'separado cancelado';
  final String metodoPago;
  final String? factura;
  final int numUsos;
  final String? ultimoUso;
  final List<UsoBono> usos;
  final String? canceladoPorNombre, canceladoAt, motivoCancelacion;

  const Bono({
    required this.id,
    required this.codigo,
    required this.valorOriginal,
    required this.saldo,
    required this.estado,
    required this.estaVigente,
    required this.fechaVencimiento,
    required this.createdAt,
    this.tiendaOrigenNombre,
    this.clienteNombre,
    String? estadoReal,
    this.origen = 'venta',
    this.metodoPago = '',
    this.factura,
    this.numUsos = 0,
    this.ultimoUso,
    this.usos = const [],
    this.canceladoPorNombre,
    this.canceladoAt,
    this.motivoCancelacion,
  }) : estadoReal = estadoReal ?? estado;

  double get usado => (valorOriginal - saldo).clamp(0, valorOriginal).toDouble();

  factory Bono.fromJson(Map<String, dynamic> j) => Bono(
        id:                 (j['id'] as num).toInt(),
        codigo:             j['codigo'] as String,
        valorOriginal:      double.parse(j['valor_original'].toString()),
        saldo:              double.parse(j['saldo'].toString()),
        estado:             j['estado'] as String,
        estaVigente:        j['esta_vigente'] as bool? ?? false,
        fechaVencimiento:   j['fecha_vencimiento'] as String? ?? '',
        createdAt:          j['created_at'] as String? ?? '',
        tiendaOrigenNombre: j['tienda_origen_nombre'] as String?,
        clienteNombre:      j['cliente_nombre'] as String?,
        estadoReal:         j['estado_real'] as String?,
        origen:             j['origen'] as String? ?? 'venta',
        metodoPago:         j['metodo_pago'] as String? ?? '',
        factura:            j['factura'] as String?,
        numUsos:            (j['num_usos'] as num?)?.toInt() ?? (j['usos'] as List?)?.length ?? 0,
        ultimoUso:          j['ultimo_uso'] as String?,
        usos: [for (final u in (j['usos'] as List? ?? const [])) UsoBono.fromJson(Map<String, dynamic>.from(u as Map))],
        canceladoPorNombre: j['cancelado_por_nombre'] as String?,
        canceladoAt:        j['cancelado_at'] as String?,
        motivoCancelacion:  j['motivo_cancelacion'] as String?,
      );
}
