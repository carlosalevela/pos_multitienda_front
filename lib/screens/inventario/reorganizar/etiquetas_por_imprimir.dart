// lib/screens/inventario/reorganizar/etiquetas_por_imprimir.dart
//
// Lo que cambió de código al reorganizar necesita etiqueta nueva. Aquí se
// elige la tienda (cuántas van según las unidades que hay allá), se ajusta
// la cantidad y se imprimen todas de una vez en el rollo.

import 'package:flutter/material.dart';

import '../../../services/etiqueta_service.dart' show LoteItem;
import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show CM, cf;
import '../../etiquetas/imprimir_rollo.dart';
import '../widgets/inventario_movil.dart' show TiendaMovil;

typedef ImprimirEtiquetas = Future<String?> Function(List<LoteItem> items);

class EtiquetasPorImprimir extends StatefulWidget {
  final List<Map<String, dynamic>> etiquetas;
  final List<TiendaMovil> tiendas;
  final int tienda;
  final ImprimirEtiquetas imprimir;
  /// Texto con la impresora y el rollo que se van a usar.
  final Future<String> Function() rollo;
  /// Ids que ya se imprimieron en esta sesión.
  final Set<Object?> impresas;
  final ValueChanged<Set<Object?>> onImpresas;

  const EtiquetasPorImprimir({
    super.key,
    required this.etiquetas,
    required this.tiendas,
    required this.tienda,
    required this.imprimir,
    required this.rollo,
    required this.impresas,
    required this.onImpresas,
  });

  @override
  State<EtiquetasPorImprimir> createState() => _EtiquetasPorImprimirState();
}

class _EtiquetasPorImprimirState extends State<EtiquetasPorImprimir> {
  late int _tienda = widget.tienda;
  final Map<Object?, int> _cant = {};
  bool _imprimiendo = false;
  String? _error;
  String _rollo = '';

  @override
  void initState() {
    super.initState();
    _llenar();
    widget.rollo().then((r) { if (mounted) setState(() => _rollo = r); });
  }

  /// Tiendas donde hay unidades de lo que cambió de código.
  List<TiendaMovil> get _tiendasConUnidades {
    final ids = <String>{
      for (final e in widget.etiquetas) ...((e['por_tienda'] as Map?)?.keys.map((k) => '$k') ?? const <String>[]),
    };
    return widget.tiendas.where((t) => ids.contains('${t.id}')).toList();
  }

  int _sugerida(Map<String, dynamic> e) {
    final pt = e['por_tienda'] as Map?;
    final n = pt == null ? e['cantidad'] : pt['$_tienda'];
    return ((n as num?) ?? 0).round();
  }

  void _llenar() {
    for (final e in widget.etiquetas) {
      _cant[e['id']] = widget.impresas.contains(e['id']) ? 0 : _sugerida(e);
    }
  }

  int get _total => _cant.values.fold(0, (a, n) => a + n);

