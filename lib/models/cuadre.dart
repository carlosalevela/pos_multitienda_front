// lib/models/cuadre.dart
//
// Cuadre de inventario contra ventas: lo que devuelve
// GET /productos/inventario/cuadre/ y los formatos que usan la pantalla
// y el PDF de resumen.

double _n(Object? v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
double? _nn(Object? v) => v == null ? null : _n(v);
int _i(Object? v) => _n(v).round();
DateTime? _fecha(Object? v) {
  if (v == null) return null;
  try {
    return DateTime.parse(v.toString()).toLocal();
  } catch (_) {
    return null;
  }
}

/// Un producto: el stock que debería haber contra el que hay.
class CuadreProducto {
  final int     id;
  final String  nombre;
  final String  codigo;
  final double  costo;
  /// null si no tiene stock inicial registrado.
  final double? habia;
  final double  entro;
  /// Positivo: unidades que salieron por ventas (menos las anuladas).
  final double  vendido;
  final double  otrasSalidas;
  /// Con signo: lo que sumaron o restaron averías y ajustes.
  final double  ajustes;
  final double? deberia;
  final double  hay;
  /// hay − debería. Negativo: faltan. null: sin stock inicial.
  final double? diferencia;
  /// diferencia × costo.
  final double? valor;
  final bool    sinStockInicial;
  /// Unidades vendidas en el período que no salieron del inventario.
  final double  ventasSinDescontar;

  const CuadreProducto({
    required this.id,
    required this.nombre,
    this.codigo = '',
    this.costo = 0,
    this.habia,
    this.entro = 0,
    this.vendido = 0,
    this.otrasSalidas = 0,
    this.ajustes = 0,
    this.deberia,
    this.hay = 0,
    this.diferencia,
    this.valor,
    this.sinStockInicial = false,
    this.ventasSinDescontar = 0,
  });

  bool get falta  => (diferencia ?? 0) < 0;
  bool get sobra  => (diferencia ?? 0) > 0;
  bool get cuadra => diferencia == 0;

  factory CuadreProducto.fromJson(Map<String, dynamic> j) => CuadreProducto(
        id: _i(j['producto_id']),
        nombre: (j['nombre'] ?? 'Producto').toString(),
        codigo: (j['codigo'] ?? '').toString(),
        costo: _n(j['costo']),
        habia: _nn(j['habia']),
        entro: _n(j['entro']),
        vendido: _n(j['vendido']),
        otrasSalidas: _n(j['otras_salidas']),
        ajustes: _n(j['ajustes']),
        deberia: _nn(j['deberia']),
        hay: _n(j['hay']),
        diferencia: _nn(j['diferencia']),
        valor: _nn(j['valor']),
        sinStockInicial: j['sin_stock_inicial'] == true,
        ventasSinDescontar: _n(j['ventas_sin_descontar']),
      );
}

/// Una factura en la que lo facturado no coincide con lo que salió.
class CuadreVenta {
  final int       ventaId;
  final String    factura;
  final DateTime? fecha;
  final bool      anulada;
  final int       productoId;
  final String    producto;
  final double    facturado;
  final double    salio;
  /// facturado − salió. Positivo: se vendió y no se descontó.
  final double    diferencia;

  const CuadreVenta({
    required this.ventaId,
    required this.factura,
    required this.productoId,
    required this.producto,
    this.fecha,
    this.anulada = false,
    this.facturado = 0,
    this.salio = 0,
    this.diferencia = 0,
  });

  String get nota => anulada && diferencia < 0
      ? 'Anulada y no volvió al inventario'
      : diferencia > 0
          ? 'Se vendió y no se descontó'
          : 'Salió más de lo facturado';

  factory CuadreVenta.fromJson(Map<String, dynamic> j) => CuadreVenta(
        ventaId: _i(j['venta_id']),
        factura: (j['factura'] ?? '').toString(),
        fecha: _fecha(j['fecha']),
        anulada: j['anulada'] == true,
        productoId: _i(j['producto_id']),
        producto: (j['producto'] ?? 'Producto').toString(),
        facturado: _n(j['facturado']),
        salio: _n(j['salio']),
        diferencia: _n(j['diferencia']),
      );
}

/// Un movimiento que vale la pena mirar.
class CuadreRevisar {
  final DateTime? fecha;
  final int       productoId;
  final String    producto;
  final String    tipo;
  final String    detalle;
  final String    empleado;
  final String    observacion;

  const CuadreRevisar({
    required this.productoId,
    required this.producto,
    required this.tipo,
    this.fecha,
    this.detalle = '',
    this.empleado = '',
    this.observacion = '',
  });

  factory CuadreRevisar.fromJson(Map<String, dynamic> j) => CuadreRevisar(
        fecha: _fecha(j['fecha']),
        productoId: _i(j['producto_id']),
        producto: (j['producto'] ?? 'Producto').toString(),
        tipo: (j['tipo'] ?? '').toString(),
        detalle: (j['detalle'] ?? '').toString(),
        empleado: (j['empleado'] ?? '').toString(),
        observacion: (j['observacion'] ?? '').toString(),
      );
}

class CuadreResumen {
  final int    productos;
  final int    cuadran;
  final int    faltan;
  final int    sobran;
  final int    sinStockInicial;
  final double unidadesFaltantes;
  final double faltanteCosto;
  final int    ventasSinCuadrar;
  final double unidadesSinDescontar;
  final int    movimientosRevisar;

  const CuadreResumen({
    this.productos = 0,
    this.cuadran = 0,
    this.faltan = 0,
    this.sobran = 0,
    this.sinStockInicial = 0,
    this.unidadesFaltantes = 0,
    this.faltanteCosto = 0,
    this.ventasSinCuadrar = 0,
    this.unidadesSinDescontar = 0,
    this.movimientosRevisar = 0,
  });

  factory CuadreResumen.fromJson(Map<String, dynamic> j) => CuadreResumen(
        productos: _i(j['productos']),
        cuadran: _i(j['cuadran']),
        faltan: _i(j['faltan']),
        sobran: _i(j['sobran']),
        sinStockInicial: _i(j['sin_stock_inicial']),
        unidadesFaltantes: _n(j['unidades_faltantes']),
        faltanteCosto: _n(j['faltante_costo']),
        ventasSinCuadrar: _i(j['ventas_sin_cuadrar']),
        unidadesSinDescontar: _n(j['unidades_sin_descontar']),
        movimientosRevisar: _i(j['movimientos_revisar']),
      );
}

class CuadreDatos {
  final int      tiendaId;
  final String   tienda;
  final DateTime desde;
  final DateTime hasta;
  final CuadreResumen        resumen;
  final List<CuadreProducto> productos;
  final List<CuadreVenta>    ventas;
  final List<CuadreRevisar>  revisar;

  const CuadreDatos({
    required this.tiendaId,
    required this.tienda,
    required this.desde,
    required this.hasta,
    this.resumen = const CuadreResumen(),
    this.productos = const [],
    this.ventas = const [],
    this.revisar = const [],
  });

  /// Los que faltan, sobran o no tienen stock inicial (en ese orden, como
  /// los manda el servidor).
  List<CuadreProducto> get noCuadran =>
      productos.where((p) => !p.cuadra).toList();
  List<CuadreProducto> get cuadranLista =>
      productos.where((p) => p.cuadra).toList();

  CuadreProducto? producto(int id) {
    for (final p in productos) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Ventas que no cuadran, agrupadas por producto.
  List<VentasDeProducto> get ventasPorProducto {
    final grupos = <int, List<CuadreVenta>>{};
    for (final v in ventas) {
      grupos.putIfAbsent(v.productoId, () => []).add(v);
    }
    final lista = grupos.values.map((vs) => VentasDeProducto(vs)).toList()
      ..sort((a, b) => b.diferencia.abs().compareTo(a.diferencia.abs()));
    return lista;
  }

  factory CuadreDatos.fromJson(Map<String, dynamic> j) {
    List<Map<String, dynamic>> l(Object? v) => (v as List? ?? const [])
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
    final hoy = DateTime.now();
    return CuadreDatos(
      tiendaId: _i(j['tienda_id']),
      tienda: (j['tienda'] ?? 'Tienda').toString(),
      desde: DateTime.tryParse('${j['desde']}') ?? hoy,
      hasta: DateTime.tryParse('${j['hasta']}') ?? hoy,
      resumen: CuadreResumen.fromJson(
          j['resumen'] is Map ? Map<String, dynamic>.from(j['resumen']) : const {}),
      productos: l(j['productos']).map(CuadreProducto.fromJson).toList(),
      ventas: l(j['ventas']).map(CuadreVenta.fromJson).toList(),
      revisar: l(j['revisar']).map(CuadreRevisar.fromJson).toList(),
    );
  }
}

class VentasDeProducto {
  final List<CuadreVenta> ventas;
  const VentasDeProducto(this.ventas);

  int    get productoId => ventas.first.productoId;
  String get producto   => ventas.first.producto;
  double get facturado  => ventas.fold(0, (s, v) => s + v.facturado);
  double get salio      => ventas.fold(0, (s, v) => s + v.salio);
  double get diferencia => ventas.fold(0, (s, v) => s + v.diferencia);
  List<String> get facturas => ventas.map((v) => v.factura).toSet().toList();
}

// ── Período ───────────────────────────────────────────────────

enum PeriodoCuadre { hoy, semana, mes, fecha }

/// Primer día del período. "Esta semana" empieza el lunes, como en el
/// servidor.
DateTime inicioPeriodoCuadre(PeriodoCuadre p, DateTime hoy, {DateTime? fecha}) {
  final d = DateTime(hoy.year, hoy.month, hoy.day);
  return switch (p) {
    PeriodoCuadre.hoy    => d,
    PeriodoCuadre.semana => d.subtract(Duration(days: d.weekday - 1)),
    PeriodoCuadre.mes    => DateTime(d.year, d.month, 1),
    PeriodoCuadre.fecha  => fecha == null
        ? d.subtract(Duration(days: d.weekday - 1))
        : DateTime(fecha.year, fecha.month, fecha.day),
  };
}

/// 2026-12-03
String fechaIsoCuadre(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

// ── Formatos ──────────────────────────────────────────────────

const _meses = ['', 'ene', 'feb', 'mar', 'abr', 'may', 'jun',
                'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

/// "27 nov"
String diaCuadre(DateTime d) => '${d.day} ${_meses[d.month]}';

/// "27 nov al 3 dic" · "3 dic" si es el mismo día.
String rangoCuadre(DateTime desde, DateTime hasta) {
  final a = DateTime(desde.year, desde.month, desde.day);
  final b = DateTime(hasta.year, hasta.month, hasta.day);
  if (a == b) return diaCuadre(a);
  final fin = a.year == b.year ? diaCuadre(b) : '${diaCuadre(b)} ${b.year}';
  final ini = a.year == b.year ? diaCuadre(a) : '${diaCuadre(a)} ${a.year}';
  return '$ini al $fin';
}

String periodoTextoCuadre(PeriodoCuadre p, DateTime desde) => switch (p) {
      PeriodoCuadre.hoy    => 'Hoy',
      PeriodoCuadre.semana => 'Esta semana',
      PeriodoCuadre.mes    => 'Este mes',
      PeriodoCuadre.fecha  => 'Desde el ${diaCuadre(desde)}',
    };

/// 1234.5 → "1.235"
String milesCuadre(double v) => v
    .abs()
    .round()
    .toString()
    .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.');

/// "$62.000" · "−$26.000"
String plataCuadre(double v) => '${v < 0 ? '−' : ''}\$${milesCuadre(v)}';

/// Unidades: "4", "1.5".
String undCuadre(double v) {
  final a = v.abs();
  final t = a == a.roundToDouble() ? a.toInt().toString() : a.toStringAsFixed(1);
  return v < 0 ? '−$t' : t;
}

/// Con signo siempre: "+24", "−31", "0".
String conSignoCuadre(double v) =>
    v > 0 ? '+${undCuadre(v)}' : undCuadre(v);
