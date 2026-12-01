// Selector que una pantalla pone en la barra de arriba del celular.
//
// En el celular la app tiene una sola barra ("Contabilidad" + avatar). Una
// pantalla que necesita escoger tienda (Contabilidad) pone aquí lo que se ve
// debajo del título y qué pasa al tocarlo, en vez de tener un segundo
// encabezado propio. Al salir de la pantalla lo quita y la barra vuelve a
// mostrar la sucursal.

import 'package:flutter/material.dart';

import '../screens/clientes/widgets/clientes_movil.dart' show CM, cf;

class SelectorEncabezado {
  /// Lo que se ve debajo del título: "Todas las tiendas", "Consentida 27".
  final String etiqueta;
  /// null = solo se muestra (el cajero no puede cambiar de tienda).
  final VoidCallback? onTap;
  /// Quién lo puso, para que solo esa pantalla lo quite.
  final Object duenio;

  const SelectorEncabezado({required this.etiqueta, required this.duenio, this.onTap});

  @override
  bool operator ==(Object o) =>
      o is SelectorEncabezado && o.etiqueta == etiqueta && o.onTap == onTap && identical(o.duenio, duenio);

  @override
  int get hashCode => Object.hash(etiqueta, onTap, duenio);
}

class EncabezadoMovil {
  EncabezadoMovil._();

  static final selector = ValueNotifier<SelectorEncabezado?>(null);

  /// Pone o actualiza el selector (sin avisar si no cambió nada).
  static void poner(SelectorEncabezado s) {
    if (selector.value != s) selector.value = s;
  }

  /// Lo quita, solo si lo había puesto [duenio].
  static void quitar(Object duenio) {
    if (selector.value != null && identical(selector.value!.duenio, duenio)) selector.value = null;
  }
}

/// El chip debajo del título: "🏬 Todas las tiendas ▾".
class SelectorTiendaBarra extends StatelessWidget {
  final SelectorEncabezado selector;
  const SelectorTiendaBarra({super.key, required this.selector});

  @override
  Widget build(BuildContext context) {
    final s = selector;
    final toca = s.onTap != null;
    final chip = Container(
      margin: const EdgeInsets.only(top: 3),
      padding: toca ? const EdgeInsets.fromLTRB(8, 3, 6, 3) : const EdgeInsets.only(top: 1),
      decoration: toca
          ? BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(20),
              border: Border.all(color: CM.borde2, width: 1.3))
          : null,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.storefront_rounded, size: 13, color: CM.verdeOs),
        const SizedBox(width: 4),
        Flexible(child: Text(s.etiqueta, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: cf(size: 12, w: FontWeight.w700, color: CM.verdeOs))),
        if (toca) const Icon(Icons.expand_more_rounded, size: 16, color: CM.verdeOs),
      ]),
    );
    if (!toca) return chip;
    return Semantics(
      button: true,
      label: 'Tienda: ${s.etiqueta}. Cambiar',
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: s.onTap, child: chip),
    );
  }
}

/// Lo que se escogió en la lista: [id] null = todas las tiendas.
class TiendaElegida {
  final int? id;
  const TiendaElegida(this.id);
}

/// Lista de tiendas desde abajo. Devuelve null si se cierra sin escoger.
Future<TiendaElegida?> elegirTiendaMovil(BuildContext context,
    {required List<Map<String, dynamic>> tiendas, required int? actual}) {
  Widget opcion(BuildContext ctx, int? id, String nombre) {
    final on = id == actual;
    return Padding(
      padding: const EdgeInsets.only(top: 7),
      child: Material(
        color: on ? const Color(0xFFECFDF5) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.of(ctx).pop(TiendaElegida(id)),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12),
                border: Border.all(color: on ? CM.verde : const Color(0xFFE2E8F0), width: 1.5)),
            child: Row(children: [
              Icon(id == null ? Icons.storefront_rounded : Icons.store_mall_directory_outlined,
                  size: 18, color: on ? CM.verdeOs : CM.gris2),
              const SizedBox(width: 10),
              Expanded(child: Text(nombre, style: cf(size: 13.5, w: on ? FontWeight.w800 : FontWeight.w600))),
              if (on) const Icon(Icons.check_rounded, size: 18, color: CM.verdeOs),
            ]),
          ),
        ),
      ),
    );
  }

  return showModalBottomSheet<TiendaElegida>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .8),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: Container(width: 40, height: 4, margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(2)))),
            Text('Ver contabilidad de', style: cf(size: 16, w: FontWeight.w800)),
            opcion(ctx, null, 'Todas las tiendas'),
            for (final t in tiendas) opcion(ctx, t['id'] as int?, '${t['nombre'] ?? ''}'),
          ]),
        ),
      ),
    ),
  );
}
