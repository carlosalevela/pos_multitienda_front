// lib/screens/compras/pc/ordenes_pc.dart
//
// Pestaña Órdenes en el computador: números de arriba, buscador, filtros
// por estado, la lista (a dónde va, cómo se paga, cuánto llegó) y el panel
// de la orden elegida con «Recibir mercancía». Reglas en ordenes_reglas.dart.

import 'package:flutter/material.dart';

import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show cf;
import 'estilo_pc.dart';
import 'ordenes_reglas.dart';

typedef AccionOrden = void Function(Map<String, dynamic> orden);

class OrdenesPc extends StatefulWidget {
  final List<Map<String, dynamic>> ordenes;
  final bool cargando;
  final DateTime hoy;
  final Object? seleccionId;
  final AccionOrden onSeleccionar;
  final VoidCallback onNueva;
  final AccionOrden onRecibir;
  final AccionOrden onVerFactura;
  final AccionOrden onSubirFactura;
  final AccionOrden onPdfOrden;
  final AccionOrden onCancelar;
  final VoidCallback onIrCuentas;

  const OrdenesPc({super.key, required this.ordenes, required this.cargando, required this.hoy,
      required this.seleccionId, required this.onSeleccionar, required this.onNueva, required this.onRecibir,
      required this.onVerFactura, required this.onSubirFactura, required this.onPdfOrden, required this.onCancelar,
      required this.onIrCuentas});

  @override
  State<OrdenesPc> createState() => _OrdenesPcState();
}

class _OrdenesPcState extends State<OrdenesPc> {
  FiltroOrden _filtro = FiltroOrden.porRecibir;
  final _buscar = TextEditingController();
  String _q = '';
  bool _todosProductos = false;

  @override
  void dispose() {
    _buscar.dispose();
    super.dispose();
  }

  Map<String, dynamic>? get _sel {
    for (final o in widget.ordenes) {
      if (o['id'] == widget.seleccionId) return o;
    }
    return null;
  }

  String _u(double v) => v == v.roundToDouble() ? milesEP(v) : v.toStringAsFixed(1).replaceAll('.', ',');

