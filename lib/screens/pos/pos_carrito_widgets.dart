// lib/screens/pos/pos_carrito_widgets.dart
//
// «Lo que lleva el cliente»: filas de alto fijo (no se deforman), el botón
// cuadrado MAYOR y la ventana con la lista completa editable.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/item_carrito.dart';
import '../../providers/pos_provider.dart';
import '../../utils/categoria_visual.dart';
import 'pos_estilo.dart';

/// Índices del carrito con el último que entró primero.
List<int> ordenVisible(List<ItemCarrito> carrito) =>
    [for (var i = carrito.length - 1; i >= 0; i--) i];

/// «por mayor (llegó a 6)» o «por mayor a mano».
String etiquetaMayor(ItemCarrito it) => it.mayoreoAutomatico
    ? 'por mayor (llegó a ${it.producto.umbralMayoreo})'
    : 'por mayor a mano';

Color _tintaMayor(ItemCarrito it) =>
    it.mayoreoAutomatico ? PosC.verdeOscuro : PosC.ambarTinta;

// ══════════════════════════════════════════════════════════
// Botón MAYOR
// ══════════════════════════════════════════════════════════

/// Verde: automático (llegó al mínimo). Ámbar: puesto a mano. Blanco: apagado.
class BotonMayor extends StatelessWidget {
  final ItemCarrito item;
  final VoidCallback onTap;
  final double ancho;
  final double alto;
  const BotonMayor({super.key, required this.item, required this.onTap,
      this.ancho = 52, this.alto = 44});

  @override
  Widget build(BuildContext context) {
    final auto  = item.mayoreoAutomatico;
    final mano  = item.esMayoreoManual;
    final fondo = auto ? PosC.verde : mano ? PosC.ambar : Colors.white;
    final borde = auto ? PosC.verde : mano ? PosC.ambar : PosC.borde;
    final tinta = (auto || mano) ? Colors.white : PosC.textoSuave;
    final ayuda = auto
        ? 'Por mayor automático: llegó a ${item.producto.umbralMayoreo}'
        : mano
            ? 'Por mayor a mano: no llega al mínimo de ${item.producto.umbralMayoreo ?? '-'}'
            : 'Cobrar este producto al por mayor';
    return Tooltip(
      message: ayuda,
      child: Semantics(
        toggled: auto || mano,
        child: PosToque(
          etiqueta: 'Precio por mayor',
          onTap: auto ? null : onTap,
          child: Container(
            width: ancho, height: alto,
            decoration: BoxDecoration(
              color: fondo,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: borde, width: 1.5),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.layers_rounded, size: 16, color: tinta),
              const SizedBox(height: 1),
              Text('MAYOR', style: posT(10, w: FontWeight.w800, c: tinta, espaciado: .2)),
            ]),
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════
// Piezas comunes
// ══════════════════════════════════════════════════════════

class _BotonCantidad extends StatelessWidget {
  final IconData icono;
  final VoidCallback onTap;
  final double lado;
  final String etiqueta;
  const _BotonCantidad(this.icono, this.onTap, this.etiqueta, {this.lado = 40});

  @override
  Widget build(BuildContext context) => PosToque(
        etiqueta: etiqueta,
        onTap: onTap,
        child: Container(
          width: lado, height: lado,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(lado >= 44 ? 12 : 10),
            border: Border.all(color: PosC.borde, width: lado >= 44 ? 1.5 : 1),
          ),
          child: Icon(icono, size: lado >= 44 ? 22 : 19, color: PosC.textoSub),
        ),
      );
}

/// Menos · cantidad · más.
class SelectorCantidad extends StatelessWidget {
  final int cantidad;
  final VoidCallback onMenos;
  final VoidCallback onMas;
  final double lado;
  const SelectorCantidad({super.key, required this.cantidad, required this.onMenos,
      required this.onMas, this.lado = 40});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        _BotonCantidad(Icons.remove_rounded, onMenos, 'Quitar uno', lado: lado),
        SizedBox(
          width: lado >= 44 ? 36 : 32,
          child: Text('$cantidad', textAlign: TextAlign.center,
              style: posT(lado >= 44 ? 18 : 17, w: FontWeight.w800)),
        ),
        _BotonCantidad(Icons.add_rounded, onMas, 'Agregar uno', lado: lado),
      ]);
}

