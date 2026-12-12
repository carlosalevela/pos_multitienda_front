// lib/screens/compras/pc/ordenes_reglas.dart
//
// Pestaña Órdenes (computador): filtros, buscador, números de arriba y cómo
// se describe cada orden (a dónde va, cómo se paga, cuánto llegó). Todo sale
// de la lista `GET compras/`, que ya trae detalles y reparto.

enum FiltroOrden { porRecibir, parcial, recibidas, canceladas, todas }

const nombresFiltro = {
  FiltroOrden.porRecibir: 'Por recibir',
  FiltroOrden.parcial: 'Llegó una parte',
  FiltroOrden.recibidas: 'Recibidas',
  FiltroOrden.canceladas: 'Canceladas',
  FiltroOrden.todas: 'Todas',
};

/// Una orden sin recibir de más de estos días se marca para no olvidarla.
const diasOlvidada = 15;

double _n(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

DateTime? fechaDe(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();

DateTime _dia(DateTime d) => DateTime(d.year, d.month, d.day);

List<Map<String, dynamic>> detallesDe(Map<String, dynamic> o) =>
    [for (final d in (o['detalles'] as List? ?? const [])) Map<String, dynamic>.from(d as Map)];

bool cumpleFiltro(Map<String, dynamic> o, FiltroOrden f) => switch (f) {
      FiltroOrden.porRecibir => o['estado'] == 'pendiente',
      FiltroOrden.parcial => o['estado'] == 'parcial',
      FiltroOrden.recibidas => o['estado'] == 'recibida',
      FiltroOrden.canceladas => o['estado'] == 'cancelada',
      FiltroOrden.todas => true,
    };

String _sinTildes(String s) {
  const a = 'áéíóúüñ', b = 'aeiouun';
  final t = s.toLowerCase();
  final buf = StringBuffer();
  for (final c in t.split('')) {
    final i = a.indexOf(c);
    buf.write(i >= 0 ? b[i] : c);
  }
  return buf.toString();
}

/// Busca por proveedor, número de orden o nombre / código de un producto.
bool cumpleBusqueda(Map<String, dynamic> o, String q) {
  final t = _sinTildes(q.trim());
  if (t.isEmpty) return true;
  final textos = [
    '${o['numero_orden'] ?? ''}',
    '${o['proveedor_nombre'] ?? ''}',
    for (final d in detallesDe(o)) ...['${d['producto_nombre'] ?? d['nombre_libre'] ?? ''}', '${d['codigo_proveedor'] ?? ''}'],
  ];
  return textos.any((x) => _sinTildes(x).contains(t));
}

List<Map<String, dynamic>> ordenesFiltradas(List<Map<String, dynamic>> todas, FiltroOrden f, String q) =>
    todas.where((o) => cumpleFiltro(o, f) && cumpleBusqueda(o, q)).toList();

Map<FiltroOrden, int> conteos(List<Map<String, dynamic>> todas) =>
    {for (final f in FiltroOrden.values) f: todas.where((o) => cumpleFiltro(o, f)).length};

({double pedidas, double llegaron}) unidadesDe(Map<String, dynamic> o) {
  var p = 0.0, r = 0.0;
  for (final d in detallesDe(o)) {
    p += _n(d['cantidad']);
    r += _n(d['cantidad_recibida']);
  }
  return (pedidas: p, llegaron: r);
}

/// A dónde va: la tienda de la orden, o las del reparto, o «se decide al recibir».
String vaA(Map<String, dynamic> o) {
  if (o['tienda_nombre'] != null) return '${o['tienda_nombre']}';
  final nombres = <String>[];
  for (final d in detallesDe(o)) {
    for (final r in (d['distribuciones'] as List? ?? const [])) {
      final n = '${(r as Map)['tienda_nombre'] ?? ''}';
      if (n.isNotEmpty && !nombres.contains(n)) nombres.add(n);
    }
  }
  if (nombres.isEmpty) return 'Se decide al recibir';
  return nombres.map((n) => n.replaceFirst(RegExp(r'^Tienda ', caseSensitive: false), '')).join(' · ');
}

const _meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
String fechaCorta(DateTime d, {bool anio = false}) => '${d.day} ${_meses[d.month - 1]}${anio ? ' ${d.year}' : ''}';

/// (título, detalle) de cómo se paga.
(String, String) comoSePaga(Map<String, dynamic> o) {
  final estado = o['estado'];
  if (o['a_credito'] == true) {
    if (o['pagado'] == true) return ('A crédito', 'pagada');
    final v = fechaDe(o['fecha_vencimiento']);
    return ('A crédito', v == null ? 'sin fecha' : 'vence ${fechaCorta(v)}');
  }
  return (
    'De contado',
    switch (estado) {
      'pendiente' => 'se paga al recibir',
      'parcial' => 'pagado lo que llegó',
      'cancelada' => 'no se pagó',
      _ => 'pagada al recibir',
    }
  );
}

/// Días desde que se pidió, si sigue sin recibir hace mucho; si no, null.
int? diasSinRecibir(Map<String, dynamic> o, DateTime hoy) {
  if (o['estado'] != 'pendiente') return null;
  final f = fechaDe(o['fecha_orden']);
  if (f == null) return null;
  final d = _dia(hoy).difference(_dia(f)).inDays;
  return d > diasOlvidada ? d : null;
}

bool _vencida(Map<String, dynamic> o, DateTime hoy) {
  final v = fechaDe(o['fecha_vencimiento']);
  return v != null && _dia(v).isBefore(_dia(hoy));
}

/// A crédito, recibida y sin pagar: lo que se debe.
bool esDeuda(Map<String, dynamic> o) => o['a_credito'] == true && o['pagado'] != true && o['estado'] == 'recibida';

({
  int porRecibir, double porRecibirPlata,
  int parcial, double faltan,
  double recibidoMes, int recibidasMes, int proveedoresMes,
  double debes, int vencidas,
}) numerosOrdenes(List<Map<String, dynamic>> todas, DateTime hoy) {
  var pr = 0, par = 0, rm = 0, venc = 0;
  var prP = 0.0, falt = 0.0, recP = 0.0, debe = 0.0;
  final provMes = <Object?>{};
  for (final o in todas) {
    final e = o['estado'];
    if (e == 'pendiente') {
      pr++;
      prP += _n(o['total']);
    }
    if (e == 'parcial') {
      par++;
      final u = unidadesDe(o);
      falt += u.pedidas - u.llegaron;
    }
    final fr = fechaDe(o['fecha_recepcion']);
    if ((e == 'recibida' || e == 'parcial') && fr != null && fr.year == hoy.year && fr.month == hoy.month) {
      rm++;
      provMes.add(o['proveedor']);
      for (final d in detallesDe(o)) {
        recP += _n(d['cantidad_recibida']) * _n(d['precio_unitario']);
      }
    }
    if (esDeuda(o)) {
      debe += _n(o['total']);
      if (_vencida(o, hoy)) venc++;
    }
  }
  return (
    porRecibir: pr, porRecibirPlata: prP,
    parcial: par, faltan: falt,
    recibidoMes: recP, recibidasMes: rm, proveedoresMes: provMes.length,
    debes: debe, vencidas: venc,
  );
}

/// Vencidas que se deben, para el aviso en la pestaña Cuentas por pagar.
int vencidasPorPagar(List<Map<String, dynamic>> todas, DateTime hoy) =>
    todas.where((o) => esDeuda(o) && _vencida(o, hoy)).length;
