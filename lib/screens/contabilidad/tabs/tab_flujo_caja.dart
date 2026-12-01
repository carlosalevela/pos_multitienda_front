// Flujo de caja (computador): lo que entró y salió de las cajas, turno por
// turno, con las mismas reglas del cierre de caja.
//   • Arriba: entró, salió, flujo, y faltantes y sobrantes POR SEPARADO
//     (antes se sumaban y un sobrante tapaba un faltante).
//   • "Cómo entró la plata": por medio (efectivo, tarjeta, transferencia) y por
//     concepto (ventas, compra de bonos, abonos, cobros de cambios).
//   • Turnos con los descuadres primero; al tocar uno se ve su detalle y el
//     cuadre del cajón.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../models/contabilidad_models.dart';
import '../../../providers/contabilidad_provider.dart';
import 'export_guard.dart';

enum _PeriodoFlujo { semana, mes, custom }

// Paleta del computador (la de la tarjeta de Caja).
class _F {
  static const fondo   = Color(0xFFF7F9FB);
  static const borde   = Color(0xFFE0E3E5);
  static const linea   = Color(0xFFECEEF0);
  static const tinta   = Color(0xFF191C1E);
  static const texto   = Color(0xFF45464D);
  static const tenue   = Color(0xFF76777D);
  static const verde   = Color(0xFF006C49);
  static const verdeBg = Color(0xFFE8FFF4);
  static const mint    = Color(0xFF6CF8BB);
  static const noche   = Color(0xFF131B2E);
  static const nocheTx = Color(0xFFBEC6E0);
  static const rojo    = Color(0xFFBA1A1A);
  static const rojoOs  = Color(0xFF93000A);
  static const rojoBg  = Color(0xFFFFDAD6);
  static const rojoFila = Color(0xFFFFF8F7);
  static const ambar   = Color(0xFF92400E);
  static const ambarBg = Color(0xFFFEF3C7);
  static const ambarLn = Color(0xFFFDE68A);
  static const ambarFila = Color(0xFFFFFCF2);
  static const tarjeta = Color(0xFF4F46E5);
  static const transf  = Color(0xFF0284C7);
  static const azulBg  = Color(0xFFE0F2FE);
  static const azulOs  = Color(0xFF075985);
}

final _nf = NumberFormat('#,##0', 'es_CO');
/// $100.000 (negativos con −).
String pesos(num v) => '${v < 0 ? '−' : ''}\$${_nf.format(v.abs().round())}';
double _n(dynamic v) => double.tryParse('${v ?? 0}') ?? 0;

const _mesesCortos = ['', 'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const _meses = ['', 'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto',
  'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'];

/// "14 nov" o "9 → 14 nov" para un turno que duró varios días.
String fechaTurno(Map<String, dynamic> s) {
  final a = DateTime.tryParse('${s['fecha']}');
  final c = DateTime.tryParse('${s['fecha_cierre'] ?? ''}');
  if (a == null) return '—';
  if (c == null || c == a) return '${a.day} ${_mesesCortos[a.month]}';
  return a.month == c.month
      ? '${a.day} → ${c.day} ${_mesesCortos[c.month]}'
      : '${a.day} ${_mesesCortos[a.month]} → ${c.day} ${_mesesCortos[c.month]}';
}

/// Efectivo / otros medios de un turno (con el servidor viejo, lo que haya).
(double, double) entradasTurno(Map<String, dynamic> s) {
  final e = (s['entradas'] as Map?) ?? const {};
  if (e.containsKey('efectivo')) return (_n(e['efectivo']), _n(e['otros']));
  return (_n(e['ventas_efectivo']), _n(e['ventas_tarjeta']) + _n(e['ventas_transferencia']));
}

/// 0 exacto, -1 faltó, 1 sobró, 2 abierta.
int estadoCierre(Map<String, dynamic> s) {
  if (s['estado'] == 'abierta') return 2;
  final d = _n(s['diferencia']);
  return d <= -1 ? -1 : d >= 1 ? 1 : 0;
}

