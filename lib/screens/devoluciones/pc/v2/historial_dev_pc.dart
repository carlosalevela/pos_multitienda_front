// lib/screens/devoluciones/pc/v2/historial_dev_pc.dart
//
// Historial de cambios y devoluciones en el computador: hoy, la semana, el
// mes o las fechas que se elijan; buscar por cliente, producto o DEV; filas
// por día; a la derecha el comprobante de la que se toca (imprimir otra vez
// o cancelar) y «Por qué devuelven».
// No habla con el servidor: recibe las devoluciones y avisa con callbacks.

import 'package:flutter/material.dart';

import '../../../../models/devolucion_model.dart';
import '../../../../widgets/tablero_pc.dart';
import '../../movil/devoluciones_reglas.dart';
import 'dev_v2_comun.dart';

class HistorialDevPc extends StatefulWidget {
  /// Devoluciones desde el lunes de esta semana o el 1 del mes (lo que sea antes).
  final List<DevolucionModel> devs;

  /// Las de las fechas elegidas (null si no se han elegido).
  final List<DevolucionModel>? elegidas;
  final DateTime? desde, hasta;
  final bool cargando;
  final DateTime ahora;
  final String tienda;
  final bool puedeCancelar;
  final VoidCallback onVolver;
  final Future<void> Function(DevolucionModel d) onImprimir;
  final Future<bool> Function(DevolucionModel d)? onCancelar;

  /// Pide las devoluciones de otras fechas.
  final Future<void> Function(DateTime desde, DateTime hasta) onElegirFechas;
  final int? abrirId;

  const HistorialDevPc({
    super.key,
    required this.devs,
    required this.cargando,
    required this.ahora,
    required this.onVolver,
    required this.onImprimir,
    required this.onElegirFechas,
    this.elegidas,
    this.desde,
    this.hasta,
    this.tienda = '',
    this.puedeCancelar = false,
    this.onCancelar,
    this.abrirId,
  });

  @override
  State<HistorialDevPc> createState() => _HistorialDevPcState();
}

class _HistorialDevPcState extends State<HistorialDevPc> {
  RangoDevs _rango = RangoDevs.mes;
  final _busca = TextEditingController();
  int? _abierta;
  bool _imprimiendo = false;

  @override
  void initState() {
    super.initState();
    _abierta = widget.abrirId;
    if (widget.abrirId != null) {
      final d = widget.devs.where((x) => x.id == widget.abrirId).firstOrNull;
      if (d != null && mismoDia(d.createdAt, widget.ahora)) _rango = RangoDevs.hoy;
    }
  }

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  List<DevolucionModel> _delRango(RangoDevs r) {
    if (r == RangoDevs.elegido) return widget.elegidas ?? const [];
    final (ini, fin) = fechasDeRango(r, widget.ahora);
    final hasta = fin.add(const Duration(days: 1));
    return widget.devs.where((d) => !d.createdAt.isBefore(ini) && d.createdAt.isBefore(hasta)).toList();
  }

  List<DevolucionModel> get _visibles {
    final l = devsVisibles(_delRango(_rango), FiltroDevs.todas, _busca.text)..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return l;
  }

