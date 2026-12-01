// Contabilidad › Vendedores en el celular: cuánto y cómo vendió cada persona.
// Solo dibuja; los datos llegan de VentasContaMovil.
// "Vendido" = productos; la compra de bonos que hizo cada uno va aparte.

import 'package:flutter/material.dart';

import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show CM, cf;
import '../../inventario/widgets/inventario_movil.dart' show formatoCompacto;

double _n(dynamic v) => v is num ? v.toDouble() : double.tryParse('${v ?? 0}') ?? 0.0;
int _i(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? 0}') ?? 0;

class VendedoresMovil extends StatefulWidget {
  final List<Map<String, dynamic>> empleados;
  final bool cargando, error;
  final VoidCallback onReintentar;
  const VendedoresMovil({super.key, required this.empleados, required this.cargando, required this.error,
      required this.onReintentar});

  @override
  State<VendedoresMovil> createState() => _VendedoresMovilState();
}

class _VendedoresMovilState extends State<VendedoresMovil> {
  final _abiertos = <int>{};

  @override
  Widget build(BuildContext context) {
    final es = [...widget.empleados]..sort((a, b) => _n(b['total_ventas']).compareTo(_n(a['total_ventas'])));
    if (widget.cargando && es.isEmpty) return const Center(child: CircularProgressIndicator(color: CM.verde));
    if (widget.error && es.isEmpty) {
      return _estado(Icons.cloud_off_rounded, 'No se pudo cargar', 'Revisa la conexión e intenta de nuevo.', boton: true);
    }
    if (es.isEmpty) return _estado(Icons.person_search_outlined, 'Sin ventas en el período', 'Prueba con otro período.');
    final total = es.fold<double>(0, (a, e) => a + _n(e['total_ventas']));
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
      itemCount: es.length + (es.length > 1 ? 0 : 1),
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        if (i >= es.length) {
          return Text('Con más vendedores salen ordenados de mayor a menor, cada uno con su parte del total.',
              textAlign: TextAlign.center, style: cf(size: 11, color: CM.gris2));
        }
        final e = es[i];
        final id = _i(e['empleado_id']);
        return _tarjeta(e, total, _abiertos.contains(id),
            () => setState(() => _abiertos.contains(id) ? _abiertos.remove(id) : _abiertos.add(id)));
      },
    );
  }

  Widget _tarjeta(Map<String, dynamic> e, double total, bool abierto, VoidCallback onTap) {
    final nombre = '${e['nombre'] ?? '—'}';
    final vendido = _n(e['total_ventas']);
    final num = _i(e['num_ventas']);
    final bonosT = _n(e['bonos_vendidos_total']);
    final bonosN = _i(e['bonos_vendidos_cantidad']);
    final medios = [
      ('Efectivo', _n(e['ventas_efectivo']), CM.verde),
      ('Tarjeta', _n(e['ventas_tarjeta']), const Color(0xFF6366F1)),
      ('Bonos', _n(e['ventas_bono']), const Color(0xFFD97706)),
      ('Transf.', _n(e['ventas_transferencia']), const Color(0xFF0EA5E9)),
      ('Crédito', _n(e['ventas_credito']), CM.rojo),
    ].where((m) => m.$2 > 0).toList();
    final sumaMedios = medios.fold<double>(0, (a, m) => a + m.$2);
    final nDev = _i(e['num_devoluciones']);
    final dev = _n(e['total_devoluciones']);
    final porDia = (e['ventas_por_dia'] as List? ?? const []).cast<Map>();
    final ps = nombre.trim().split(RegExp(r'\s+'));
    final ini = (ps.first.isEmpty ? '—' : ps.first[0] + (ps.length > 1 ? ps[1][0] : '')).toUpperCase();

    return Semantics(
      button: true,
      label: '$nombre: ${pesosCO(vendido)}',
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16),
                border: Border.all(color: CM.borde, width: 1.5)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Container(
                  width: 40, height: 40, alignment: Alignment.center,
                  decoration: BoxDecoration(color: CM.borde, borderRadius: BorderRadius.circular(12)),
                  child: Text(ini, style: cf(size: 14, w: FontWeight.w800, color: CM.verdeOs)),
                ),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 14, w: FontWeight.w800)),
                  Text('${total > 0 ? '${(vendido / total * 100).round()}% de lo vendido · ' : ''}'
                      '$num venta${num == 1 ? '' : 's'}', style: cf(size: 11, color: CM.gris2)),
                ])),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(pesosCO(vendido), style: cf(size: 16, w: FontWeight.w800)),
                  Text('en productos', style: cf(size: 10.5, w: FontWeight.w700, color: CM.verdeOs)),
                ]),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                _dato('Ventas', '$num'),
                const SizedBox(width: 6),
                _dato('Ticket', pesosCO(_n(e['promedio_venta']))),
                const SizedBox(width: 6),
                _dato('Bonos vendidos', bonosN == 0 ? '0' : '$bonosN · \$${formatoCompacto(bonosT)}'),
              ]),
              if (medios.isNotEmpty) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(height: 10, child: Row(children: [
                    for (final (i, m) in medios.indexed) ...[
                      if (i > 0) const SizedBox(width: 2),
                      Expanded(flex: (m.$2 / sumaMedios * 1000).round().clamp(1, 1000), child: Container(color: m.$3)),
                    ],
                  ])),
                ),
                const SizedBox(height: 6),
                Wrap(spacing: 10, runSpacing: 2, children: [
                  for (final m in medios)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 8, height: 8, decoration: BoxDecoration(color: m.$3, shape: BoxShape.circle)),
                      const SizedBox(width: 4),
                      Text('${m.$1} \$${formatoCompacto(m.$2)}', style: cf(size: 10.5, color: CM.gris)),
                    ]),
                ]),
              ],
              if (nDev > 0) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.fromLTRB(9, 6, 9, 6),
                  decoration: BoxDecoration(
                    color: dev <= 0 ? const Color(0xFFECFDF5) : const Color(0xFFFFF1F2),
                    borderRadius: BorderRadius.circular(9)),
                  child: Text(
                    dev < 0
                        ? '$nDev cambio${nDev == 1 ? '' : 's'} · las clientas pagaron ${pesosCO(-dev)} de diferencia'
                        : '$nDev cambio${nDev == 1 ? '' : 's'} o devolución${nDev == 1 ? '' : 'es'} · −${pesosCO(dev)}',
                    style: cf(size: 11.5, color: dev <= 0 ? const Color(0xFF065F46) : CM.rojo)),
                ),
              ],
              if (abierto && porDia.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text('DÍA POR DÍA', style: cf(size: 10.5, w: FontWeight.w800, color: CM.verdeOs, ls: .8)),
                const SizedBox(height: 4),
                for (final d in porDia) _filaDia(d, porDia),
              ],
              Align(
                alignment: Alignment.center,
                child: Icon(abierto ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    size: 20, color: const Color(0xFF94A3B8)),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _filaDia(Map d, List<Map> todos) {
    final max = todos.map((x) => _n(x['total'])).fold<double>(0, (a, b) => a > b ? a : b);
    final f = DateTime.tryParse('${d['fecha']}');
    const dias = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        SizedBox(width: 58, child: Text(f == null ? '${d['fecha']}' : '${dias[f.weekday - 1]} ${f.day}',
            style: cf(size: 11.5, color: CM.gris))),
        Expanded(child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: max <= 0 ? 0 : _n(d['total']) / max, minHeight: 8,
            backgroundColor: const Color(0xFFF1F5F9), color: const Color(0xFF6EE7B7)),
        )),
        const SizedBox(width: 8),
        SizedBox(width: 78, child: Text(pesosCO(_n(d['total'])), textAlign: TextAlign.right,
            style: cf(size: 11.5, w: FontWeight.w700))),
      ]),
    );
  }

  static Widget _dato(String k, String v) => Expanded(child: Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
        decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(k, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 10, w: FontWeight.w700, color: CM.gris2)),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
              child: Text(v, style: cf(size: 13, w: FontWeight.w800))),
        ]),
      ));

  Widget _estado(IconData i, String t, String s, {bool boton = false}) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 24),
        children: [
          Icon(i, size: 38, color: CM.borde2),
          const SizedBox(height: 10),
          Text(t, textAlign: TextAlign.center, style: cf(size: 15, w: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(s, textAlign: TextAlign.center, style: cf(size: 12.5, color: CM.gris)),
          if (boton) ...[
            const SizedBox(height: 14),
            Center(child: FilledButton.icon(
              onPressed: widget.onReintentar,
              style: FilledButton.styleFrom(backgroundColor: CM.verde),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text('Reintentar', style: cf(size: 13, w: FontWeight.w700, color: Colors.white)),
            )),
          ],
        ],
      );
}