class _ChipNuevo extends StatelessWidget {
  const _ChipNuevo();
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(left: 6),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(color: PosC.verde, borderRadius: BorderRadius.circular(6)),
        child: Text('Nuevo', style: posT(11, w: FontWeight.w700, c: Colors.white)),
      );
}

/// «$24.900 c/u · por mayor a mano  [Nuevo]»
class LineaPrecio extends StatelessWidget {
  final ItemCarrito item;
  final bool nuevo;
  final double tam;
  const LineaPrecio({super.key, required this.item, this.nuevo = false, this.tam = 12.5});

  @override
  Widget build(BuildContext context) => Row(children: [
        Flexible(
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: '${pesos(item.precioUnitario)} c/u'),
              if (item.aplicaMayoreo)
                TextSpan(
                  text: ' · ${etiquetaMayor(item)}',
                  style: posT(tam, w: FontWeight.w700, c: _tintaMayor(item)),
                ),
            ]),
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: posT(tam, c: PosC.textoSuave),
          ),
        ),
        if (nuevo) const _ChipNuevo(),
      ]);
}

/// Subtotal; si va al por mayor, debajo el precio normal tachado.
class Subtotal extends StatelessWidget {
  final ItemCarrito item;
  final double tam;
  const Subtotal({super.key, required this.item, this.tam = 16});

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(pesos(item.subtotal), style: posT(tam, w: FontWeight.w800)),
          if (item.ahorroMayoreo > 0)
            Text(pesos(item.subtotalNormal),
                style: posT(11.5, c: PosC.textoSuave, deco: TextDecoration.lineThrough)),
        ],
      );
}

// ══════════════════════════════════════════════════════════
// Fila del computador (68 px)
// ══════════════════════════════════════════════════════════

class FilaCarritoPc extends StatelessWidget {
  static const alto = 68.0;
  final ItemCarrito item;
  final bool nuevo;
  /// La tienda maneja mayoreo: hay columna MAYOR (con hueco si este producto no tiene).
  final bool columnaMayor;
  /// Panel angosto del computador: dibujito de la categoría (si no hay
  /// columna MAYOR), botones más chicos y fondo suave.
  final bool compacta;
  final VoidCallback onMenos, onMas, onMayor;
  const FilaCarritoPc({super.key, required this.item, required this.nuevo,
      required this.columnaMayor, required this.onMenos, required this.onMas,
      required this.onMayor, this.compacta = false});

  @override
  Widget build(BuildContext context) => Container(
        height: alto,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: nuevo ? PosC.verdeSuave : (compacta ? const Color(0xFFF7FEFB) : Colors.white),
          borderRadius: BorderRadius.circular(compacta ? 14 : 10),
          border: compacta ? Border.all(color: nuevo ? PosC.borde : const Color(0xFFECFDF5)) : null,
        ),
        child: Row(children: [
          if (compacta && !columnaMayor) ...[
            Container(
              width: 36, height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tonoCategoria(item.producto.categoria).$1,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Text(emojiCategoria(item.producto.categoria), style: const TextStyle(fontSize: 17)),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.producto.nombre, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: posT(compacta ? 14 : 15, w: FontWeight.w700)),
                const SizedBox(height: 3),
                LineaPrecio(item: item, nuevo: nuevo, tam: compacta ? 12 : 12.5),
              ],
            ),
          ),
          SizedBox(width: compacta ? 8 : 10),
          if (columnaMayor) ...[
            item.puedeMayoreo
                ? BotonMayor(item: item, onTap: onMayor, ancho: compacta ? 48 : 52, alto: compacta ? 40 : 44)
                : SizedBox(width: compacta ? 48 : 52),
            SizedBox(width: compacta ? 8 : 10),
          ],
          SelectorCantidad(cantidad: item.cantidad, onMenos: onMenos, onMas: onMas, lado: compacta ? 34 : 40),
          SizedBox(width: compacta ? 8 : 10),
          SizedBox(
            width: compacta ? 84 : 92,
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight,
                  child: Subtotal(item: item, tam: compacta ? 15 : 16)),
            ),
          ),
        ]),
      );
}