  Future<void> _imprimir() async {
    setState(() { _imprimiendo = true; _error = null; });
    final items = [
      for (final e in widget.etiquetas)
        if ((_cant[e['id']] ?? 0) > 0)
          LoteItem(producto: productoDeEtiqueta(e), cantidad: _cant[e['id']]!),
    ];
    final total = _total;
    final error = await widget.imprimir(items);
    if (!mounted) return;
    if (error != null) {
      setState(() { _imprimiendo = false; _error = error; });
      return;
    }
    final impresas = {...widget.impresas, for (final i in items) i.producto['id']};
    widget.onImpresas(impresas);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Se mandaron $total etiquetas a la impresora.'),
      backgroundColor: CM.verdeOs,
    ));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final tiendas = _tiendasConUnidades;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Etiquetas por imprimir', style: cf(size: 18, w: FontWeight.w800)),
        const SizedBox(height: 3),
        Text('Estos productos cambiaron de código. Sin la etiqueta nueva, al escanear la vieja sale otro producto.',
            style: cf(size: 12.5, color: CM.gris2, h: 1.35)),
        if (tiendas.length > 1) ...[
          const SizedBox(height: 12),
          Text('¿En qué tienda las vas a pegar?', style: cf(size: 12.5, w: FontWeight.w700, color: CM.gris)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 6, children: [
            for (final t in tiendas)
              ChoiceChip(
                key: Key('tienda_etq_${t.id}'),
                label: Text(t.nombre, style: cf(size: 12.5, w: FontWeight.w700,
                    color: _tienda == t.id ? Colors.white : CM.oscuro)),
                selected: _tienda == t.id,
                selectedColor: CM.morado,
                showCheckmark: false,
                onSelected: (_) => setState(() { _tienda = t.id!; _llenar(); }),
              ),
          ]),
        ],
        const SizedBox(height: 12),
        Flexible(child: ListView.separated(
          shrinkWrap: true,
          itemCount: widget.etiquetas.length,
          separatorBuilder: (_, _) => const Divider(height: 1, color: CM.borde),
          itemBuilder: (_, i) => _fila(widget.etiquetas[i]),
        )),
        const SizedBox(height: 10),
        Row(children: [
          const Icon(Icons.print_outlined, size: 16, color: CM.gris),
          const SizedBox(width: 6),
          Expanded(child: Text(
            _rollo.isEmpty ? '' : 'Se imprimen en: $_rollo. El diseño y la impresora se cambian en Etiquetas.',
            style: cf(size: 11.5, color: CM.gris, h: 1.3))),
        ]),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, key: const Key('error_imprimir'),
              style: cf(size: 12.5, w: FontWeight.w700, color: const Color(0xFFBE123C))),
        ],
        const SizedBox(height: 10),
        FilledButton.icon(
          key: const Key('imprimir_etiquetas'),
          onPressed: _total > 0 && !_imprimiendo ? _imprimir : null,
          icon: _imprimiendo
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.print_rounded, size: 18),
          label: Text(_imprimiendo ? 'Imprimiendo…'
              : _total == 0 ? 'No hay etiquetas para imprimir' : 'Imprimir $_total etiquetas',
              style: cf(size: 14.5, w: FontWeight.w800, color: Colors.white)),
          style: FilledButton.styleFrom(
            backgroundColor: CM.morado,
            disabledBackgroundColor: const Color(0xFFCBD5E1),
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ]),
    );
  }

  Widget _fila(Map<String, dynamic> e) {
    final id = e['id'];
    final n = _cant[id] ?? 0;
    final ya = widget.impresas.contains(id);
    void poner(int v) => setState(() => _cant[id] = v.clamp(0, 999));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${e['nombre']}', style: cf(size: 13.5, w: FontWeight.w700)),
          const SizedBox(height: 2),
          Text.rich(TextSpan(children: [
            TextSpan(text: '${e['codigo']}', style: cf(size: 12.5, w: FontWeight.w800, color: CM.morado)),
            TextSpan(text: '  ·  ${pesosCO(((e['precio'] as num?) ?? 0).toDouble())}',
                style: cf(size: 12.5, color: CM.gris)),
            if (ya) TextSpan(text: '  ·  ya impresas', style: cf(size: 12, w: FontWeight.w700, color: CM.verde)),
          ])),
        ])),
        _boton(Key('menos_$id'), Icons.remove_rounded, n > 0 ? () => poner(n - 1) : null),
        SizedBox(width: 44, child: Text('$n', key: Key('cant_etq_$id'), textAlign: TextAlign.center,
            style: cf(size: 16, w: FontWeight.w800, color: n == 0 ? CM.gris : CM.oscuro))),
        _boton(Key('mas_$id'), Icons.add_rounded, () => poner(n + 1)),
      ]),
    );
  }

  Widget _boton(Key key, IconData icono, VoidCallback? onTap) => Material(
        color: onTap == null ? const Color(0xFFF1F5F9) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: CM.borde2, width: 1.4)),
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: SizedBox(width: 34, height: 34,
              child: Icon(icono, size: 18, color: onTap == null ? CM.gris : CM.oscuro)),
        ),
      );
}

/// Texto del rollo guardado, para mostrar dónde se imprime.
Future<String> rolloGuardadoTexto() async => (await RolloGuardado.cargar()).descripcion;
