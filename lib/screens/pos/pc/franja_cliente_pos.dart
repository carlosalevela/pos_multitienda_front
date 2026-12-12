// lib/screens/pos/pc/franja_cliente_pos.dart
//
// El cliente en «Lo que lleva el cliente»: una sola franja debajo del título.
// Sin cliente, una línea punteada «＋ Agregar cliente · opcional». Con
// cliente, franja verde con el nombre, el celular y lo importante (separados
// abiertos, lo que debe, descuento por nivel), más «Cambiar» y ✕.

import 'package:flutter/material.dart';

import '../../../models/cliente.dart';
import '../../clientes/widgets/clientes_movil.dart' show cf;
import '../../compras/pc/estilo_pc.dart' show EP;
import '../../clientes/widgets/cliente_contacto.dart' show celularLocal, pesosCO;
import 'cliente_pos_reglas.dart' show inicialDe;

/// «SEBASTIAN ORTIZ» → «Sebastian Ortiz». Lo que ya viene mezclado se deja.
String nombreBonito(String n) {
  final t = n.trim();
  if (t != t.toUpperCase() && t != t.toLowerCase()) return t;
  return t.split(RegExp(r'\s+')).where((p) => p.isNotEmpty)
      .map((p) => p[0].toUpperCase() + p.substring(1).toLowerCase()).join(' ');
}

String _pct(double p) => p.toStringAsFixed(p % 1 == 0 ? 0 : 1);

class FranjaClientePos extends StatelessWidget {
  final Cliente? cliente;
  /// Separados abiertos (el resumen del cliente, más fresco que la lista).
  final int separados;
  final VoidCallback onAgregar;
  final VoidCallback onQuitar;
  final EdgeInsets margen;
  const FranjaClientePos({super.key, required this.cliente, this.separados = 0, required this.onAgregar,
      required this.onQuitar, this.margen = const EdgeInsets.fromLTRB(14, 0, 14, 0)});

  @override
  Widget build(BuildContext context) {
    final c = cliente;
    if (c == null) {
      return Padding(
        padding: margen,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: const Key('pos_cliente'),
            borderRadius: BorderRadius.circular(12),
            onTap: onAgregar,
            child: CustomPaint(
              painter: _Punteado(),
              child: Container(
                height: 44,
                alignment: Alignment.center,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.person_add_alt_1_rounded, size: 17, color: EP.verde),
                  const SizedBox(width: 7),
                  Text('Agregar cliente', style: cf(size: 13.5, w: FontWeight.w700, color: EP.verde)),
                  Text(' · opcional', style: cf(size: 13, color: EP.gris3)),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    final cel = celularLocal(c.telefono);
    final celTxt = cel.length == 10 ? '${cel.substring(0, 3)} ${cel.substring(3, 6)} ${cel.substring(6)}' : c.telefono.trim();
    final debe = c.saldos?.credito ?? 0;
    final tier = c.tierInfo;
    final chips = <Widget>[
      if (separados > 0)
        _chip(separados == 1 ? '1 separado abierto' : '$separados separados abiertos', EP.azulFondo, EP.azul),
      if (debe > 0) _chip('Debe ${pesosCO(debe)}', EP.ambarFondo, EP.ambar),
      if (tier != null)
        _chip(tier.descuentoPct > 0 ? '${tier.nombre} · ${_pct(tier.descuentoPct)}% desc.' : tier.nombre,
            EP.blanco, EP.verde),
    ];
    final detalle = <Widget>[
      if (celTxt.isNotEmpty) Text(celTxt, style: cf(size: 12, color: EP.gris))
      else if ((c.cedulaNit ?? '').isNotEmpty) Text('CC ${c.cedulaNit}', style: cf(size: 12, color: EP.gris)),
      ...chips,
    ];
    return Padding(
      padding: margen,
      child: Container(
        key: const Key('pos_franja_cliente'),
        padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
        decoration: BoxDecoration(color: EP.verdeFondo, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          CircleAvatar(radius: 18, backgroundColor: EP.blanco,
              child: Text(inicialDe(c), style: cf(size: 14, w: FontWeight.w800, color: EP.verde))),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(nombreBonito(c.nombreCompleto), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: cf(size: 14, w: FontWeight.w800)),
            if (detalle.isNotEmpty) ...[
              const SizedBox(height: 3),
              Wrap(spacing: 6, runSpacing: 3, crossAxisAlignment: WrapCrossAlignment.center, children: detalle),
            ],
          ])),
          TextButton(
            key: const Key('pos_cambiar_cliente'),
            onPressed: onAgregar,
            style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: const Size(0, 34)),
            child: Text('Cambiar', style: cf(size: 12.5, w: FontWeight.w700, color: EP.verde)),
          ),
          IconButton(
            key: const Key('pos_quitar_cliente'),
            tooltip: 'Quitar cliente',
            onPressed: onQuitar,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded, size: 17, color: EP.gris),
          ),
        ]),
      ),
    );
  }

  Widget _chip(String t, Color fondo, Color tinta) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(6)),
        child: Text(t, style: cf(size: 11, w: FontWeight.w700, color: tinta)),
      );
}

class _Punteado extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = EP.verdeBorde
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)).deflate(.75);
    final path = Path()..addRRect(r);
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, (d + 5).clamp(0, m.length)), p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
