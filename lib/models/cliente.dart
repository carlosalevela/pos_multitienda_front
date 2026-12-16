class TierInfo {
  final int    id;
  final String nombre;
  final double descuentoPct;
  final String colorHex;

  const TierInfo({
    required this.id,
    required this.nombre,
    required this.descuentoPct,
    required this.colorHex,
  });

  factory TierInfo.fromJson(Map<String, dynamic> j) => TierInfo(
    id:           j['id'] as int,
    nombre:       j['nombre'] as String,
    descuentoPct: double.parse(j['descuento_pct'].toString()),
    colorHex:     j['color_hex'] as String? ?? '#76777D',
  );
}

class Cliente {
  final int       id;
  final String    nombre;
  final String    apellido;
  final String?   cedulaNit;
  final String    telefono;
  final String    email;
  final String    direccion;
  final bool      activo;
  final DateTime  createdAt;
  final TierInfo? tierInfo;
  final double    totalAcumulado;
  final double    limiteCredito;
  /// Lo que debe (separados activos + crédito). null si el servidor no lo
  /// mandó (versiones viejas).
  final SaldosCliente? saldos;
  /// Cuándo compró por última vez, cuántas compras y cuánto este año.
  /// null si el servidor no lo mandó (versiones viejas).
  final ComprasCliente? compras;

  Cliente({
    required this.id,
    required this.nombre,
    required this.apellido,
    this.cedulaNit,
    required this.telefono,
    required this.email,
    required this.direccion,
    required this.activo,
    required this.createdAt,
    this.tierInfo,
    this.totalAcumulado = 0,
    this.limiteCredito  = 0,
    this.saldos,
    this.compras,
  });

  double get debe => saldos?.total ?? 0;

  factory Cliente.fromJson(Map<String, dynamic> j) => Cliente(
    id:        j['id']        as int,
    nombre:    j['nombre']    as String? ?? '',
    apellido:  j['apellido']  as String? ?? '',
    cedulaNit: j['cedula_nit'] as String?,
    telefono:  j['telefono']  as String? ?? '',
    email:     j['email']     as String? ?? '',
    direccion: j['direccion'] as String? ?? '',
    activo:    j['activo']    as bool?   ?? true,
    createdAt: j['created_at'] != null
        ? DateTime.parse(j['created_at'] as String).toLocal()
        : DateTime.now(),
    tierInfo:  j['tier_info'] != null
        ? TierInfo.fromJson(j['tier_info'] as Map<String, dynamic>)
        : null,
    totalAcumulado: double.parse(
        (j['total_acumulado'] ?? '0').toString()),
    limiteCredito: double.parse(
        (j['limite_credito'] ?? '0').toString()),
    saldos: j['saldos'] is Map
        ? SaldosCliente.fromJson(Map<String, dynamic>.from(j['saldos'] as Map))
        : null,
    compras: j['compras'] is Map
        ? ComprasCliente.fromJson(Map<String, dynamic>.from(j['compras'] as Map))
        : null,
  );

  // Para crear / editar
  Map<String, dynamic> toJson() => {
    'nombre':    nombre,
    'apellido':  apellido,
    if (cedulaNit != null && cedulaNit!.isNotEmpty)
      'cedula_nit': cedulaNit,              // ✅ excluye string vacío también
    'telefono':  telefono,
    'email':     email,
    'direccion': direccion,
    'activo':    activo,                    // ✅ incluido
  };

  // ✅ copyWith para edición en formularios
  Cliente copyWith({
    int?      id,
    String?   nombre,
    String?   apellido,
    String?   cedulaNit,
    String?   telefono,
    String?   email,
    String?   direccion,
    bool?     activo,
    DateTime? createdAt,
    TierInfo? tierInfo,
    double?   totalAcumulado,
    double?   limiteCredito,
    SaldosCliente? saldos,
    ComprasCliente? compras,
  }) =>
      Cliente(
        id:             id             ?? this.id,
        nombre:         nombre         ?? this.nombre,
        apellido:       apellido       ?? this.apellido,
        cedulaNit:      cedulaNit      ?? this.cedulaNit,
        telefono:       telefono       ?? this.telefono,
        email:          email          ?? this.email,
        direccion:      direccion      ?? this.direccion,
        activo:         activo         ?? this.activo,
        createdAt:      createdAt      ?? this.createdAt,
        tierInfo:       tierInfo       ?? this.tierInfo,
        totalAcumulado: totalAcumulado ?? this.totalAcumulado,
        limiteCredito:  limiteCredito  ?? this.limiteCredito,
        saldos:         saldos         ?? this.saldos,
        compras:        compras        ?? this.compras,
      );

  // ✅ Nombre completo sin espacio doble cuando no hay apellido
  String get nombreCompleto =>
      apellido.isNotEmpty ? '$nombre $apellido' : nombre;

  @override
  String toString() => 'Cliente($id, $nombreCompleto)';

  @override
  bool operator ==(Object other) =>
      other is Cliente && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// Cuándo compró por última vez, cuántas compras lleva y cuánto este año.
class ComprasCliente {
  final DateTime? ultima;
  final int       numero;
  final double    totalAnio;

  const ComprasCliente({this.ultima, this.numero = 0, this.totalAnio = 0});

  factory ComprasCliente.fromJson(Map<String, dynamic> j) {
    final u = j['ultima'];
    return ComprasCliente(
      ultima:    u == null ? null : DateTime.tryParse('$u')?.toLocal(),
      numero:    (j['numero'] as num?)?.toInt() ?? 0,
      totalAnio: double.tryParse('${j['total_anio'] ?? 0}') ?? 0,
    );
  }
}

/// Lo que debe un cliente: separados activos y ventas a crédito sin pagar.
class SaldosCliente {
  final double    separados;
  final int       separadosActivos;
  final DateTime? proximoVencimiento;
  final double    credito;

  const SaldosCliente({
    this.separados = 0,
    this.separadosActivos = 0,
    this.proximoVencimiento,
    this.credito = 0,
  });

  double get total => separados + credito;

  factory SaldosCliente.fromJson(Map<String, dynamic> j) {
    double n(Object? v) => double.tryParse('${v ?? 0}') ?? 0;
    final v = j['proximo_vencimiento'];
    return SaldosCliente(
      separados:          n(j['separados']),
      separadosActivos:   (j['separados_activos'] as num?)?.toInt() ?? 0,
      proximoVencimiento: v == null ? null : DateTime.tryParse('$v'),
      credito:            n(j['credito']),
    );
  }
}
