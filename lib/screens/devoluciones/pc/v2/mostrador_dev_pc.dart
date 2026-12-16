// lib/screens/devoluciones/pc/v2/mostrador_dev_pc.dart
//
// Inicio de Devoluciones en el computador: «¿Qué viene a cambiar o
// devolver?». Un buscador (recibo escaneado, FAC, SEP, cliente o producto),
// las ventas y separados pagados de la última semana como recibos de papel,
// y a la derecha lo que pasó hoy y ayer en el mostrador.
// No habla con el servidor: recibe los datos y avisa con callbacks.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../models/devolucion_model.dart';
import '../../../../models/venta_model.dart';
import '../../../../widgets/tablero_pc.dart';
import '../../movil/devoluciones_reglas.dart';
import 'dev_v2_comun.dart';

class MostradorDevPc extends StatefulWidget {
  /// Ventas y separados pagados recientes (más nuevos primero).
  final List<VentaResumenModel> ventas;
  final bool cargando;
  /// Devoluciones y cambios de hoy y ayer (para la columna de la derecha).
  final List<DevolucionModel> recientes;
  final DateTime ahora;
  final int diasVentas;
  /// Abre el cambio de esa venta. Devuelve el error para mostrar (o null).
  final Future<String?> Function(VentaResumenModel v) onAbrir;
  /// Busca en el servidor (número de factura, SEP-… o cliente).
  final Future<List<VentaResumenModel>> Function(String q) onBuscar;
  final VoidCallback onHistorial;
  final void Function(DevolucionModel d)? onVerDevolucion;
  final Future<void> Function()? onRefrescar;
  /// Lo que lee el lector de códigos (el número del recibo).
  final Stream<String>? escaneos;

  const MostradorDevPc({
    super.key,
    required this.ventas,
    required this.cargando,
    required this.recientes,
    required this.ahora,
    required this.onAbrir,
    required this.onBuscar,
    required this.onHistorial,
    this.diasVentas = 7,
    this.onVerDevolucion,
    this.onRefrescar,
    this.escaneos,
  });

  @override
  State<MostradorDevPc> createState() => _MostradorDevPcState();
}

