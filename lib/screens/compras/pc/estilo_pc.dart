// lib/screens/compras/pc/estilo_pc.dart
//
// Paleta verde y piezas comunes de las pestañas de Compras en el computador
// (Órdenes y Cuentas por pagar).

import 'package:flutter/material.dart';

import '../../clientes/widgets/clientes_movil.dart' show cf;

class EP {
  static const bg = Color(0xFFECFDF5);
  static const blanco = Colors.white;
  static const borde = Color(0xFFE1E5EB);
  static const linea = Color(0xFFEEF1F5);
  static const suave = Color(0xFFFAFBFC);
  static const tinta = Color(0xFF0F1A14);
  static const gris = Color(0xFF5B6170);
  static const gris3 = Color(0xFF6B7A73);
  static const verde = Color(0xFF047857);
  static const verdeFondo = Color(0xFFECFDF5);
  static const verdeBorde = Color(0xFFA7F3D0);
  static const ambar = Color(0xFF92400E);
  static const ambarFondo = Color(0xFFFEF3C7);
  static const ambarBorde = Color(0xFFFCD34D);
  static const ambarSuave = Color(0xFFFFFBEB);
  static const ambarBarra = Color(0xFFF59E0B);
  static const ambarPista = Color(0xFFFDE68A);
  static const rojo = Color(0xFF991B1B);
  static const rojoFondo = Color(0xFFFEF2F2);
  static const rojoBorde = Color(0xFFFCA5A5);
  static const rojoBarra = Color(0xFFDC2626);
  static const azul = Color(0xFF075985);
  static const azulFondo = Color(0xFFE0F2FE);
  static const morado = Color(0xFF5B21B6);
  static const moradoFondo = Color(0xFFEDE9FE);
  static const grisFondo = Color(0xFFF4F6FA);
}

String milesEP(num v) => v.round().toString()
    .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.');

/// Tarjeta de número de arriba.
Widget numeroEP(String titulo, String grande, String detalle,
        {Color fondo = EP.blanco, Color borde = EP.borde, Color tinta = EP.tinta, Color sub = EP.gris,
        VoidCallback? onTap, Key? key}) =>
    InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(14), border: Border.all(color: borde)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(titulo.toUpperCase(), style: cf(size: 10.5, w: FontWeight.w800, color: tinta == EP.tinta ? EP.gris : tinta, ls: .6)),
          const SizedBox(height: 2),
          Text(grande, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 22, w: FontWeight.w800, color: tinta)),
          Text(detalle, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 12, color: sub)),
        ]),
      ),
    );

Widget chipEP(String t, Color fondo, Color tinta, {Color? borde}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(99),
          border: borde == null ? null : Border.all(color: borde)),
      child: Text(t, maxLines: 1, style: cf(size: 11.5, w: FontWeight.w800, color: tinta)),
    );

/// Botón de filtro redondo con su cantidad.
Widget filtroEP(String t, bool sel, VoidCallback onTap, {int? n, Key? key}) => InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: sel ? EP.verdeFondo : EP.blanco,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: sel ? EP.verde : EP.borde, width: 1.5),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(t, style: cf(size: 13, w: FontWeight.w700, color: sel ? EP.verde : EP.gris)),
          if (n != null) ...[
            const SizedBox(width: 7),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              decoration: BoxDecoration(color: sel ? EP.verde : EP.linea, borderRadius: BorderRadius.circular(99)),
              child: Text('$n', style: cf(size: 12, w: FontWeight.w800, color: sel ? EP.blanco : EP.gris)),
            ),
          ],
        ]),
      ),
    );

Widget buscadorEP(TextEditingController c, String pista, ValueChanged<String> onCambio, {Key? key}) => SizedBox(
      height: 38,
      child: TextField(
        key: key,
        controller: c,
        onChanged: onCambio,
        style: cf(size: 13.5, color: EP.tinta),
        decoration: InputDecoration(
          hintText: pista,
          hintStyle: cf(size: 13.5, color: EP.gris3),
          prefixIcon: const Icon(Icons.search_rounded, size: 18, color: EP.gris3),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: EP.borde, width: 1.5)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: EP.verde, width: 1.5)),
        ),
      ),
    );
