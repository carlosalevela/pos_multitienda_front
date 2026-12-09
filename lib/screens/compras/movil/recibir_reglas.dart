// lib/screens/compras/movil/recibir_reglas.dart
//
// Reglas de Recibir mercancía (sin pantalla: se prueban solas). La orden y
// la comparación con la factura llegan del servidor como mapas.
//
// Pasos: ① factura PDF ② lo que llegó ③ precios y ganancia ④ bodega o
// tiendas ⑤ confirmar.

import 'compras_reglas.dart';

/// En el reparto, la bodega central va con esta clave (el servidor la crea
/// si la empresa aún no tiene).
const claveBodega = 'bodega';
const nombreBodega = 'Bodega central';

class Destino {
  final String clave;
  final String nombre;
  final bool bodega;
  const Destino(this.clave, this.nombre, {this.bodega = false});
}

/// Un producto de la orden al recibir.
class LineaRecibo {
  final Map<String, dynamic> detalle;
  final double pendiente;
  final double costoOrden;
  double cantidad;
  double costo;
  double venta;
  double? mayoreo;

  /// Si llegó menos: true = lo que falta ya no llega (la orden se ajusta).
  bool noLlega = false;
  Map<String, double> reparto = {};

  LineaRecibo(this.detalle, {required this.pendiente, required this.costoOrden,
      required this.cantidad, required this.costo, required this.venta, this.mayoreo});

  String get id => '${detalle['id']}';
  String get nombre => nombreProducto(detalle);
  bool get nuevo => detalle['producto'] == null;

  /// Costo y precio que tenía el producto antes de esta compra (0 si es nuevo).
  double get costoAnterior => numDe(detalle['producto_precio_compra']);
  double get ventaAnterior => numDe(detalle['producto_precio_venta']);

  bool get llego => cantidad > 0;
  double get falta => pendiente - cantidad;
  bool get cuadra => cantidad == pendiente && costo == costoOrden;
  double get repartido => reparto.values.fold(0.0, (a, b) => a + b);
  double get ganancia => margen(costo, venta);
}

double pendienteDe(Map d) {
  if (d.containsKey('pendiente')) return numDe(d['pendiente']);
  final p = numDe(d['cantidad']) - numDe(d['cantidad_recibida']);
  return p < 0 ? 0 : p;
}

/// Precio que deja [pct] % de ganancia sobre el costo, en cientos de pesos.
double precioConGanancia(double costo, double pct) =>
    costo <= 0 ? 0 : ((costo * (1 + pct / 100)) / 100).roundToDouble() * 100;

/// Lo que falta por recibir de cada producto, con el precio que tenía (o
/// el de la orden, o costo + 30 %).
List<LineaRecibo> lineasDeOrden(Map orden) {
  final out = <LineaRecibo>[];
  for (final raw in (orden['detalles'] as List? ?? const [])) {
    final d = Map<String, dynamic>.from(raw as Map);
    final pend = pendienteDe(d);
    if (pend <= 0) continue;
    final costo = numDe(d['precio_unitario']);
    final antes = numDe(d['producto_precio_venta']);
    final venta = antes > 0
        ? antes
        : numDe(d['precio_venta']) > 0 ? numDe(d['precio_venta']) : precioConGanancia(costo, 30);
    final may = numDe(d['producto_precio_mayoreo']);
    final l = LineaRecibo(d, pendiente: pend, costoOrden: costo,
        cantidad: pend, costo: costo, venta: venta, mayoreo: may > 0 ? may : null);
    l.reparto = repartoOrden(orden, d, pend);
    out.add(l);
  }
  return out;
}

/// Las tiendas a las que va la orden, y la bodega central de última.
List<Destino> destinosDe(Map orden) {
  final vistos = <String>{};
  final out = <Destino>[];
  void add(String clave, String nombre, {bool bodega = false}) {
    if (vistos.add(clave)) out.add(Destino(clave, nombre, bodega: bodega));
  }
  final t = orden['tienda'];
  String? nombreB;
  if (t != null && orden['tienda_es_bodega'] == true) {
    nombreB = '${orden['tienda_nombre'] ?? nombreBodega}';
  } else if (t != null) {
    add('$t', '${orden['tienda_nombre'] ?? 'Tienda'}');
  }
  final dists = <Map>[
    for (final d in (orden['detalles'] as List? ?? const []))
      for (final r in ((d as Map)['distribuciones'] as List? ?? const [])) r as Map,
  ]..sort((a, b) => numDe(a['tienda']).compareTo(numDe(b['tienda'])));
  for (final r in dists) {
    if (r['es_bodega'] == true) {
      nombreB = '${r['tienda_nombre'] ?? nombreBodega}';
      continue;
    }
    add('${r['tienda']}', '${r['tienda_nombre'] ?? 'Tienda'}');
  }
  add(claveBodega, nombreB ?? nombreBodega, bodega: true);
  return out;
}

