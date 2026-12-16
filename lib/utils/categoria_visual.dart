// lib/utils/categoria_visual.dart
//
// Dibujito y colores de una categoría según su nombre. Siempre los mismos
// para el mismo nombre, en el POS y en el Inventario.

import 'package:flutter/material.dart';

const _tonos = [
  (Color(0xFFFCE7F3), Color(0xFF9D174D)),
  (Color(0xFFDBEAFE), Color(0xFF1E40AF)),
  (Color(0xFFEDE9FE), Color(0xFF5B21B6)),
  (Color(0xFFFEF3C7), Color(0xFF92400E)),
  (Color(0xFFE0F2FE), Color(0xFF075985)),
  (Color(0xFFCCFBF1), Color(0xFF115E59)),
  (Color(0xFFFFE4E6), Color(0xFF9F1239)),
  (Color(0xFFD1FAE5), Color(0xFF065F46)),
];

/// (fondo, letra) de la categoría.
(Color, Color) tonoCategoria(String categoria) {
  final c = categoria.trim().toLowerCase();
  if (c.isEmpty || c == 'sin categoría') return (const Color(0xFFF0FDF8), const Color(0xFF3F5249));
  var h = 0;
  for (final u in c.codeUnits) {
    h = (h * 31 + u) & 0x7fffffff;
  }
  return _tonos[h % _tonos.length];
}

/// Un dibujito según el nombre de la categoría.
String emojiCategoria(String categoria) {
  final c = categoria.toLowerCase();
  bool hay(List<String> l) => l.any(c.contains);
  if (hay(['blusa', 'camis', 'top', 'buzo', 'saco', 'chaqueta', 'prenda', 'ropa'])) return '👚';
  if (hay(['jean', 'pantal', 'short', 'falda', 'licra', 'leggin'])) return '👖';
  if (hay(['vestido', 'enterizo', 'conjunto'])) return '👗';
  if (hay(['bisut', 'joya', 'arete', 'collar', 'anillo', 'pulsera'])) return '💍';
  if (hay(['accesor'])) return '💍';
  if (hay(['calzado', 'zapat', 'sandal', 'tenis', 'bota', 'tacon', 'tacón'])) return '👠';
  if (hay(['bolso', 'cartera', 'morral', 'billetera', 'maleta'])) return '👜';
  if (hay(['ropa interior', 'brasier', 'panty', 'lencer', 'pijama'])) return '🩱';
  if (hay(['gorra', 'sombrero'])) return '🧢';
  if (hay(['perfum', 'belleza', 'maquill', 'cosm'])) return '💄';
  if (hay(['niñ', 'bebé', 'bebe', 'infantil', 'juguete'])) return '🧸';
  if (hay(['bebida', 'gaseosa', 'jugo', 'agua'])) return '🥤';
  if (hay(['botana', 'snack', 'papas', 'dulce'])) return '🍿';
  if (hay(['lácteo', 'lacteo', 'leche', 'queso'])) return '🥛';
  if (hay(['pan', 'panader'])) return '🍞';
  if (hay(['limpieza', 'aseo', 'jabón', 'jabon'])) return '🧼';
  return '🏷️';
}
