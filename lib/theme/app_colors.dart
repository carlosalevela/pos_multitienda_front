import 'package:flutter/material.dart';

/// Paleta de la app: la misma menta/esmeralda del celular, para todo
/// (computador, web y celular).
class AppColors {
  AppColors._();

  // ── Paleta base (igual a la del celular) ─────────────
  static const menta      = Color(0xFFECFDF5); // fondo de pantalla
  static const mentaSuave = Color(0xFFF0FDF8); // fondos dentro de tarjetas
  static const mentaClara = Color(0xFFD1FAE5); // chips, resaltados, bordes suaves
  static const borde      = Color(0xFFA7F3D0); // bordes de campos y barras
  static const mentaMedia = Color(0xFF6EE7B7); // bordes activos
  static const verde      = Color(0xFF059669); // acento vivo
  static const verdeMedio = Color(0xFF047857); // botones y texto de acción
  static const verdeOscuro= Color(0xFF064E3B); // títulos fuertes, fondos oscuros
  static const teal       = Color(0xFF0D9488);
  static const tinta      = Color(0xFF0F1A14); // texto principal
  static const tintaSuave = Color(0xFF3F5249); // texto secundario
  static const tintaTenue = Color(0xFF6B7A73); // texto de ayuda
  static const aviso      = Color(0xFFE11D48); // puntico rojo de avisos

  // ── Surfaces (fondos, tarjetas) ───────────────────────
  static const surface                 = menta;
  static const surfaceContainerLowest  = Color(0xFFFFFFFF);
  static const surfaceContainerLow     = mentaSuave;
  static const surfaceContainer        = mentaClara;
  static const surfaceContainerHigh    = mentaClara;
  static const surfaceContainerHighest = mentaClara;
  static const surfaceDim              = borde;

  // ── On-surface (texto sobre fondos) ──────────────────
  static const onSurface        = tinta;
  static const onSurfaceVariant = tintaSuave;
  static const outline          = tintaTenue;
  static const outlineVariant   = borde;

  // ── Primary (verde oscuro — botones fuertes) ─────────
  static const primary          = verdeOscuro;
  static const onPrimary        = Color(0xFFFFFFFF);
  static const primaryContainer = verdeOscuro;

  // ── Secondary (esmeralda — acento principal) ─────────
  static const secondary              = verdeMedio;
  static const onSecondary            = Color(0xFFFFFFFF);
  static const secondaryContainer     = mentaMedia;
  static const onSecondaryContainer   = verdeOscuro;

  // ── Verde mint (variante clara — badges, highlights) ─
  static const mint      = Color(0xFF34D399);
  static const mintLight = menta;
  static const mintDark  = Color(0xFF065F46);

  // ── Warning (stock bajo, vencimientos próximos) ──────
  static const warning          = Color(0xFFF59E0B);
  static const warningContainer = Color(0xFFFEF3C7);

  // ── Error ─────────────────────────────────────────────
  static const error            = Color(0xFFBA1A1A);
  static const onError          = Color(0xFFFFFFFF);
  static const errorContainer   = Color(0xFFFFDAD6);
  static const onErrorContainer = Color(0xFF93000A);
}