class _MostradorDevPcState extends State<MostradorDevPc> {
  final _busca = TextEditingController();
  final _foco = FocusNode();
  StreamSubscription<String>? _scan;
  /// Resultados del servidor (null = se muestran las de la semana).
  List<VentaResumenModel>? _resultados;
  String? _aviso;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _scan = widget.escaneos?.listen(_escaneado);
    HardwareKeyboard.instance.addHandler(_tecla);
  }

  @override
  void didUpdateWidget(covariant MostradorDevPc old) {
    super.didUpdateWidget(old);
    if (old.escaneos != widget.escaneos) {
      _scan?.cancel();
      _scan = widget.escaneos?.listen(_escaneado);
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_tecla);
    _scan?.cancel();
    _busca.dispose();
    _foco.dispose();
    super.dispose();
  }

  bool _tecla(KeyEvent e) {
    if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.f2 && mounted) {
      _foco.requestFocus();
      return true;
    }
    return false;
  }

  void _escaneado(String c) {
    if (!mounted || _ocupado || c.trim().isEmpty) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    _busca.text = c.trim();
    _buscarServidor(c.trim(), abrirSiUna: true);
  }

  List<VentaResumenModel> get _visibles {
    final base = _resultados ?? widget.ventas;
    final q = _busca.text.trim().toLowerCase();
    if (q.isEmpty || _resultados != null) return base;
    return base.where((v) {
      final texto = [v.numeroFactura, v.clienteNombre, ...v.productos].join(' ').toLowerCase();
      return texto.contains(q) || v.numeroFactura.toLowerCase().replaceAll(RegExp(r'[-0]'), '').contains(q.replaceAll(RegExp(r'[-0]'), ''));
    }).toList();
  }

  Future<void> _abrir(VentaResumenModel v) async {
    if (_ocupado) return;
    setState(() {
      _ocupado = true;
      _aviso = null;
    });
    final error = await widget.onAbrir(v);
    if (!mounted) return;
    setState(() {
      _ocupado = false;
      _aviso = error;
    });
  }

  Future<void> _buscarServidor(String q, {bool abrirSiUna = false}) async {
    setState(() {
      _ocupado = true;
      _aviso = null;
    });
    List<VentaResumenModel> l;
    try {
      l = await widget.onBuscar(q);
    } catch (_) {
      l = [];
    }
    if (!mounted) return;
    l = l.where((v) => v.estado != 'anulada').toList();
    setState(() => _ocupado = false);
    if (l.isEmpty) {
      setState(() => _aviso = 'No se encontró «$q» en facturas ni en separados pagados.');
      return;
    }
    if (l.length == 1 && abrirSiUna) {
      await _abrir(l.first);
      return;
    }
    setState(() => _resultados = l);
  }

  void _enter() {
    final q = _busca.text.trim();
    if (q.isEmpty) return;
    final vis = _visibles;
    if (vis.length == 1) {
      _abrir(vis.first);
    } else if (vis.isEmpty) {
      _buscarServidor(q, abrirSiUna: true);
    }
  }

  void _limpiar() => setState(() {
        _busca.clear();
        _resultados = null;
        _aviso = null;
      });

  @override
  Widget build(BuildContext context) => FondoPuntos(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 14),
          child: LayoutBuilder(builder: (_, c) {
            final conLado = c.maxWidth >= 1080;
            return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: _principal()),
              if (conLado) ...[
                const SizedBox(width: 16),
                SizedBox(width: c.maxWidth >= 1300 ? 360 : 310, child: _hoy()),
              ],
            ]);
          }),
        ),
      );

  // ── Buscador y recibos ────────────────────────────────────

  Widget _principal() {
    final vis = _visibles;
    final q = _busca.text.trim();
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: tarjetaT(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
          color: const Color(0xFFFFFDF7),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const IconoPropio('devoluciones', tam: 42, fondo: TPc.rojoFondo, radio: 12),
              const SizedBox(width: 13),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('¿Qué viene a cambiar o devolver?', style: fT(19, FontWeight.w800, TPc.tinta, espacio: -.3)),
                  Text('Busca la venta, el separado o el cambio. Si no trae el recibo, escribe su nombre o el producto.',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
                ]),
              ),
              const SizedBox(width: 10),
              _botonSuave(const Key('dvm_historial'), Icons.history_rounded, 'Ver el historial', widget.onHistorial),
            ]),
            const SizedBox(height: 12),
            Container(
              height: 50,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: TPc.verdeVivo, width: 2),
                boxShadow: const [BoxShadow(color: Color(0x1A10B981), blurRadius: 0, spreadRadius: 4)],
              ),
              child: Row(children: [
                const SizedBox(width: 14),
                const Icon(Icons.search_rounded, size: 21, color: TPc.verde),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    key: const Key('dvm_buscar'),
                    controller: _busca,
                    focusNode: _foco,
                    autofocus: true,
                    style: fT(14.5, FontWeight.w600, TPc.tinta),
                    onChanged: (_) => setState(() {
                      _resultados = null;
                      _aviso = null;
                    }),
                    onSubmitted: (_) => _enter(),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: 'Escanea el recibo, o escribe FAC, SEP, DEV, cliente o producto…',
                      hintStyle: fT(14.5, FontWeight.w500, TPc.tintaTenue),
                    ),
                  ),
                ),
                if (_ocupado)
                  const Padding(
                    padding: EdgeInsets.only(right: 10),
                    child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: TPc.verde)),
                  ),
                if (q.isNotEmpty)
                  IconButton(
                    key: const Key('dvm_limpiar'),
                    tooltip: 'Borrar',
                    onPressed: _limpiar,
                    icon: const Icon(Icons.close_rounded, size: 18, color: TPc.tintaTenue),
                  )
                else
                  Container(
                    margin: const EdgeInsets.only(right: 12),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: TPc.borde)),
                    child: Text('F2', style: fT(11, FontWeight.w700, TPc.tintaTenue)),
                  ),
              ]),
            ),
            if (_aviso != null) ...[
              const SizedBox(height: 10),
              _avisoCaja(_aviso!),
            ],
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: Row(children: [
            Expanded(
              child: Text(
                _resultados != null
                    ? 'RESULTADOS PARA «${q.toUpperCase()}»'
                    : q.isNotEmpty
                        ? '${vis.length} DE LA ÚLTIMA SEMANA CON «${q.toUpperCase()}»'
                        : 'VENTAS, SEPARADOS Y CAMBIOS DE LOS ÚLTIMOS ${widget.diasVentas} DÍAS',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: fEtiqueta(),
              ),
            ),
            if (q.isNotEmpty && _resultados == null)
              InkWell(
                key: const Key('dvm_buscar_todo'),
                onTap: () => _buscarServidor(q),
                child: Text('Buscar en todas las fechas →', style: fT(12, FontWeight.w800, TPc.verde)),
              )
            else
              Text('más nuevas primero', style: fT(11.5, FontWeight.w700, TPc.verde)),
          ]),
        ),
        Expanded(child: _grilla(vis)),
      ]),
    );
  }

  Widget _grilla(List<VentaResumenModel> vis) {
    if (widget.cargando && widget.ventas.isEmpty && _resultados == null) {
      return const Center(child: CircularProgressIndicator(color: TPc.verde));
    }
    if (vis.isEmpty) {
      final q = _busca.text.trim();
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const IconoPropio('sep_lista', tam: 52, fondo: TPc.fondo),
            const SizedBox(height: 12),
            Text(q.isEmpty ? 'No hay ventas en los últimos ${widget.diasVentas} días' : 'Nada con «$q» esta semana',
                style: fT(15, FontWeight.w800, TPc.tinta)),
            const SizedBox(height: 4),
            Text(q.isEmpty
                ? 'Escribe el número del recibo (FAC o SEP) o el nombre del cliente y presiona Enter.'
                : 'Presiona Enter para buscarlo en todas las fechas.',
                textAlign: TextAlign.center, style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
          ]),
        ),
      );
    }
    return LayoutBuilder(builder: (_, c) {
      final cols = (c.maxWidth / 250).floor().clamp(1, 6);
      final grilla = GridView.builder(
        padding: const EdgeInsets.fromLTRB(20, 2, 20, 18),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          mainAxisExtent: 148,
        ),
        itemCount: vis.length,
        itemBuilder: (_, i) => _recibo(vis[i]),
      );
      return widget.onRefrescar == null ? grilla : RefreshIndicator(onRefresh: widget.onRefrescar!, child: grilla);
    });
  }

  Widget _recibo(VentaResumenModel v) {
    final sep = v.separado;
    final cam = v.cambio;
    final fondo = sep ? const Color(0xFFF0FDFA) : cam ? DV.llevaFondo : DV.papel;
    final borde = sep ? const Color(0xFF99F6E4) : cam ? DV.llevaBorde : DV.papelBorde;
    final prods = v.productos;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('dvm_${v.clave}'),
        onTap: () => _abrir(v),
        borderRadius: BorderRadius.circular(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(13, 10, 13, 8),
              decoration: BoxDecoration(
                color: fondo,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
                border: Border(top: BorderSide(color: borde), left: BorderSide(color: borde), right: BorderSide(color: borde)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Flexible(
                    child: Text(v.numeroFactura, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: fT(12, FontWeight.w800, DV.tintaPapel, espacio: .4)),
                  ),
                  const SizedBox(width: 6),
                  const Spacer(),
                  Text(cuandoTarjeta(v.createdAt, widget.ahora), maxLines: 1, style: fT(11, FontWeight.w600, TPc.tintaTenue)),
                ]),
                const SizedBox(height: 6),
                Row(children: [
                  AvatarDev(v.clienteNombre, tam: 20),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(nombreCliente(v.clienteNombre), maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: fT(13.5, FontWeight.w800, TPc.tinta)),
                  ),
                  if (sep)
                    Container(
                      margin: const EdgeInsets.only(left: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                      decoration: BoxDecoration(color: TPc.tealFondo, borderRadius: BorderRadius.circular(99)),
                      child: Text('separado', style: fT(10, FontWeight.w800, TPc.teal)),
                    ),
                  if (cam)
                    Container(
                      margin: const EdgeInsets.only(left: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                      decoration: BoxDecoration(color: TPc.azulFondo, borderRadius: BorderRadius.circular(99)),
                      child: Text('cambio', style: fT(10, FontWeight.w800, DV.lleva)),
                    ),
                ]),
                const SizedBox(height: 5),
                for (final p in prods.take(2))
                  Text('· $p', maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11.5, FontWeight.w500, TPc.tintaSuave)),
                if (prods.length > 2)
                  Text('  y ${prods.length - 2} más', style: fT(11, FontWeight.w600, TPc.tintaTenue)),
                const Spacer(),
                const LineaPunteada(color: DV.papelBorde),
                const SizedBox(height: 5),
                Row(children: [
                  Expanded(
                    child: Text('${sep ? 'pagado' : cam ? 'se lo llevó' : 'compró'} ${haceCorto(v.createdAt, widget.ahora)}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11, FontWeight.w700, TPc.verde)),
                  ),
                  Text(pesosT(v.total), style: fT(14, FontWeight.w800, TPc.tinta)),
                ]),
              ]),
            ),
          ),
          BordeRecibo(color: fondo, borde: borde),
        ]),
      ),
    );
  }

  // ── Hoy en el mostrador ───────────────────────────────────

  Widget _hoy() {
    final hoy = widget.recientes.where((d) => mismoDia(d.createdAt, widget.ahora)).toList();
    final ayer = widget.recientes
        .where((d) => mismoDia(d.createdAt, widget.ahora.subtract(const Duration(days: 1))))
        .toList();
    final p = plataDevs(hoy);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: tarjetaT(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CabezaT(
          icono: 'sep_historial',
          fondo: TPc.fondo,
          titulo: 'Hoy en el mostrador',
          extra: Text(hoy.isEmpty ? 'ninguno' : '${hoy.length} hoy', style: fT(12, FontWeight.w800, TPc.verde)),
        ),
        Expanded(
          child: hoy.isEmpty && ayer.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text('Todavía no hay cambios ni devoluciones hoy ni ayer.',
                        textAlign: TextAlign.center, style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
                  ),
                )
              : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 14, 8), children: [
                  if (hoy.isNotEmpty) ...[_grupo('HOY'), for (final d in hoy) _filaHoy(d)],
                  if (hoy.isEmpty) ...[
                    _grupo('HOY'),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text('Ninguno todavía.', style: fT(12, FontWeight.w500, TPc.tintaTenue)),
                    ),
                  ],
                  if (ayer.isNotEmpty) ...[_grupo('AYER'), for (final d in ayer) _filaHoy(d)],
                ]),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          color: TPc.suave,
          child: Row(children: [
            Expanded(child: _plata('SALIÓ HOY', p.salio, TPc.rojo, 'cierre_sacar', TPc.rojoFondo)),
            const SizedBox(width: 10),
            Expanded(child: _plata('ENTRÓ HOY', p.entro, TPc.verde, 'cierre_moneda', TPc.fondo)),
          ]),
        ),
        InkWell(
          key: const Key('dvm_ver_historial'),
          onTap: widget.onHistorial,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text('Ver todo el historial →', textAlign: TextAlign.center, style: fT(13, FontWeight.w800, TPc.verde)),
          ),
        ),
      ]),
    );
  }

  Widget _grupo(String t) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 6),
        child: Row(children: [
          Text(t, style: fEtiqueta()),
          const SizedBox(width: 8),
          const Expanded(child: Divider(color: TPc.borde, height: 1)),
        ]),
      );

  Widget _filaHoy(DevolucionModel d) {
    final cambio = d.tipo == 'cambio';
    final (monto, color) = montoFila(d);
    return InkWell(
      key: Key('dvm_dev_${d.id}'),
      onTap: widget.onVerDevolucion == null ? null : () => widget.onVerDevolucion!(d),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(color: cambio ? TPc.azulFondo : TPc.rojoFondo, shape: BoxShape.circle),
            child: Icon(cambio ? Icons.swap_horiz_rounded : Icons.undo_rounded, size: 16, color: cambio ? DV.lleva : TPc.rojo),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${cambio ? 'Cambio' : 'Devolución'} · ${quienDev(d)}', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: fT(13, FontWeight.w800, d.estado == 'cancelada' ? TPc.tintaTenue : TPc.tinta,
                      deco: d.estado == 'cancelada' ? TextDecoration.lineThrough : null)),
              Text(productosDev(d), maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11.5, FontWeight.w500, TPc.tintaSuave)),
              Text('${horaCorta(d.createdAt)}${d.empleadoNombre.isEmpty ? '' : ' · ${d.empleadoNombre.split(' ').first}'}',
                  style: fT(10.5, FontWeight.w500, TPc.tintaTenue)),
            ]),
          ),
          const SizedBox(width: 6),
          Text(monto, style: fT(12.5, FontWeight.w800, color)),
        ]),
      ),
    );
  }

  Widget _plata(String t, double v, Color c, String icono, Color fondo) => Row(children: [
        IconoPropio(icono, tam: 30, fondo: fondo, radio: 9, sombra: false),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: fT(10, FontWeight.w800, TPc.tintaTenue, espacio: .4)),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(pesosT(v), style: fT(15, FontWeight.w800, v == 0 ? TPc.tintaTenue : c)),
            ),
          ]),
        ),
      ]);
}

Widget _botonSuave(Key k, IconData i, String t, VoidCallback onTap) => OutlinedButton.icon(
      key: k,
      onPressed: onTap,
      icon: Icon(i, size: 17, color: TPc.verde),
      label: Text(t, style: fT(12.5, FontWeight.w800, TPc.verde)),
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
        side: const BorderSide(color: TPc.bordeFuerte),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );

Widget _avisoCaja(String t) => Container(
      key: const Key('dvm_aviso'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: TPc.ambarFondo,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: TPc.ambarBorde),
      ),
      child: Row(children: [
        const Icon(Icons.info_outline_rounded, size: 17, color: TPc.ambar),
        const SizedBox(width: 8),
        Expanded(child: Text(t, style: fT(12.5, FontWeight.w600, TPc.ambarOscuro))),
      ]),
    );
