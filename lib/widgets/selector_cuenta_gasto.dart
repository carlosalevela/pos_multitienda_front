// lib/widgets/selector_cuenta_gasto.dart
//
// «¿De qué cuenta sale?» para un gasto pagado por transferencia o tarjeta.
// Sin cuenta, un gasto así no sale de ningún lado: ni del cajón (solo cuenta
// el efectivo) ni del extracto de una cuenta. Carga las cuentas activas de
// la tienda y muestra las del método (tarjeta → datáfonos; transferencia →
// las demás). Si hay una sola, queda elegida.

import 'package:flutter/material.dart';

import '../models/cuenta_bancaria.dart';
import '../services/cuenta_bancaria_service.dart';

/// Las cuentas que sirven para ese método.
List<CuentaBancaria> cuentasDelMetodo(List<CuentaBancaria> l, String metodo) {
  if (metodo != 'transferencia' && metodo != 'tarjeta') return const [];
  return l.where((c) => c.activo && (metodo == 'tarjeta' ? c.tipo == 'tarjeta' : c.tipo != 'tarjeta')).toList();
}

class SelectorCuentaGasto extends StatefulWidget {
  final int? tiendaId;
  final String metodo;
  final int? valor;
  final ValueChanged<int?> onCambio;
  /// Avisa cuántas cuentas hay para el método (si hay, hay que elegir una).
  final ValueChanged<int>? onCuantas;
  final Color color;
  final Future<List<CuentaBancaria>> Function(int tiendaId)? cargar; // pruebas

  const SelectorCuentaGasto({
    super.key,
    required this.tiendaId,
    required this.metodo,
    required this.valor,
    required this.onCambio,
    this.onCuantas,
    this.color = const Color(0xFF047857),
    this.cargar,
  });

  @override
  State<SelectorCuentaGasto> createState() => _SelectorCuentaGastoState();
}

class _SelectorCuentaGastoState extends State<SelectorCuentaGasto> {
  List<CuentaBancaria>? _todas;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(covariant SelectorCuentaGasto old) {
    super.didUpdateWidget(old);
    if (old.tiendaId != widget.tiendaId) {
      _todas = null;
      _cargar();
    } else if (old.metodo != widget.metodo) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _avisar());
    }
  }

  Future<void> _cargar() async {
    final t = widget.tiendaId;
    List<CuentaBancaria> l;
    try {
      l = t == null ? const [] : await (widget.cargar ?? CuentaBancariaService().listar)(t);
    } catch (_) {
      l = const [];
    }
    if (!mounted) return;
    setState(() => _todas = l);
    _avisar();
  }

  /// Avisa cuántas hay y, si hay una sola, la deja elegida.
  void _avisar() {
    if (!mounted || _todas == null) return;
    final l = cuentasDelMetodo(_todas!, widget.metodo);
    widget.onCuantas?.call(l.length);
    if (l.length == 1 && widget.valor != l.first.id) {
      widget.onCambio(l.first.id);
    } else if (widget.valor != null && !l.any((c) => c.id == widget.valor)) {
      widget.onCambio(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.metodo != 'transferencia' && widget.metodo != 'tarjeta') return const SizedBox.shrink();
    final todas = _todas;
    if (todas == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
      );
    }
    final tarjeta = widget.metodo == 'tarjeta';
    final cuentas = cuentasDelMetodo(todas, widget.metodo);
    if (cuentas.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          'Esta tienda no tiene ${tarjeta ? 'datáfonos' : 'cuentas'} en Configuración › Cuentas: '
          'el gasto queda sin cuenta.',
          style: TextStyle(fontSize: 12, color: Colors.amber.shade900),
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 10),
      Text(tarjeta ? '¿Con qué tarjeta se pagó?' : '¿De qué cuenta sale la plata?',
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      for (final c in cuentas)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Material(
            color: widget.valor == c.id ? widget.color.withValues(alpha: 0.07) : Colors.white,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              key: Key('gasto_cuenta_${c.id}'),
              borderRadius: BorderRadius.circular(10),
              onTap: () => widget.onCambio(c.id),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: widget.valor == c.id ? widget.color : const Color(0xFFE2E8F0),
                      width: widget.valor == c.id ? 1.6 : 1),
                ),
                child: Row(children: [
                  Icon(widget.valor == c.id ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                      size: 18, color: widget.valor == c.id ? widget.color : Colors.grey.shade500),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(c.nombre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  ),
                  if (c.numero.isNotEmpty) Text(c.numero, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }
}
