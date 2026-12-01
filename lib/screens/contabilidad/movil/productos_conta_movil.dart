// Contabilidad › Productos en el celular: con período, y tres listas
// (los que más se venden, los que más ganancia dejan y los que hay que
// revisar). Avisa cuántos productos no tienen precio de compra.

import 'package:flutter/material.dart';

import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show CM, cf;
import 'comun_movil.dart';

enum ListaProductos { vendidos, ganancia, revisar }

/// Margen bajo: menos de esto (en %) se marca para revisar.
const margenBajo = 35.0;

class ProductoConta {
  final String nombre, categoria;
  final double cantidad, vendido, costo, ganancia, margen;
  final bool tieneCosto;
  const ProductoConta(this.nombre, this.categoria, this.cantidad, this.vendido, this.costo, this.ganancia,
      this.margen, this.tieneCosto);
  factory ProductoConta.fromJson(Map j) => ProductoConta('${j['nombre'] ?? ''}', '${j['categoria'] ?? ''}',
      numD(j['cantidad_vendida']), numD(j['ingresos']), numD(j['costo_total']), numD(j['utilidad']),
      numD(j['margen_pct']), j['tiene_costo'] == true);
}

/// Los que hay que revisar: vendidos sin costo o con margen bajo.
List<ProductoConta> paraRevisar(List<ProductoConta> ps) =>
    ps.where((p) => !p.tieneCosto || p.margen < margenBajo).toList()
      ..sort((a, b) => b.vendido.compareTo(a.vendido));

class ProductosContaMovil extends StatefulWidget {
  final int? tiendaId;
  final DateTime? hoy;
  const ProductosContaMovil({super.key, required this.tiendaId, this.hoy});

  @override
  State<ProductosContaMovil> createState() => _ProductosContaMovilState();
}

class _ProductosContaMovilState extends State<ProductosContaMovil> {
  late final DateTime _hoy = hoyLocal(widget.hoy);
  late Periodo _p = Periodo.de(TipoPeriodo.mes, _hoy, _hoy);
  final _c = Cargador<Map<String, dynamic>>();
  ListaProductos _lista = ListaProductos.ganancia;

  @override
  void initState() {
    super.initState();
    alAparecer(this, _cargar);
  }

  @override
  void didUpdateWidget(ProductosContaMovil old) {
    super.didUpdateWidget(old);
    if (old.tiendaId != widget.tiendaId) {
      alAparecer(this, _cargar);
    }
  }