/// Descuadres primero (faltantes, sobrantes), luego abiertas, luego lo que
/// más movió.
List<Map<String, dynamic>> ordenarTurnos(List<Map<String, dynamic>> l, {bool descuadres = true}) {
  final r = [...l];
  if (!descuadres) {
    r.sort((a, b) => '${a['fecha']}'.compareTo('${b['fecha']}') != 0
        ? '${a['fecha']}'.compareTo('${b['fecha']}')
        : (_n(a['sesion_id'])).compareTo(_n(b['sesion_id'])));
    return r;
  }
  int peso(Map<String, dynamic> s) => switch (estadoCierre(s)) { -1 => 0, 1 => 1, 2 => 2, _ => 3 };
  r.sort((a, b) {
    final p = peso(a).compareTo(peso(b));
    if (p != 0) return p;
    return _n((b['entradas'] as Map?)?['total']).compareTo(_n((a['entradas'] as Map?)?['total']));
  });
  return r;
}

class TabFlujoCaja extends StatefulWidget {
  final ContabilidadProvider cont;
  final NumberFormat         fmt;
  final int?                 tiendaId;

  const TabFlujoCaja({
    super.key,
    required this.cont,
    required this.fmt,
    required this.tiendaId,
  });

  @override
  State<TabFlujoCaja> createState() => _TabFlujoCajaState();
}

