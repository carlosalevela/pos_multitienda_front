// lib/models/cuentas_extracto.dart
//
// Contabilidad › Cuentas: lo que devuelve GET /config/cuentas-extracto/.
// Cada cuenta con lo que había al empezar el período, lo que entró, lo que
// salió y cuánto debería haber (solo si tiene saldo inicial).

double _d(dynamic v) => v == null ? 0 : (v as num).toDouble();
double? _dn(dynamic v) => v == null ? null : (v as num).toDouble();

class SaldoInicialCuenta {
  final int      id;
  final DateTime fecha;
  final double   monto;
  final String   nota;
  final String   creadoPor;
  final DateTime? creadoEl;

  const SaldoInicialCuenta({
    required this.id,
    required this.fecha,
    required this.monto,
    this.nota = '',
    this.creadoPor = '',
    this.creadoEl,
  });

  factory SaldoInicialCuenta.fromJson(Map<String, dynamic> j) => SaldoInicialCuenta(
        id:        (j['id'] as num).toInt(),
        fecha:     DateTime.parse(j['fecha'] as String),
        monto:     _d(j['monto']),
        nota:      (j['nota'] ?? '').toString(),
        creadoPor: (j['creado_por'] ?? '').toString(),
        creadoEl:  j['created_at'] == null
            ? null
            : DateTime.tryParse(j['created_at'] as String)?.toLocal(),
      );
}

class CuentaResumen {
  final int     id;
  final String  nombre;
  final String  tipo;
  final String  tipoDisplay;
  final String  numero;
  final String? tienda;      // null = de todas las tiendas
  final bool    activo;
  final SaldoInicialCuenta? saldoInicial;
  final double? habia;
  final double  entro;
  final double  salio;
  final double? deberia;
  final int     movimientos;

  const CuentaResumen({
    required this.id,
    required this.nombre,
    required this.tipo,
    this.tipoDisplay = '',
    this.numero = '',
    this.tienda,
    this.activo = true,
    this.saldoInicial,
    this.habia,
    this.entro = 0,
    this.salio = 0,
    this.deberia,
    this.movimientos = 0,
  });

  bool get tieneSaldo => deberia != null;

  /// "NEQUI", "DATÁFONO", "BANCO"…
  String get etiquetaTipo => switch (tipo) {
        'nequi'         => 'NEQUI',
        'daviplata'     => 'DAVIPLATA',
        'tarjeta'       => 'DATÁFONO',
        'transferencia' => 'BANCO',
        _               => 'OTRA',
      };

  factory CuentaResumen.fromJson(Map<String, dynamic> j) => CuentaResumen(
        id:           (j['id'] as num).toInt(),
        nombre:       (j['nombre'] ?? '').toString(),
        tipo:         (j['tipo'] ?? '').toString(),
        tipoDisplay:  (j['tipo_display'] ?? '').toString(),
        numero:       (j['numero'] ?? '').toString(),
        tienda:       j['tienda']?.toString(),
        activo:       j['activo'] != false,
        saldoInicial: j['saldo_inicial'] == null
            ? null
            : SaldoInicialCuenta.fromJson(j['saldo_inicial'] as Map<String, dynamic>),
        habia:        _dn(j['habia']),
        entro:        _d(j['entro']),
        salio:        _d(j['salio']),
        deberia:      _dn(j['deberia']),
        movimientos:  (j['movimientos'] as num?)?.toInt() ?? 0,
      );
}

class MovimientoCuenta {
  final DateTime fecha;
  final String   tipo;
  final String   titulo;
  final String   referencia;
  final String   detalle;
  final String   empleado;
  final String   tienda;
  final double   monto;     // + entró, − salió
  final double?  saldo;     // lo que debería haber después (con saldo inicial)

  const MovimientoCuenta({
    required this.fecha,
    required this.tipo,
    required this.titulo,
    this.referencia = '',
    this.detalle = '',
    this.empleado = '',
    this.tienda = '',
    required this.monto,
    this.saldo,
  });

  bool get entra => monto > 0;