  Future<void> _cargar() => _c.cargar(this, () => getMapa('/contabilidad/reportes/rentabilidad/', {
        ..._p.params, 'limite': '300',
        if (widget.tiendaId != null) 'tienda_id': '${widget.tiendaId}',
      }));

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SelectorPeriodo(periodo: _p, hoy: _hoy, onCambio: (p) { setState(() => _p = p); _cargar(); }),
      Container(height: 1, color: CM.borde),
      Expanded(child: ColoredBox(
        color: CM.fondo,
        child: RefreshIndicator(
          color: CM.verde,
          onRefresh: _cargar,
          child: _c.datos == null
              ? estadoMovil(cargando: _c.cargando || !_c.error, error: _c.error, onReintentar: _cargar)
              : listaMovil(_piezas(context, _c.datos!)),
        ),
      )),
    ]);
  }

  List<Widget> _piezas(BuildContext context, Map<String, dynamic> d) {
    final ps = (d['productos'] as List? ?? const []).map((e) => ProductoConta.fromJson(e as Map)).toList();
    final sc = Map<String, dynamic>.from(d['sin_costo'] as Map? ?? {});
    final nSin = numI(sc['cantidad']);
    final revisar = paraRevisar(ps);
    final lista = switch (_lista) {
      ListaProductos.vendidos => [...ps]..sort((a, b) => b.cantidad.compareTo(a.cantidad)),
      ListaProductos.ganancia => [...ps]..sort((a, b) => b.ganancia.compareTo(a.ganancia)),
      ListaProductos.revisar => revisar,
    };
    final total = ps.fold<double>(0, (a, p) => a + p.vendido);
    final gan = ps.fold<double>(0, (a, p) => a + p.ganancia);

    return [
      if (nSin > 0)
        avisoMovil('Su ganancia sale igual a lo vendido. Toca para ver cuáles y corregirlos en Inventario.',
            negrita: '$nSin de ${numI(sc['total_productos'])} productos no tienen precio de compra.',
            onTap: () => hojaListaMovil(context, 'Sin precio de compra ($nSin)',
                [for (final n in (sc['nombres'] as List? ?? const [])) ('$n', '')])),
      Row(children: [
        Expanded(child: _kpi('Vendido', pesosCO(total), '${ps.length} producto${ps.length == 1 ? '' : 's'}')),
        const SizedBox(width: 8),
        Expanded(child: _kpi('Ganancia', pesosCO(gan),
            total > 0 ? 'margen ${(gan / total * 100).round()}%' : '—')),
      ]),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final l in ListaProductos.values)
            Padding(padding: const EdgeInsets.only(right: 6), child: _chip(l, l == ListaProductos.revisar ? revisar.length : null)),
        ]),
      ),
      cajaMovil(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        tituloCaja(switch (_lista) {
          ListaProductos.vendidos => 'Los que más se venden',
          ListaProductos.ganancia => 'Los que más ganancia dejan',
          ListaProductos.revisar => 'Para revisar',
        }, sub: switch (_lista) {
          ListaProductos.vendidos => 'unidades · vendido',
          ListaProductos.ganancia => 'ganancia · margen',
          ListaProductos.revisar => 'margen bajo o sin costo',
        }),
        if (lista.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(
              ps.isEmpty ? 'No se vendieron productos en este período.'
                  : 'Nada para revisar: todos tienen costo y buen margen ✓',
              textAlign: TextAlign.center, style: cf(size: 12, color: CM.gris2)),
          )
        else
          for (final (i, p) in lista.take(30).indexed) _fila(p, i, i == lista.take(30).length - 1),
        if (lista.length > 30)
          Padding(padding: const EdgeInsets.only(top: 6),
              child: Text('y ${lista.length - 30} más', textAlign: TextAlign.center, style: cf(size: 11, color: CM.gris2))),
      ])),
    ];
  }

  Widget _fila(ProductoConta p, int i, bool ultimo) {
    final colorM = !p.tieneCosto ? CM.gris2 : p.margen < margenBajo ? CM.rojo : p.margen < 55 ? CM.ambar : CM.verde;
    final cant = p.cantidad == p.cantidad.roundToDouble() ? '${p.cantidad.toInt()}' : p.cantidad.toStringAsFixed(1);
    final revisar = _lista == ListaProductos.revisar;
    return filaMovil(
      rank: revisar ? (p.tieneCosto ? '!' : '\$') : '${i + 1}',
      fondoIcono: revisar ? (p.tieneCosto ? const Color(0xFFFFE4E6) : const Color(0xFFFEF3C7)) : null,
      colorIcono: revisar ? (p.tieneCosto ? CM.rojo : CM.ambar) : null,
      titulo: p.nombre,
      detalle: revisar
          ? (p.tieneCosto
              ? 'Margen ${p.margen.round()}%: $cant und, deja ${pesosCO(p.ganancia)} de ${pesosCO(p.vendido)}'
              : 'Sin precio de compra · $cant und · vendido ${pesosCO(p.vendido)}')
          : '$cant und · vendido ${pesosCO(p.vendido)}',
      extra: revisar ? null : Padding(
        padding: const EdgeInsets.only(top: 4),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(value: p.tieneCosto ? (p.margen / 100).clamp(0.0, 1.0) : 0,
              minHeight: 5, backgroundColor: const Color(0xFFF1F5F9), color: colorM),
        ),
      ),
      valor: revisar ? null : _lista == ListaProductos.vendidos ? '$cant und' : pesosCO(p.ganancia),
      sub: revisar ? null : _lista == ListaProductos.vendidos
          ? pesosCO(p.vendido)
          : (p.tieneCosto ? '${p.margen.round()}%' : 'sin costo'),
      colorSub: _lista == ListaProductos.vendidos ? CM.gris2 : colorM,
      ultimo: ultimo,
    );
  }

  Widget _kpi(String t, String v, String s) => Container(
        padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
            border: Border.all(color: CM.borde, width: 1.5)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t, style: cf(size: 10.5, w: FontWeight.w700, color: CM.gris)),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
              child: Text(v, style: cf(size: 16, w: FontWeight.w800))),
          Text(s, style: cf(size: 10.5, color: CM.gris2)),
        ]),
      );

  Widget _chip(ListaProductos l, int? n) {
    final on = l == _lista;
    final t = switch (l) {
      ListaProductos.vendidos => 'Más vendidos',
      ListaProductos.ganancia => 'Más ganancia',
      ListaProductos.revisar => 'Para revisar',
    };
    return Semantics(
      button: true, selected: on,
      child: InkWell(
        onTap: () => setState(() => _lista = l),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(color: on ? CM.verde : Colors.white, borderRadius: BorderRadius.circular(20),
              border: Border.all(color: on ? CM.verde : CM.borde, width: 1.3)),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: t, style: cf(size: 11.5, w: FontWeight.w700, color: on ? Colors.white : const Color(0xFF334155))),
            if (n != null) TextSpan(text: '  $n', style: cf(size: 11, w: FontWeight.w600,
                color: on ? const Color(0xD9FFFFFF) : CM.gris2)),
          ])),
        ),
      ),
    );
  }
}
