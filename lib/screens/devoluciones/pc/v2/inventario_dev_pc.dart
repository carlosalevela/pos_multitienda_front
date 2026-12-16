// lib/screens/devoluciones/pc/v2/inventario_dev_pc.dart
//
// «Escoge lo que se lleva»: todo el inventario de la tienda en una ventana,
// para cuando el cliente quiere mirar. Busca por nombre o código, filtra por
// categoría, ordena por lo más cercano al precio de lo que trae y oculta lo
// agotado. A la derecha, lo que se va llevando y cuánto paga o se le devuelve.
// Devuelve la lista nueva de lo que se lleva (o null si se cerró sin cambios).

import 'package:flutter/material.dart';

import '../../../../models/producto.dart';
import '../../../../widgets/tablero_pc.dart';
import '../../movil/devoluciones_reglas.dart' show LineaLleva, cantidadTexto;
import 'dev_v2_comun.dart';

Future<List<LineaLleva>?> abrirInventarioDevPc(BuildContext context,
    {required List<Producto> catalogo, required List<LineaLleva> lleva, required double trae,
    required String cliente, String tienda = ''}) {
  return showDialog<List<LineaLleva>>(
    context: context,
    barrierColor: const Color(0x6B061E14),
    builder: (_) => InventarioDevPc(catalogo: catalogo, lleva: lleva, trae: trae, cliente: cliente, tienda: tienda),
  );
}

enum OrdenInv { cerca, nombre, barato }

/// Filtra y ordena el inventario (sin widgets, se prueba solo).
List<Producto> filtrarInventario(List<Producto> l,
    {String q = '', String? categoria, bool ocultarAgotados = true, OrdenInv orden = OrdenInv.cerca, double precio = 0}) {
  final t = q.trim().toLowerCase();
  final r = l.where((p) {
    if (!p.activo) return false;
    if (ocultarAgotados && p.stockActual <= 0) return false;
    if (categoria != null && p.categoria != categoria) return false;
    if (t.isEmpty) return true;
    return p.nombre.toLowerCase().contains(t) || p.referencia.toLowerCase() == t || p.referencia.toLowerCase().contains(t);
  }).toList();
  r.sort(switch (orden) {
    OrdenInv.cerca => (a, b) {
        final c = (a.precio - precio).abs().compareTo((b.precio - precio).abs());
        return c != 0 ? c : a.nombre.compareTo(b.nombre);
      },
    OrdenInv.nombre => (a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()),
    OrdenInv.barato => (a, b) => a.precio.compareTo(b.precio),
  });
  return r;
}

class InventarioDevPc extends StatefulWidget {
  final List<Producto> catalogo;
  final List<LineaLleva> lleva;
  final double trae;
  final String cliente;
  final String tienda;
  const InventarioDevPc({super.key, required this.catalogo, required this.lleva, required this.trae,
      required this.cliente, this.tienda = ''});

  @override
  State<InventarioDevPc> createState() => _InventarioDevPcState();
}

class _InventarioDevPcState extends State<InventarioDevPc> {
  late final List<LineaLleva> _lleva = [for (final x in widget.lleva) LineaLleva(x.producto, cantidad: x.cantidad)];
  final _busca = TextEditingController();
  String? _categoria;
  bool _ocultar = true;
  OrdenInv _orden = OrdenInv.cerca;

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  double get _llevaTotal => _lleva.fold(0, (s, x) => s + x.subtotal);
  /// Precio de referencia: lo que trae (si no hay nada, sin orden por precio).
  double get _ref => widget.trae;

  Map<String, int> get _categorias {
    final m = <String, int>{};
    for (final p in widget.catalogo) {
      if (!p.activo || (_ocultar && p.stockActual <= 0)) continue;
      m[p.categoria] = (m[p.categoria] ?? 0) + 1;
    }
    final l = m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return {for (final e in l) e.key: e.value};
  }

  void _sumar(Producto p, double d) => setState(() {
        final i = _lleva.indexWhere((x) => x.producto.id == p.id);
        if (i < 0) {
          if (d > 0 && p.stockActual > 0) _lleva.add(LineaLleva(p));
          return;
        }
        final n = _lleva[i].cantidad + d;
        if (n <= 0) {
          _lleva.removeAt(i);
        } else if (n <= p.stockActual) {
          _lleva[i].cantidad = n;
        }
      });