  factory MovimientoCuenta.fromJson(Map<String, dynamic> j) => MovimientoCuenta(
        fecha:      DateTime.parse(j['fecha'] as String).toLocal(),
        tipo:       (j['tipo'] ?? '').toString(),
        titulo:     (j['titulo'] ?? '').toString(),
        referencia: (j['referencia'] ?? '').toString(),
        detalle:    (j['detalle'] ?? '').toString(),
        empleado:   (j['empleado'] ?? '').toString(),
        tienda:     (j['tienda'] ?? '').toString(),
        monto:      _d(j['monto']),
        saldo:      _dn(j['saldo']),
      );
}

class CuentasDatos {
  final DateTime desde;
  final DateTime hasta;
  final double   entro;
  final double   salio;
  final List<CuentaResumen> cuentas;

  const CuentasDatos({
    required this.desde,
    required this.hasta,
    required this.entro,
    required this.salio,
    required this.cuentas,
  });

  CuentaResumen? cuenta(int id) => cuentas.where((c) => c.id == id).firstOrNull;

  factory CuentasDatos.fromJson(Map<String, dynamic> j) => CuentasDatos(
        desde:   DateTime.parse(j['desde'] as String),
        hasta:   DateTime.parse(j['hasta'] as String),
        entro:   _d(j['entro']),
        salio:   _d(j['salio']),
        cuentas: [
          for (final c in (j['cuentas'] as List? ?? const []))
            CuentaResumen.fromJson(c as Map<String, dynamic>),
        ],
      );
}

/// Filtro del extracto.
enum FiltroMovs { todo, entradas, salidas }

List<MovimientoCuenta> filtrarMovs(List<MovimientoCuenta> l, FiltroMovs f) =>
    switch (f) {
      FiltroMovs.todo     => l,
      FiltroMovs.entradas => l.where((m) => m.monto > 0).toList(),
      FiltroMovs.salidas  => l.where((m) => m.monto < 0).toList(),
    };

/// Lo que dice la app del banco contra lo que debería haber.
/// "Cuadra", "Faltan $6.000", "Sobran $2.000".
({String texto, int signo}) comparar(double deberia, double dice) {
  final dif = (dice - deberia).roundToDouble();
  if (dif.abs() < 1) return (texto: 'Cuadra', signo: 0);
  final m = '\$${milesCuenta(dif)}';
  return dif < 0 ? (texto: 'Faltan $m', signo: -1) : (texto: 'Sobran $m', signo: 1);
}

/// "Debería haber" que quedaría con un saldo inicial nuevo: el monto más lo
/// que entró y menos lo que salió desde ese día. [movs] son los del
/// período, que ya se tienen; si el día es anterior al período, no se sabe
/// hasta guardar (null).
double? deberiaConSaldo({
  required DateTime dia,
  required double monto,
  required DateTime desdePeriodo,
  required List<MovimientoCuenta> movs,
}) {
  final d = DateTime(dia.year, dia.month, dia.day);
  final p = DateTime(desdePeriodo.year, desdePeriodo.month, desdePeriodo.day);
  if (d.isBefore(p)) return null;
  return monto + movs.where((m) => !m.fecha.isBefore(d)).fold(0.0, (a, m) => a + m.monto);
}

// ── Formatos ──────────────────────────────────────────────────

/// 1234.5 → "1.235"
String milesCuenta(double v) => v
    .abs()
    .round()
    .toString()
    .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.');

/// "$62.000" · "−$26.000"
String plataCuenta(double v) => '${v < 0 ? '−' : ''}\$${milesCuenta(v)}';

/// "+$62.000" · "−$26.000"
String plataSigno(double v) => '${v < 0 ? '−' : '+'}\$${milesCuenta(v)}';

/// "4:48 p. m."
String horaCuenta(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m ${d.hour < 12 ? 'a. m.' : 'p. m.'}';
}

const _dias = ['', 'lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
const _meses = ['', 'ene', 'feb', 'mar', 'abr', 'may', 'jun',
                'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

/// "HOY · 3 DIC", "AYER · 2 DIC", "LUN 1 DIC".
String grupoDiaCuenta(DateTime d, DateTime hoy) {
  final a = DateTime(d.year, d.month, d.day);
  final h = DateTime(hoy.year, hoy.month, hoy.day);
  final dm = '${d.day} ${_meses[d.month]}';
  final t = a == h
      ? 'hoy · $dm'
      : a == h.subtract(const Duration(days: 1))
          ? 'ayer · $dm'
          : '${_dias[d.weekday]} $dm';
  return t.toUpperCase();
}
