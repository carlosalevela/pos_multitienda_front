// lib/screens/compras/pc/etiquetas_recepcion.dart
//
// Al terminar de recibir: qué etiquetas imprimir (productos nuevos y los que
// cambiaron de precio) y cuántas van a cada tienda según el reparto.

import '../../inventario/widgets/inventario_movil.dart' show TiendaMovil;
import '../movil/recibir_reglas.dart' show claveBodega;
import 'recibir_pasos_pc.dart' show RecepcionHecha;
import 'recibir_pasos_reglas.dart';

/// Id local para la bodega en el diálogo de etiquetas (puede que la bodega
/// aún no tuviera id cuando se armó el reparto).
const idBodegaEtiquetas = -1;

/// Devuelve las etiquetas para `EtiquetasPorImprimir` y las tiendas donde van.
(List<Map<String, dynamic>>, List<TiendaMovil>) etiquetasDeRecepcion(RecepcionHecha h) {
  if (!h.etiquetasNuevos && !h.etiquetasPrecios) return (const [], const []);
  final rc = h.recepcion;
  final porDetalle = <String, LineaPaso>{for (final p in rc.lineas) p.r.id: p};
  int idDe(String clave) => clave == claveBodega ? idBodegaEtiquetas : int.tryParse(clave) ?? idBodegaEtiquetas;

  final etiquetas = <Map<String, dynamic>>[];
  final usadas = <int>{};
  for (final f in (h.resultado['productos'] as List? ?? const [])) {
    final fila = Map<String, dynamic>.from(f as Map);
    final p = porDetalle['${fila['detalle_id']}'];
    if (p == null) continue;
    final nuevo = fila['es_nuevo'] == true;
    final cambio = !nuevo && cambiaPrecio(p);
    if (!((nuevo && h.etiquetasNuevos) || (cambio && h.etiquetasPrecios))) continue;
    final porTienda = <String, int>{};
    p.r.reparto.forEach((clave, n) {
      final id = idDe(clave);
      if (n > 0) porTienda['$id'] = (porTienda['$id'] ?? 0) + n.round();
      usadas.add(id);
    });
    etiquetas.add({
      'id': fila['id'],
      'nombre': fila['producto'],
      'codigo': fila['codigo_barras'],
      'precio': fila['precio_venta'],
      'cantidad': (fila['cantidad_recibida'] as num? ?? 0).round(),
      'por_tienda': porTienda,
    });
  }
  final tiendas = <TiendaMovil>[
    for (final d in rc.destinos)
      if (usadas.contains(idDe(d.clave))) TiendaMovil(idDe(d.clave), d.nombre),
  ];
  if (etiquetas.isNotEmpty && tiendas.isEmpty) tiendas.add(const TiendaMovil(idBodegaEtiquetas, 'Bodega central'));
  return (etiquetas, tiendas);
}
