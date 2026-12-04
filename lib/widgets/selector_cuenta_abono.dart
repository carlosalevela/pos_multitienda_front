// lib/widgets/selector_cuenta_abono.dart
//
// "¿A qué cuenta entró?" para los abonos a crédito por transferencia o
// tarjeta. Carga las cuentas activas de la tienda de la venta. Así el abono
// sale en el extracto de esa cuenta (Contabilidad › Cuentas).

import 'package:flutter/material.dart';

import '../models/cuenta_bancaria.dart';
import '../services/cuenta_bancaria_service.dart';

class SelectorCuentaAbono extends StatefulWidget {
  final int? tiendaId;
  final Color color;
  final ValueChanged<int?> onCambio;
  /// Avisa si hay cuentas (si hay, hay que elegir una).
  final ValueChanged<bool>? onHayCuentas;
  final Future<List<CuentaBancaria>> Function(int tiendaId)? cargar;   // pruebas

  const SelectorCuentaAbono({
    super.key,
    required this.tiendaId,
    required this.onCambio,
    this.onHayCuentas,
    this.color = const Color(0xFF006C49),
    this.cargar,
  });

  @override
  State<SelectorCuentaAbono> createState() => _SelectorCuentaAbonoState();
}

class _SelectorCuentaAbonoState extends State<SelectorCuentaAbono> {
  List<CuentaBancaria>? _cuentas;
  int? _sel;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final t = widget.tiendaId;
    final l = t == null
        ? const <CuentaBancaria>[]
        : await (widget.cargar ?? CuentaBancariaService().listar)(t);
    if (!mounted) return;
    final activas = l.where((c) => c.activo).toList();
    setState(() {
      _cuentas = activas;
      if (activas.length == 1) _sel = activas.first.id;
    });
    widget.onHayCuentas?.call(activas.isNotEmpty);
    widget.onCambio(_sel);
  }

  @override
  Widget build(BuildContext context) {
    final cuentas = _cuentas;
    if (cuentas == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
      );
    }
    if (cuentas.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text('Esta tienda no tiene cuentas registradas.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('¿A qué cuenta entró?', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      for (final c in cuentas)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Material(
            color: _sel == c.id ? widget.color.withValues(alpha: 0.07) : Colors.white,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () {
                setState(() => _sel = c.id);
                widget.onCambio(c.id);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: _sel == c.id ? widget.color : const Color(0xFFE2E8F0),
                      width: _sel == c.id ? 1.6 : 1),
                ),
                child: Row(children: [
                  Icon(_sel == c.id ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                      size: 18, color: _sel == c.id ? widget.color : Colors.grey.shade500),
                  const SizedBox(width: 8),
                  Expanded(child: Text(c.nombre,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600))),
                  if (c.numero.isNotEmpty)
                    Text(c.numero, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }
}
