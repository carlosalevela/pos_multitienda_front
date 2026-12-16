// Reportes en el computador (1536 × 660 sin bajar): a la izquierda el día y
// el efectivo del cajón (o el cuadre si ya se cerró), en el centro todo lo
// que pasó en el día y a la derecha por dónde entró la plata.

import 'package:flutter/material.dart';

import '../../../models/sesion_caja.dart';
import '../../../widgets/tablero_pc.dart';
import 'comun_reportes_pc.dart';
import 'datos_reporte.dart';

class ReportesEscritorio extends StatefulWidget {
  final DateTime fecha;
  final ReporteDia dia;
  final SesionCaja? sesion;

  /// La caja de ese día sigue abierta (se ve el efectivo que debe haber).
  final bool cajaAbierta;
  final String titulo;
  final double meta;
  final bool cargando;
  final ValueChanged<DateTime> onFecha;
  final VoidCallback onOtraFecha;
  final ValueChanged<Movimiento> onAbrir;
  final VoidCallback? onEditarMeta;
  final VoidCallback? onImprimirCierre;
  final Future<void> Function()? onReenviarCierre;

  /// Para pruebas: qué día es hoy.
  final DateTime? hoy;

  const ReportesEscritorio({
    super.key,
    required this.fecha,
    required this.dia,
    required this.sesion,
    required this.cajaAbierta,
    required this.onFecha,
    required this.onOtraFecha,
    required this.onAbrir,
    this.titulo = 'Reporte del turno',
    this.meta = 0,
    this.cargando = false,
    this.onEditarMeta,
    this.onImprimirCierre,
    this.onReenviarCierre,
    this.hoy,
  });

  @override
  State<ReportesEscritorio> createState() => _ReportesEscritorioState();
}

class _ReportesEscritorioState extends State<ReportesEscritorio> {
  TipoMov? _tipo;
  bool _todo = true;
  String? _cuenta;
  String _texto = '';
  bool _enviando = false;
  final _buscar = TextEditingController();

  ReporteDia get d => widget.dia;
  DateTime get _hoy => widget.hoy ?? DateTime.now();

  @override
  void didUpdateWidget(covariant ReportesEscritorio old) {
    super.didUpdateWidget(old);
    if (!mismoDia(old.fecha, widget.fecha)) {
      _tipo = null;
      _todo = true;
      _cuenta = null;
      _texto = '';
      _buscar.clear();
    }
  }

  @override
  void dispose() {
    _buscar.dispose();
    super.dispose();
  }