String _clave(Map r) => r['es_bodega'] == true ? claveBodega : '${r['tienda']}';

/// El reparto de la orden para [cantidad]. Si llegó menos de lo que falta,
/// se quita primero de la bodega y luego de la última tienda; si llegó más,
/// lo de más va a la primera tienda. Igual que el servidor.
Map<String, double> repartoOrden(Map orden, Map d, double cantidad) {
  if (cantidad <= 0) return {};
  final dists = [for (final r in (d['distribuciones'] as List? ?? const [])) r as Map];
  if (dists.isEmpty) {
    final t = orden['tienda'];
    if (t == null) return {};
    return {orden['tienda_es_bodega'] == true ? claveBodega : '$t': cantidad};
  }
  final falta = <String, double>{};
  final orden_ = <String>[];
  dists.sort((a, b) => numDe(a['tienda']).compareTo(numDe(b['tienda'])));
  for (final r in dists) {
    final k = _clave(r);
    final f = numDe(r['cantidad']) - numDe(r['cantidad_recibida']);
    falta[k] = (falta[k] ?? 0) + (f > 0 ? f : 0);
    if (!orden_.contains(k)) orden_.add(k);
  }
  var sobra = falta.values.fold(0.0, (a, b) => a + b) - cantidad;
  if (sobra > 0) {
    final quitar = [
      if (falta.containsKey(claveBodega)) claveBodega,
      ...orden_.where((k) => k != claveBodega).toList().reversed,
    ];
    for (final k in quitar) {
      final q = falta[k]! < sobra ? falta[k]! : sobra;
      falta[k] = falta[k]! - q;
      sobra -= q;
      if (sobra <= 0) break;
    }
  } else if (sobra < 0) {
    final primera = orden_.firstWhere((k) => k != claveBodega, orElse: () => orden_.first);
    falta[primera] = falta[primera]! - sobra;
  }
  return {for (final e in falta.entries) if (e.value > 0) e.key: e.value};
}

// ── ① Factura ────────────────────────────────────────────────

class ResumenFactura {
  final int iguales;
  final List<String> diferencias;
  final double? total;
  const ResumenFactura(this.iguales, this.diferencias, this.total);
}

/// Pone en cada línea lo que dice la factura (cantidad y costo) y resume
/// qué cuadra con la orden.
ResumenFactura aplicarFactura(Map orden, List<LineaRecibo> lineas, Map comp) {
  var iguales = 0;
  final dif = <String>[];
  for (final c in (comp['comparacion'] as List? ?? const [])) {
    final m = c as Map;
    final l = lineas.where((x) => x.id == '${m['detalle_id']}').firstOrNull;
    if (l == null) continue;
    final cant = numDe(m['cantidad']);
    final costo = numDe(m['costo']);
    if (cant > 0) {
      l.cantidad = cant;
      l.reparto = repartoOrden(orden, l.detalle, cant);
    }
    if (costo > 0) l.costo = costo;
    if (l.cuadra) {
      iguales++;
    } else {
      dif.add(textoDiferencia(l));
    }
  }
  final total = comp['total_factura'];
  return ResumenFactura(iguales, dif, total == null ? null : numDe(total));
}

String _unid(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1).replaceAll('.', ',');

String _pesos(double v) => '\$${v.round().toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.')}';

/// "Collar perla x3 cuesta $9.000 (la orden decía $8.500)", "Pulsera tejida: llegan 30 de 36".
String textoDiferencia(LineaRecibo l) {
  final partes = <String>[];
  if (l.costo != l.costoOrden) {
    partes.add('cuesta ${_pesos(l.costo)} (la orden decía ${_pesos(l.costoOrden)})');
  }
  if (l.cantidad != l.pendiente) {
    partes.add('llegan ${_unid(l.cantidad)} de ${_unid(l.pendiente)}');
  }
  return '${l.nombre}: ${partes.join(' y ')}';
}

// ── ② Lo que llegó ───────────────────────────────────────────

/// La etiqueta de lo distinto: "Subió el costo", "Faltan 6", ...
String? etiquetaDiferencia(LineaRecibo l) {
  if (l.cantidad < l.pendiente) return l.cantidad == 0 ? 'No llegó' : 'Faltan ${_unid(l.falta)}';
  if (l.cantidad > l.pendiente) return 'Llegaron ${_unid(-l.falta)} de más';
  if (l.costo > l.costoOrden) return 'Subió el costo';
  if (l.costo < l.costoOrden) return 'Bajó el costo';
  return null;
}