class _TabFlujoCajaState extends State<TabFlujoCaja> {
  _PeriodoFlujo _periodo   = _PeriodoFlujo.mes;
  DateTime      _customIni = DateTime.now().subtract(const Duration(days: 30));
  DateTime      _customFin = DateTime.now();
  bool _descuadres = true;
  final _abiertos = <int>{};

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) _cargar();
    });
  }

  @override
  void didUpdateWidget(TabFlujoCaja oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tiendaId != widget.tiendaId) {
      Future.microtask(() {
        if (mounted) _cargar();
      });
    }
  }

  (String, String) _rango() {
    final now = DateTime.now();
    switch (_periodo) {
      case _PeriodoFlujo.semana:
        final ini = now.subtract(Duration(days: now.weekday - 1));
        return (_s(ini), _s(now));
      case _PeriodoFlujo.mes:
        return (_s(DateTime(now.year, now.month, 1)), _s(now));
      case _PeriodoFlujo.custom:
        return (_s(_customIni), _s(_customFin));
    }
  }

  String _s(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  void _cargar() {
    final (ini, fin) = _rango();
    _abiertos.clear();
    widget.cont.cargarFlujoCaja(fechaIni: ini, fechaFin: fin, tiendaId: widget.tiendaId);
  }

  TextStyle _t(double size, {FontWeight w = FontWeight.w500, Color c = _F.tinta, double? ls}) =>
      GoogleFonts.inter(fontSize: size, fontWeight: w, color: c, letterSpacing: ls);

  // ── Build ────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cont  = widget.cont;
    final flujo = cont.flujoCaja;

    return ColoredBox(
      color: _F.fondo,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _encabezado(flujo),
        const SizedBox(height: 14),
        if (cont.cargandoFlujo)
          const Expanded(child: Center(child: CircularProgressIndicator(color: _F.verde)))
        else if (cont.errorFlujo != null)
          _mensaje(Icons.cloud_off_rounded, cont.errorFlujo!, reintentar: true)
        else if (flujo == null || flujo.sesiones.isEmpty)
          _mensaje(Icons.account_balance_wallet_outlined, 'No hay turnos de caja en este período')
        else
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 28),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (flujo.cajasAbiertas.isNotEmpty) ...[_avisoAbiertas(flujo), const SizedBox(height: 12)],
                _kpis(flujo),
                const SizedBox(height: 14),
                _comoEntro(flujo),
                const SizedBox(height: 14),
                _turnos(flujo),
                const SizedBox(height: 10),
                Text('Faltantes y sobrantes se cuentan por separado: un sobrante no tapa un faltante. '
                    'Los cambios y devoluciones se cuentan en el turno en que se hicieron, igual que en Caja.',
                    style: _t(12, c: _F.tenue)),
              ]),
            ),
          ),
      ]),
    );
  }

  // ── Encabezado: período y exportar ──────────────────

  String get _nombrePeriodo {
    final now = DateTime.now();
    return switch (_periodo) {
      _PeriodoFlujo.semana => 'Esta semana',
      _PeriodoFlujo.mes => '${_meses[now.month]} ${now.year}',
      _PeriodoFlujo.custom =>
        '${DateFormat('dd/MM/yy').format(_customIni)} – ${DateFormat('dd/MM/yy').format(_customFin)}',
    };
  }

  Widget _encabezado(FlujoCajaResumen? flujo) {
    final tiendas = {for (final s in flujo?.sesiones ?? const <Map<String, dynamic>>[]) '${s['tienda_nombre']}'};
    final donde = flujo == null || flujo.sesiones.isEmpty
        ? ''
        : (flujo.variasTiendas || tiendas.length > 1) ? ' · todas las tiendas' : ' · ${tiendas.first}';
    return Wrap(
      spacing: 14, runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.end,
      alignment: WrapAlignment.spaceBetween,
      children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Flujo de caja', style: _t(22, w: FontWeight.w700)),
          Text('Lo que entró y salió de las cajas, turno por turno$donde', style: _t(13, c: _F.texto)),
        ]),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          _chip('Esta semana', _periodo == _PeriodoFlujo.semana, () {
            setState(() => _periodo = _PeriodoFlujo.semana);
            _cargar();
          }),
          _chip(_periodo == _PeriodoFlujo.mes ? _nombrePeriodo : 'Este mes', _periodo == _PeriodoFlujo.mes, () {
            setState(() => _periodo = _PeriodoFlujo.mes);
            _cargar();
          }),
          _chip(_periodo == _PeriodoFlujo.custom ? _nombrePeriodo : 'Elegir fechas',
              _periodo == _PeriodoFlujo.custom, _elegirCustom, icono: Icons.date_range_rounded),
          _botonExportar(),
        ]),
      ],
    );
  }

  Widget _chip(String t, bool on, VoidCallback f, {IconData? icono}) => Material(
        color: on ? _F.verde : Colors.white,
        shape: StadiumBorder(side: BorderSide(color: on ? _F.verde : _F.borde)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: f,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icono != null) ...[Icon(icono, size: 14, color: on ? Colors.white : _F.texto), const SizedBox(width: 6)],
              Text(t, style: _t(12.5, w: FontWeight.w600, c: on ? Colors.white : _F.texto)),
            ]),
          ),
        ),
      );

  Widget _botonExportar() {
    final cont = widget.cont;
    return FilledButton.icon(
      onPressed: cont.exportando
          ? null
          : () async {
              final (ini, fin) = _rango();
              final ok = await verificarReporteAntesDe(context, tiendaId: widget.tiendaId);
              if (!ok || !mounted) return;
              await cont.exportarExcel(tipo: 'flujo-caja', fechaIni: ini, fechaFin: fin, tiendaId: widget.tiendaId);
            },
      style: FilledButton.styleFrom(
        backgroundColor: _F.noche,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      icon: cont.exportando
          ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
          : const Icon(Icons.download_rounded, size: 16, color: Colors.white),
      label: Text('Exportar Excel', style: _t(12.5, w: FontWeight.w700, c: Colors.white)),
    );
  }

  // ── Aviso de cajas abiertas ─────────────────────────

  Widget _avisoAbiertas(FlujoCajaResumen f) {
    final n = f.cajasAbiertas.length;
    final quien = f.cajasAbiertas.map((c) => '${c['tienda']} (desde las ${c['desde']})').join(', ');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: _F.ambarBg, borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _F.ambarLn)),
      child: Row(children: [
        const Icon(Icons.lock_open_rounded, size: 18, color: _F.ambar),
        const SizedBox(width: 10),
        Expanded(child: Text(
          '${n == 1 ? 'Hay 1 caja abierta' : 'Hay $n cajas abiertas'}: $quien. Sus números pueden cambiar hasta que cierre.',
          style: _t(12.5, w: FontWeight.w600, c: _F.ambar))),
      ]),
    );
  }

  // ── KPIs ─────────────────────────────────────────────

  Widget _kpis(FlujoCajaResumen f) {
    String turnos(List<int> l) => l.isEmpty
        ? 'ninguno'
        : '${l.length} turno${l.length == 1 ? '' : 's'} · ${l.take(4).map((i) => '#$i').join(', ')}${l.length > 4 ? '…' : ''}';
    final tarjetas = [
      _kpi('Entró a las cajas', pesos(f.totalEntradas), _F.verde,
          '${f.numSesiones} turno${f.numSesiones == 1 ? '' : 's'} · ventas, abonos y cambios'),
      _kpi('Salió', f.totalSalidas == 0 ? pesos(0) : pesos(-f.totalSalidas), _F.rojo,
          'gastos ${pesos(f.gastos)} · devoluciones ${pesos(f.devoluciones)}'),
      _kpi('Flujo del período', pesos(f.flujoNeto), Colors.white, 'entró − salió', oscura: true),
      _kpi('Faltantes en cierres', f.faltantes == 0 ? pesos(0) : pesos(f.faltantes),
          f.faltantes < 0 ? _F.rojo : _F.tinta, turnos(f.turnosFaltantes),
          icono: Icons.arrow_downward_rounded, tono: _F.rojoOs, borde: _F.rojoBg),
      _kpi('Sobrantes en cierres', f.sobrantes == 0 ? pesos(0) : '+${pesos(f.sobrantes)}',
          f.sobrantes > 0 ? _F.ambar : _F.tinta, turnos(f.turnosSobrantes),
          icono: Icons.arrow_upward_rounded, tono: _F.ambar, borde: _F.ambarLn),
    ];
    return LayoutBuilder(builder: (_, c) {
      final porFila = c.maxWidth >= 1050 ? 5 : c.maxWidth >= 640 ? 3 : 2;
      final ancho = (c.maxWidth - 12 * (porFila - 1)) / porFila;
      return Wrap(spacing: 12, runSpacing: 12, children: [
        for (final t in tarjetas) SizedBox(width: ancho, child: t),
      ]);
    });
  }

  Widget _kpi(String titulo, String valor, Color color, String sub,
      {bool oscura = false, IconData? icono, Color? tono, Color? borde}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: oscura ? _F.noche : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: oscura ? null : Border.all(color: borde ?? _F.borde),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (icono != null) ...[Icon(icono, size: 14, color: tono), const SizedBox(width: 5)],
          Flexible(child: Text(titulo, overflow: TextOverflow.ellipsis,
              style: _t(12, w: FontWeight.w600, c: oscura ? _F.nocheTx : (tono ?? _F.texto)))),
        ]),
        const SizedBox(height: 4),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
            child: Text(valor, style: _t(22, w: FontWeight.w700, c: color))),
        const SizedBox(height: 3),
        Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: _t(11.5, c: oscura ? _F.nocheTx : _F.tenue)),
      ]),
    );
  }

  // ── Cómo entró la plata ─────────────────────────────

  Widget _comoEntro(FlujoCajaResumen f) {
    final medios = [
      ('Efectivo', f.porMedio['efectivo'] ?? 0, _F.verde),
      ('Tarjeta', f.porMedio['tarjeta'] ?? 0, _F.tarjeta),
      ('Transferencia', f.porMedio['transferencia'] ?? 0, _F.transf),
    ];
    final total = medios.fold<double>(0, (a, m) => a + m.$2);
    final pc = f.porConcepto;
    final conceptos = [
      ('Ventas', pc['ventas'] ?? 0),
      ('Compra de bonos', pc['bonos_vendidos'] ?? 0),
      ('Abonos', (pc['abonos'] ?? 0) + (pc['ingresos'] ?? 0)),
      ('Cobrado en cambios', pc['cambios'] ?? 0),
    ];
    final redimidos = pc['bonos_redimidos'] ?? 0;
    return _caja(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 10, children: [
        Text('Cómo entró la plata', style: _t(14, w: FontWeight.w700)),
        Text('ventas, compra de bonos, abonos y cobros de cambios, por medio', style: _t(12, c: _F.tenue)),
      ]),
      const SizedBox(height: 12),
      if (total > 0)
        Semantics(
          label: medios.map((m) => '${m.$1} ${(m.$2 / total * 100).round()} por ciento').join(', '),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: SizedBox(height: 14, child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, m) in medios.where((m) => m.$2 > 0).indexed) ...[
                if (i > 0) const SizedBox(width: 2),
                Expanded(flex: (m.$2 / total * 1000).round().clamp(1, 1000), child: ColoredBox(color: m.$3)),
              ],
            ])),
          ),
        ),
      const SizedBox(height: 12),
      LayoutBuilder(builder: (_, c) {
        final ancho = c.maxWidth >= 560 ? (c.maxWidth - 24) / 3 : c.maxWidth;
        return Wrap(spacing: 12, runSpacing: 10, children: [
          for (final m in medios)
            SizedBox(width: ancho, child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(width: 10, height: 10, margin: const EdgeInsets.only(top: 4),
                  decoration: BoxDecoration(color: m.$3, borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 10),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${m.$1} · ${total > 0 ? (m.$2 / total * 100).round() : 0}%', style: _t(12.5, c: _F.texto)),
                Text(pesos(m.$2), style: _t(16, w: FontWeight.w700)),
              ]),
            ])),
        ]);
      }),
      const SizedBox(height: 10),
      Container(height: 1, color: _F.linea),
      const SizedBox(height: 10),
      Wrap(spacing: 22, runSpacing: 6, children: [
        for (final (k, v) in conceptos)
          Text.rich(TextSpan(children: [
            TextSpan(text: '$k ', style: _t(12.5, c: _F.texto)),
            TextSpan(text: pesos(v), style: _t(12.5, w: FontWeight.w700)),
          ])),
        if (redimidos > 0)
          Text('Pagado con bonos: ${pesos(redimidos)} (no es plata nueva, no se cuenta aquí)',
              style: _t(12.5, c: _F.tenue)),
      ]),
    ]));
  }

  // ── Turnos ───────────────────────────────────────────

  static const _anchos = {'turno': 70.0, 'fecha': 110.0, 'cierre': 128.0, 'mas': 28.0};

  Widget _turnos(FlujoCajaResumen f) {
    final varias = f.variasTiendas;
    final ses = ordenarTurnos(f.sesiones, descuadres: _descuadres);
    final descuadres = f.turnosFaltantes.length + f.turnosSobrantes.length;
    final efTot = f.porMedio['efectivo'] ?? 0;
    final otrosTot = (f.porMedio['tarjeta'] ?? 0) + (f.porMedio['transferencia'] ?? 0);
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _F.borde)),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 14, 12),
          child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 8, children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: 'Turnos', style: _t(14, w: FontWeight.w700)),
              TextSpan(text: ' · ${ses.length} en el período', style: _t(12.5, c: _F.tenue)),
            ])),
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(color: const Color(0xFFF2F4F6), borderRadius: BorderRadius.circular(9)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                _orden('Descuadres primero', _descuadres, () => setState(() => _descuadres = true)),
                _orden('Por fecha', !_descuadres, () => setState(() => _descuadres = false)),
              ]),
            ),
          ]),
        ),
        Container(height: 1, color: _F.linea),
        LayoutBuilder(builder: (_, c) {
          final ancho = c.maxWidth < 980 ? 980.0 : c.maxWidth;
          final tabla = SizedBox(
            width: ancho,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _filaTitulos(varias),
              for (final s in ses) ...[
                _fila(s, varias),
                if (_abiertos.contains(_n(s['sesion_id']).toInt())) _detalle(s),
              ],
              _filaTotal(varias, efTot, otrosTot, f, descuadres),
            ]),
          );
          return c.maxWidth < 980
              ? SingleChildScrollView(scrollDirection: Axis.horizontal, child: tabla)
              : tabla;
        }),
      ]),
    );
  }

  Widget _orden(String t, bool on, VoidCallback f) => Material(
        color: on ? Colors.white : Colors.transparent,
        elevation: on ? 1 : 0,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          onTap: f,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(t, style: _t(12, w: on ? FontWeight.w700 : FontWeight.w600, c: on ? _F.tinta : _F.texto)),
          ),
        ),
      );

  /// Las columnas de la tabla: anchos fijos y flexibles.
  List<Widget> _celdas(List<Widget> c, bool varias) {
    final flex = [if (varias) 12, 12, 9, 10, 10, 9, 10];   // tienda?, cajero, base, efectivo, otros, salió, flujo
    var i = 0;
    Widget fijo(String k, Widget w) => SizedBox(width: _anchos[k], child: w);
    Widget flexible(Widget w) => Expanded(flex: flex[i++], child: w);
    return [
      fijo('turno', c[0]), const SizedBox(width: 10),
      fijo('fecha', c[1]), const SizedBox(width: 10),
      for (final w in c.sublist(2, c.length - 2)) ...[flexible(w), const SizedBox(width: 10)],
      fijo('cierre', c[c.length - 2]), const SizedBox(width: 6),
      fijo('mas', c[c.length - 1]),
    ];
  }

  Widget _der(String t, {Color c = _F.tinta, FontWeight w = FontWeight.w500}) =>
      Text(t, textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(13, w: w, c: c));

  Widget _filaTitulos(bool varias) {
    Widget th(String t, {bool der = false, bool centro = false}) => Text(t,
        textAlign: der ? TextAlign.right : centro ? TextAlign.center : TextAlign.left,
        style: _t(11, w: FontWeight.w700, c: _F.tenue, ls: .4));
    return Container(
      color: _F.fondo,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
      child: Row(children: _celdas([
        th('TURNO'), th('FECHA'),
        if (varias) th('TIENDA'),
        th('CAJERO'), th('BASE', der: true), th('EFECTIVO', der: true), th('OTROS MEDIOS', der: true),
        th('SALIÓ', der: true), th('FLUJO', der: true), th('CIERRE', centro: true), const SizedBox(),
      ], varias)),
    );
  }

  Widget _chipCierre(Map<String, dynamic> s) {
    final d = _n(s['diferencia']);
    final (t, fondo, color) = switch (estadoCierre(s)) {
      -1 => ('Faltó ${pesos(d.abs())}', _F.rojoBg, _F.rojoOs),
      1 => ('Sobró ${pesos(d)}', _F.ambarBg, _F.ambar),
      2 => ('Abierta', _F.azulBg, _F.azulOs),
      _ => ('Exacto', _F.verdeBg, _F.verde),
    };
    return Center(child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(7)),
      child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(11.5, w: FontWeight.w800, c: color)),
    ));
  }

  Widget _fila(Map<String, dynamic> s, bool varias) {
    final id = _n(s['sesion_id']).toInt();
    final abierto = _abiertos.contains(id);
    final (ef, otros) = entradasTurno(s);
    final salio = _n((s['salidas'] as Map?)?['total']);
    final flujo = _n(s['flujo_sesion']);
    final sinMov = ef == 0 && otros == 0 && salio == 0;
    final estado = estadoCierre(s);
    final fondo = abierto ? _F.fondo : estado == -1 ? _F.rojoFila : estado == 1 ? _F.ambarFila : Colors.white;
    final emp = '${s['empleado'] ?? '—'}';
    return Material(
      color: fondo,
      child: InkWell(
        onTap: () => setState(() => abierto ? _abiertos.remove(id) : _abiertos.add(id)),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: _F.linea))),
          child: Row(children: _celdas([
            Text('#$id', style: _t(13, w: FontWeight.w700)),
            Text(fechaTurno(s), style: _t(13, c: _F.texto)),
            if (varias) Text('${s['tienda_nombre'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(13)),
            Text(emp, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(13)),
            s['sin_base'] == true
                ? Align(alignment: Alignment.centerRight, child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: _F.ambarBg, borderRadius: BorderRadius.circular(6)),
                    child: Text('sin base', style: _t(11, w: FontWeight.w700, c: _F.ambar))))
                : _der(pesos(_n(s['monto_inicial'])), c: _F.texto),
            _der(ef == 0 ? '—' : pesos(ef), c: ef == 0 ? _F.tenue : _F.tinta),
            _der(otros == 0 ? '—' : pesos(otros), c: otros == 0 ? _F.tenue : _F.tinta),
            _der(salio == 0 ? '—' : pesos(-salio), c: salio == 0 ? _F.tenue : _F.rojo),
            sinMov ? _der('sin ventas', c: _F.tenue)
                : _der(pesos(flujo), c: flujo < 0 ? _F.rojo : _F.verde, w: FontWeight.w700),
            _chipCierre(s),
            Icon(abierto ? Icons.expand_less_rounded : Icons.chevron_right_rounded,
                size: 20, color: abierto ? _F.verde : _F.tenue),
          ], varias)),
        ),
      ),
    );
  }

  Widget _detalle(Map<String, dynamic> s) {
    final e = (s['entradas'] as Map?) ?? const {};
    final det = (e['detalle'] as Map?) ?? const {};
    final sal = (s['salidas'] as Map?) ?? const {};
    final sd = (sal['detalle'] as Map?) ?? const {};
    double de(Map m, String k, String medio) => _n((m[k] as Map?)?[medio]);
    double todos(Map m, String k) => ['efectivo', 'tarjeta', 'transferencia'].fold(0.0, (a, x) => a + de(m, k, x));
    final cu = (s['cuadre'] as Map?) ?? const {};
    final abierta = s['estado'] == 'abierta';
    final dif = _n(s['diferencia']);

    Widget bloque(String titulo, Color color, List<(String, String)> filas, {bool oscuro = false, Widget? pie}) =>
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: oscuro ? _F.noche : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: oscuro ? null : Border.all(color: _F.borde),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(titulo, style: _t(11, w: FontWeight.w700, c: color, ls: .4)),
            const SizedBox(height: 4),
            for (final (k, v) in filas)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 1.5),
                child: Row(children: [
                  Expanded(child: Text(k, style: _t(12.5, c: oscuro ? _F.nocheTx : _F.texto))),
                  Text(v, style: _t(12.5, w: FontWeight.w600, c: oscuro ? Colors.white : _F.tinta)),
                ]),
              ),
            ?pie,
          ]),
        );

    final bloques = [
      bloque('EFECTIVO', _F.verde, [
        ('Ventas', pesos(de(det, 'ventas', 'efectivo'))),
        if (de(det, 'bonos_vendidos', 'efectivo') > 0) ('Compra de bonos', pesos(de(det, 'bonos_vendidos', 'efectivo'))),
        ('Abonos', pesos(de(det, 'abonos', 'efectivo') + de(det, 'ingresos', 'efectivo'))),
        ('Cobrado en cambios', pesos(de(det, 'cambios', 'efectivo'))),
      ]),
      bloque('OTROS MEDIOS', _F.tarjeta, [
        ('Tarjeta', pesos(['ventas', 'bonos_vendidos', 'abonos', 'ingresos', 'cambios']
            .fold(0.0, (a, k) => a + de(det, k, 'tarjeta')))),
        ('Transferencia', pesos(['ventas', 'bonos_vendidos', 'abonos', 'ingresos', 'cambios']
            .fold(0.0, (a, k) => a + de(det, k, 'transferencia')))),
        if (_n(s['bonos_redimidos']) > 0) ('Pagado con bonos', '${pesos(_n(s['bonos_redimidos']))} (no es plata)'),
      ]),
      bloque('SALIÓ', _F.rojo, [
        ('Gastos en efectivo', pesos(de(sd, 'gastos', 'efectivo'))),
        if (todos(sd, 'gastos') - de(sd, 'gastos', 'efectivo') > 0)
          ('Gastos por otros medios', pesos(todos(sd, 'gastos') - de(sd, 'gastos', 'efectivo'))),
        ('Devoluciones', pesos(todos(sd, 'devoluciones'))),
        if (todos(sd, 'cancelaciones') > 0) ('Separados cancelados', pesos(todos(sd, 'cancelaciones'))),
      ]),
      bloque('CUADRE DEL CAJÓN', _F.nocheTx, [
        ('Base + efectivo − salidas', pesos(_n(cu['debia']))),
        abierta ? ('Contado', 'sigue abierta') : ('Contado', cu['contado'] == null ? '—' : pesos(_n(cu['contado']))),
      ], oscuro: true, pie: abierta || dif.abs() < 1 ? null : Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(dif < 0 ? 'Faltó ${pesos(-dif)}' : 'Sobró ${pesos(dif)}',
            style: _t(12.5, w: FontWeight.w800, c: dif < 0 ? const Color(0xFFFFB4AB) : _F.mint)),
      )),
    ];
    return Container(
      color: _F.fondo,
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, b) in bloques.indexed) ...[if (i > 0) const SizedBox(width: 12), Expanded(child: b)],
      ]),
    );
  }

  Widget _filaTotal(bool varias, double ef, double otros, FlujoCajaResumen f, int descuadres) {
    TextStyle st({Color c = _F.tinta}) => _t(13, w: FontWeight.w800, c: c);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: _F.tinta, width: 2))),
      child: Row(children: _celdas([
        Text('Total', style: st()), const SizedBox(),
        if (varias) const SizedBox(),
        const SizedBox(), const SizedBox(),
        Text(pesos(ef), textAlign: TextAlign.right, style: st()),
        Text(pesos(otros), textAlign: TextAlign.right, style: st()),
        Text(f.totalSalidas == 0 ? '—' : pesos(-f.totalSalidas), textAlign: TextAlign.right, style: st(c: _F.rojo)),
        Text(pesos(f.flujoNeto), textAlign: TextAlign.right, style: st(c: _F.verde)),
        Text(descuadres == 0 ? 'sin descuadres' : '$descuadres descuadre${descuadres == 1 ? '' : 's'}',
            textAlign: TextAlign.center, style: _t(11.5, w: FontWeight.w700, c: _F.texto)),
        const SizedBox(),
      ], varias)),
    );
  }

  // ── Comunes ─────────────────────────────────────────

  Widget _caja(Widget hijo) => Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _F.borde)),
        child: hijo,
      );

  Widget _mensaje(IconData i, String t, {bool reintentar = false}) => Expanded(
        child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 48, color: _F.borde),
          const SizedBox(height: 10),
          Text(t, style: _t(15, w: FontWeight.w600, c: _F.texto)),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _cargar,
            child: Text(reintentar ? 'Reintentar' : 'Actualizar',
                style: _t(13, w: FontWeight.w700, c: _F.verde)),
          ),
        ])),
      );

  // ── Selector de rango custom ──────────────────────────

  Future<void> _elegirCustom() async {
    DateTime? ini = _customIni;
    DateTime? fin = _customFin;
    bool selIni   = true;

    await showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: StatefulBuilder(
          builder: (ctx, setL) => Padding(
            padding: const EdgeInsets.all(20),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _F.verde.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.date_range_rounded, color: _F.verde, size: 18),
                ),
                const SizedBox(width: 10),
                Text('Elegir fechas', style: _t(15, w: FontWeight.w700)),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18, color: _F.tenue),
                  onPressed: () => Navigator.pop(ctx),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: _fechaBox(
                  label:  'Desde',
                  valor:  ini != null ? DateFormat('dd/MM/yyyy').format(ini!) : 'Selecciona',
                  activo: selIni,
                  onTap:  () => setL(() => selIni = true),
                )),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(Icons.arrow_forward_rounded, size: 16, color: _F.tenue),
                ),
                Expanded(child: _fechaBox(
                  label:  'Hasta',
                  valor:  fin != null ? DateFormat('dd/MM/yyyy').format(fin!) : 'Selecciona',
                  activo: !selIni,
                  onTap:  () => setL(() => selIni = false),
                )),
              ]),
              const SizedBox(height: 8),
              Text(selIni ? 'Elige el día de inicio' : 'Elige el día final',
                  style: _t(11, c: _F.verde)),
              const SizedBox(height: 8),
              SizedBox(
                height: 270,
                child: CalendarDatePicker(
                  initialDate: selIni ? (ini ?? DateTime.now()) : (fin ?? ini ?? DateTime.now()),
                  firstDate: DateTime(2024),
                  lastDate: DateTime.now(),
                  onDateChanged: (d) {
                    setL(() {
                      if (selIni) {
                        ini = d;
                        if (fin != null && fin!.isBefore(d)) fin = null;
                        selIni = false;
                      } else {
                        if (ini != null && d.isBefore(ini!)) {
                          ini = d; fin = null;
                        } else {
                          fin = d;
                        }
                      }
                    });
                  },
                ),
              ),
              const Divider(height: 20),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text('Cancelar', style: _t(13, c: _F.texto)),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: ini != null && fin != null
                      ? () {
                          setState(() {
                            _customIni = ini!;
                            _customFin = fin!;
                            _periodo   = _PeriodoFlujo.custom;
                          });
                          Navigator.pop(ctx);
                          _cargar();
                        }
                      : null,
                  style: FilledButton.styleFrom(backgroundColor: _F.verde),
                  child: Text('Aplicar', style: _t(13, w: FontWeight.w700, c: Colors.white)),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _fechaBox({
    required String label,
    required String valor,
    required bool activo,
    required VoidCallback onTap,
  }) =>
      GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: activo ? _F.verde.withValues(alpha: 0.08) : _F.fondo,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: activo ? _F.verde : _F.borde, width: activo ? 1.5 : 1),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: _t(10, c: activo ? _F.verde : _F.tenue)),
            Text(valor, style: _t(13, w: FontWeight.w600, c: activo ? _F.verde : _F.tinta)),
          ]),
        ),
      );
}