  @override
  Widget build(BuildContext context) {
    final n = numerosOrdenes(widget.ordenes, widget.hoy);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: numeroEP('Por recibir', '${n.porRecibir} ${n.porRecibir == 1 ? 'orden' : 'órdenes'}',
              n.porRecibir == 0 ? 'No hay nada en camino' : '${pesosCO(n.porRecibirPlata)} en mercancía que no ha llegado',
              key: const Key('or_n_recibir'), onTap: () => setState(() => _filtro = FiltroOrden.porRecibir))),
          const SizedBox(width: 14),
          Expanded(child: n.parcial == 0
              ? numeroEP('Llegó una parte', '0 órdenes', 'Ninguna a medias',
                  onTap: () => setState(() => _filtro = FiltroOrden.parcial))
              : numeroEP('Llegó una parte', '${n.parcial} ${n.parcial == 1 ? 'orden' : 'órdenes'}',
                  'Faltan ${_u(n.faltan)} unidades por llegar',
                  fondo: EP.ambarSuave, borde: EP.ambarBorde, tinta: EP.ambar, sub: EP.ambar,
                  onTap: () => setState(() => _filtro = FiltroOrden.parcial))),
          const SizedBox(width: 14),
          Expanded(child: numeroEP('Recibido este mes', pesosCO(n.recibidoMes),
              '${n.recibidasMes} ${n.recibidasMes == 1 ? 'orden' : 'órdenes'} · ${n.proveedoresMes} '
              '${n.proveedoresMes == 1 ? 'proveedor' : 'proveedores'}')),
          const SizedBox(width: 14),
          Expanded(child: numeroEP('A crédito sin pagar', pesosCO(n.debes),
              '${n.vencidas == 0 ? 'Ninguna vencida' : n.vencidas == 1 ? '1 vencida' : '${n.vencidas} vencidas'} · ver Cuentas por pagar →',
              tinta: n.vencidas > 0 ? EP.rojo : EP.tinta, key: const Key('or_n_cuentas'), onTap: widget.onIrCuentas)),
        ]),
        const SizedBox(height: 14),
        Expanded(
          child: LayoutBuilder(builder: (_, c) {
            final panel = c.maxWidth >= 1000;
            return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: _lista()),
              if (panel) ...[const SizedBox(width: 16), SizedBox(width: 360, child: _panel())],
            ]);
          }),
        ),
      ]),
    );
  }

  // ── Lista ──────────────────────────────────────────────────

  static const _flex = [9, 15, 7, 7, 12, 11, 10, 12];

  Widget _lista() {
    final cuenta = conteos(widget.ordenes);
    final filas = ordenesFiltradas(widget.ordenes, _filtro, _q);
    return Container(
      decoration: BoxDecoration(color: EP.blanco, borderRadius: BorderRadius.circular(14), border: Border.all(color: EP.borde)),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                SizedBox(width: 250, child: buscadorEP(_buscar, 'Buscar proveedor, orden o producto…',
                    (v) => setState(() => _q = v), key: const Key('or_buscar'))),
                for (final f in FiltroOrden.values)
                  filtroEP(nombresFiltro[f]!, _filtro == f, () => setState(() => _filtro = f),
                      n: cuenta[f], key: Key('or_f_${f.name}')),
              ]),
            ),
            const SizedBox(width: 10),
            FilledButton.icon(
              key: const Key('or_nueva'),
              onPressed: widget.onNueva,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text('Nueva orden', style: cf(size: 13.5, w: FontWeight.w800, color: EP.blanco)),
              style: FilledButton.styleFrom(backgroundColor: EP.verde, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            ),
          ]),
        ),
        Container(
          color: EP.suave,
          padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
          child: Row(children: [
            for (final (i, t) in ['Orden', 'Proveedor', 'Pedida', 'Productos', 'A dónde va', 'Cómo se paga', 'Total', 'Estado']
                .indexed) ...[
              if (i == 4 || i == 7) const SizedBox(width: 14),
              Expanded(
                flex: _flex[i],
                child: Text(t.toUpperCase(), textAlign: i == 3 || i == 6 ? TextAlign.right : TextAlign.left,
                    style: cf(size: 10.5, w: FontWeight.w800, color: EP.gris, ls: .5)),
              ),
            ],
          ]),
        ),
        const Divider(height: 1, color: EP.linea),
        Expanded(
          child: widget.cargando && widget.ordenes.isEmpty
              ? const Center(child: CircularProgressIndicator(color: EP.verde))
              : filas.isEmpty
                  ? _vacio()
                  : ListView.separated(
                      itemCount: filas.length,
                      separatorBuilder: (_, _) => const Divider(height: 1, color: EP.linea),
                      itemBuilder: (_, i) => _fila(filas[i]),
                    ),
        ),
      ]),
    );
  }

  Widget _vacio() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
                _q.trim().isNotEmpty
                    ? 'Ninguna orden coincide con «${_q.trim()}».'
                    : switch (_filtro) {
                        FiltroOrden.porRecibir => 'No hay órdenes esperando mercancía.',
                        FiltroOrden.parcial => 'Ninguna orden quedó a medias.',
                        FiltroOrden.recibidas => 'Todavía no hay órdenes recibidas.',
                        FiltroOrden.canceladas => 'No hay órdenes canceladas.',
                        FiltroOrden.todas => 'Todavía no hay órdenes de compra.',
                      },
                textAlign: TextAlign.center,
                style: cf(size: 13.5, color: EP.gris)),
            if (_filtro == FiltroOrden.porRecibir || _filtro == FiltroOrden.todas) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: widget.onNueva,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text('Nueva orden', style: cf(size: 13.5, w: FontWeight.w800, color: EP.blanco)),
                style: FilledButton.styleFrom(backgroundColor: EP.verde,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
              ),
            ],
          ]),
        ),
      );

  (String, Color, Color) _estado(String e) => switch (e) {
        'pendiente' => ('Por recibir', EP.azulFondo, EP.azul),
        'parcial' => ('Llegó una parte', EP.ambarFondo, EP.ambar),
        'recibida' => ('Recibida', EP.verdeFondo, EP.verde),
        'cancelada' => ('Cancelada', EP.grisFondo, EP.gris),
        _ => (e, EP.grisFondo, EP.gris),
      };

  Widget _fila(Map<String, dynamic> o) {
    final sel = o['id'] == widget.seleccionId;
    final e = '${o['estado'] ?? ''}';
    final u = unidadesDe(o);
    final (pago, pagoSub) = comoSePaga(o);
    final (est, estF, estT) = _estado(e);
    final fecha = fechaDe(o['fecha_orden']);
    final olvidada = diasSinRecibir(o, widget.hoy);
    final factura = o['factura'] is Map ? 'Factura ${(o['factura'] as Map)['nombre'] ?? ''} guardada' : 'Sin factura';
    final sub = e == 'parcial' ? 'Llegaron ${_u(u.llegaron)} de ${_u(u.pedidas)} u.' : factura;
    return InkWell(
      key: Key('or_fila_${o['id']}'),
      onTap: () {
        setState(() => _todosProductos = false);
        widget.onSeleccionar(o);
      },
      child: Container(
        decoration: BoxDecoration(
          color: sel ? EP.verdeFondo : (e == 'parcial' ? EP.ambarSuave : EP.blanco),
          border: Border(left: BorderSide(color: sel ? EP.verde : Colors.transparent, width: 3)),
        ),
        padding: const EdgeInsets.fromLTRB(13, 10, 16, 10),
        child: Row(children: [
          Expanded(flex: _flex[0], child: Text('${o['numero_orden'] ?? ''}',
              style: cf(size: 13, w: FontWeight.w800, color: EP.verde))),
          Expanded(
            flex: _flex[1],
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${o['proveedor_nombre'] ?? '—'}', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: cf(size: 13.5, w: FontWeight.w700, color: EP.tinta)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 11.5, color: EP.gris)),
            ]),
          ),
          Expanded(
            flex: _flex[2],
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(fecha == null ? '—' : fechaCorta(fecha), style: cf(size: 13, color: EP.tinta)),
              if (olvidada != null)
                Text('hace $olvidada días', style: cf(size: 11, w: FontWeight.w800, color: EP.rojo)),
            ]),
          ),
          Expanded(flex: _flex[3], child: Text('${detallesDe(o).length}', textAlign: TextAlign.right,
              style: cf(size: 13, w: FontWeight.w800, color: EP.tinta))),
          const SizedBox(width: 14),
          Expanded(flex: _flex[4], child: Text(vaA(o), maxLines: 2, overflow: TextOverflow.ellipsis,
              style: cf(size: 12, color: EP.gris))),
          Expanded(
            flex: _flex[5],
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              pago == 'A crédito' ? chipEP(pago, EP.moradoFondo, EP.morado) : chipEP(pago, EP.grisFondo, EP.gris),
              const SizedBox(height: 2),
              Text(pagoSub, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 11.5, color: EP.gris)),
            ]),
          ),
          Expanded(flex: _flex[6], child: Text(pesosCO((o['total'] as num?) ?? double.tryParse('${o['total']}') ?? 0),
              textAlign: TextAlign.right, style: cf(size: 13, w: FontWeight.w800, color: EP.tinta))),
          const SizedBox(width: 14),
          Expanded(
            flex: _flex[7],
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              chipEP(est, estF, estT),
              if (e == 'parcial' && u.pedidas > 0) ...[
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(value: (u.llegaron / u.pedidas).clamp(0, 1), minHeight: 5,
                      backgroundColor: EP.ambarPista, color: EP.ambarBarra),
                ),
              ],
            ]),
          ),
        ]),
      ),
    );
  }

  // ── Panel de la orden elegida ──────────────────────────────

  Widget _panel() {
    final o = _sel;
    if (o == null) {
      return Container(
        decoration: BoxDecoration(color: EP.blanco, borderRadius: BorderRadius.circular(14), border: Border.all(color: EP.borde)),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: Text('Elige una orden de la lista para ver qué se pidió, cómo se paga y recibirla.',
            textAlign: TextAlign.center, style: cf(size: 13.5, color: EP.gris, h: 1.4)),
      );
    }
    final e = '${o['estado'] ?? ''}';
    final (est, estF, estT) = _estado(e);
    final (pago, pagoSub) = comoSePaga(o);
    final u = unidadesDe(o);
    final det = detallesDe(o);
    final fecha = fechaDe(o['fecha_orden']);
    final factura = o['factura'];
    final recibir = e == 'pendiente' || e == 'parcial';
    final muestra = _todosProductos ? det : det.take(6).toList();
    final vence = fechaDe(o['fecha_vencimiento']);

    Widget dato(String k, String v, String sub, {Color color = EP.tinta, VoidCallback? onTap, Key? key}) => InkWell(
          key: key,
          onTap: onTap,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(k.toUpperCase(), style: cf(size: 10.5, w: FontWeight.w800, color: EP.gris, ls: .6)),
            Text(v, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 13.5, w: FontWeight.w800, color: color)),
            Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 11.5, color: EP.gris)),
          ]),
        );

    return Container(
      key: const Key('or_panel'),
      decoration: BoxDecoration(color: EP.blanco, borderRadius: BorderRadius.circular(14), border: Border.all(color: EP.borde)),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('${o['numero_orden'] ?? ''}', style: cf(size: 18, w: FontWeight.w800, color: EP.tinta)),
              const SizedBox(width: 8),
              chipEP(est, estF, estT),
            ]),
            const SizedBox(height: 2),
            Text([
              '${o['proveedor_nombre'] ?? ''}',
              if (fecha != null) 'pedida el ${fechaCorta(fecha)}',
              if (o['empleado_nombre'] != null) 'por ${o['empleado_nombre']}',
            ].join(' · '), style: cf(size: 12.5, color: EP.gris)),
          ]),
        ),
        const Divider(height: 1, color: EP.linea),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: dato('Cómo se paga', pago,
                  pago == 'A crédito' && vence != null && o['pagado'] != true
                      ? 'Pagar antes del ${fechaCorta(vence, anio: true)}'
                      : pagoSub)),
              const SizedBox(width: 12),
              Expanded(child: dato('A dónde va', vaA(o), vaA(o) == 'Se decide al recibir' ? 'tiendas o bodega' : 'reparto')),
            ]),
            const SizedBox(height: 10),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: factura is Map
                    ? dato('Factura', '${factura['nombre'] ?? 'Factura'}', 'toca para verla', color: EP.verde,
                        onTap: () => widget.onVerFactura(o), key: const Key('or_factura'))
                    : dato('Factura', 'Sin factura', e == 'cancelada' ? '—' : 'toca para subirla', color: EP.gris,
                        onTap: e == 'cancelada' ? null : () => widget.onSubirFactura(o), key: const Key('or_factura')),
              ),
              const SizedBox(width: 12),
              Expanded(child: dato('Pedido', '${det.length} ${det.length == 1 ? 'producto' : 'productos'}',
                  e == 'parcial' || e == 'recibida'
                      ? 'llegaron ${_u(u.llegaron)} de ${_u(u.pedidas)} u.'
                      : '${_u(u.pedidas)} unidades')),
            ]),
          ]),
        ),
        const Divider(height: 1, color: EP.linea),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(children: [
            Expanded(child: Text('PRODUCTO', style: cf(size: 10.5, w: FontWeight.w800, color: EP.gris, ls: .5))),
            SizedBox(width: 60, child: Text('PIDIÓ', textAlign: TextAlign.right,
                style: cf(size: 10.5, w: FontWeight.w800, color: EP.gris, ls: .5))),
            SizedBox(width: 60, child: Text('LLEGÓ', textAlign: TextAlign.right,
                style: cf(size: 10.5, w: FontWeight.w800, color: EP.gris, ls: .5))),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.symmetric(horizontal: 16), children: [
            for (final d in muestra) _producto(d),
            if (det.length > 6)
              TextButton(
                key: const Key('or_ver_todos'),
                onPressed: () => setState(() => _todosProductos = !_todosProductos),
                style: TextButton.styleFrom(alignment: Alignment.centerLeft, padding: EdgeInsets.zero),
                child: Text(_todosProductos ? 'Ver menos' : 'Ver los ${det.length} productos',
                    style: cf(size: 13, w: FontWeight.w700, color: EP.verde)),
              ),
          ]),
        ),
        Container(
          color: EP.suave,
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Text('Total', style: cf(size: 13.5, w: FontWeight.w700, color: EP.tinta)),
              const Spacer(),
              Text(pesosCO((o['total'] as num?) ?? double.tryParse('${o['total']}') ?? 0),
                  style: cf(size: 20, w: FontWeight.w800, color: EP.tinta)),
            ]),
            if (recibir) ...[
              const SizedBox(height: 10),
              FilledButton(
                key: const Key('or_recibir'),
                onPressed: () => widget.onRecibir(o),
                style: FilledButton.styleFrom(backgroundColor: EP.verde, padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11))),
                child: Text(e == 'parcial' ? 'Recibir lo que falta' : 'Recibir mercancía',
                    style: cf(size: 14, w: FontWeight.w800, color: EP.blanco)),
              ),
            ],
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: _btn('PDF orden', () => widget.onPdfOrden(o), const Key('or_pdf'))),
              if (e == 'pendiente') ...[
                const SizedBox(width: 8),
                Expanded(child: _btn('Cancelar', () => widget.onCancelar(o), const Key('or_cancelar'),
                    borde: EP.rojoBorde, tinta: EP.rojo)),
              ],
            ]),
            if (e == 'parcial')
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Ya llegó una parte: no se puede cancelar.', style: cf(size: 11.5, color: EP.gris)),
              ),
          ]),
        ),
      ]),
    );
  }

  Widget _producto(Map<String, dynamic> d) {
    final pidio = (d['cantidad'] as num?)?.toDouble() ?? double.tryParse('${d['cantidad']}') ?? 0;
    final llego = (d['cantidad_recibida'] as num?)?.toDouble() ?? double.tryParse('${d['cantidad_recibida']}') ?? 0;
    final tiene = d['producto'] != null;
    final cod = '${d['codigo_proveedor'] ?? ''}';
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: EP.linea))),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${d['producto_nombre'] ?? d['nombre_libre'] ?? '—'}', maxLines: 1, overflow: TextOverflow.ellipsis,
                style: cf(size: 12.5, w: FontWeight.w600, color: EP.tinta)),
            Text([tiene ? 'Ya lo tienes' : 'Por revisar al recibir', if (cod.isNotEmpty) cod].join(' · '),
                style: cf(size: 11, color: tiene ? EP.gris : EP.ambar)),
          ]),
        ),
        SizedBox(width: 60, child: Text(_u(pidio), textAlign: TextAlign.right,
            style: cf(size: 12.5, w: FontWeight.w800, color: EP.tinta))),
        SizedBox(width: 60, child: Text(llego > 0 ? _u(llego) : '—', textAlign: TextAlign.right,
            style: cf(size: 12.5, w: FontWeight.w800, color: llego > 0 ? (llego < pidio ? EP.ambar : EP.verde) : EP.gris3))),
      ]),
    );
  }

  Widget _btn(String t, VoidCallback onTap, Key key, {Color borde = EP.borde, Color tinta = EP.tinta}) => OutlinedButton(
        key: key,
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          backgroundColor: EP.blanco, side: BorderSide(color: borde),
          padding: const EdgeInsets.symmetric(vertical: 11),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        ),
        child: Text(t, style: cf(size: 13, w: FontWeight.w700, color: tinta)),
      );
}