/// Al cambiar cuánto llegó, el reparto vuelve al de la orden.
void cambiarCantidad(Map orden, LineaRecibo l, double cantidad) {
  l.cantidad = cantidad < 0 ? 0 : cantidad;
  l.reparto = repartoOrden(orden, l.detalle, l.cantidad);
  if (l.cantidad >= l.pendiente) l.noLlega = false;
}

/// Lo que se puede pasar del paso ②: null si todo bien.
String? errorLlego(List<LineaRecibo> lineas) {
  for (final l in lineas) {
    if (l.llego && l.costo <= 0) return 'Escribe el costo de ${l.nombre}.';
  }
  if (!lineas.any((l) => l.llego) && !lineas.any((l) => l.noLlega)) {
    return 'No llegó nada: escribe cuántas unidades llegaron.';
  }
  return null;
}

// ── ③ Precios ────────────────────────────────────────────────

/// Si subió el costo: (lo que ganaba antes en %, el precio para ganar lo
/// mismo). null si no subió o no hay precio anterior.
(double, double)? costoSubio(LineaRecibo l) {
  final antes = l.costoAnterior;
  if (antes <= 0 || l.costo <= antes || l.ventaAnterior <= 0) return null;
  final pct = margen(antes, l.ventaAnterior);
  final precio = precioConGanancia(l.costo, pct);
  if (precio <= l.venta) return null;
  return (pct, precio);
}

void gananciaATodos(List<LineaRecibo> lineas, double pct) {
  for (final l in lineas) {
    if (l.llego) l.venta = precioConGanancia(l.costo, pct);
  }
}

String? errorPrecios(List<LineaRecibo> lineas) {
  for (final l in lineas.where((l) => l.llego)) {
    if (l.venta <= 0) return 'Escribe el precio de venta de ${l.nombre}.';
  }
  return null;
}

// ── ④ Repartir ───────────────────────────────────────────────

void todoABodega(List<LineaRecibo> lineas) {
  for (final l in lineas) {
    l.reparto = l.llego ? {claveBodega: l.cantidad} : {};
  }
}

void comoEnLaOrden(Map orden, List<LineaRecibo> lineas) {
  for (final l in lineas) {
    l.reparto = repartoOrden(orden, l.detalle, l.cantidad);
  }
}

/// "Faltan 2 por repartir" / "Sobran 3" / null si cuadra.
String? textoReparto(LineaRecibo l) {
  final d = l.cantidad - l.repartido;
  if (d == 0) return null;
  return d > 0 ? 'Faltan ${_unid(d)} por repartir' : 'Sobran ${_unid(-d)}';
}

String? errorReparto(List<LineaRecibo> lineas) {
  for (final l in lineas.where((l) => l.llego)) {
    final t = textoReparto(l);
    if (t != null) return '${l.nombre}: ${t.toLowerCase()}.';
  }
  return null;
}

Map<String, double> totalesPorDestino(List<LineaRecibo> lineas) {
  final m = <String, double>{};
  for (final l in lineas) {
    for (final e in l.reparto.entries) {
      m[e.key] = (m[e.key] ?? 0) + e.value;
    }
  }
  return m;
}

// ── ⑤ Confirmar ──────────────────────────────────────────────

class Totales {
  final double unidades, pagas, vendes;
  const Totales(this.unidades, this.pagas, this.vendes);
  double get ganas => vendes - pagas;
  double get pct => margen(pagas, vendes);
}

Totales totales(List<LineaRecibo> lineas) {
  var u = 0.0, p = 0.0, v = 0.0;
  for (final l in lineas) {
    u += l.cantidad;
    p += l.cantidad * l.costo;
    v += l.cantidad * l.venta;
  }
  return Totales(u, p, v);
}

/// El cuerpo para POST recibir/.
Map<String, dynamic> cuerpoRecibir(List<LineaRecibo> lineas, {bool manejaMayoreo = false,
    Map<String, dynamic>? pago}) => {
      'lineas': {
        for (final l in lineas)
          l.id: {
            'cantidad': l.cantidad,
            'costo': l.costo,
            if (l.llego) 'precio_venta': l.venta,
            if (l.llego && manejaMayoreo && (l.mayoreo ?? 0) > 0) 'precio_mayoreo': l.mayoreo,
            'faltante': l.noLlega ? 'no_llega' : 'despues',
            if (l.llego) 'reparto': l.reparto,
          },
      },
      ...?pago,
    };
