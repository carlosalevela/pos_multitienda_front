// lib/screens/compras/pc/recibir_pasos_reglas.dart
//
// Reglas de Recibir en el computador, en 5 pasos (sin pantalla: se prueban
// solas). Usan las de siempre (movil/recibir_reglas.dart) y les suman lo
// que trae GET compras/<id>/revisar/: el barrido de productos (ya lo
// tienes / se parece / nuevo), la categoría sugerida, los precios de hoy,
// lo que hay en cada tienda y si se pide precio por mayor.
//
// ① Lo que llegó ② Productos ③ Precios ④ A dónde va ⑤ Confirmar

import '../movil/compras_reglas.dart';
import '../movil/recibir_reglas.dart';

enum Paso { llego, productos, precios, destino, confirmar }

const nombresPaso = {
  Paso.llego: 'Lo que llegó',
  Paso.productos: 'Productos',
  Paso.precios: 'Precios',
  Paso.destino: 'A dónde va',
  Paso.confirmar: 'Confirmar',
};

/// Qué se decidió con un producto que no estaba ligado a uno nuestro.
enum Eleccion { pendiente, unir, nuevo }

/// Un producto de la orden con lo del barrido.
class LineaPaso {
  final LineaRecibo r;
  final Map<String, dynamic> barrido;

  /// «tienes» (por la orden o la libreta), «parecido» o «nuevo».
  final String estado;
  Eleccion eleccion;

  /// El producto nuestro al que se une (de los parecidos o el que ya tenía).
  Map<String, dynamic>? unirA;
  String nombre;
  int? categoriaId;
  String? categoriaNueva;

  LineaPaso(this.r, this.barrido)
      : estado = '${barrido['estado'] ?? 'nuevo'}',
        eleccion = barrido['estado'] == 'nuevo' ? Eleccion.nuevo : Eleccion.pendiente,
        nombre = '${barrido['nombre'] ?? r.nombre}' {
    if (estado == 'tienes') {
      eleccion = Eleccion.unir;
      unirA = _mapa(barrido['producto']);
    }
    final sug = barrido['categoria_sugerida'];
    categoriaId = sug is Map ? (sug['id'] as num?)?.toInt() : null;
    categoriaId ??= (barrido['categoria_id'] as num?)?.toInt();
  }

  String get id => r.id;
  String get codigoProveedor => '${barrido['codigo_proveedor'] ?? barrido['codigo'] ?? ''}';
  List<Map<String, dynamic>> get parecidos =>
      [for (final p in (barrido['parecidos'] as List? ?? const [])) Map<String, dynamic>.from(p as Map)];
  Map<String, dynamic>? get sugerida => _mapa(barrido['categoria_sugerida']);

  /// Lo reconoció la libreta del proveedor (no se pregunta).
  bool get porLibreta => barrido['por'] == 'libreta';

  /// Se crea un producto nuevo (y un código propio) al confirmar.
  bool get esNuevo => eleccion == Eleccion.nuevo;
  bool get decidido => eleccion != Eleccion.pendiente;

  /// El producto nuestro con el que queda (null si es nuevo).
  Map<String, dynamic>? get producto => eleccion == Eleccion.unir ? unirA : null;

  double get ventaHoy => numDe(producto?['precio_venta']);
  double get costoHoy => numDe(producto?['precio_compra']);
  double? get mayoreoHoy {
    final m = numDe(producto?['precio_mayoreo']);
    return m > 0 ? m : null;
  }

  /// {tiendaId: unidades} de hoy (vacío si es nuevo).
  Map<String, double> get existencias => {
        for (final e in ((producto?['existencias'] as Map?) ?? const {}).entries) '${e.key}': numDe(e.value),
      };
}

Map<String, dynamic>? _mapa(Object? v) => v is Map ? Map<String, dynamic>.from(v) : null;

/// Todo lo de una recepción. [orden] es la de `GET compras/<id>/` (para el
/// reparto de la orden) y [revision] la de `GET compras/<id>/revisar/`.
class Recepcion {
  final Map orden;
  final Map revision;
  final List<LineaPaso> lineas;

  Recepcion._(this.orden, this.revision, this.lineas);

  factory Recepcion(Map orden, Map revision) {
    final porDetalle = {
      for (final b in (revision['lineas'] as List? ?? const [])) '${(b as Map)['detalle_id']}': Map<String, dynamic>.from(b),
    };
    final out = <LineaPaso>[];
    for (final l in lineasDeOrden(orden)) {
      final b = porDetalle[l.id];
      if (b == null) continue;
      final p = LineaPaso(l, b);
      // Sin reparto en la orden: si no tocas nada, va a la bodega.
      if (l.reparto.isEmpty && l.llego) l.reparto = {claveBodega: l.cantidad};
      _precioInicial(p);
      out.add(p);
    }
    return Recepcion._(orden, revision, out);
  }

  bool get mayoreo => (revision['mayoreo'] as Map?)?['activo'] == true;
  int? get mayoreoDesde => ((revision['mayoreo'] as Map?)?['desde'] as num?)?.toInt();
  bool get aCredito => revision['a_credito'] == true || orden['a_credito'] == true;

