// Contabilidad › Finanzas en el celular: estado de resultados paso a paso,
// punto de equilibrio explicado, flujo de caja por turno y cuentas.
// Las reglas son las del Dashboard: bonos aparte, cambios que no restan como
// venta perdida y ganancia real.

import 'package:flutter/material.dart';

import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show CM, cf;
import 'comun_movil.dart';

class DatosFinanzas {
  final Map<String, dynamic> estado, pe, flujo;
  /// Cuentas por tienda: [(nombre de la tienda, cuentas)].
  final List<(String, List<Map<String, dynamic>>)> cuentas;
  const DatosFinanzas(this.estado, this.pe, this.flujo, this.cuentas);
}

class FinanzasMovil extends StatefulWidget {
  final int? tiendaId;
  /// Para las cuentas con "Todas las tiendas".
  final List<Map<String, dynamic>> tiendas;
  final DateTime? hoy;
  const FinanzasMovil({super.key, required this.tiendaId, this.tiendas = const [], this.hoy});

  @override
  State<FinanzasMovil> createState() => _FinanzasMovilState();
}

class _FinanzasMovilState extends State<FinanzasMovil> {
  late final DateTime _hoy = hoyLocal(widget.hoy);
  late Periodo _p = Periodo.de(TipoPeriodo.mes, _hoy, _hoy);
  final _c = Cargador<DatosFinanzas>();
  bool _todosTurnos = false;
  final _fijosCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    alAparecer(this, _cargar);
  }

  @override
  void didUpdateWidget(FinanzasMovil old) {
    super.didUpdateWidget(old);
    if (old.tiendaId != widget.tiendaId || old.tiendas.length != widget.tiendas.length) {
      alAparecer(this, _cargar);
    }
  }

  @override
  void dispose() {
    _fijosCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargar() => _c.cargar(this, () async {
        final q = {..._p.params, if (widget.tiendaId != null) 'tienda_id': '${widget.tiendaId}'};
        const r = '/contabilidad/reportes/';
        // Las cuentas son por tienda: con "Todas" se piden las de cada una.
        final tiendasCuentas = widget.tiendaId != null
            ? [<String, dynamic>{'id': widget.tiendaId, 'nombre': ''}]
            : widget.tiendas;
        final res = await Future.wait([
          getMapa('${r}estado-resultados/', q),
          getMapa('${r}punto-equilibrio/', q),
          getMapa('${r}flujo-caja/', q),
          Future.wait([
            for (final t in tiendasCuentas)
              getLista('/config/cuentas/${t['id']}/resumen/')
                  .then((l) => ('${t['nombre'] ?? ''}', l.map((e) => Map<String, dynamic>.from(e as Map)).toList()))
                  .catchError((_) => ('${t['nombre'] ?? ''}', <Map<String, dynamic>>[])),
          ]),
        ]);
        return DatosFinanzas(res[0] as Map<String, dynamic>, res[1] as Map<String, dynamic>,
            res[2] as Map<String, dynamic>, res[3] as List<(String, List<Map<String, dynamic>>)>);
      });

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

  List<Widget> _piezas(DatosFinanzas d) => [
        _estado(d.estado),
        _puntoEquilibrio(d.pe),
        _flujo(d.flujo),
        _cuentas(d.cuentas),
      ];

  // ── Estado de resultados ──

  Widget _estado(Map<String, dynamic> e) {
    final ing = Map<String, dynamic>.from(e['ingresos'] as Map? ?? {});
    final ventas = numD(ing['ventas_brutas']);
    final cambios = numD(ing['menos_devoluciones']);
    final ingresos = numD(ing['ingresos_netos']);
    final costo = numD(e['costo_ventas']);
    final margen = numD(e['margen_bruto']);
    final gastos = Map<String, dynamic>.from(e['gastos_operativos'] as Map? ?? {});
    final detalle = (gastos['detalle'] as List? ?? const []).cast<Map>();
    final averias = numD((e['averias'] as Map?)?['perdida_neta']);
    final ganancia = numD(e['utilidad_operativa']);
    final bonos = Map<String, dynamic>.from(ing['bonos_vendidos'] as Map? ?? {});
    final descuentos = numD(ing['menos_descuentos']);
    String pct(double v) => ingresos > 0 ? '${(v / ingresos * 100).toStringAsFixed(1).replaceAll('.', ',')}%' : '';

    Widget linea(String k, String v, {String? pc, Color? c, bool parcial = false, bool total = false,
        bool sub = false, String? n}) {
      final estilo = cf(size: total ? 13.5 : sub ? 11.5 : 12.5,
          w: total ? FontWeight.w800 : parcial ? FontWeight.w700 : FontWeight.w500,
          color: total ? CM.oscuro : sub ? CM.gris2 : const Color(0xFF334155));
      return Container(
        margin: parcial ? const EdgeInsets.symmetric(vertical: 2) : EdgeInsets.zero,
        padding: EdgeInsets.fromLTRB(sub ? 14 : parcial ? 8 : 0, total ? 8 : 5, parcial ? 8 : 0, 5),
        decoration: total
            ? const BoxDecoration(border: Border(top: BorderSide(color: CM.borde2, width: 1.5)))
            : parcial
                ? BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8))
                : sub ? null : const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9)))),
        child: Row(children: [
          Expanded(child: Text.rich(TextSpan(style: estilo, children: [
            TextSpan(text: k),
            if (n != null) TextSpan(text: '  $n', style: cf(size: 10.5, color: CM.gris2, w: FontWeight.w600)),
            if (pc != null && pc.isNotEmpty) TextSpan(text: '  $pc', style: cf(size: 10.5, color: CM.gris2, w: FontWeight.w600)),
          ]))),
          Text(v, style: estilo.copyWith(color: c ?? (total ? (ganancia < 0 ? CM.rojo : CM.oscuro) : null),
              fontWeight: sub ? FontWeight.w600 : FontWeight.w800)),
        ]),
      );
    }

    return cajaMovil(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      tituloCaja('Estado de resultados', sub: 'el "P&L"'),
      linea('Ventas de productos', pesosCO(ventas), n: '${numI(ing['num_ventas'])}'),
      if (descuentos > 0) linea('(ya con descuentos de ${pesosCO(descuentos)})', '', sub: true),
      if (cambios != 0)
        linea(cambios < 0 ? '+ Cambios (pagaron diferencia)' : '− Cambios y devoluciones',
            '${cambios < 0 ? '+' : '−'}${pesosCO(cambios.abs())}',
            n: '${numI(ing['num_devoluciones'])}', c: cambios < 0 ? CM.verdeOs : CM.rojo),
      linea('= Ingresos', pesosCO(ingresos), parcial: true),
      linea('− Costo de la mercancía', '−${pesosCO(costo)}', c: CM.rojo),
      linea('= Margen bruto', pesosCO(margen), pc: pct(margen), parcial: true),
      linea('− Gastos', '−${pesosCO(numD(gastos['total']))}', c: CM.rojo),
      for (final g in detalle)
        linea('${g['categoria']} (${g['cantidad']})', pesosCO(numD(g['total'])), sub: true),
      if (averias > 0) linea('− Averías', '−${pesosCO(averias)}', c: CM.rojo),
      linea('= Ganancia', pesosCO(ganancia), pc: pct(ganancia), total: true),
      if (numI(bonos['cantidad']) > 0)
        notaMovil('Aparte: ${numI(bonos['cantidad'])} bonos vendidos por ${pesosCO(numD(bonos['total']))} '
            '(entró la plata; cuentan como venta cuando se gasten).',
            fondo: const Color(0xFFFFFBEB), color: const Color(0xFF92400E)),
      if (costo == 0 && ventas > 0)
        notaMovil('No hay costo registrado para lo vendido: la ganancia sale igual a lo vendido. '
            'Pon el precio de compra en los productos para verla real.'),
    ]));
  }

  // ── Punto de equilibrio ──

  Widget _puntoEquilibrio(Map<String, dynamic> pe) {
    final ingresos = numD(pe['ingresos_netos']);
    final fijos = numD(pe['gastos_fijos']);
    final mcPct = numD(pe['margen_contribucion_pct']);
    final detalleFijos = (pe['detalle_gastos_fijos'] as List? ?? const []).cast<Map>();
    final hipotesis = double.tryParse(_fijosCtrl.text.replaceAll('.', '').replaceAll(',', '').trim()) ?? 0;
    final usarFijos = fijos > 0 ? fijos : hipotesis;
    final necesita = mcPct > 0 && usarFijos > 0 ? usarFijos / (mcPct / 100) : 0.0;
    final avance = necesita > 0 ? (ingresos / necesita).clamp(0.0, 1.0) : 0.0;

    return cajaMovil(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      tituloCaja('Punto de equilibrio', sub: '¿cuánto hay que vender?'),
      if (fijos == 0) ...[
        avisoMovil('(arriendo, servicios, nómina). Sin ellos no se puede saber cuánto hay que vender para no perder. '
            'Regístralos como gastos de tipo "fijo".', negrita: 'No hay gastos fijos registrados en este período'),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: Text('Prueba con tus gastos fijos del mes:', style: cf(size: 12, color: CM.gris))),
          SizedBox(
            width: 120,
            child: TextField(
              controller: _fijosCtrl,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              style: cf(size: 13, w: FontWeight.w700),
              decoration: InputDecoration(
                isDense: true, prefixText: '\$ ', hintText: '1.500.000',
                hintStyle: cf(size: 13, color: const Color(0xFFCBD5E1)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: CM.borde2)),
              ),
            ),
          ),
        ]),
      ] else ...[
        for (final g in detalleFijos)
          filaMovil(titulo: '${g['categoria']}', valor: pesosCO(numD(g['total'])), ultimo: g == detalleFijos.last),
      ],
      if (necesita > 0) ...[
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(value: avance, minHeight: 12,
              backgroundColor: const Color(0xFFF1F5F9), color: avance >= 1 ? CM.verde : CM.ambar),
        ),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: Text.rich(TextSpan(style: cf(size: 12), children: [
            const TextSpan(text: 'Vas en '),
            TextSpan(text: pesosCO(ingresos), style: cf(size: 12, w: FontWeight.w800)),
          ]))),
          Text.rich(TextSpan(style: cf(size: 12), children: [
            const TextSpan(text: 'Necesitas '),
            TextSpan(text: pesosCO(necesita), style: cf(size: 12, w: FontWeight.w800)),
          ])),
        ]),
        notaMovil(avance >= 1
            ? 'Ya cubriste lo fijo: lo que vendas de aquí en adelante es ganancia.'
            : 'Te faltan ${pesosCO(necesita - ingresos)} para cubrir lo fijo. '
                'De cada \$100 que vendes, \$${mcPct.round()} ayudan a pagarlo.'),
      ],
    ]));
  }

  // ── Flujo de caja ──

  Widget _flujo(Map<String, dynamic> f) {
    final r = Map<String, dynamic>.from(f['resumen'] as Map? ?? {});
    final ses = (f['sesiones'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final dif = numD(r['total_diferencias']);
    // Primero los turnos con diferencia; luego los de más movimiento.
    final orden = [...ses]..sort((a, b) {
        final da = numD(a['diferencia']).abs() >= 1 ? 1 : 0, db = numD(b['diferencia']).abs() >= 1 ? 1 : 0;
        if (da != db) return db - da;
        return numD((b['entradas'] as Map?)?['total']).compareTo(numD((a['entradas'] as Map?)?['total']));
      });
    final ver = _todosTurnos ? orden : orden.take(4).toList();
    Widget l(String k, String v, {Color? c, bool parcial = false}) => Container(
          padding: EdgeInsets.fromLTRB(parcial ? 8 : 0, 5, parcial ? 8 : 0, 5),
          margin: parcial ? const EdgeInsets.symmetric(vertical: 2) : EdgeInsets.zero,
          decoration: parcial ? BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8)) : null,
          child: Row(children: [
            Expanded(child: Text(k, style: cf(size: 12.5, w: parcial ? FontWeight.w700 : FontWeight.w500,
                color: const Color(0xFF334155)))),
            Text(v, style: cf(size: 12.5, w: FontWeight.w800, color: c ?? CM.tinta)),
          ]),
        );

    return cajaMovil(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      tituloCaja('Flujo de caja', sub: '${numI(r['num_sesiones'])} turno${numI(r['num_sesiones']) == 1 ? '' : 's'}'),
      if (ses.isEmpty)
        Text('No hay turnos de caja en este período.', style: cf(size: 12, color: CM.gris2))
      else ...[
        l('Entró a las cajas', '+${pesosCO(numD(r['total_entradas']))}', c: CM.verdeOs),
        l('Salió (gastos y devoluciones)', '−${pesosCO(numD(r['total_salidas']))}', c: CM.rojo),
        l('= Flujo del período', pesosCO(numD(r['flujo_neto'])), parcial: true),
        // Faltantes y sobrantes aparte: sumados, un sobrante tapaba un faltante.
        if (r['faltantes'] is Map || r['sobrantes'] is Map) ...[
          l('Faltantes en cierres', numD((r['faltantes'] as Map?)?['total']) == 0 ? pesosCO(0)
              : '−${pesosCO(numD((r['faltantes'] as Map?)?['total']).abs())}',
              c: numD((r['faltantes'] as Map?)?['total']) < 0 ? CM.rojo : CM.verdeOs),
          l('Sobrantes en cierres', numD((r['sobrantes'] as Map?)?['total']) == 0 ? pesosCO(0)
              : '+${pesosCO(numD((r['sobrantes'] as Map?)?['total']))}',
              c: numD((r['sobrantes'] as Map?)?['total']) > 0 ? CM.ambar : CM.verdeOs),
        ] else
          l('Diferencias en los cierres', '${dif > 0 ? '+' : dif < 0 ? '−' : ''}${pesosCO(dif.abs())}',
              c: dif < 0 ? CM.rojo : dif > 0 ? CM.ambar : CM.verdeOs),
        const SizedBox(height: 6),
        for (final (i, s) in ver.indexed) _turno(s, i == ver.length - 1),
        if (ses.length > 4)
          TextButton(
            onPressed: () => setState(() => _todosTurnos = !_todosTurnos),
            child: Text(_todosTurnos ? 'Ver menos' : 'Ver los ${ses.length} turnos',
                style: cf(size: 12, w: FontWeight.w700, color: CM.verdeOs)),
          ),
      ],
    ]));
  }

  Widget _turno(Map<String, dynamic> s, bool ultimo) {
    final f = DateTime.tryParse('${s['fecha']}');
    final ent = numD((s['entradas'] as Map?)?['total']);
    final sal = s['salidas'] is Map ? numD((s['salidas'] as Map)['total']) : numD(s['salidas']);
    final dif = numD(s['diferencia']);
    final emp = '${s['empleado'] ?? '—'}'.trim().split(RegExp(r'\s+'));
    final quien = emp.length > 1 ? '${emp.first} ${emp[1][0]}.' : emp.first;
    final abierta = s['estado'] == 'abierta';
    final chip = abierta
        ? ('Abierta', const Color(0xFFE0F2FE), const Color(0xFF075985))
        : dif.abs() < 1
            ? ('Exacto', const Color(0xFFD1FAE5), const Color(0xFF065F46))
            : dif > 0
                ? ('+${pesosCO(dif)}', const Color(0xFFFEF3C7), const Color(0xFF92400E))
                : ('−${pesosCO(-dif)}', const Color(0xFFFFE4E6), const Color(0xFF9F1239));
    return filaMovil(
      rank: f == null ? '—' : '${f.day}',
      titulo: '$quien · turno #${s['sesion_id']}',
      detalle: [
        if (ent == 0 && sal == 0) 'sin movimiento' else 'entró ${pesosCO(ent)}${sal > 0 ? ' · salió ${pesosCO(sal)}' : ''}',
        if (numD(s['monto_inicial']) == 0) 'abrió sin base',
      ].join(' · '),
      cola: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: chip.$2, borderRadius: BorderRadius.circular(7)),
        child: Text(chip.$1, style: cf(size: 10.5, w: FontWeight.w800, color: chip.$3)),
      ),
      ultimo: ultimo,
    );
  }

  // ── Cuentas ──

  Widget _cuentas(List<(String, List<Map<String, dynamic>>)> grupos) {
    final conCuentas = grupos.where((g) => g.$2.isNotEmpty).toList();
    final varias = widget.tiendaId == null;
    (Color, Color, IconData) estilo(String tipo) => switch (tipo) {
          'nequi' || 'daviplata' => (const Color(0xFFF3E8FF), const Color(0xFF7C3AED), Icons.phone_android_rounded),
          'tarjeta' => (const Color(0xFFE0E7FF), const Color(0xFF4F46E5), Icons.credit_card_rounded),
          _ => (const Color(0xFFE0F2FE), const Color(0xFF0369A1), Icons.account_balance_rounded),
        };
    return cajaMovil(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      tituloCaja('Cuentas', sub: 'lo que ha entrado a cada una'),
      if (conCuentas.isEmpty)
        Text(grupos.isEmpty ? 'Escoge una tienda para ver sus cuentas.' : 'No hay cuentas registradas.',
            style: cf(size: 12, color: CM.gris2))
      else
        for (final g in conCuentas) ...[
          if (varias)
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 2),
              child: Text(g.$1.toUpperCase(), style: cf(size: 10.5, w: FontWeight.w800, color: CM.verdeOs, ls: .6)),
            ),
          for (final (i, c) in g.$2.indexed)
            filaMovil(
              icono: estilo('${c['tipo']}').$3, fondoIcono: estilo('${c['tipo']}').$1, colorIcono: estilo('${c['tipo']}').$2,
              titulo: '${c['tipo_display'] ?? c['tipo']} · ${c['nombre']}',
              detalle: '${c['numero'] ?? ''}'.length > 4 ? '…${'${c['numero']}'.substring('${c['numero']}'.length - 4)}' : null,
              valor: pesosCO(numD(c['total_acumulado'])),
              sub: numD(c['sesion_total']) > 0 ? 'hoy ${pesosCO(numD(c['sesion_total']))}' : null,
              ultimo: i == g.$2.length - 1,
            ),
        ],
    ]));
  }
}