  void _filtrarTipo(TipoMov? t) => setState(() {
        _tipo = t;
        _todo = t == null;
      });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final angosto = c.maxWidth < 1320;
      // Por debajo de 1180 no caben tres columnas: se oculta la de la derecha.
      final conDerecha = c.maxWidth >= 1180;
      final izq = angosto ? 320.0 : 360.0;
      final der = angosto ? 300.0 : 340.0;
      return Container(
        color: TPc.fondo,
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(width: izq, child: _izquierda()),
          const SizedBox(width: 14),
          Expanded(child: _centro()),
          if (conDerecha) ...[
            const SizedBox(width: 14),
            SizedBox(width: der, child: _derecha()),
          ],
        ]),
      );
    });
  }

  // ── Izquierda ───────────────────────────────────────────────

  bool get _esHoy => mismoDia(widget.fecha, _hoy);
  bool get _esAyer => mismoDia(widget.fecha, _hoy.subtract(const Duration(days: 1)));

  Widget _izquierda() {
    final s = widget.sesion;
    return LayoutBuilder(builder: (_, c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _cabeza(s),
      const SizedBox(height: 12),
      _tiles(compacto: c.maxHeight < 600),
      const SizedBox(height: 12),
      Expanded(
        child: s == null
            ? _sinCaja()
            : widget.cajaAbierta
                ? _efectivo(s)
                : _cuadre(s),
      ),
    ]));
  }

  Widget _cabeza(SesionCaja? s) {
    String sub = diaCorto(widget.fecha);
    if (s != null) {
      sub += widget.cajaAbierta
          ? ' · ${s.empleadoNombre} · ${horaR(s.fecha_apertura)}'
          : ' · turno #${s.id} · ${s.empleadoNombre}';
    }
    final Widget estado = s == null
        ? const PastillaR('Sin caja', tinta: TPc.tintaSuave, fondo: TPc.filaSuave, borde: TPc.borde)
        : widget.cajaAbierta
            ? const PastillaR('Abierta', punto: TPc.verdeVivo)
            : const PastillaR('Cerrada', tinta: TPc.tintaSuave, fondo: TPc.filaSuave, borde: TPc.borde);
    return CajaR(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const IconoPropio('reportes', tam: 46, fondo: TPc.ambarSuave, sombra: false, radio: 13),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(widget.titulo, maxLines: 1, style: fT(19, FontWeight.w800, TPc.tinta)),
              ),
              Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: fT(12, FontWeight.w500, TPc.tintaSuave)),
            ]),
          ),
          const SizedBox(width: 8),
          estado,
        ]),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: TPc.filaSuave, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            _seg('Hoy', _esHoy, () => widget.onFecha(_hoy), const Key('rep_hoy')),
            _seg('Ayer', _esAyer, () => widget.onFecha(_hoy.subtract(const Duration(days: 1))), const Key('rep_ayer')),
            _seg(_esHoy || _esAyer ? 'Otra fecha' : diaCorto(widget.fecha), !_esHoy && !_esAyer, widget.onOtraFecha,
                const Key('rep_otra_fecha')),
          ]),
        ),
      ]),
    );
  }

  Widget _seg(String t, bool on, VoidCallback onTap, Key k) => Expanded(
        child: Material(
          color: on ? TPc.verde : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            key: k,
            borderRadius: BorderRadius.circular(9),
            onTap: onTap,
            child: SizedBox(
              height: 32,
              child: Center(
                child: Text(t,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: fT(13, FontWeight.w700, on ? Colors.white : TPc.tinta)),
              ),
            ),
          ),
        ),
      );

  Widget _tiles({bool compacto = false}) {
    final meta = widget.meta;
    final pct = meta > 0 ? (d.vendido / meta * 100).round() : null;
    final notaVenta = '${d.numVentas} ${d.numVentas == 1 ? 'venta' : 'ventas'}'
        '${pct != null ? ' · $pct% de la meta' : ''}';
    final primerGasto = d.gastos.isEmpty
        ? 'ninguno'
        : '${d.numGastos} · ${(d.gastos.first.categoria.isNotEmpty ? d.gastos.first.categoria : d.gastos.first.descripcion).toLowerCase()}';
    return Column(children: [
      Row(children: [
        Expanded(
          child: _tile(_esHoy ? 'VENDISTE' : 'VENDIERON', pesosT(d.vendido), notaVenta, 'cierre_venta', TPc.filaSuave,
              TPc.bordeFuerte, TPc.verde, compacto,
              accion: meta <= 0 && widget.onEditarMeta != null ? ('Poner meta', widget.onEditarMeta!) : null),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _tile('POR VENTA', pesosT(d.porVenta), 'en promedio', 'sep_grafica', const Color(0xFFF0F9FF),
              const Color(0xFFBAE6FD), TPc.tinta, compacto),
        ),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          child: _tile('ABONOS', pesosT(d.abonosTotal),
              d.numAbonos == 0 ? 'ninguno' : '${d.numAbonos} a separados', 'sep_abono', TPc.ambarFondo,
              TPc.ambarBorde, TPc.tinta, compacto),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _tile('GASTOS', d.gastosTotal == 0 ? r'$0' : '−${pesosT(d.gastosTotal)}', primerGasto, 'gastos',
              TPc.rojoFondo, TPc.rojoBorde, d.gastosTotal == 0 ? TPc.tinta : TPc.rojo, compacto),
        ),
      ]),
    ]);
  }

  Widget _tile(String titulo, String valor, String nota, String icono, Color fondo, Color borde, Color tinta,
      bool compacto, {(String, VoidCallback)? accion}) {
    if (compacto) {
      // Bajito: ícono al lado y sin la nota (va en el globo).
      return Tooltip(
        message: nota,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(14), border: Border.all(color: borde)),
          child: Row(children: [
            IconoPropio(icono, tam: 30, radio: 9),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, style: fT(10.5, FontWeight.w800, TPc.tintaSuave, espacio: .4)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(valor, style: fT(17, FontWeight.w800, tinta)),
                ),
              ]),
            ),
          ]),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borde),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconoPropio(icono, tam: 30, radio: 9),
          const SizedBox(width: 8),
          Expanded(child: Text(titulo, style: fT(11, FontWeight.w800, TPc.tintaSuave, espacio: .4))),
        ]),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(valor, style: fT(21, FontWeight.w800, tinta, espacio: -.3)),
        ),
        Row(children: [
          Flexible(
            child: Text(nota, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11.5, FontWeight.w500, TPc.tintaSuave)),
          ),
          if (accion != null) ...[
            const SizedBox(width: 6),
            InkWell(
              key: const Key('rep_poner_meta'),
              onTap: accion.$2,
              child: Text(accion.$1, style: fT(11.5, FontWeight.w800, TPc.verde, deco: TextDecoration.underline)),
            ),
          ],
        ]),
      ]),
    );
  }

  /// Las piezas de lo que debe haber en el cajón (ícono, texto, valor, resta).
  List<(String, String, double, bool)> _piezas(SesionCaja s) {
    final p = s.desglose;
    if (p == null) {
      return [
        ('caja', 'Base al abrir', s.saldo_inicial, false),
        if (s.gastosTotal != 0) ('gastos', '− Gastos', s.gastosTotal, true),
      ];
    }
    return [
      ('caja', 'Base al abrir', p.pieza('base'), false),
      ('cierre_efectivo', '+ Ventas en efectivo', p.pieza('ventas'), false),
      if (p.pieza('abonos') != 0) ('sep_abono', '+ Abonos en efectivo', p.pieza('abonos'), false),
      if (p.pieza('ingresos') != 0) ('sep_monedas', '+ Otros ingresos', p.pieza('ingresos'), false),
      if (p.pieza('cambios') != 0) ('devoluciones', '+ Cambios cobrados', p.pieza('cambios'), false),
      if (p.pieza('gastos') != 0) ('gastos', '− Gastos en efectivo', p.pieza('gastos'), true),
      if (p.pieza('devuelto') != 0) ('devoluciones', '− Devuelto en efectivo', p.pieza('devuelto'), true),
      if (p.pieza('cancelaciones') != 0) ('sep_cancelado', '− Separados cancelados', p.pieza('cancelaciones'), true),
    ];
  }

  Widget _filaIcono(String icono, String texto, String monto, {Color tinta = TPc.tinta}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          IconoPropio(icono, tam: 26, fondo: TPc.filaSuave, sombra: false, radio: 8),
          const SizedBox(width: 10),
          Expanded(child: Text(texto, style: fT(13, FontWeight.w500, TPc.tintaSuave))),
          Text(monto, style: fT(13, FontWeight.w700, tinta)),
        ]),
      );

  Widget _efectivo(SesionCaja s) {
    final piezas = _piezas(s);
    return CajaR(
      key: const Key('rep_efectivo'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        tituloR('Efectivo que debe haber en el cajón'),
        const SizedBox(height: 6),
        Expanded(
          child: SingleChildScrollView(
            child: Column(children: [
              for (final (ic, t, v, resta) in piezas)
                _filaIcono(ic, t, resta ? '−${pesosT(v)}' : pesosT(v), tinta: resta ? TPc.rojo : TPc.tinta),
            ]),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(color: TPc.verde, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            const IconoPropio('cierre_contar', tam: 30, radio: 8, sombra: false),
            const SizedBox(width: 10),
            Expanded(child: Text('Debe haber', style: fT(13.5, FontWeight.w800, Colors.white))),
            Text(pesosT(s.montoEsperado), key: const Key('rep_debe_haber'), style: fT(24, FontWeight.w800, Colors.white)),
          ]),
        ),
      ]),
    );
  }

  Widget _cuadre(SesionCaja s) {
    final debia = s.montoEsperado;
    final conto = s.saldo_final;
    final dif = conto - debia;
    final exacto = dif.abs() < 1;
    final sobran = dif > 0;
    final (tinta, fondo, borde) = exacto
        ? (TPc.verde, TPc.filaSuave, TPc.bordeFuerte)
        : sobran
            ? (RC.ambarTinta, TPc.ambarFondo, TPc.ambarBorde)
            : (TPc.rojo, TPc.rojoFondo, TPc.rojoBorde);
    final notas = <String>[
      if (!exacto && (conto - d.totalEntro).abs() < 1 && d.totalEntro > 0)
        'Es igual a todo lo que entró (${pesosT(d.totalEntro)}): parece que se escribió ese total y no el efectivo.',
      if (s.observaciones.trim().isNotEmpty) 'La nota dice «${s.observaciones.trim()}».',
    ];
    return CajaR(
      key: const Key('rep_cuadre'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        tituloR('Cuadre del efectivo'),
        const SizedBox(height: 6),
        _filaIcono('cierre_contar', 'Debía haber', pesosT(debia)),
        _filaIcono('cierre_recibo', 'Escribieron que contaron', pesosT(conto)),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: fondo,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borde),
          ),
          child: Row(children: [
            IconoPropio(exacto ? 'cierre_listo' : 'cierre_alerta', tam: 30, fondo: Colors.transparent, sombra: false),
            const SizedBox(width: 8),
            Expanded(
                child: Text(exacto ? 'Cuadró exacto' : (sobran ? 'Sobran' : 'Faltan'),
                    style: fT(13.5, FontWeight.w800, tinta))),
            Text(exacto ? r'$0' : '${sobran ? '+' : '−'}${pesosT(dif.abs())}',
                key: const Key('rep_diferencia'), style: fT(22, FontWeight.w800, tinta)),
          ]),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: SingleChildScrollView(
            child: Text(notas.join(' '), style: fT(12, FontWeight.w500, exacto ? TPc.tintaSuave : tinta, alto: 1.4)),
          ),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: BotonR('Imprimir cierre',
                icono: 'cierre_imprimir', alto: 40, onTap: widget.onImprimirCierre, clave: const Key('rep_imprimir_cierre')),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: BotonR('Reenviar',
                icono: 'cierre_mensaje',
                lleno: false,
                alto: 40,
                cargando: _enviando,
                clave: const Key('rep_reenviar_cierre'),
                onTap: widget.onReenviarCierre == null
                    ? null
                    : () async {
                        setState(() => _enviando = true);
                        try {
                          await widget.onReenviarCierre!();
                        } finally {
                          if (mounted) setState(() => _enviando = false);
                        }
                      }),
          ),
        ]),
      ]),
    );
  }

  Widget _sinCaja() => CajaR(
        key: const Key('rep_sin_caja'),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const IconoPropio('caja', tam: 52, fondo: TPc.filaSuave, sombra: false),
          const SizedBox(height: 10),
          Text('No hay caja de este día', style: fT(14, FontWeight.w800, TPc.tinta)),
          const SizedBox(height: 4),
          Text('El efectivo del cajón y el cuadre salen aquí cuando la caja se abre ese día.',
              textAlign: TextAlign.center, style: fT(12.5, FontWeight.w500, TPc.tintaSuave, alto: 1.4)),
        ]),
      );

  // ── Centro: todo lo del día ─────────────────────────────────

  static const _cols = [70.0, 118.0, 0.0, 196.0, 92.0];
  static const _colsCompacto = [0.0, 112.0, 0.0, 168.0, 88.0];

  Widget _centro() => LayoutBuilder(builder: (_, c) {
        _compacto = c.maxWidth < 700;
        return _centroLista();
      });

  /// Lista angosta: la hora pasa a la línea del detalle.
  bool _compacto = false;

  Widget _centroLista() {
    final lista = d.filtrar(tipo: _todo ? null : _tipo, cuenta: _cuenta, texto: _texto);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: TPc.borde),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: TPc.borde))),
          child: Row(children: [
            Expanded(
              child: _filasFiltro([
                  _pill('Todo', d.cuantos(null), _todo, () => _filtrarTipo(null), 'todo'),
                  for (final (t, n) in const [
                    (TipoMov.venta, 'Ventas'),
                    (TipoMov.abono, 'Abonos'),
                    (TipoMov.bono, 'Bonos'),
                    (TipoMov.cambio, 'Cambios'),
                    (TipoMov.gasto, 'Gastos'),
                    (TipoMov.anulada, 'Anuladas'),
                  ])
                    _pill(n, d.cuantos(t), !_todo && _tipo == t, () => _filtrarTipo(t), t.name),
              ]),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 150,
              height: 32,
              child: TextField(
                key: const Key('rep_buscar'),
                controller: _buscar,
                onChanged: (v) => setState(() => _texto = v),
                style: fT(13, FontWeight.w500, TPc.tinta),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Número o cliente',
                  hintStyle: fT(13, FontWeight.w500, TPc.tintaTenue),
                  prefixIcon: const Icon(Icons.search_rounded, size: 17, color: TPc.tintaTenue),
                  prefixIconConstraints: const BoxConstraints(minWidth: 32),
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: TPc.borde, width: 1.5)),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: TPc.verdeVivo, width: 1.5)),
                ),
              ),
            ),
          ]),
        ),
        if (_cuenta != null) _chipCuenta(_cuenta!),
        Container(
          color: TPc.filaSuave,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: _filaCols([
            Text('HORA', style: _cab),
            Text('QUÉ ES', style: _cab),
            Text('QUIÉN · DETALLE', style: _cab),
            Text('CÓMO PAGÓ', style: _cab),
            Text('VALOR', textAlign: TextAlign.right, style: _cab),
          ]),
        ),
        Expanded(
          child: widget.cargando && d.movimientos.isEmpty
              ? const Center(child: CircularProgressIndicator(color: TPc.verde))
              : lista.isEmpty
                  ? _vacio()
                  : ListView.builder(
                      key: const Key('rep_lista'),
                      itemCount: lista.length,
                      itemExtent: 52,
                      itemBuilder: (_, i) => _fila(lista[i]),
                    ),
        ),
      ]),
    );
  }

  /// En la lista ancha, los filtros en una fila; en la angosta, en dos.
  Widget _filasFiltro(List<Widget> pills) => _compacto
      ? Wrap(runSpacing: 6, children: pills)
      : SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: pills));

  TextStyle get _cab => fT(11, FontWeight.w800, TPc.tintaSuave, espacio: .5);

  Widget _filaCols(List<Widget> h) {
    final cols = _compacto ? _colsCompacto : _cols;
    return Row(children: [
      if (!_compacto) ...[
        SizedBox(width: cols[0], child: h[0]),
        const SizedBox(width: 12),
      ],
      SizedBox(width: cols[1], child: h[1]),
      const SizedBox(width: 12),
      Expanded(child: h[2]),
      const SizedBox(width: 12),
      SizedBox(width: cols[3], child: h[3]),
      const SizedBox(width: 12),
      SizedBox(width: cols[4], child: h[4]),
    ]);
  }

  Widget _pill(String t, int n, bool on, VoidCallback onTap, String clave) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Material(
          color: on ? TPc.verde : Colors.white,
          borderRadius: BorderRadius.circular(99),
          child: InkWell(
            key: Key('rep_filtro_$clave'),
            borderRadius: BorderRadius.circular(99),
            onTap: onTap,
            child: Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: on ? TPc.verde : TPc.borde, width: 1.5),
              ),
              child: Center(
                widthFactor: 1,
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: t, style: fT(12, FontWeight.w700, on ? Colors.white : TPc.tinta)),
                  TextSpan(
                      text: ' $n',
                      style: fT(12, FontWeight.w700, (on ? Colors.white : TPc.tinta).withValues(alpha: .7))),
                ])),
              ),
            ),
          ),
        ),
      );

  /// Franja azul cuando la lista muestra solo una cuenta.
  Widget _chipCuenta(String c) => Container(
        key: const Key('rep_chip_cuenta'),
        padding: const EdgeInsets.fromLTRB(14, 4, 8, 4),
        decoration: const BoxDecoration(
          color: TPc.azulFondo,
          border: Border(bottom: BorderSide(color: Color(0xFFBAE6FD))),
        ),
        child: Row(children: [
          const Icon(Icons.filter_alt_rounded, size: 16, color: RC.azulTinta),
          const SizedBox(width: 6),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: 'Solo lo que entró por ', style: fT(12.5, FontWeight.w500, RC.azulTinta)),
                TextSpan(text: c, style: fT(12.5, FontWeight.w800, RC.azulTinta)),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton.icon(
            key: const Key('rep_quitar_cuenta'),
            onPressed: () => setState(() => _cuenta = null),
            style: TextButton.styleFrom(
              foregroundColor: RC.azulTinta,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            icon: const Icon(Icons.close_rounded, size: 16),
            label: Text('Ver todo', style: fT(12.5, FontWeight.w800, RC.azulTinta)),
          ),
        ]),
      );

  Widget _vacio() {
    final filtrado = !_todo || _cuenta != null || _texto.trim().isNotEmpty;
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const IconoPropio('cierre_recibo', tam: 52, fondo: TPc.filaSuave, sombra: false),
        const SizedBox(height: 10),
        Text(filtrado ? 'Nada con ese filtro' : 'Todavía no hay movimientos este día',
            style: fT(14, FontWeight.w800, TPc.tinta)),
        const SizedBox(height: 4),
        Text(
            filtrado
                ? 'Toca «Todo» o quita la cuenta para ver la lista completa.'
                : 'Las ventas, abonos, bonos, cambios y gastos salen aquí apenas se hacen.',
            style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
      ]),
    );
  }

  bool _seAbre(Movimiento m) =>
      m.tipo != TipoMov.gasto;

  Widget _fila(Movimiento m) {
    final (tTinta, tFondo) = colorTipo(m.tipo);
    final cuenta = m.cuentas.isEmpty ? '' : m.cuentas.first;
    final (ic, icFondo) = iconoMedio(m.medio, cuenta: cuenta);
    final anulada = m.tipo == TipoMov.anulada;
    final raya = anulada ? TextDecoration.lineThrough : null;
    final Color valorTinta = anulada
        ? TPc.tintaTenue
        : m.valor < 0
            ? TPc.rojo
            : m.conMas
                ? TPc.verde
                : TPc.tinta;
    final valor = m.valor < 0 ? '−${pesosT(m.valor.abs())}' : '${m.conMas ? '+' : ''}${pesosT(m.valor)}';
    return Material(
      color: anulada ? RC.filaAnulada : Colors.white,
      child: InkWell(
        key: Key('rep_fila_${m.numero}'),
        onTap: _seAbre(m) ? () => widget.onAbrir(m) : null,
        hoverColor: TPc.filaSuave,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: TPc.fondo))),
          child: _filaCols([
            Text(horaR(m.hora), style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
            Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(m.numero,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontFamily: 'monospace',
                      fontFamilyFallback: const ['Consolas', 'Courier New'],
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: TPc.tinta,
                      decoration: raya)),
              const SizedBox(height: 3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(color: tFondo, borderRadius: BorderRadius.circular(99)),
                child: Text(m.tipoTexto, maxLines: 1, style: fT(10.5, FontWeight.w800, tTinta)),
              ),
            ]),
            Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(m.quien, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(13.5, FontWeight.w700, TPc.tinta)),
              Text(_compacto ? '${horaR(m.hora)} · ${m.detalle}' : m.detalle,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(12, FontWeight.w500, TPc.tintaSuave)),
            ]),
            Row(children: [
              IconoPropio(ic, tam: 28, fondo: icFondo, sombra: false, radio: 8),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(m.pagoTitulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(12.5, FontWeight.w700, TPc.tinta)),
                  if (m.pagoSub.isNotEmpty)
                    Text(m.pagoSub, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11.5, FontWeight.w500, TPc.tintaSuave)),
                ]),
              ),
            ]),
            Text(valor, textAlign: TextAlign.right, style: fT(14, FontWeight.w800, valorTinta, deco: raya)),
          ]),
        ),
      ),
    );
  }

  // ── Derecha ─────────────────────────────────────────────────

  Widget _derecha() {
    final cerrada = widget.sesion != null && !widget.cajaAbierta;
    return LayoutBuilder(builder: (_, c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _cuentas(bajito: c.maxHeight < 600),
      const SizedBox(height: 12),
      _aparte(cerrada),
      const SizedBox(height: 12),
      Expanded(child: cerrada ? _comoCerro(widget.sesion!) : _categorias()),
    ]));
  }

  static const _coloresCuenta = [TPc.verdeVivo, Color(0xFFEC4899), TPc.azul, TPc.ambarVivo, TPc.teal];

  Widget _cuentas({bool bajito = false}) {
    final cs = d.cuentas;
    final maximo = cs.isEmpty ? 1.0 : cs.first.total;
    final cuantas = bajito ? 3 : 4;
    final vistas = cs.take(cuantas).toList();
    return CajaR(
      key: const Key('rep_cuentas'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: tituloR('Por dónde entró la plata')),
          Text(pesosT(d.totalEntro), style: fT(15, FontWeight.w800, TPc.verde)),
        ]),
        const SizedBox(height: 4),
        if (cs.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('Todavía no ha entrado plata.', style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
          ),
        for (var i = 0; i < vistas.length; i++) _filaCuenta(vistas[i], maximo, _coloresCuenta[i % _coloresCuenta.length]),
        if (cs.length > cuantas)
          Text('y ${cs.length - cuantas} ${cs.length - cuantas == 1 ? 'cuenta' : 'cuentas'} más',
              style: fT(11.5, FontWeight.w600, TPc.tintaTenue)),
      ]),
    );
  }

  Widget _filaCuenta(CuentaDia c, double maximo, Color color) {
    final (ic, fondo) = iconoMedio(c.medio, cuenta: c.nombre);
    final on = _cuenta == c.nombre;
    return Tooltip(
      message: on ? 'Tocar otra vez para ver todo' : 'Ver solo lo que entró por ${c.nombre}',
      waitDuration: const Duration(milliseconds: 500),
      child: Material(
      color: on ? TPc.azulFondo : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        key: Key('rep_cuenta_${c.nombre}'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _cuenta = on ? null : c.nombre),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          child: Row(children: [
            IconoPropio(ic, tam: 36, fondo: fondo, sombra: false, radio: 10),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(
                    child: Text(c.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(13, FontWeight.w700, TPc.tinta)),
                  ),
                  Text(pesosT(c.total), style: fT(13.5, FontWeight.w800, TPc.tinta)),
                ]),
                const SizedBox(height: 3),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: maximo <= 0 ? 0 : (c.total / maximo).clamp(0.0, 1.0),
                    minHeight: 5,
                    backgroundColor: TPc.fondo,
                    color: color,
                  ),
                ),
                const SizedBox(height: 3),
                Text(c.detalle, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11.5, FontWeight.w500, TPc.tintaSuave)),
              ]),
            ),
          ]),
        ),
      ),
    ));
  }

  Widget _aparte(bool cerrada) {
    String n(int c, [String otro = '']) => c == 0 ? 'ninguno' : '$c$otro';
    final filas = <(String, String, String, String, Color, Color, TipoMov?)>[
      ('sep_abono', 'Abonos a separados', n(d.numAbonos), pesosT(d.abonosTotal), TPc.ambarFondo, TPc.tinta,
          TipoMov.abono),
      ('bonos', 'Bonos vendidos', n(d.numBonosVendidos), pesosT(d.bonosVendidos), TPc.tealFondo, TPc.tinta,
          TipoMov.bono),
      ('bonos', 'Bono de otra tienda', d.otraTiendaCant == 0 ? 'ninguno' : 'dato', pesosT(d.otraTienda),
          TPc.azulFondo, RC.azulTinta, null),
      ('devoluciones', 'Cambios', n(d.numCambios),
          d.cambiosNeto > 0 ? '+${pesosT(d.cambiosNeto)}' : (d.cambiosNeto < 0 ? '−${pesosT(-d.cambiosNeto)}' : r'$0'),
          TPc.fondo, d.cambiosNeto < 0 ? TPc.rojo : TPc.verde, TipoMov.cambio),
    ];
    return CajaR(
      key: const Key('rep_aparte'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        tituloR('Aparte de las ventas'),
        const SizedBox(height: 3),
        for (final (ic, t, nota, monto, fondo, tinta, tipo) in filas)
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            child: InkWell(
              key: Key('rep_aparte_$t'),
              borderRadius: BorderRadius.circular(9),
              onTap: tipo == null ? null : () => _filtrarTipo(tipo),
              child: SizedBox(
                height: 32,
                child: Row(children: [
                  IconoPropio(ic, tam: 28, fondo: fondo, sombra: false, radio: 8),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: t, style: fT(13, FontWeight.w700, TPc.tinta)),
                        TextSpan(text: ' · $nota', style: fT(13, FontWeight.w500, TPc.tintaSuave)),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(monto, style: fT(13, FontWeight.w800, tinta)),
                  SizedBox(
                    width: 18,
                    child: tipo == null
                        ? null
                        : const Icon(Icons.chevron_right_rounded, size: 16, color: TPc.tintaTenue),
                  ),
                ]),
              ),
            ),
          ),
      ]),
    );
  }

  static const _coloresCat = [
    (TPc.verdeVivo, TPc.fondo),
    (TPc.azul, TPc.azulFondo),
    (TPc.ambarVivo, TPc.ambarFondo),
  ];

  Widget _categorias() {
    final cats = d.categorias();
    final total = cats.fold(0.0, (s, c) => s + c.total);
    return CajaR(
      key: const Key('rep_categorias'),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const IconoPropio('sep_etiqueta', tam: 26, fondo: TPc.filaSuave, sombra: false, radio: 8),
          const SizedBox(width: 9),
          Expanded(child: tituloR(_esHoy ? 'Qué se vendió más hoy' : 'Qué se vendió más')),
          Text('por categoría', style: fT(11.5, FontWeight.w500, TPc.tintaTenue)),
        ]),
        const SizedBox(height: 6),
        if (cats.isEmpty)
          Expanded(
            child: Center(
              child: Text('Cuando haya ventas, aquí sale qué se vendió más.',
                  textAlign: TextAlign.center, style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
            ),
          )
        else ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: SizedBox(
              height: 8,
              child: Row(children: [
                for (var i = 0; i < cats.length; i++) ...[
                  if (i > 0) const SizedBox(width: 2),
                  Expanded(
                    flex: total <= 0 ? 1 : (cats[i].total / total * 1000).round().clamp(1, 1000),
                    child: Container(color: _coloresCat[i % 3].$1),
                  ),
                ],
              ]),
            ),
          ),
          const SizedBox(height: 2),
          Expanded(
            child: SingleChildScrollView(
              child: Column(children: [
                for (var i = 0; i < cats.length; i++) _categoria(cats[i], total, i),
              ]),
            ),
          ),
        ],
      ]),
    );
  }

  Widget _categoria(CategoriaDia c, double total, int i) {
    final (color, fondo) = _coloresCat[i % 3];
    final u = c.unidades == c.unidades.roundToDouble() ? '${c.unidades.toInt()}' : c.unidades.toStringAsFixed(1);
    final pct = total <= 0 ? 0 : (c.total / total * 100).round();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(children: [
        IconoPropio('sep_etiqueta', tam: 28, fondo: fondo, sombra: false, radio: 8),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(13, FontWeight.w700, TPc.tinta, alto: 1.2)),
            Text('$u ${u == '1' ? 'unidad' : 'unidades'} · ${c.ventas} ${c.ventas == 1 ? 'venta' : 'ventas'}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11.5, FontWeight.w500, TPc.tintaSuave, alto: 1.2)),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(pesosT(c.total), style: fT(13.5, FontWeight.w800, TPc.tinta, alto: 1.2)),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 5),
            Text('$pct%', style: fT(11.5, FontWeight.w500, TPc.tintaSuave, alto: 1.2)),
          ]),
        ]),
      ]),
    );
  }

  Widget _comoCerro(SesionCaja s) {
    final filas = <(String, String, String, Color)>[
      ('cierre_listo', 'Lo cerró',
          '${s.empleadoNombre}${s.fecha_cierre == null ? '' : ' · ${horaR(s.fecha_cierre)}'}', TPc.tinta),
      if (s.observaciones.trim().isNotEmpty) ('cierre_recibo', 'Nota de la cajera', '«${s.observaciones.trim()}»', TPc.tinta),
      if (d.pagadoConBonos > 0)
        ('bonos', 'Pagado con bonos', '${pesosT(d.pagadoConBonos)} · no es plata', TPc.tintaSuave),
    ];
    return CajaR(
      key: const Key('rep_como_cerro'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        tituloR('Cómo se cerró'),
        const SizedBox(height: 4),
        Expanded(
          child: SingleChildScrollView(
            child: Column(children: [
              for (final (ic, k, v, tinta) in filas)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    IconoPropio(ic, tam: 28, fondo: TPc.filaSuave, sombra: false, radio: 8),
                    const SizedBox(width: 9),
                    Text(k, style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(v,
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: fT(12.5, FontWeight.w700, tinta)),
                    ),
                  ]),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}