// ══════════════════════════════════════════════════════════
// Fila del celular (104 px)
// ══════════════════════════════════════════════════════════

class FilaCarritoMovil extends StatelessWidget {
  static const alto = 104.0;
  final ItemCarrito item;
  final bool nuevo;
  final VoidCallback onMenos, onMas, onMayor, onQuitar;
  const FilaCarritoMovil({super.key, required this.item, required this.nuevo,
      required this.onMenos, required this.onMas, required this.onMayor,
      required this.onQuitar});

  @override
  Widget build(BuildContext context) => Container(
        height: alto,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: nuevo ? PosC.verdeSuave : Colors.white,
          border: const Border(bottom: BorderSide(color: PosC.sup1)),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(item.producto.nombre, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: posT(15, w: FontWeight.w700)),
                const SizedBox(height: 2),
                LineaPrecio(item: item, nuevo: nuevo),
              ]),
            ),
            const SizedBox(width: 10),
            Subtotal(item: item),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            PosToque(
              etiqueta: 'Quitar de la venta',
              onTap: onQuitar,
              child: Container(
                width: 40, height: 40,
                decoration: BoxDecoration(color: PosC.errorFondo, borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.delete_outline_rounded, size: 18, color: PosC.errorTinta),
              ),
            ),
            const Spacer(),
            if (item.puedeMayoreo) ...[
              BotonMayor(item: item, onTap: onMayor, ancho: 56),
              const SizedBox(width: 8),
            ],
            SelectorCantidad(cantidad: item.cantidad, onMenos: onMenos, onMas: onMas, lado: 44),
          ]),
        ]),
      );
}

// ══════════════════════════════════════════════════════════
// Ventana con la lista completa (computador)
// ══════════════════════════════════════════════════════════

Future<void> mostrarVentanaCarrito(BuildContext context) => showDialog(
      context: context,
      builder: (_) => const _VentanaCarrito(),
    );

class _VentanaCarrito extends StatefulWidget {
  const _VentanaCarrito();
  @override
  State<_VentanaCarrito> createState() => _VentanaCarritoState();
}

class _VentanaCarritoState extends State<_VentanaCarrito> {
  String _filtro = '';

