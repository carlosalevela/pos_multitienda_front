// lib/screens/compras/pc/nueva_orden_reglas.dart
//
// Crear la orden en el computador = solo el pedido: proveedor, contado o
// crédito y lo que dice la factura (nombre, código del proveedor, cantidad y
// costo). Precios de venta, categorías y a dónde va cada cosa se deciden al
// recibir.

/// Un producto del pedido.
class LineaOrden {
  final String nombre;
  final String codigo;
  final double costo;
  double cantidad;

  /// Cuando la libreta del proveedor lo reconoce: {id, nombre, ...}.
  final Map<String, dynamic>? producto;

  /// 'tienes' | 'parecido' | 'nuevo' (vacío si aún no se sabe el proveedor).
  final String estado;

  /// Cuántas líneas iguales de la factura se juntaron en esta.
  final int repetido;

  LineaOrden({required this.nombre, this.codigo = '', required this.costo, required this.cantidad,
      this.producto, this.estado = '', this.repetido = 1});

  factory LineaOrden.deLectura(Map<String, dynamic> p) => LineaOrden(
        nombre: '${p['nombre'] ?? ''}'.trim(),
        codigo: '${p['codigo'] ?? ''}'.trim(),
        costo: (p['precio_unitario'] as num?)?.toDouble() ?? 0,
        cantidad: (p['cantidad'] as num?)?.toDouble() ?? 0,
        producto: p['producto'] is Map ? Map<String, dynamic>.from(p['producto'] as Map) : null,
        estado: '${p['estado'] ?? ''}',
        repetido: (p['repetido'] as num?)?.toInt() ?? 1,
      );

  /// Ya lo tienes: lo reconoció la libreta del proveedor.
  bool get loTienes => estado == 'tienes' && producto != null;
  double get subtotal => cantidad * costo;
}

List<LineaOrden> lineasDeLectura(Map<String, dynamic>? lectura) => [
      for (final p in (lectura?['productos'] as List? ?? const []))
        LineaOrden.deLectura(Map<String, dynamic>.from(p as Map)),
    ];

({int productos, double unidades, double total, int tienes, int revisar}) totalesOrden(List<LineaOrden> l) {
  var u = 0.0, t = 0.0, ya = 0;
  for (final x in l) {
    u += x.cantidad;
    t += x.subtotal;
    if (x.loTienes) ya++;
  }
  return (productos: l.length, unidades: u, total: t, tienes: ya, revisar: l.length - ya);
}

/// Qué falta para poder crear la orden (null si nada).
String? errorOrden({required int? proveedor, required List<LineaOrden> lineas, required bool aCredito,
    DateTime? vence, required DateTime hoy}) {
  if (proveedor == null) return 'Elige el proveedor.';
  if (lineas.isEmpty) return 'Agrega al menos un producto.';
  final sinCant = lineas.where((l) => l.cantidad <= 0).length;
  if (sinCant > 0) return sinCant == 1 ? '1 producto está en cero.' : '$sinCant productos están en cero.';
  final sinCosto = lineas.where((l) => l.costo <= 0).length;
  if (sinCosto > 0) return sinCosto == 1 ? '1 producto no tiene costo.' : '$sinCosto productos no tienen costo.';
  if (aCredito) {
    if (vence == null) return 'Elige hasta cuándo hay plazo para pagar.';
    final d = DateTime(hoy.year, hoy.month, hoy.day);
    if (vence.isBefore(d)) return 'La fecha para pagar no puede ser pasada.';
  }
  return null;
}

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Lo que se manda a `POST compras/`: sin tienda ni reparto.
Map<String, dynamic> cuerpoOrden({required int proveedor, required List<LineaOrden> lineas, required bool aCredito,
        DateTime? vence, String notas = ''}) =>
    {
      'proveedor': proveedor,
      'a_credito': aCredito,
      if (aCredito && vence != null) 'fecha_vencimiento': _iso(vence),
      'observaciones': notas.trim(),
      'detalles': [
        for (final l in lineas)
          {
            if (l.loTienes) 'producto': l.producto!['id'],
            'nombre_libre': l.nombre,
            'codigo_proveedor': l.codigo,
            'cantidad': l.cantidad,
            'precio_unitario': l.costo,
          },
      ],
    };
