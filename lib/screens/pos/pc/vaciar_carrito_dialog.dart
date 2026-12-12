// lib/screens/pos/pc/vaciar_carrito_dialog.dart
//
// «¿Vaciar el carrito?»: muestra qué se va a borrar y ofrece dejar la venta
// en espera si el cliente vuelve en un rato.

import 'package:flutter/material.dart';

import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show cf;
import '../../compras/pc/estilo_pc.dart' show EP;

enum AccionVaciar { vaciar, espera }

class LineaVaciar {
  final String nombre;
  final int cantidad;
  final double subtotal;
  const LineaVaciar({required this.nombre, required this.cantidad, required this.subtotal});
}

/// null = cancelar.
Future<AccionVaciar?> confirmarVaciarCarrito(BuildContext context,
        {required List<LineaVaciar> lineas, required double total, String? cliente}) =>
    showDialog<AccionVaciar>(
      context: context,
      barrierColor: const Color(0x6B061E14),
      builder: (_) => VaciarCarritoDialog(lineas: lineas, total: total, cliente: cliente),
    );

class VaciarCarritoDialog extends StatelessWidget {
  final List<LineaVaciar> lineas;
  final double total;
  final String? cliente;
  const VaciarCarritoDialog({super.key, required this.lineas, required this.total, this.cliente});

  @override
  Widget build(BuildContext context) {
    final unidades = lineas.fold<int>(0, (s, l) => s + l.cantidad);
    final resto = lineas.length - 3;
    return Dialog(
      backgroundColor: EP.blanco,
      surfaceTintColor: EP.blanco,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(
                width: 42, height: 42,
                decoration: BoxDecoration(color: EP.rojoFondo, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.delete_outline_rounded, color: EP.rojo, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('¿Vaciar el carrito?', style: cf(size: 17, w: FontWeight.w800)),
                Text('Se borra todo lo que llevas de esta venta.', style: cf(size: 12.5, color: EP.gris)),
              ])),
            ]),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              decoration: BoxDecoration(color: EP.grisFondo, borderRadius: BorderRadius.circular(12)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final l in lineas.take(3))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      SizedBox(width: 30, child: Text('${l.cantidad}×', style: cf(size: 13, w: FontWeight.w700, color: EP.gris))),
                      Expanded(child: Text(l.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 13))),
                      Text(pesosCO(l.subtotal), style: cf(size: 13, w: FontWeight.w700)),
                    ]),
                  ),
                if (resto > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text('y $resto ${resto == 1 ? 'producto más' : 'productos más'}',
                        key: const Key('vc_resto'), style: cf(size: 12.5, color: EP.gris)),
                  ),
                const Divider(height: 16, color: EP.borde),
                Row(children: [
                  Expanded(child: Text(
                    '$unidades ${unidades == 1 ? 'unidad' : 'unidades'}${cliente == null ? '' : ' · $cliente'}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 12.5, color: EP.gris))),
                  Text(pesosCO(total), key: const Key('vc_total'), style: cf(size: 17, w: FontWeight.w800)),
                ]),
              ]),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
              decoration: BoxDecoration(color: EP.verdeFondo, borderRadius: BorderRadius.circular(10)),
              child: Row(children: [
                const Icon(Icons.pause_circle_outline_rounded, size: 18, color: EP.verde),
                const SizedBox(width: 8),
                Expanded(child: Text('¿El cliente vuelve en un rato? Déjala en espera y atiende a otro.',
                    style: cf(size: 12.5, color: EP.verde, h: 1.35))),
              ]),
            ),
            const SizedBox(height: 16),
            Row(children: [
              TextButton(
                key: const Key('vc_cancelar'),
                onPressed: () => Navigator.pop(context),
                child: Text('Cancelar', style: cf(size: 13.5, w: FontWeight.w600, color: EP.gris)),
              ),
              const Spacer(),
              OutlinedButton.icon(
                key: const Key('vc_espera'),
                onPressed: () => Navigator.pop(context, AccionVaciar.espera),
                icon: const Icon(Icons.pause_rounded, size: 18),
                style: OutlinedButton.styleFrom(
                  foregroundColor: EP.verde,
                  side: const BorderSide(color: EP.verdeBorde, width: 1.5),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                label: Text('Dejar en espera', style: cf(size: 13.5, w: FontWeight.w700, color: EP.verde)),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                key: const Key('vc_vaciar'),
                onPressed: () => Navigator.pop(context, AccionVaciar.vaciar),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                style: FilledButton.styleFrom(
                  backgroundColor: EP.rojo,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                label: Text('Vaciar', style: cf(size: 13.5, w: FontWeight.w700, color: Colors.white)),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
