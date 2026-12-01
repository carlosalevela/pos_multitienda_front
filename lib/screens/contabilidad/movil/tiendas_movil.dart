// Contabilidad › Tiendas en el celular: una tarjeta por tienda, de la que
// más deja a la que menos, con su parte del total y los bonos vendidos aparte.

import 'package:flutter/material.dart';

import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show CM, cf;
import '../../inventario/widgets/inventario_movil.dart' show formatoCompacto;
import 'comun_movil.dart';

class TiendasMovil extends StatefulWidget {
  final DateTime? hoy;
  const TiendasMovil({super.key, this.hoy});

  @override
  State<TiendasMovil> createState() => _TiendasMovilState();
}

class _TiendasMovilState extends State<TiendasMovil> {
  late final DateTime _hoy = hoyLocal(widget.hoy);
  late Periodo _p = Periodo.de(TipoPeriodo.mes, _hoy, _hoy);
  final _c = Cargador<Map<String, dynamic>>();

  @override
  void initState() {
    super.initState();
    alAparecer(this, _cargar);
  }

  Future<void> _cargar() =>
      _c.cargar(this, () => getMapa('/contabilidad/reportes/comparativo-tiendas/', _p.params));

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
              : listaMovil(_piezas(_c.datos!)),
        ),
      )),
    ]);
  }

  List<Widget> _piezas(Map<String, dynamic> d) {
    final ts = (d['tiendas'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final tot = Map<String, dynamic>.from(d['totales'] as Map? ?? {});
    final ganTotal = numD(tot['utilidad_operativa']);
    final sumaPositiva = ts.fold<double>(0, (a, t) => a + (numD(t['utilidad_operativa']) > 0 ? numD(t['utilidad_operativa']) : 0));
    return [
      Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(18),
            gradient: const LinearGradient(colors: [CM.oscuro, CM.verdeOs],
                begin: Alignment.topLeft, end: Alignment.bottomRight)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${ts.length == 1 ? 'LA TIENDA' : 'LAS ${ts.length} TIENDAS'} · GANANCIA REAL',
              style: cf(size: 10.5, w: FontWeight.w700, color: const Color(0xCCFFFFFF), ls: .8)),
          const SizedBox(height: 2),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
              child: Text(pesosCO(ganTotal), style: cf(size: 28, w: FontWeight.w800,
                  color: ganTotal < 0 ? const Color(0xFFFECDD3) : Colors.white))),
          Text('Vendido en productos ${pesosCO(numD(tot['ventas_brutas']))} · ${numI(tot['num_ventas'])} ventas'
              '${numD(tot['bonos_vendidos']) > 0 ? '\n+ ${pesosCO(numD(tot['bonos_vendidos']))} en bonos vendidos' : ''}',
              style: cf(size: 12, color: const Color(0xE6FFFFFF), h: 1.35)),
        ]),
      ),
      if (ts.isEmpty)
        Text('No hay tiendas para mostrar.', textAlign: TextAlign.center, style: cf(size: 12, color: CM.gris2)),
      for (final (i, t) in ts.indexed) _tarjeta(t, i + 1, sumaPositiva),
    ];
  }

  Widget _tarjeta(Map<String, dynamic> t, int pos, double sumaPositiva) {
    final ven = numD(t['ventas_brutas']);
    final gan = numD(t['utilidad_operativa']);
    final nVen = numI(t['num_ventas']);
    final bonos = numD(t['bonos_vendidos']);
    final camb = numD(t['devoluciones']);
    final gastos = numD(t['gastos']);
    final sinNada = ven == 0 && gastos == 0 && bonos == 0 && camb == 0;
    final parte = sumaPositiva > 0 && gan > 0 ? gan / sumaPositiva : 0.0;
    String nombre(String n) => n.split(' ').map((p) => p.isEmpty ? p : p[0].toUpperCase() + p.substring(1).toLowerCase()).join(' ');

    Widget dato(String k, String v, {Color? c}) => Expanded(child: Container(
          padding: const EdgeInsets.fromLTRB(7, 6, 7, 6),
          decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(9)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(k, style: cf(size: 9.5, w: FontWeight.w700, color: CM.gris2)),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                child: Text(v, style: cf(size: 12, w: FontWeight.w800, color: c ?? CM.tinta))),
          ]),
        ));

    return Opacity(
      opacity: sinNada ? .6 : 1,
      child: cajaMovil(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 28, height: 28, alignment: Alignment.center,
            decoration: BoxDecoration(color: pos == 1 && gan > 0 ? CM.verde : CM.borde2, borderRadius: BorderRadius.circular(9)),
            child: Text('$pos', style: cf(size: 12, w: FontWeight.w800, color: pos == 1 && gan > 0 ? Colors.white : CM.oscuro)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(nombre('${t['tienda_nombre'] ?? '—'}'), maxLines: 2, overflow: TextOverflow.ellipsis,
              style: cf(size: 13.5, w: FontWeight.w800))),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(pesosCO(gan), style: cf(size: 15, w: FontWeight.w800, color: gan < 0 ? CM.rojo : CM.tinta)),
            Text(sinNada ? 'sin ventas'
                : 'ganancia${ven > 0 ? ' · ${(gan / (ven - camb) * 100).toStringAsFixed(1).replaceAll('.', ',')}%' : ''}',
                style: cf(size: 10.5, w: FontWeight.w700, color: gan < 0 ? CM.rojo : CM.verdeOs)),
          ]),
        ]),
        if (!sinNada) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: parte, minHeight: 7,
                backgroundColor: const Color(0xFFF1F5F9), color: CM.verde),
          ),
          const SizedBox(height: 8),
          Row(children: [
            // Valores chicos completos ($11.500, no $12K).
            dato('Vendido', ven < 100000 ? pesosCO(ven) : '\$${formatoCompacto(ven)}'),
            const SizedBox(width: 5),
            dato('Ventas', '$nVen'),
            const SizedBox(width: 5),
            dato('Ticket', pesosCO(numD(t['ticket']))),
            const SizedBox(width: 5),
            dato('Cambios', camb == 0 ? '0' : '${camb < 0 ? '+' : '−'}\$${formatoCompacto(camb.abs())}',
                c: camb < 0 ? CM.verdeOs : camb > 0 ? CM.rojo : null),
          ]),
          if (gastos > 0 && ven == 0)
            notaMovil('Tuvo ${pesosCO(gastos)} en gastos sin ventas en el período.',
                fondo: const Color(0xFFFFF1F2), color: CM.rojo),
          if (bonos > 0)
            notaMovil(
                '+ ${numI(t['num_bonos_vendidos'])} bono${numI(t['num_bonos_vendidos']) == 1 ? '' : 's'} vendido${numI(t['num_bonos_vendidos']) == 1 ? '' : 's'} '
                'por ${pesosCO(bonos)}${bonos > ven * 2 ? ': casi todo lo del período fue venta de bonos' : ''}',
                fondo: const Color(0xFFFFFBEB), color: const Color(0xFF92400E)),
        ],
      ])),
    );
  }
}
