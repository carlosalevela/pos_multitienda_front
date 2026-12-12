// lib/screens/compras/pc/cuentas_pagar_pc.dart
//
// Cuentas por pagar compacta en el computador: números de arriba, filtros,
// un grupo plegable por proveedor (lo vencido primero, en rojo) y aparte lo
// que viene en camino a crédito. «Pagar» abre la hoja de pago de siempre.
// Reglas en cuentas_pagar_reglas.dart.

import 'package:flutter/material.dart';

import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show cf;
import 'cuentas_pagar_reglas.dart';
import 'estilo_pc.dart';
import 'ordenes_reglas.dart' show fechaCorta;

class CuentasPagarPc extends StatefulWidget {
  /// Compras recibidas a crédito sin pagar (`compras` de cuentas-pagar).
  final List<Map<String, dynamic>> compras;

  /// A crédito todavía sin recibir (`por_recibir`).
  final List<Map<String, dynamic>> porRecibir;
  final bool cargando;
  final DateTime hoy;

  /// Id de la compra que se está preparando para pagar.
  final int? pagando;
  final void Function(Map<String, dynamic> compra) onPagar;
  final VoidCallback onActualizar;

  const CuentasPagarPc({super.key, required this.compras, required this.porRecibir, required this.cargando,
      required this.hoy, required this.pagando, required this.onPagar, required this.onActualizar});

  @override
  State<CuentasPagarPc> createState() => _CuentasPagarPcState();
}

class _CuentasPagarPcState extends State<CuentasPagarPc> {
  FiltroDeuda _filtro = FiltroDeuda.todo;
  final _buscar = TextEditingController();
  String _q = '';

  /// Proveedores abiertos (o cerrados) a mano; si no, abiertos los que tienen vencidas.
  final Map<Object?, bool> _abierto = {};
  bool _caminoAbierto = false;

  @override
  void dispose() {
    _buscar.dispose();
    super.dispose();
  }