  @override
  Widget build(BuildContext context) {
    final pos = context.watch<PosProvider>();
    final carrito = pos.carrito;
    final columnaMayor = carrito.any((i) => i.puedeMayoreo);
    final f = _filtro.toLowerCase();
    final indices = ordenVisible(carrito).where((i) {
      if (f.isEmpty) return true;
      final p = carrito[i].producto;
      return p.nombre.toLowerCase().contains(f) || p.referencia.toLowerCase().contains(f);
    }).toList();
    final tam = MediaQuery.sizeOf(context);

    Widget cab(String t, double? w, {TextAlign a = TextAlign.left}) {
      final txt = Text(t, textAlign: a, style: posT(12, w: FontWeight.w700, c: PosC.textoSuave));
      return w == null ? Expanded(child: txt) : SizedBox(width: w, child: txt);
    }

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 780, maxHeight: tam.height < 720 ? tam.height - 48 : 660),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 18),
          child: Column(children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Lo que lleva el cliente', style: posT(19, w: FontWeight.w800)),
                  Text('${pos.unidades} unidades · ${carrito.length} productos',
                      style: posT(13, c: PosC.textoSuave)),
                ]),
              ),
              IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: PosC.textoSub),
              ),
            ]),
            const SizedBox(height: 12),
            TextField(
              autofocus: true,
              onChanged: (v) => setState(() => _filtro = v.trim()),
              style: posT(14),
              decoration: InputDecoration(
                hintText: 'Buscar en la lista',
                hintStyle: posT(14, c: PosC.textoSuave),
                prefixIcon: const Icon(Icons.search_rounded, color: PosC.textoSuave),
                isDense: true,
                filled: true, fillColor: PosC.sup1,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                cab('Producto', null),
                const SizedBox(width: 12),
                cab('Precio', 96, a: TextAlign.right),
                if (columnaMayor) ...[const SizedBox(width: 12), cab('Mayor', 52, a: TextAlign.center)],
                const SizedBox(width: 12),
                cab('Cantidad', 124, a: TextAlign.center),
                const SizedBox(width: 12),
                cab('Subtotal', 96, a: TextAlign.right),
                const SizedBox(width: 52),
              ]),
            ),
            const Divider(height: 1, color: PosC.sup3),
            Expanded(
              child: indices.isEmpty
                  ? Center(child: Text(carrito.isEmpty ? 'No hay productos' : 'Nada coincide con «$_filtro»',
                      style: posT(14, c: PosC.textoSuave)))
                  : ListView.builder(
                      itemCount: indices.length,
                      itemExtent: 64,
                      itemBuilder: (_, k) {
                        final i = indices[k];
                        final it = carrito[i];
                        return Container(
                          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: PosC.sup1))),
                          child: Row(children: [
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(it.producto.nombre, maxLines: 1, overflow: TextOverflow.ellipsis,
                                      style: posT(14.5, w: FontWeight.w700)),
                                  Text.rich(
                                    TextSpan(children: [
                                      TextSpan(text: it.producto.referencia),
                                      if (it.aplicaMayoreo)
                                        TextSpan(text: ' · ${etiquetaMayor(it)}',
                                            style: posT(12, w: FontWeight.w700, c: _tintaMayor(it))),
                                    ]),
                                    maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: posT(12, c: PosC.textoSuave),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            SizedBox(
                              width: 96,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(pesos(it.precioUnitario), style: posT(13.5, c: PosC.textoSub)),
                                  if (it.ahorroMayoreo > 0)
                                    Text(pesos(it.producto.precio),
                                        style: posT(11.5, c: PosC.textoSuave, deco: TextDecoration.lineThrough)),
                                ],
                              ),
                            ),
                            if (columnaMayor) ...[
                              const SizedBox(width: 12),
                              it.puedeMayoreo
                                  ? BotonMayor(item: it, onTap: () => pos.alternarMayoreo(i))
                                  : const SizedBox(width: 52),
                            ],
                            const SizedBox(width: 12),
                            SizedBox(
                              width: 124,
                              child: Center(
                                child: SelectorCantidad(
                                  cantidad: it.cantidad, lado: 38,
                                  onMenos: () => pos.decrementar(i),
                                  onMas: () => pos.incrementar(i),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            SizedBox(width: 96,
                                child: Text(pesos(it.subtotal), textAlign: TextAlign.right,
                                    style: posT(15, w: FontWeight.w800))),
                            const SizedBox(width: 12),
                            PosToque(
                              etiqueta: 'Quitar de la venta',
                              onTap: () => pos.eliminarItem(i),
                              child: Container(
                                width: 40, height: 40,
                                decoration: BoxDecoration(color: PosC.errorFondo, borderRadius: BorderRadius.circular(10)),
                                child: const Icon(Icons.delete_outline_rounded, size: 18, color: PosC.errorTinta),
                              ),
                            ),
                          ]),
                        );
                      },
                    ),
            ),
            const Divider(height: 1, color: PosC.sup3),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text.rich(TextSpan(children: [
                    TextSpan(text: 'Total  ', style: posT(15, w: FontWeight.w600, c: PosC.textoSub)),
                    TextSpan(text: pesos(pos.total), style: posT(26, w: FontWeight.w800)),
                  ])),
                  if (pos.ahorroMayoreo > 0)
                    Text('Ahorro por mayor − ${pesos(pos.ahorroMayoreo)}',
                        style: posT(12.5, w: FontWeight.w700, c: PosC.verdeOscuro)),
                ]),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                style: FilledButton.styleFrom(
                  backgroundColor: PosC.verdeOscuro,
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Text('Listo', style: posT(15, w: FontWeight.w800, c: Colors.white)),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