  @override
  Widget build(BuildContext context) {
    final s = MediaQuery.sizeOf(context);
    final w = (s.width - 80).clamp(700.0, 1320.0);
    final h = (s.height - 48).clamp(460.0, 760.0);
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: w,
        height: h,
        child: Column(children: [
          _cabeza(),
          const Divider(height: 1, color: TPc.borde),
          Expanded(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: _catalogoVista()),
              Container(width: 1, color: TPc.borde),
              SizedBox(width: w >= 1100 ? 310 : 270, child: _lado()),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _cabeza() => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 14, 14),
        child: Row(children: [
          const IconoPropio('vender', tam: 38, fondo: TPc.fondo, radio: 11),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Escoge lo que se lleva', style: fT(17, FontWeight.w800, TPc.tinta)),
              Text(
                  'Todo el inventario${widget.tienda.isEmpty ? '' : ' de ${widget.tienda}'} · '
                  '${primerNombre(widget.cliente)} trae ${pesosT(widget.trae)} para cambiar',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
            ]),
          ),
          IconButton(
            key: const Key('dvi_cerrar'),
            tooltip: 'Cerrar sin cambios',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded, color: TPc.tintaSuave),
          ),
        ]),
      );

  Widget _catalogoVista() {
    final lista = filtrarInventario(widget.catalogo,
        q: _busca.text, categoria: _categoria, ocultarAgotados: _ocultar, orden: _orden, precio: _ref);
    final cats = _categorias;
    final top = cats.entries.take(7).toList();
    final total = cats.values.fold(0, (a, b) => a + b);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Container(
              height: 44,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: TPc.verdeVivo, width: 1.6)),
              child: Row(children: [
                const SizedBox(width: 12),
                const Icon(Icons.search_rounded, size: 19, color: TPc.verde),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const Key('dvi_buscar'),
                    controller: _busca,
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                    style: fT(13.5, FontWeight.w600, TPc.tinta),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: 'Nombre o código del producto',
                      hintStyle: fT(13.5, FontWeight.w500, TPc.tintaTenue),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text('también puedes escanear el código', style: fT(11, FontWeight.w500, TPc.tintaTenue)),
                ),
              ]),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: TPc.borde)),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<OrdenInv>(
                key: const Key('dvi_orden'),
                value: _orden,
                style: fT(12.5, FontWeight.w700, TPc.tinta),
                items: [
                  DropdownMenuItem(value: OrdenInv.cerca, child: Text('Más cerca de ${pesosT(_ref)}')),
                  const DropdownMenuItem(value: OrdenInv.barato, child: Text('Menor precio primero')),
                  const DropdownMenuItem(value: OrdenInv.nombre, child: Text('Por nombre')),
                ],
                onChanged: (v) => setState(() => _orden = v ?? _orden),
              ),
            ),
          ),
          const SizedBox(width: 10),
          InkWell(
            key: const Key('dvi_agotados'),
            onTap: () => setState(() => _ocultar = !_ocultar),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              height: 44,
              padding: const EdgeInsets.only(left: 12, right: 4),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: TPc.borde)),
              child: Row(children: [
                Text('Ocultar agotados', style: fT(12.5, FontWeight.w700, TPc.tinta)),
                IgnorePointer(
                  child: Switch(value: _ocultar, onChanged: (_) {}, activeThumbColor: Colors.white, activeTrackColor: TPc.verdeVivo),
                ),
              ]),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        SizedBox(
          height: 34,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            _chip('Todo', total, _categoria == null, () => setState(() => _categoria = null), 'dvi_cat_todo'),
            for (final e in top)
              _chip(e.key, e.value, _categoria == e.key, () => setState(() => _categoria = e.key), 'dvi_cat_${e.key}'),
          ]),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: Text(
              '${lista.length} ${lista.length == 1 ? 'PRODUCTO' : 'PRODUCTOS'}'
              '${_busca.text.trim().isEmpty ? '' : ' CON «${_busca.text.trim().toUpperCase()}»'}'
              '${_categoria == null ? '' : ' EN ${_categoria!.toUpperCase()}'}',
              style: fEtiqueta(),
            ),
          ),
          if (_orden == OrdenInv.cerca && _ref > 0)
            Text('los del mismo precio salen primero', style: fT(11.5, FontWeight.w500, TPc.tintaTenue)),
        ]),
        const SizedBox(height: 8),
        Expanded(
          child: lista.isEmpty
              ? Center(
                  child: Text(
                    widget.catalogo.isEmpty ? 'No se pudo cargar el inventario.' : 'Nada con esa búsqueda.',
                    style: fT(13.5, FontWeight.w600, TPc.tintaSuave),
                  ),
                )
              : LayoutBuilder(builder: (_, c) {
                  final cols = (c.maxWidth / 170).floor().clamp(2, 7);
                  return GridView.builder(
                    padding: const EdgeInsets.only(bottom: 16),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      mainAxisExtent: 196,
                    ),
                    itemCount: lista.length,
                    itemBuilder: (_, i) => _tarjeta(lista[i]),
                  );
                }),
        ),
      ]),
    );
  }

  Widget _chip(String t, int n, bool sel, VoidCallback f, String k) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: InkWell(
          key: Key(k),
          onTap: f,
          borderRadius: BorderRadius.circular(99),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: sel ? TPc.verde : Colors.white,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: sel ? TPc.verde : TPc.borde, width: 1.3),
            ),
            child: Text.rich(TextSpan(children: [
              TextSpan(text: t, style: fT(12.5, FontWeight.w800, sel ? Colors.white : TPc.tinta)),
              TextSpan(text: '  $n', style: fT(11, FontWeight.w600, sel ? Colors.white70 : TPc.tintaTenue)),
            ])),
          ),
        ),
      );

  Widget _tarjeta(Producto p) {
    final i = _lleva.indexWhere((x) => x.producto.id == p.id);
    final n = i < 0 ? 0.0 : _lleva[i].cantidad;
    final agotado = p.stockActual <= 0;
    final dif = p.precio - _ref;
    final color = DV.avatares[p.nombre.hashCode.abs() % DV.avatares.length];
    final String vs;
    final Color vsColor;
    if (_ref <= 0) {
      vs = '';
      vsColor = TPc.tintaTenue;
    } else if (dif.abs() < 1) {
      vs = 'mismo precio';
      vsColor = TPc.verde;
    } else {
      vs = '${dif > 0 ? '+' : '−'}${pesosT(dif.abs())} vs lo que trae';
      vsColor = dif > 0 ? TPc.ambar : TPc.tintaSuave;
    }
    return Opacity(
      opacity: agotado ? .5 : 1,
      child: Container(
        key: Key('dvi_prod_${p.id}'),
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: n > 0 ? DV.llevaVivo : TPc.borde, width: n > 0 ? 2 : 1),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            height: 52,
            decoration: BoxDecoration(color: color.withValues(alpha: .14), borderRadius: BorderRadius.circular(10)),
            child: Stack(children: [
              Positioned.fill(child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Rayas(color.withValues(alpha: .12)))),
              Center(child: Text(p.nombre.isEmpty ? '?' : p.nombre[0].toUpperCase(), style: fT(22, FontWeight.w800, color))),
              if (n > 0)
                Positioned(
                  right: 5,
                  top: 5,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: DV.lleva, borderRadius: BorderRadius.circular(99)),
                    child: Text('lleva ${cantidadTexto(n)}', style: fT(10.5, FontWeight.w800, Colors.white)),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 7),
          Text(p.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(13, FontWeight.w800, TPc.tinta)),
          Text(p.categoria, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11, FontWeight.w500, TPc.tintaTenue)),
          const SizedBox(height: 3),
          Row(children: [
            Expanded(child: Text(pesosT(p.precio), style: fT(14.5, FontWeight.w800, TPc.tinta))),
            Text(agotado ? 'agotado' : 'quedan ${cantidadTexto(p.stockActual)}',
                style: fT(11, FontWeight.w700, agotado ? TPc.rojo : (p.stockActual <= 3 ? TPc.ambar : TPc.tintaSuave))),
          ]),
          if (vs.isNotEmpty) Text(vs, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11, FontWeight.w700, vsColor)),
          const Spacer(),
          if (agotado)
            const SizedBox(height: 30)
          else if (n > 0)
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              _mini(Icons.remove_rounded, () => _sumar(p, -1), 'dvi_menos_${p.id}', false),
              SizedBox(width: 34, child: Text(cantidadTexto(n), textAlign: TextAlign.center, style: fT(14, FontWeight.w800, TPc.tinta))),
              _mini(Icons.add_rounded, n < p.stockActual ? () => _sumar(p, 1) : null, 'dvi_mas_${p.id}', true),
            ])
          else
            SizedBox(
              height: 30,
              child: OutlinedButton(
                key: Key('dvi_agregar_${p.id}'),
                onPressed: () => _sumar(p, 1),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: DV.llevaBorde),
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                ),
                child: Text('+ Agregar', style: fT(12.5, FontWeight.w800, DV.lleva)),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _mini(IconData i, VoidCallback? f, String k, bool lleno) => InkWell(
        key: Key(k),
        onTap: f,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: lleno && f != null ? DV.lleva : Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: lleno && f != null ? DV.lleva : TPc.borde),
          ),
          child: Icon(i, size: 16, color: lleno && f != null ? Colors.white : (f == null ? TPc.borde : DV.lleva)),
        ),
      );

  Widget _lado() {
    final lleva = _llevaTotal;
    final dif = lleva - widget.trae;
    final nombre = primerNombre(widget.cliente);
    final n = _lleva.fold<double>(0, (s, x) => s + x.cantidad);
    return Container(
      color: TPc.suave,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const IconoPropio('vender', tam: 32, fondo: Colors.white, radio: 9, sombra: false),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Se lleva', style: fT(15, FontWeight.w800, DV.lleva)),
            Text(n == 0 ? 'nada todavía' : '${cantidadTexto(n)} ${n == 1 ? 'producto' : 'productos'}',
                style: fT(11.5, FontWeight.w500, TPc.tintaSuave)),
          ]),
        ]),
        const SizedBox(height: 10),
        Expanded(
          child: _lleva.isEmpty
              ? Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('Toca «Agregar» en lo que escoja. Si no se lleva nada, es una devolución.',
                      style: fT(12, FontWeight.w500, TPc.tintaSuave)),
                )
              : ListView(children: [
                  for (final x in _lleva)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: TPc.borde))),
                      child: Row(children: [
                        SizedBox(width: 26, child: Text(cantidadTexto(x.cantidad), style: fT(13, FontWeight.w800, DV.lleva))),
                        Expanded(child: Text(x.producto.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(13, FontWeight.w700, TPc.tinta))),
                        Text(pesosT(x.subtotal), style: fT(13, FontWeight.w800, TPc.tinta)),
                        InkWell(
                          key: Key('dvi_quitar_${x.producto.id}'),
                          onTap: () => setState(() => _lleva.remove(x)),
                          child: const Padding(
                            padding: EdgeInsets.only(left: 8),
                            child: Icon(Icons.close_rounded, size: 16, color: TPc.tintaTenue),
                          ),
                        ),
                      ]),
                    ),
                ]),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: TPc.borde)),
          child: Column(children: [
            _fila('Se lleva', pesosT(lleva), TPc.tintaSuave),
            _fila('Trae', '− ${pesosT(widget.trae)}', TPc.tintaSuave),
            const Divider(height: 14, color: TPc.borde),
            if (dif > 0)
              _fila('$nombre paga', pesosT(dif), TPc.verde, grande: true)
            else if (dif < 0)
              _fila(lleva == 0 ? 'Le devuelves' : 'Sobran', pesosT(-dif), TPc.rojo, grande: true)
            else
              _fila('Cambio exacto', r'$0', TPc.verde, grande: true),
          ]),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 50,
          child: FilledButton.icon(
            key: const Key('dvi_listo'),
            onPressed: () => Navigator.of(context).pop(_lleva),
            icon: const Icon(Icons.check_rounded, size: 19),
            label: Text('Listo, volver al cambio', style: fT(14.5, FontWeight.w800, Colors.white)),
            style: FilledButton.styleFrom(
              backgroundColor: TPc.verde,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _fila(String t, String v, Color c, {bool grande = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(child: Text(t, style: fT(grande ? 13.5 : 12.5, grande ? FontWeight.w800 : FontWeight.w500, grande ? c : TPc.tintaSuave))),
          Text(v, style: fT(grande ? 20 : 13, FontWeight.w800, grande ? c : TPc.tinta)),
        ]),
      );
}