  double _n(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
  DateTime? _f(Object? v) => v == null ? null : DateTime.tryParse('$v');

  @override
  Widget build(BuildContext context) {
    if (widget.cargando && widget.compras.isEmpty && widget.porRecibir.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: EP.verde));
    }
    final n = numerosDeudas(widget.compras, widget.porRecibir, widget.hoy);
    final visibles = widget.compras.where((c) => cumpleDeuda(c, _filtro, _q, widget.hoy)).toList();
    final grupos = agruparDeudas(visibles, widget.hoy);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      children: [
        Row(children: [
          Expanded(child: numeroEP('Debes en total', pesosCO(n.debes),
              n.ordenes == 0
                  ? 'No le debes nada a ningún proveedor'
                  : '${n.ordenes} ${n.ordenes == 1 ? 'orden recibida' : 'órdenes recibidas'} a crédito · '
                      '${n.proveedores} ${n.proveedores == 1 ? 'proveedor' : 'proveedores'}',
              onTap: () => setState(() => _filtro = FiltroDeuda.todo))),
          const SizedBox(width: 14),
          Expanded(child: n.nVencidas == 0
              ? numeroEP('Ya se pasó la fecha', pesosCO(0), 'Nada vencido', sub: EP.verde)
              : numeroEP('Ya se pasó la fecha', pesosCO(n.vencido),
                  '${n.nVencidas} ${n.nVencidas == 1 ? 'orden' : 'órdenes'} · la más vieja hace ${n.masVieja} '
                  '${n.masVieja == 1 ? 'día' : 'días'}',
                  fondo: EP.rojoFondo, borde: EP.rojoBorde, tinta: EP.rojo, sub: EP.rojo,
                  key: const Key('cp_n_vencido'), onTap: () => setState(() => _filtro = FiltroDeuda.vencidas))),
          const SizedBox(width: 14),
          Expanded(child: n.nSemana == 0
              ? numeroEP('Vence en 7 días', pesosCO(0), 'Nada esta semana')
              : numeroEP('Vence en 7 días', pesosCO(n.semana),
                  '${n.nSemana} ${n.nSemana == 1 ? 'orden' : 'órdenes'} · desde el ${fechaCorta(n.primeraSemana!)}',
                  fondo: EP.ambarSuave, borde: EP.ambarBorde, tinta: EP.ambar, sub: EP.ambar,
                  onTap: () => setState(() => _filtro = FiltroDeuda.semana))),
          const SizedBox(width: 14),
          Expanded(child: numeroEP('Viene en camino a crédito', pesosCO(n.enCamino),
              n.nEnCamino == 0
                  ? 'Nada pedido a crédito sin recibir'
                  : '${n.nEnCamino} ${n.nEnCamino == 1 ? 'orden sin recibir' : 'órdenes sin recibir'}: se deben cuando lleguen')),
        ]),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(width: 300, child: buscadorEP(_buscar, 'Buscar proveedor u orden…', (v) => setState(() => _q = v),
              key: const Key('cp_buscar'))),
          for (final f in FiltroDeuda.values)
            filtroEP(nombresFiltroDeuda[f]!, _filtro == f, () => setState(() => _filtro = f), key: Key('cp_f_${f.name}')),
          const SizedBox(width: 8),
          TextButton.icon(
            onPressed: widget.cargando ? null : widget.onActualizar,
            icon: widget.cargando
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: EP.verde))
                : const Icon(Icons.refresh_rounded, size: 16, color: EP.verde),
            label: Text('Actualizar', style: cf(size: 13, w: FontWeight.w700, color: EP.verde)),
          ),
        ]),
        const SizedBox(height: 14),
        if (grupos.isEmpty)
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(color: EP.blanco, borderRadius: BorderRadius.circular(14), border: Border.all(color: EP.borde)),
            child: Column(children: [
              Icon(widget.compras.isEmpty ? Icons.check_circle_outline_rounded : Icons.search_off_rounded,
                  size: 40, color: widget.compras.isEmpty ? EP.verde : EP.gris3),
              const SizedBox(height: 8),
              Text(
                  widget.compras.isEmpty
                      ? 'No le debes nada a ningún proveedor.'
                      : _q.trim().isNotEmpty
                          ? 'Nada coincide con «${_q.trim()}».'
                          : _filtro == FiltroDeuda.vencidas
                              ? 'No hay nada vencido.'
                              : 'Nada vence en los próximos 7 días.',
                  style: cf(size: 14, color: EP.gris)),
            ]),
          )
        else
          Container(
            decoration: BoxDecoration(color: EP.blanco, borderRadius: BorderRadius.circular(14), border: Border.all(color: EP.borde)),
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              for (final (i, g) in grupos.indexed) ...[
                if (i > 0) const Divider(height: 1, color: EP.borde),
                ..._grupo(g, grupos.length == 1),
              ],
            ]),
          ),
        if (widget.porRecibir.isNotEmpty) ...[
          const SizedBox(height: 14),
          _enCamino(),
        ],
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(color: EP.verdeFondo, borderRadius: BorderRadius.circular(12),
              border: Border.all(color: EP.verdeBorde)),
          child: Text.rich(TextSpan(style: cf(size: 13, color: EP.verde, h: 1.45), children: [
            TextSpan(text: 'Al tocar «Pagar» ', style: cf(size: 13, w: FontWeight.w800, color: EP.verde)),
            const TextSpan(text: 'se elige con qué: efectivo de la caja abierta o transferencia desde una cuenta, y la fecha. '
                'Queda como gasto de proveedor y la orden sale de esta lista.'),
          ])),
        ),
      ],
    );
  }

  // ── Un proveedor ───────────────────────────────────────────

  static const _flex = [10, 9, 16, 15, 11, 9];

  List<Widget> _grupo(GrupoDeuda g, bool unico) {
    final venc = g.vencidas(widget.hoy);
    final abierto = _abierto[g.proveedorId] ?? (unico || venc > 0 || _filtro != FiltroDeuda.todo || _q.trim().isNotEmpty);
    final prox = g.proxima;
    final proxTexto = prox == null
        ? 'sin fecha para pagar'
        : '${g.compras.length == 1 ? 'vence' : 'la próxima vence'} el ${fechaCorta(prox)}'
            '${venc > 0 ? ' (pasada)' : ''}';
    return [
      InkWell(
        key: Key('cp_prov_${g.proveedorId}'),
        onTap: () => setState(() => _abierto[g.proveedorId] = !abierto),
        child: Container(
          color: venc > 0 ? EP.rojoFondo : EP.blanco,
          padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
          child: Row(children: [
            Icon(abierto ? Icons.keyboard_arrow_down_rounded : Icons.keyboard_arrow_right_rounded,
                size: 22, color: venc > 0 ? EP.rojo : EP.gris),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(g.proveedor, style: cf(size: 14.5, w: FontWeight.w800, color: EP.tinta)),
                Text('${g.compras.length} ${g.compras.length == 1 ? 'orden' : 'órdenes'} · $proxTexto',
                    style: cf(size: 12, color: EP.gris)),
              ]),
            ),
            venc > 0
                ? chipEP(venc == 1 ? '1 vencida' : '$venc vencidas', EP.blanco, EP.rojo, borde: EP.rojoBorde)
                : chipEP('al día', EP.verdeFondo, EP.verde),
            const SizedBox(width: 16),
            SizedBox(width: 130, child: Text(pesosCO(g.total), textAlign: TextAlign.right,
                style: cf(size: 17, w: FontWeight.w800, color: EP.tinta))),
            const SizedBox(width: 102),
          ]),
        ),
      ),
      if (abierto) ...[
        Container(
          color: EP.suave,
          padding: const EdgeInsets.fromLTRB(44, 8, 16, 8),
          child: Row(children: [
            for (final (i, t) in ['Orden', 'Recibida', 'Pagar antes del', 'Va para', 'Debes', ''].indexed)
              Expanded(flex: _flex[i], child: Text(t.toUpperCase(), textAlign: i == 4 ? TextAlign.right : TextAlign.left,
                  style: cf(size: 10.5, w: FontWeight.w800, color: EP.gris, ls: .5))),
          ]),
        ),
        for (final c in g.compras) _fila(c),
      ],
    ];
  }

  Widget _fila(Map<String, dynamic> c) {
    final dias = diasParaPagar(c, widget.hoy);
    final venc = dias != null && dias < 0;
    final pronto = dias != null && dias >= 0 && dias <= 7;
    final rec = _f(c['fecha_recepcion']);
    final v = _f(c['fecha_vencimiento']);
    final va = (c['va_para'] as List?)?.map((e) => '$e'.replaceFirst(RegExp(r'^Tienda ', caseSensitive: false), '')).join(' · ') ??
        '${c['tienda_nombre'] ?? ''}';
    final id = c['id'] as int;
    final color = venc ? EP.rojo : pronto ? EP.ambar : EP.tinta;
    return Container(
      key: Key('cp_fila_$id'),
      decoration: BoxDecoration(
        border: Border(top: const BorderSide(color: EP.linea), left: BorderSide(color: venc ? EP.rojoBarra : Colors.transparent, width: 3)),
      ),
      padding: const EdgeInsets.fromLTRB(41, 8, 16, 8),
      child: Row(children: [
        Expanded(flex: _flex[0], child: Text('${c['numero_orden'] ?? ''}', style: cf(size: 13, w: FontWeight.w800, color: EP.verde))),
        Expanded(flex: _flex[1], child: Text(rec == null ? '—' : fechaCorta(rec), style: cf(size: 13, color: EP.tinta))),
        Expanded(
          flex: _flex[2],
          child: Row(children: [
            Text(v == null ? 'Sin fecha' : fechaCorta(v), style: cf(size: 13, w: FontWeight.w800, color: color)),
            if (dias != null) ...[
              const SizedBox(width: 6),
              Flexible(child: venc
                  ? chipEP(cuandoVence(dias), EP.rojoFondo, EP.rojo)
                  : pronto
                      ? chipEP(cuandoVence(dias), EP.ambarFondo, EP.ambar)
                      : Text(cuandoVence(dias), style: cf(size: 11.5, color: EP.gris))),
            ],
          ]),
        ),
        Expanded(flex: _flex[3], child: Text(va.isEmpty ? '—' : va, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: cf(size: 12, color: EP.gris))),
        Expanded(flex: _flex[4], child: Text(pesosCO(_n(c['total'])), textAlign: TextAlign.right,
            style: cf(size: 13.5, w: FontWeight.w800, color: EP.tinta))),
        Expanded(
          flex: _flex[5],
          child: Padding(
            padding: const EdgeInsets.only(left: 14),
            child: SizedBox(
              height: 34,
              child: FilledButton(
                key: Key('cp_pagar_$id'),
                onPressed: widget.pagando != null ? null : () => widget.onPagar(c),
                style: FilledButton.styleFrom(backgroundColor: EP.verde, padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9))),
                child: widget.pagando == id
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: EP.blanco))
                    : Text('Pagar', style: cf(size: 13, w: FontWeight.w800, color: EP.blanco)),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  // ── A crédito, todavía sin recibir ─────────────────────────

  Widget _enCamino() {
    final total = widget.porRecibir.fold(0.0, (s, c) => s + _n(c['total']));
    return Container(
      decoration: BoxDecoration(color: EP.blanco, borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFD5DAE1))),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        InkWell(
          key: const Key('cp_camino'),
          onTap: () => setState(() => _caminoAbierto = !_caminoAbierto),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
            child: Row(children: [
              Icon(_caminoAbierto ? Icons.keyboard_arrow_down_rounded : Icons.keyboard_arrow_right_rounded,
                  size: 22, color: EP.gris),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('A crédito, todavía sin recibir', style: cf(size: 14, w: FontWeight.w800, color: EP.tinta)),
                  Text('No se deben aún: pasan arriba cuando se reciben, solo por lo que llegó.',
                      style: cf(size: 12, color: EP.gris)),
                ]),
              ),
              chipEP('${widget.porRecibir.length} ${widget.porRecibir.length == 1 ? 'orden' : 'órdenes'}', EP.azulFondo, EP.azul),
              const SizedBox(width: 16),
              SizedBox(width: 130, child: Text(pesosCO(total), textAlign: TextAlign.right,
                  style: cf(size: 15, w: FontWeight.w800, color: EP.gris))),
              const SizedBox(width: 102),
            ]),
          ),
        ),
        if (_caminoAbierto)
          for (final c in widget.porRecibir)
            Container(
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: EP.linea))),
              padding: const EdgeInsets.fromLTRB(44, 9, 16, 9),
              child: Row(children: [
                Expanded(flex: 10, child: Text('${c['numero_orden'] ?? ''}', style: cf(size: 13, w: FontWeight.w800, color: EP.verde))),
                Expanded(flex: 25, child: Text('${c['proveedor_nombre'] ?? ''}', style: cf(size: 13, color: EP.tinta))),
                Expanded(flex: 15, child: Text(
                    _f(c['fecha_vencimiento']) == null ? 'Sin fecha' : 'Pagar antes del ${fechaCorta(_f(c['fecha_vencimiento'])!)}',
                    style: cf(size: 12, color: EP.gris))),
                Expanded(flex: 11, child: Text(pesosCO(_n(c['total'])), textAlign: TextAlign.right,
                    style: cf(size: 13.5, w: FontWeight.w800, color: EP.gris))),
                const Expanded(flex: 9, child: SizedBox()),
              ]),
            ),
      ]),
    );
  }
}