  /// Tiendas y bodega. La bodega va con la clave «bodega» si todavía no existe.
  List<Destino> get destinos => [
        for (final d in (revision['destinos'] as List? ?? const []))
          Destino((d as Map)['es_bodega'] == true ? claveBodega : '${d['id']}', '${d['nombre']}',
              bodega: d['es_bodega'] == true),
      ];

  /// El id de verdad de la bodega (para leer sus existencias), si ya existe.
  String? get idBodega {
    for (final d in (revision['destinos'] as List? ?? const [])) {
      if ((d as Map)['es_bodega'] == true && '${d['id']}' != claveBodega) return '${d['id']}';
    }
    return null;
  }

  List<Map<String, dynamic>> get categorias =>
      [for (final c in (revision['categorias'] as List? ?? const [])) Map<String, dynamic>.from(c as Map)];

  String nombreCategoria(LineaPaso p) {
    if (p.categoriaNueva != null && p.categoriaNueva!.trim().isNotEmpty) return p.categoriaNueva!.trim();
    for (final c in categorias) {
      if (c['id'] == p.categoriaId) return '${c['nombre']}';
    }
    return 'Sin categoría';
  }

  Iterable<LineaPaso> get llegaron => lineas.where((p) => p.r.llego);
}

/// El precio con el que empieza: el de hoy si ya lo tienes; si no, el de la
/// orden; si no, vacío (lo escribe la persona).
void _precioInicial(LineaPaso p) {
  final r = p.r;
  if (p.producto != null) {
    r.venta = p.ventaHoy;
    r.mayoreo = p.mayoreoHoy;
  } else {
    r.venta = numDe(r.detalle['precio_venta']);
    r.mayoreo = null;
  }
}

// ── ① Lo que llegó ───────────────────────────────────────────

/// Los que llegaron incompletos y todavía no dicen si lo demás llega.
/// (Llega después es lo que queda si no se toca; se pregunta igual.)
List<LineaPaso> faltantes(Recepcion rc) => [for (final p in rc.lineas) if (p.r.cantidad < p.r.pendiente) p];

String? errorPaso1(Recepcion rc) => errorLlego([for (final p in rc.lineas) p.r]);

// ── ② Productos ──────────────────────────────────────────────

/// Unir con un producto que ya tienes: toma su precio de hoy.
void unir(LineaPaso p, Map<String, dynamic> producto) {
  p.eleccion = Eleccion.unir;
  p.unirA = producto;
  _precioInicial(p);
}

void crearNuevo(LineaPaso p) {
  p.eleccion = Eleccion.nuevo;
  p.unirA = null;
  _precioInicial(p);
}

int porDecidir(Recepcion rc) => rc.llegaron.where((p) => !p.decidido).length;

/// Cuántos códigos propios se crean al confirmar.
int codigosNuevos(Recepcion rc) => rc.llegaron.where((p) => p.esNuevo).length;

({int tienes, int parecidos, int nuevos}) conteoBarrido(Recepcion rc) => (
      tienes: rc.llegaron.where((p) => p.estado == 'tienes').length,
      parecidos: rc.llegaron.where((p) => p.estado == 'parecido').length,
      nuevos: rc.llegaron.where((p) => p.estado == 'nuevo').length,
    );

String? errorPaso2(Recepcion rc) {
  final n = porDecidir(rc);
  if (n > 0) return n == 1 ? 'Falta decidir 1 producto: ¿es el mismo o es otro?' : 'Faltan $n productos por decidir.';
  for (final p in rc.llegaron.where((p) => p.esNuevo)) {
    if (p.nombre.trim().isEmpty) return 'Escribe el nombre de un producto nuevo.';
  }
  return null;
}

// ── ③ Precios ────────────────────────────────────────────────

enum FiltroPrecio { sinPrecio, pierdes, subio, todos }

bool sinPrecio(LineaPaso p) => p.r.venta <= 0;
bool pierdes(LineaPaso p) => p.r.venta > 0 && p.r.venta < p.r.costo;

/// El costo es más alto que la última vez que se compró.
bool subioCosto(LineaPaso p) => p.costoHoy > 0 && p.r.costo > p.costoHoy;

bool cumpleFiltroPrecio(LineaPaso p, FiltroPrecio f) => switch (f) {
      FiltroPrecio.sinPrecio => sinPrecio(p),
      FiltroPrecio.pierdes => pierdes(p),
      FiltroPrecio.subio => subioCosto(p),
      FiltroPrecio.todos => true,
    };

/// Si subió el costo: (lo que ganaba antes en %, el precio para ganar lo mismo).
(double, double)? sugerenciaPrecio(LineaPaso p) {
  if (!subioCosto(p) || p.ventaHoy <= 0) return null;
  final pct = margen(p.costoHoy, p.ventaHoy);
  final precio = precioConGanancia(p.r.costo, pct);
  return precio > p.r.venta ? (pct, precio) : null;
}