  Future<void> _elegirFechas() async {
    final hoy = widget.ahora;
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(hoy.year - 2),
      lastDate: DateTime(hoy.year, hoy.month, hoy.day),
      initialDateRange: widget.desde != null
          ? DateTimeRange(start: widget.desde!, end: widget.hasta ?? widget.desde!)
          : DateTimeRange(
              start: DateTime(hoy.year, hoy.month, hoy.day).subtract(const Duration(days: 30)),
              end: DateTime(hoy.year, hoy.month, hoy.day),
            ),
      helpText: 'Elige las fechas',
      saveText: 'Ver',
    );
    if (r == null || !mounted) return;
    setState(() => _rango = RangoDevs.elegido);
    await widget.onElegirFechas(r.start, r.end);
  }

  @override
  Widget build(BuildContext context) {
    final vis = _visibles;
    final abierta = vis.where((d) => d.id == _abierta).firstOrNull ?? (vis.isEmpty ? null : vis.first);
    return FondoPuntos(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _barra(),
            const SizedBox(height: 10),
            _resumen(_delRango(_rango)),
            const SizedBox(height: 10),
            Expanded(
              child: LayoutBuilder(
                builder: (_, c) {
                  final lado = c.maxWidth >= 1000;
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _lista(vis, abierta)),
                      if (lado) ...[
                        const SizedBox(width: 16),
                        SizedBox(width: c.maxWidth >= 1300 ? 350 : 320, child: _ladoDerecho(abierta)),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _barra() {
    Widget chip(RangoDevs r, String t) {
      final sel = _rango == r;
      final n = _delRango(r).length;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: InkWell(
          key: Key('dvh_rango_${r.name}'),
          onTap: () => setState(() => _rango = r),
          borderRadius: BorderRadius.circular(99),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: sel ? TPc.verde : Colors.white,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: sel ? TPc.verde : TPc.borde, width: 1.3),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(t, style: fT(13, FontWeight.w800, sel ? Colors.white : TPc.tinta)),
                const SizedBox(width: 7),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(color: sel ? Colors.white24 : TPc.fondo, borderRadius: BorderRadius.circular(99)),
                  child: Text('$n', style: fT(11, FontWeight.w800, sel ? Colors.white : TPc.verde)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final fechas = widget.desde == null
        ? 'Elegir fechas'
        : '${cuandoDev(widget.desde!, widget.ahora)} – ${cuandoDev(widget.hasta ?? widget.desde!, widget.ahora)}';
    return Row(
      children: [
        OutlinedButton.icon(
          key: const Key('dvh_volver'),
          onPressed: widget.onVolver,
          icon: const Icon(Icons.arrow_back_rounded, size: 17, color: TPc.verde),
          label: Text('Mostrador', style: fT(13, FontWeight.w800, TPc.verde)),
          style: OutlinedButton.styleFrom(
            backgroundColor: Colors.white,
            side: const BorderSide(color: TPc.borde),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(width: 14),
        Text('Historial', style: fT(20, FontWeight.w800, TPc.tinta, espacio: -.3)),
        const SizedBox(width: 16),
        chip(RangoDevs.hoy, 'Hoy'),
        chip(RangoDevs.semana, 'Semana'),
        chip(RangoDevs.mes, 'Este mes'),
        InkWell(
          key: const Key('dvh_fechas'),
          onTap: _elegirFechas,
          borderRadius: BorderRadius.circular(99),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: _rango == RangoDevs.elegido ? TPc.verde : Colors.white,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: _rango == RangoDevs.elegido ? TPc.verde : TPc.borde, width: 1.3),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.calendar_month_outlined, size: 15, color: _rango == RangoDevs.elegido ? Colors.white : TPc.tinta),
                const SizedBox(width: 6),
                Text(fechas, style: fT(13, FontWeight.w800, _rango == RangoDevs.elegido ? Colors.white : TPc.tinta)),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 290),
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: TPc.borde),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  const Icon(Icons.search_rounded, size: 19, color: TPc.tintaSuave),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('dvh_buscar'),
                      controller: _busca,
                      onChanged: (_) => setState(() {}),
                      style: fT(13.5, FontWeight.w600, TPc.tinta),
                      decoration: InputDecoration(
                        isCollapsed: true,
                        border: InputBorder.none,
                        hintText: 'Cliente, producto o DEV',
                        hintStyle: fT(13.5, FontWeight.w500, TPc.tintaTenue),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _resumen(List<DevolucionModel> l) {
    final p = plataDevs(l);
    final periodo = switch (_rango) {
      RangoDevs.hoy => 'Hoy',
      RangoDevs.semana => 'Esta semana',
      RangoDevs.mes => 'Este mes',
      RangoDevs.elegido => 'En esas fechas',
    };
    String n(int x, String uno, String varios) => '$x ${x == 1 ? uno : varios}';
    Widget dato(String t, double v, Color c) => Padding(
      padding: const EdgeInsets.only(left: 18),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: '$t ', style: fT(13, FontWeight.w500, TPc.tintaSuave)),
            TextSpan(text: pesosT(v), style: fT(13, FontWeight.w800, v == 0 ? TPc.tintaTenue : c)),
          ],
        ),
      ),
    );
    return Container(
      key: const Key('dvh_resumen'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: TPc.borde),
      ),
      child: Row(
        children: [
          Text.rich(
            TextSpan(
              style: fT(13, FontWeight.w500, TPc.tintaSuave),
              children: [
                TextSpan(text: '$periodo: '),
                TextSpan(text: n(p.cambios, 'cambio', 'cambios'), style: fT(13, FontWeight.w800, TPc.tinta)),
                const TextSpan(text: ' y '),
                TextSpan(text: n(p.devoluciones, 'devolución', 'devoluciones'), style: fT(13, FontWeight.w800, TPc.tinta)),
              ],
            ),
          ),
          Container(width: 1, height: 18, margin: const EdgeInsets.only(left: 18), color: TPc.borde),
          dato('salió', p.salio, TPc.rojo),
          dato('entró', p.entro, TPc.verde),
          dato('en bonos', p.bonos, TPc.verde),
          const Spacer(),
          if (p.averias > 0)
            Row(
              children: [
                const IconoPropio('inventario', tam: 24, fondo: TPc.ambarSuave, radio: 7, sombra: false),
                const SizedBox(width: 7),
                Text(
                  '${p.averias} ${p.averias == 1 ? 'producto fue' : 'productos fueron'} a averías',
                  style: fT(13, FontWeight.w800, TPc.ambar),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _lista(List<DevolucionModel> vis, DevolucionModel? abierta) {
    if (widget.cargando && vis.isEmpty) return const Center(child: CircularProgressIndicator(color: TPc.verde));
    if (vis.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const IconoPropio('devoluciones', tam: 52, fondo: Colors.white),
            const SizedBox(height: 10),
            Text(
              _busca.text.trim().isEmpty ? 'No hay cambios ni devoluciones en estas fechas' : 'Nada con «${_busca.text.trim()}»',
              style: fT(15, FontWeight.w800, TPc.tinta),
            ),
          ],
        ),
      );
    }
    final filas = <Widget>[];
    DateTime? dia;
    for (final d in vis) {
      if (dia == null || !mismoDia(dia, d.createdAt)) {
        dia = d.createdAt;
        filas.add(
          Padding(
            padding: EdgeInsets.only(top: filas.isEmpty ? 0 : 10, bottom: 6, left: 2),
            child: Text(tituloDia(d.createdAt, widget.ahora), style: fEtiqueta(TPc.tintaSuave)),
          ),
        );
      }
      filas.add(_fila(d, d.id == abierta?.id));
    }
    return ListView(padding: const EdgeInsets.only(bottom: 10), children: filas);
  }

  Widget _fila(DevolucionModel d, bool sel) {
    final cambio = d.tipo == 'cambio';
    final cancelada = d.estado == 'cancelada';
    final color = cambio ? DV.lleva : TPc.rojo;
    final (monto, colorMonto) = montoFila(d);
    final motivo = motivoDe(d);
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: InkWell(
        key: Key('dvh_fila_${d.id}'),
        onTap: () => setState(() => _abierta = d.id),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 54,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: sel ? const Color(0xFFF0FDF8) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: sel ? TPc.verdeVivo : TPc.borde, width: sel ? 2 : 1),
          ),
          child: Row(
            children: [
              Container(
                width: 96,
                color: cambio ? const Color(0xFFF0F9FF) : TPc.rojoFondo,
                alignment: Alignment.center,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('DEV-${d.id}', style: fT(12.5, FontWeight.w800, color)),
                    Text(
                      cancelada ? 'CANCELADA' : (cambio ? 'CAMBIO' : 'DEVOLUCIÓN'),
                      style: fT(10, FontWeight.w800, cancelada ? TPc.tintaTenue : color, espacio: .4),
                    ),
                  ],
                ),
              ),
              Container(width: 1, color: cambio ? DV.llevaBorde : TPc.rojoBorde),
              const SizedBox(width: 12),
              AvatarDev(d.clienteNombre, tam: 30),
              const SizedBox(width: 10),
              SizedBox(
                width: 170,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(quienDev(d), maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(13.5, FontWeight.w800, TPc.tinta)),
                    Text(
                      '${horaCorta(d.createdAt)} · ${d.ventaNumero}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: fT(11, FontWeight.w500, TPc.tintaTenue),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  productosDev(d),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: fT(13, FontWeight.w500, TPc.tintaSuave, deco: cancelada ? TextDecoration.lineThrough : null),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: esAveria(motivo) ? TPc.ambarSuave : TPc.suave,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(motivo, style: fT(11.5, FontWeight.w800, esAveria(motivo) ? TPc.ambar : TPc.tintaSuave)),
              ),
              SizedBox(
                width: 130,
                child: Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: Text(
                    monto,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: fT(13.5, FontWeight.w800, colorMonto),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Derecha: comprobante y por qué devuelven ──────────────

  Widget _ladoDerecho(DevolucionModel? d) => ListView(
    padding: EdgeInsets.zero,
    children: [
      if (d != null) ...[
        _comprobante(d),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 46,
                child: FilledButton.icon(
                  key: const Key('dvh_imprimir'),
                  onPressed: _imprimiendo
                      ? null
                      : () async {
                          setState(() => _imprimiendo = true);
                          await widget.onImprimir(d);
                          if (mounted) setState(() => _imprimiendo = false);
                        },
                  icon: const Icon(Icons.print_outlined, size: 18),
                  label: Text('Imprimir otra vez', style: fT(13.5, FontWeight.w800, Colors.white)),
                  style: FilledButton.styleFrom(
                    backgroundColor: TPc.verde,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ),
            if (widget.puedeCancelar && widget.onCancelar != null && d.estado != 'cancelada') ...[
              const SizedBox(width: 8),
              SizedBox(
                height: 46,
                child: OutlinedButton(
                  key: const Key('dvh_cancelar'),
                  onPressed: () => _confirmarCancelar(d),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: TPc.rojoBorde),
                    backgroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text('Cancelar', style: fT(13, FontWeight.w800, TPc.rojo)),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
      ],
      _porQue(_delRango(_rango)),
    ],
  );

  Future<void> _confirmarCancelar(DevolucionModel d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('¿Cancelar DEV-${d.id}?', style: fT(17, FontWeight.w800, TPc.tinta)),
        content: Text(
          'El inventario vuelve a como estaba antes. Si salió o entró plata, '
          'hay que arreglarla en la caja a mano.',
          style: fT(13, FontWeight.w500, TPc.tintaSuave),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text('Volver', style: fT(13, FontWeight.w700, TPc.tintaSuave)),
          ),
          FilledButton(
            key: const Key('dvh_cancelar_si'),
            onPressed: () => Navigator.pop(c, true),
            style: FilledButton.styleFrom(backgroundColor: TPc.rojo),
            child: Text('Sí, cancelar', style: fT(13, FontWeight.w800, Colors.white)),
          ),
        ],
      ),
    );
    if (ok == true) await widget.onCancelar!(d);
  }

  Widget _comprobante(DevolucionModel d) {
    final cambio = d.tipo == 'cambio';
    final mono = fT(12, FontWeight.w500, DV.tintaPapel);
    Widget linea(String a, String b, {bool fuerte = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(a, style: fuerte ? fT(12, FontWeight.w800, DV.tintaPapel) : mono)),
          Text(b, style: fuerte ? fT(12, FontWeight.w800, DV.tintaPapel) : mono),
        ],
      ),
    );
    Widget titulo(String t, Color c) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 2),
      child: Text(t, style: fT(11, FontWeight.w800, c, espacio: .5)),
    );
    final reemplazos = d.reemplazos.isNotEmpty
        ? [for (final r in d.reemplazos) (r.productoNombre, r.cantidad, r.subtotal)]
        : d.productoReemplazoNombre != null
        ? [(d.productoReemplazoNombre!, d.cantidadReemplazo ?? 1, d.subtotalReemplazo ?? 0)]
        : <(String, double, double)>[];
    final dif = (d.tipoDiferencia ?? '').toLowerCase();
    return Column(
      key: Key('dvh_comprobante_${d.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          decoration: const BoxDecoration(
            color: DV.papel,
            borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
            border: Border(
              top: BorderSide(color: DV.papelBorde),
              left: BorderSide(color: DV.papelBorde),
              right: BorderSide(color: DV.papelBorde),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                (widget.tienda.isEmpty ? d.tiendaNombre : widget.tienda).toUpperCase(),
                textAlign: TextAlign.center,
                style: fT(13, FontWeight.w800, DV.tintaPapel, espacio: .8),
              ),
              Text(
                cambio ? 'COMPROBANTE DE CAMBIO' : 'COMPROBANTE DE DEVOLUCIÓN',
                textAlign: TextAlign.center,
                style: fT(11, FontWeight.w700, TPc.tintaSuave, espacio: .4),
              ),
              Text(
                'DEV-${d.id} · ${fechaRecibo(d.createdAt)}${d.empleadoNombre.isEmpty ? '' : ' · ${d.empleadoNombre.split(' ').first}'}',
                textAlign: TextAlign.center,
                style: fT(11, FontWeight.w500, TPc.tintaSuave),
              ),
              Text(
                '${d.ventaNumero.startsWith('SEP') ? 'separado' : 'venta'} ${d.ventaNumero} · ${quienDev(d)}',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: fT(11, FontWeight.w500, TPc.tintaSuave),
              ),
              if (d.estado == 'cancelada')
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('CANCELADA', textAlign: TextAlign.center, style: fT(12, FontWeight.w800, TPc.rojo, espacio: 1)),
                ),
              const SizedBox(height: 6),
              const LineaPunteada(color: DV.papelBorde),
              titulo('TRAJO', DV.trae),
              for (final x in d.detalles)
                linea('${x.productoNombre} ×${cantidadTexto(x.cantidad)}${x.aAverias ? ' (dañado)' : ''}', pesosT(x.subtotal)),
              if (reemplazos.isNotEmpty) ...[
                titulo('SE LLEVÓ', DV.lleva),
                for (final (n, c, s) in reemplazos) linea('$n ×${cantidadTexto(c)}', pesosT(s)),
              ],
              const SizedBox(height: 6),
              const LineaPunteada(color: DV.papelBorde),
              const SizedBox(height: 4),
              if (cambio) ...[
                if (dif == 'cobrar') ...[
                  linea('Diferencia que pagó', pesosT(d.diferencia ?? 0), fuerte: true),
                  linea(
                    'Pagó en ${nombreMetodo(d.metodoPagoDiferencia ?? '').toLowerCase()}',
                    pesosT(d.montoRecibido ?? d.diferencia ?? 0),
                  ),
                  if ((d.cambioEntregado ?? 0) > 0) linea('Vueltas', pesosT(d.cambioEntregado!)),
                ] else if (dif == 'devolver')
                  linea('Se le devolvió', pesosT(d.diferencia ?? 0), fuerte: true)
                else if (d.aBono <= 0 && d.abonadoCredito <= 0)
                  linea('Cambio exacto', r'$0', fuerte: true),
              ] else if (d.reembolsado > 0) ...[
                linea('Se le devolvió', pesosT(d.reembolsado), fuerte: true),
                linea('Medio', nombreMetodo(d.metodoDevolucion)),
              ],
              if (d.abonadoCredito > 0) linea('Abonó a su deuda', pesosT(d.abonadoCredito), fuerte: true),
              if (d.aBono > 0) linea('A un bono${d.bonoCodigo == null ? '' : ' ${d.bonoCodigo}'}', pesosT(d.aBono), fuerte: true),
              const SizedBox(height: 6),
              Text(
                'Motivo: ${motivoDe(d).toLowerCase()}'
                '${d.detalles.any((x) => x.aAverias) ? ' · fue a averías' : ''}'
                '${d.observaciones.trim().isEmpty ? '' : '\n${d.observaciones.trim()}'}',
                textAlign: TextAlign.center,
                style: fT(11, FontWeight.w500, TPc.tintaTenue),
              ),
              if (d.autorizadoPorNombre != null && d.autorizadoPorNombre!.isNotEmpty)
                Text(
                  'Autorizó ${d.autorizadoPorNombre}',
                  textAlign: TextAlign.center,
                  style: fT(11, FontWeight.w600, TPc.tintaTenue),
                ),
            ],
          ),
        ),
        const BordeRecibo(),
      ],
    );
  }

  Widget _porQue(List<DevolucionModel> l) {
    final m = <String, int>{};
    for (final d in l.where((d) => d.estado != 'cancelada')) {
      final k = motivoDe(d);
      m[k] = (m[k] ?? 0) + 1;
    }
    final orden = m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final max = orden.isEmpty ? 1 : orden.first.value;
    return Container(
      key: const Key('dvh_porque'),
      clipBehavior: Clip.antiAlias,
      decoration: tarjetaT(radio: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CabezaT(
            icono: 'cierre_mensaje',
            fondo: TPc.ambarSuave,
            titulo: 'Por qué devuelven',
            extra: Text(nombreRango(_rango).toLowerCase(), style: fT(11.5, FontWeight.w700, TPc.verde)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: orden.isEmpty
                ? Text('Sin datos en estas fechas.', style: fT(12.5, FontWeight.w500, TPc.tintaSuave))
                : Column(
                    children: [
                      for (final e in orden)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 9),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(child: Text(e.key, style: fT(13, FontWeight.w700, TPc.tinta))),
                                  Text(
                                    '${e.value} ${e.value == 1 ? 'vez' : 'veces'}',
                                    style: fT(12, FontWeight.w600, TPc.tintaSuave),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(99),
                                child: LinearProgressIndicator(
                                  value: e.value / max,
                                  minHeight: 6,
                                  backgroundColor: TPc.ambarSuave,
                                  color: TPc.ambarVivo,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