/// Pone [pct] % de ganancia solo a los que no tienen precio.
int gananciaASinPrecio(Recepcion rc, double pct) {
  var n = 0;
  for (final p in rc.llegaron) {
    if (sinPrecio(p)) {
      p.r.venta = precioConGanancia(p.r.costo, pct);
      n++;
    }
  }
  return n;
}

/// Precio por mayor [pct] % menos que el normal, a los que no lo tienen.
int mayoreoMenos(Recepcion rc, double pct) {
  var n = 0;
  for (final p in rc.llegaron) {
    if (p.r.venta > 0 && (p.r.mayoreo ?? 0) <= 0) {
      p.r.mayoreo = ((p.r.venta * (1 - pct / 100)) / 100).roundToDouble() * 100;
      n++;
    }
  }
  return n;
}

String? errorPaso3(Recepcion rc) {
  final n = rc.llegaron.where(sinPrecio).length;
  if (n > 0) return n == 1 ? 'Falta 1 precio.' : 'Faltan $n precios.';
  for (final p in rc.llegaron) {
    final m = p.r.mayoreo ?? 0;
    if (rc.mayoreo && m > p.r.venta) return '${p.nombre}: el precio por mayor es más alto que el normal.';
  }
  return null;
}

// ── ④ A dónde va ─────────────────────────────────────────────

/// Pone [q] en [clave] sin pasar de lo que llegó.
void ponerEn(LineaPaso p, String clave, double q) {
  final otros = p.r.repartido - (p.r.reparto[clave] ?? 0);
  final tope = p.r.cantidad - otros;
  final v = q < 0 ? 0.0 : (q > tope ? tope : q);
  if (v == 0) {
    p.r.reparto.remove(clave);
  } else {
    p.r.reparto[clave] = v;
  }
}

/// Lo que falta repartir de esta línea se va a la bodega.
void restoABodega(LineaPaso p) {
  final falta = p.r.cantidad - p.r.repartido;
  if (falta > 0) p.r.reparto[claveBodega] = (p.r.reparto[claveBodega] ?? 0) + falta;
}

void todoA(Recepcion rc, String clave) {
  for (final p in rc.llegaron) {
    p.r.reparto = {clave: p.r.cantidad};
  }
}

/// La mitad a cada tienda (sin bodega); lo que no se puede partir, a la primera.
void mitadEntreTiendas(Recepcion rc) {
  final tiendas = [for (final d in rc.destinos) if (!d.bodega) d.clave];
  if (tiendas.isEmpty) return;
  for (final p in rc.llegaron) {
    final c = p.r.cantidad;
    final parte = (c / tiendas.length).floorToDouble();
    p.r.reparto = {for (final t in tiendas) if (parte > 0) t: parte};
    final resto = c - parte * tiendas.length;
    if (resto > 0) p.r.reparto[tiendas.first] = (p.r.reparto[tiendas.first] ?? 0) + resto;
  }
}

double sinRepartir(Recepcion rc) =>
    rc.llegaron.fold(0.0, (a, p) => a + (p.r.cantidad - p.r.repartido).clamp(0, double.infinity));

String? errorPaso4(Recepcion rc) => errorReparto([for (final p in rc.llegaron) p.r]);

// ── ⑤ Confirmar ──────────────────────────────────────────────

String? errorDe(Recepcion rc, Paso paso) => switch (paso) {
      Paso.llego => errorPaso1(rc),
      Paso.productos => errorPaso2(rc),
      Paso.precios => errorPaso3(rc),
      Paso.destino => errorPaso4(rc),
      Paso.confirmar => null,
    };

/// El primer paso con algo pendiente (para no dejar confirmar a medias).
Paso? primerPasoConError(Recepcion rc) {
  for (final p in Paso.values) {
    if (errorDe(rc, p) != null) return p;
  }
  return null;
}

/// Cambia de precio uno que ya tenías.
bool cambiaPrecio(LineaPaso p) => p.producto != null && p.ventaHoy > 0 && p.r.venta != p.ventaHoy;

/// El cuerpo para POST recibir/.
Map<String, dynamic> cuerpoPasos(Recepcion rc, {Map<String, dynamic>? pago}) {
  final base = cuerpoRecibir([for (final p in rc.lineas) p.r], manejaMayoreo: rc.mayoreo,
      pago: rc.aCredito ? null : pago);
  final lineas = base['lineas'] as Map<String, dynamic>;
  for (final p in rc.lineas) {
    final l = lineas[p.id] as Map<String, dynamic>;
    if (p.codigoProveedor.isNotEmpty) l['codigo_proveedor'] = p.codigoProveedor;
    if (p.eleccion == Eleccion.unir && p.unirA != null) {
      l['unir_a'] = p.unirA!['id'];
    } else if (p.esNuevo) {
      l['nombre'] = p.nombre.trim();
      if (p.categoriaNueva != null && p.categoriaNueva!.trim().isNotEmpty) {
        l['categoria_nombre'] = p.categoriaNueva!.trim();
      } else if (p.categoriaId != null) {
        l['categoria'] = p.categoriaId;
      }
    }
  }
  return base;
}
