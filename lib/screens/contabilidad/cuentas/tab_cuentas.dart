// lib/screens/contabilidad/cuentas/tab_cuentas.dart
//
// Contabilidad › Cuentas (solo admin y superadmin). Lo que entró y salió de
// cada cuenta (Nequi, DaviPlata, datáfono, banco) y cuánto debería haber.
//
// - TabCuentas: carga y pantalla. En computador (≥ 760 px) van las tarjetas
//   de las cuentas y abajo el extracto de la elegida; en celular, las
//   tarjetas, y el extracto se abre en otra página (ExtractoCuentaPagina).
// - mostrarSaldoInicial: el diálogo para poner lo que tenía la cuenta un
//   día. Ninguno se borra; vale el más reciente.

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/cuentas_extracto.dart';
import '../../../services/cuentas_service.dart';
import '../../../utils/file_downloader.dart';
import '../../../utils/range_picker.dart';
import '../../inventario/widgets/inventario_movil.dart' show InventarioMovil;

// ── Paleta ────────────────────────────────────────────────────

class _K {
  // Computador
  static const borde  = Color(0xFFE0E3E5);
  static const tinta  = Color(0xFF191C1E);
  static const gris   = Color(0xFF45464D);
  static const gris2  = Color(0xFF76777D);
  static const verde  = Color(0xFF006C49);
  static const verde50 = Color(0xFFE8F5EE);
  static const superf = Color(0xFFF2F4F6);
  // Celular
  static const mBorde  = Color(0xFFD1FAE5);
  static const mTinta  = Color(0xFF0F172A);
  static const mGris   = Color(0xFF64748B);
  static const mVerde  = Color(0xFF059669);
  static const mVerdeOs = Color(0xFF047857);
  static const mVerde50 = Color(0xFFECFDF5);
  static const mTitulo = Color(0xFF064E3B);
  // Los dos
  static const rojo   = Color(0xFFBE123C);
  static const rojo50 = Color(0xFFFDECEF);
  static const ambar  = Color(0xFFB45309);
  static const ambar50 = Color(0xFFFFF7E0);
}

TextStyle _f({double size = 13, FontWeight w = FontWeight.w400, Color color = _K.tinta, double? h, double? ls}) {
  final fuente = InventarioMovil.fuenteDePrueba;
  if (fuente != null) {
    return TextStyle(fontFamily: fuente, fontSize: size, fontWeight: w, color: color, height: h, letterSpacing: ls);
  }
  return GoogleFonts.inter(fontSize: size, fontWeight: w, color: color, height: h, letterSpacing: ls);
}

const _anchoComputador = 760.0;

enum PeriodoCuentas { hoy, semana, mes, fechas }

const _nombrePeriodo = {
  PeriodoCuentas.hoy:    'Hoy',
  PeriodoCuentas.semana: 'Esta semana',
  PeriodoCuentas.mes:    'Este mes',
  PeriodoCuentas.fechas: 'Elegir fechas',
};

const _meses = ['', 'ene', 'feb', 'mar', 'abr', 'may', 'jun',
                'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

String _dia(DateTime d) => '${d.day} ${_meses[d.month]}';

String _rango(DateTime a, DateTime b) {
  final x = DateTime(a.year, a.month, a.day), y = DateTime(b.year, b.month, b.day);
  if (x == y) return _dia(x);
  return x.year == y.year ? '${_dia(x)} al ${_dia(y)}' : '${_dia(x)} ${x.year} al ${_dia(y)} ${y.year}';
}

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime _soloDia(DateTime d) => DateTime(d.year, d.month, d.day);

class _MilesFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue viejo, TextEditingValue nuevo) {
    final d = nuevo.text.replaceAll(RegExp(r'[^\d]'), '');
    if (d.isEmpty) return const TextEditingValue();
    final t = milesCuenta(double.parse(d.length > 13 ? d.substring(0, 13) : d));
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

double? _leerPesos(String t) {
  final d = t.replaceAll(RegExp(r'[^\d]'), '');
  return d.isEmpty ? null : double.tryParse(d);
}

IconData _icono(String tipo) => switch (tipo) {
      'tarjeta'               => Icons.credit_card_rounded,
      'nequi' || 'daviplata'  => Icons.phone_android_rounded,
      _                       => Icons.account_balance_rounded,
    };

// ══════════════════════════════════════════════════════════════
// PESTAÑA
// ══════════════════════════════════════════════════════════════

class TabCuentas extends StatefulWidget {
  final int?    tiendaId;     // null = todas las tiendas
  final String? empresaId;    // el superadmin sin tienda
  final CuentasService? service;
  final DateTime Function()? reloj;   // pruebas

  const TabCuentas({super.key, required this.tiendaId, this.empresaId, this.service, this.reloj});

  @override
  State<TabCuentas> createState() => _TabCuentasState();
}

class _TabCuentasState extends State<TabCuentas> {
  late final CuentasService _service = widget.service ?? CuentasService();
  PeriodoCuentas _periodo = PeriodoCuentas.semana;
  DateTimeRange? _elegido;
  CuentasDatos?  _datos;
  bool    _cargando = true;
  String? _error;
  int     _pedido = 0;
  bool    _exportando = false;

  // Extracto de la cuenta elegida (computador)
  int?    _sel;
  List<MovimientoCuenta>? _movs;
  bool    _cargandoMovs = false;
  String? _errorMovs;
  int     _pedidoMovs = 0;
  FiltroMovs _filtro = FiltroMovs.todo;
  bool    _ancho = false;

  DateTime get _hoy => _soloDia((widget.reloj ?? DateTime.now)());

  (DateTime, DateTime) get _fechas {
    final h = _hoy;
    return switch (_periodo) {
      PeriodoCuentas.hoy    => (h, h),
      PeriodoCuentas.semana => (h.subtract(Duration(days: h.weekday - 1)), h),
      PeriodoCuentas.mes    => (DateTime(h.year, h.month, 1), h),
      PeriodoCuentas.fechas => (_soloDia(_elegido?.start ?? h), _soloDia(_elegido?.end ?? h)),
    };
  }

  String get _textoPeriodo => _periodo == PeriodoCuentas.fechas
      ? _rango(_fechas.$1, _fechas.$2)
      : _nombrePeriodo[_periodo]!;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(TabCuentas old) {
    super.didUpdateWidget(old);
    if (old.tiendaId != widget.tiendaId || old.empresaId != widget.empresaId) _cargar();
  }

  Future<void> _cargar() async {
    final pedido = ++_pedido;
    final (desde, hasta) = _fechas;
    setState(() {
      _cargando = true;
      _error = null;
    });
    final r = await _service.extracto(
        tiendaId: widget.tiendaId, empresaId: widget.empresaId,
        desde: _iso(desde), hasta: _iso(hasta));
    if (!mounted || pedido != _pedido) return;
    setState(() {
      _cargando = false;
      if (r['success'] == true) {
        final d = r['data'] as CuentasDatos;
        _datos = d;
        if (_sel == null || d.cuenta(_sel!) == null) {
          _sel = d.cuentas.isEmpty ? null : d.cuentas.first.id;
        }
        _movs = null;
      } else {
        _error = (r['error'] ?? 'No se pudieron cargar las cuentas').toString();
      }
    });
    if (_ancho && _sel != null) _cargarMovs();
  }

  Future<List<MovimientoCuenta>?> _pedirMovs(int cuentaId) async {
    final d = _datos;
    if (d == null) return null;
    final r = await _service.movimientos(
        cuentaId: cuentaId, tiendaId: widget.tiendaId, empresaId: widget.empresaId,
        desde: _iso(d.desde), hasta: _iso(d.hasta));
    if (r['success'] != true) throw (r['error'] ?? 'No se pudo cargar el extracto').toString();
    return r['data'] as List<MovimientoCuenta>;
  }

  Future<void> _cargarMovs() async {
    final id = _sel;
    if (id == null) return;
    final pedido = ++_pedidoMovs;
    setState(() {
      _cargandoMovs = true;
      _errorMovs = null;
    });
    try {
      final l = await _pedirMovs(id);
      if (!mounted || pedido != _pedidoMovs) return;
      setState(() {
        _movs = l;
        _cargandoMovs = false;
      });
    } catch (e) {
      if (!mounted || pedido != _pedidoMovs) return;
      setState(() {
        _errorMovs = e.toString();
        _cargandoMovs = false;
      });
    }
  }

  void _elegirCuenta(int id) {
    if (id == _sel) return;
    setState(() {
      _sel = id;
      _movs = null;
      _filtro = FiltroMovs.todo;
    });
    _cargarMovs();
  }

  Future<void> _cambiarPeriodo(PeriodoCuentas p) async {
    if (p == PeriodoCuentas.fechas) {
      final h = _hoy;
      final (a, b) = _fechas;
      final r = await showDateRangePicker(
        context: context,
        initialDateRange: DateTimeRange(start: a, end: b),
        firstDate: DateTime(h.year - 3),
        lastDate: h,
        locale: const Locale('es', 'CO'),
        builder: (ctx, child) => rangePickerDialog(ctx, child!),
      );
      if (r == null || !mounted) return;
      if (r.end.difference(r.start).inDays > 366) {
        _snack('Elige un período de máximo un año.', error: true);
        return;
      }
      _elegido = r;
    }
    setState(() => _periodo = p);
    _cargar();
  }

  void _snack(String texto, {bool error = false, SnackBarAction? accion}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(texto),
      backgroundColor: error ? _K.rojo : _K.verde,
      behavior: SnackBarBehavior.floating,
      action: accion,
    ));
  }

  Future<void> _exportar() async {
    final d = _datos;
    if (d == null || _exportando) return;
    setState(() => _exportando = true);
    final r = await _service.exportar(
        tiendaId: widget.tiendaId, empresaId: widget.empresaId,
        desde: _iso(d.desde), hasta: _iso(d.hasta));
    if (!mounted) return;
    setState(() => _exportando = false);
    if (r['success'] != true) {
      _snack((r['error'] ?? 'No se pudo exportar').toString(), error: true);
      return;
    }
    final nombre = 'cuentas_${_iso(d.desde)}_${_iso(d.hasta)}.xlsx';
    final ruta = await guardarArchivoExcel(r['bytes'] as List<int>, nombre);
    if (!mounted) return;
    _snack(kIsWeb ? 'Descargado: $nombre' : 'Guardado: $ruta',
        accion: kIsWeb
            ? null
            : SnackBarAction(label: 'Abrir', textColor: Colors.white, onPressed: () => abrirArchivo(ruta)));
  }

  Future<bool> _ponerSaldo(CuentaResumen c, List<MovimientoCuenta>? movs) async {
    final d = _datos;
    if (d == null) return false;
    final ok = await mostrarSaldoInicial(
      context,
      cuenta: c,
      desdePeriodo: d.desde,
      hoy: _hoy,
      movs: movs,
      service: _service,
      ancho: MediaQuery.sizeOf(context).width >= _anchoComputador,
    );
    if (ok && mounted) {
      _snack('Saldo inicial guardado');
      await _cargar();
    }
    return ok;
  }

  Future<void> _abrirExtractoMovil(CuentaResumen c) async {
    final d = _datos;
    if (d == null) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ExtractoCuentaPagina(
        cuenta: c,
        periodo: '$_textoPeriodo · ${_rango(d.desde, d.hasta)}',
        desde: d.desde,
        hoy: _hoy,
        mostrarTienda: widget.tiendaId == null,
        cargar: () async => (await _pedirMovs(c.id)) ?? const [],
        ponerSaldo: (movs) async {
          final ok = await _ponerSaldo(c, movs);
          return ok ? _datos?.cuenta(c.id) : null;
        },
      ),
    ));
  }

  // ── Build ───────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, cons) {
      final ancho = cons.maxWidth >= _anchoComputador;
      if (ancho != _ancho) {
        _ancho = ancho;
        if (ancho && _movs == null && !_cargandoMovs && _sel != null && _datos != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _cargarMovs();
          });
        }
      }
      return ancho ? _computador() : _celular();
    });
  }

  Widget _estado({required bool movil}) {
    if (_cargando && _datos == null) {
      return Center(child: CircularProgressIndicator(
          color: movil ? _K.mVerde : _K.verde, strokeWidth: 2.5));
    }
    if (_error != null && _datos == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off_rounded, size: 34, color: movil ? _K.mGris : _K.gris2),
            const SizedBox(height: 10),
            Text(_error!, textAlign: TextAlign.center, style: _f(size: 13.5, color: movil ? _K.mGris : _K.gris)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _cargar, child: const Text('Reintentar')),
          ]),
        ),
      );
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.account_balance_wallet_outlined, size: 36, color: movil ? _K.mGris : _K.gris2),
          const SizedBox(height: 10),
          Text('No hay cuentas registradas', style: _f(size: 15, w: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Se crean en Configuración › Cuentas bancarias.',
              textAlign: TextAlign.center, style: _f(size: 13, color: movil ? _K.mGris : _K.gris)),
        ]),
      ),
    );
  }

  // ── Computador ──────────────────────────────────────────────

  Widget _computador() {
    final d = _datos;
    final cabecera = Wrap(
      spacing: 12, runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final p in PeriodoCuentas.values) _chip(p),
        ]),
        if (d != null)
          Text(_rango(d.desde, d.hasta), style: _f(size: 13, w: FontWeight.w600, color: _K.gris)),
        if (_cargando && d != null)
          const SizedBox(width: 14, height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: _K.verde)),
      ],
    );
    final exportar = OutlinedButton.icon(
      onPressed: d == null || _exportando ? null : _exportar,
      icon: _exportando
          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.download_rounded, size: 18),
      label: const Text('Exportar'),
      style: OutlinedButton.styleFrom(
        foregroundColor: _K.tinta,
        side: const BorderSide(color: _K.borde),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        textStyle: _f(size: 13.5, w: FontWeight.w600),
      ),
    );

    if (d == null || d.cuentas.isEmpty) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: cabecera), exportar]),
        const SizedBox(height: 16),
        Expanded(child: _estado(movil: false)),
      ]);
    }

    final sel = _sel == null ? null : d.cuenta(_sel!);
    final movs = _movs == null ? null : filtrarMovs(_movs!, _filtro);
    return CustomScrollView(slivers: [
      SliverToBoxAdapter(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: cabecera), const SizedBox(width: 12), exportar]),
        const SizedBox(height: 16),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: _kpi('Entró a las cuentas', plataSigno(d.entro), _K.verde)),
            const SizedBox(width: 12),
            Expanded(child: _kpi('Salió de las cuentas', d.salio == 0 ? '−\$0' : plataSigno(-d.salio), _K.rojo)),
          ]),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(builder: (context, c) {
          final cols = (c.maxWidth / 250).floor().clamp(1, 4);
          final w = (c.maxWidth - (cols - 1) * 12) / cols;
          return Wrap(spacing: 12, runSpacing: 12, children: [
            for (final cu in d.cuentas)
              SizedBox(width: w, child: _tarjetaComputador(cu, cu.id == _sel)),
          ]);
        }),
        const SizedBox(height: 20),
        if (sel != null) _cabeceraExtracto(sel),
      ])),
      if (sel != null) ...[
        if (_cargandoMovs && _movs == null)
          const SliverToBoxAdapter(child: _Marco(
            child: Padding(padding: EdgeInsets.all(28),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2.5, color: _K.verde))),
          ))
        else if (_errorMovs != null && _movs == null)
          SliverToBoxAdapter(child: _Marco(child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(children: [
              Expanded(child: Text(_errorMovs!, style: _f(color: _K.rojo))),
              TextButton(onPressed: _cargarMovs, child: const Text('Reintentar')),
            ]),
          )))
        else if (movs != null)
          // Un solo marco redondeado para toda la tabla (encabezado, filas y
          // pie), encima de las filas.
          DecoratedSliver(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _K.borde),
            ),
            sliver: SliverMainAxisGroup(slivers: [
              SliverToBoxAdapter(child: _encabezadoTabla()),
              if (sel.habia != null && _filtro == FiltroMovs.todo)
                SliverToBoxAdapter(child: _CajaTabla(child: _filaHabia(sel, d.desde))),
              if (movs.isEmpty)
                SliverToBoxAdapter(child: _CajaTabla(child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Center(child: Text(
                      _movs!.isEmpty ? 'Esta cuenta no se movió en el período.' : 'Nada con ese filtro.',
                      style: _f(color: _K.gris))),
                )))
              else
                SliverList.builder(
                  itemCount: movs.length,
                  itemBuilder: (_, i) => _CajaTabla(child: _filaMov(movs[i])),
                ),
              SliverToBoxAdapter(child: _pieExtracto(sel)),
            ]),
          ),
      ],
      const SliverToBoxAdapter(child: SizedBox(height: 24)),
    ]);
  }

  Widget _chip(PeriodoCuentas p) {
    final activo = p == _periodo;
    return Semantics(
      button: true, selected: activo,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _cambiarPeriodo(p),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: activo ? _K.verde : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: activo ? _K.verde : _K.borde),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (p == PeriodoCuentas.fechas) ...[
              Icon(Icons.calendar_today_rounded, size: 13, color: activo ? Colors.white : _K.gris),
              const SizedBox(width: 6),
            ],
            Text(_nombrePeriodo[p]!,
                style: _f(size: 13, w: FontWeight.w600, color: activo ? Colors.white : _K.tinta)),
          ]),
        ),
      ),
    );
  }

  Widget _kpi(String titulo, String valor, Color color) => Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _K.borde)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo, style: _f(size: 12.5, w: FontWeight.w600, color: _K.gris)),
          const SizedBox(height: 4),
          Text(valor, style: _f(size: 22, w: FontWeight.w800, color: color)),
        ]),
      );

  Widget _tarjetaComputador(CuentaResumen c, bool activa) {
    return Material(
      color: activa ? _K.verde50 : Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _elegirCuenta(c.id),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: activa ? _K.verde : _K.borde, width: activa ? 2 : 1),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(_icono(c.tipo), size: 14, color: _K.gris2),
              const SizedBox(width: 5),
              Text(c.etiquetaTipo, style: _f(size: 10.5, w: FontWeight.w700, color: _K.gris2, ls: 0.6)),
              if (c.tienda != null) ...[
                const SizedBox(width: 6),
                Flexible(child: Text('· ${c.tienda}', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: _f(size: 10.5, color: _K.gris2))),
              ],
              if (!c.activo) ...[
                const SizedBox(width: 6),
                Text('· desactivada', style: _f(size: 10.5, color: _K.ambar)),
              ],
            ]),
            const SizedBox(height: 4),
            Text(c.nombre, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: _f(size: 15, w: FontWeight.w700)),
            if (c.numero.isNotEmpty)
              Text(c.numero, style: _f(size: 12, color: _K.gris2)),
            const SizedBox(height: 10),
            Wrap(spacing: 10, runSpacing: 2, children: [
              if (c.habia != null) Text('Había ${plataCuenta(c.habia!)}', style: _f(size: 12, color: _K.gris)),
              Text(plataSigno(c.entro), style: _f(size: 12, w: FontWeight.w600, color: _K.verde)),
              Text(c.salio == 0 ? '−\$0' : plataSigno(-c.salio),
                  style: _f(size: 12, w: FontWeight.w600, color: c.salio == 0 ? _K.gris2 : _K.rojo)),
            ]),
            const SizedBox(height: 10),
            if (c.tieneSaldo)
              Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Expanded(child: Text('Debería haber', style: _f(size: 12, color: _K.gris))),
                Text(plataCuenta(c.deberia!), style: _f(size: 17, w: FontWeight.w800)),
              ])
            else
              _sinSaldo(() => _ponerSaldo(c, c.id == _sel ? _movs : null), movil: false),
          ]),
        ),
      ),
    );
  }

  Widget _cabeceraExtracto(CuentaResumen c) {
    final s = c.saldoInicial;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(
        spacing: 12, runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('Extracto · ${c.nombre}', style: _f(size: 16, w: FontWeight.w800)),
            const SizedBox(height: 2),
            Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(
                s == null
                    ? 'Sin saldo inicial. '
                    : 'Saldo inicial ${plataCuenta(s.monto)} el ${_dia(s.fecha)}'
                      '${s.creadoPor.isNotEmpty ? ', puesto por ${s.creadoPor}' : ''} · ',
                style: _f(size: 12.5, color: _K.gris),
              ),
              InkWell(
                onTap: () => _ponerSaldo(c, _movs),
                child: Text(s == null ? 'Ponerlo' : 'Cambiar',
                    style: _f(size: 12.5, w: FontWeight.w700, color: _K.verde)),
              ),
            ]),
          ]),
          _segmento(movil: false),
        ],
      ),
    );
  }

  Widget _segmento({required bool movil}) {
    const ops = [(FiltroMovs.todo, 'Todo'), (FiltroMovs.entradas, 'Entradas'), (FiltroMovs.salidas, 'Salidas')];
    final verde = movil ? _K.mVerde : _K.verde;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: movil ? _K.mVerde50 : _K.superf, borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: movil ? MainAxisSize.max : MainAxisSize.min, children: [
        for (final (f, t) in ops)
          _envolver(movil, Semantics(
            button: true, selected: f == _filtro,
            child: GestureDetector(
              onTap: () => setState(() => _filtro = f),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: f == _filtro ? verde : Colors.transparent,
                    borderRadius: BorderRadius.circular(8)),
                child: Text(t, style: _f(size: 12.5, w: FontWeight.w700,
                    color: f == _filtro ? Colors.white : (movil ? _K.mVerdeOs : _K.gris))),
              ),
            ),
          )),
      ]),
    );
  }

  Widget _envolver(bool expandir, Widget w) => expandir ? Expanded(child: w) : w;

  static const _cols = [2, 5, 2, 2, 2, 2];

  Widget _fila(List<Widget> celdas, {EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 10)}) =>
      Padding(
        padding: padding,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (i, c) in celdas.indexed) Expanded(flex: _cols[i], child: c),
        ]),
      );

  Widget _encabezadoTabla() {
    Text t(String s, {bool der = false}) => Text(s, textAlign: der ? TextAlign.right : TextAlign.left,
        style: _f(size: 11, w: FontWeight.w700, color: _K.gris2, ls: 0.5));
    return Container(
      decoration: const BoxDecoration(color: _K.superf,
          borderRadius: BorderRadius.vertical(top: Radius.circular(13))),
      child: _fila([t('FECHA'), t('QUÉ FUE'), t('QUIÉN'), t('ENTRÓ', der: true), t('SALIÓ', der: true),
                    t('SALDO', der: true)]),
    );
  }

  Widget _filaHabia(CuentaResumen c, DateTime desde) => Container(
        color: const Color(0xFFFAFBFC),
        child: _fila([
          Text(_dia(desde), style: _f(size: 12.5, color: _K.gris)),
          Text('Había al empezar el período', style: _f(size: 13, w: FontWeight.w600, color: _K.gris)),
          const SizedBox(),
          const SizedBox(),
          const SizedBox(),
          Text(plataCuenta(c.habia!), textAlign: TextAlign.right, style: _f(size: 13, w: FontWeight.w700)),
        ]),
      );

  String _detalle(MovimientoCuenta m) => [
        if (m.detalle.isNotEmpty) m.detalle,
        if (widget.tiendaId == null && m.tienda.isNotEmpty) m.tienda,
      ].join(' · ');

  Widget _filaMov(MovimientoCuenta m) {
    final det = _detalle(m);
    return _fila([
      Text('${_dia(m.fecha)}\n${horaCuenta(m.fecha)}', style: _f(size: 12.5, color: _K.gris, h: 1.35)),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: m.titulo, style: _f(size: 13, w: FontWeight.w600)),
          if (m.referencia.isNotEmpty) TextSpan(text: '  ${m.referencia}', style: _f(size: 12.5, color: _K.gris2)),
        ])),
        if (det.isNotEmpty) Text(det, style: _f(size: 12, color: _K.gris)),
      ]),
      Text(m.empleado, style: _f(size: 12.5, color: _K.gris)),
      Text(m.monto > 0 ? '+${milesCuenta(m.monto)}' : '', textAlign: TextAlign.right,
          style: _f(size: 13, w: FontWeight.w700, color: _K.verde)),
      Text(m.monto < 0 ? '−${milesCuenta(m.monto)}' : '', textAlign: TextAlign.right,
          style: _f(size: 13, w: FontWeight.w700, color: _K.rojo)),
      Text(m.saldo == null || _filtro != FiltroMovs.todo ? '' : plataCuenta(m.saldo!), textAlign: TextAlign.right,
          style: _f(size: 13, color: _K.tinta)),
    ]);
  }

  Widget _pieExtracto(CuentaResumen c) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: const BoxDecoration(color: _K.superf,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(13))),
      child: c.tieneSaldo
          ? Wrap(spacing: 20, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween, children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text('${plataCuenta(c.habia!)} + ${plataCuenta(c.entro)} − ${plataCuenta(c.salio)}',
                    style: _f(size: 12.5, color: _K.gris)),
                Text.rich(TextSpan(children: [
                  TextSpan(text: 'Debería haber  ', style: _f(size: 13.5, color: _K.gris)),
                  TextSpan(text: plataCuenta(c.deberia!), style: _f(size: 20, w: FontWeight.w800)),
                ])),
              ]),
              SizedBox(width: 340, child: CompararSaldo(
                  key: ValueKey('cmp_${c.id}_${c.deberia}'),
                  deberia: c.deberia!, nombre: c.nombre, movil: false)),
            ])
          : Row(children: [
              const Icon(Icons.info_outline_rounded, size: 18, color: _K.gris2),
              const SizedBox(width: 8),
              Expanded(child: Text(
                  'Entró ${plataCuenta(c.entro)} y salió ${plataCuenta(c.salio)}. Con el saldo inicial se sabe cuánto debería haber.',
                  style: _f(size: 12.5, color: _K.gris))),
              TextButton(onPressed: () => _ponerSaldo(c, _movs), child: const Text('Poner saldo inicial')),
            ]),
    );
  }

  // ── Celular ─────────────────────────────────────────────────

  Widget _celular() {
    final d = _datos;
    const cortos = {
      PeriodoCuentas.hoy: 'Hoy', PeriodoCuentas.semana: 'Semana',
      PeriodoCuentas.mes: 'Mes', PeriodoCuentas.fechas: 'Fechas',
    };
    final selector = Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Column(children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: _K.mVerde50, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            for (final p in PeriodoCuentas.values)
              Expanded(child: Semantics(
                button: true, selected: p == _periodo,
                child: GestureDetector(
                  onTap: () => _cambiarPeriodo(p),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: p == _periodo ? _K.mVerde : Colors.transparent,
                        borderRadius: BorderRadius.circular(9)),
                    child: Text(cortos[p]!, style: _f(size: 12, w: FontWeight.w700,
                        color: p == _periodo ? Colors.white : _K.mVerdeOs)),
                  ),
                ),
              )),
          ]),
        ),
        if (d != null) ...[
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: Text(_rango(d.desde, d.hasta),
                style: _f(size: 12, w: FontWeight.w600, color: _K.mGris))),
            if (_cargando) const SizedBox(width: 12, height: 12,
                child: CircularProgressIndicator(strokeWidth: 2, color: _K.mVerde)),
            const SizedBox(width: 8),
            InkWell(
              onTap: _exportando ? null : _exportar,
              child: Row(children: [
                const Icon(Icons.download_rounded, size: 16, color: _K.mVerdeOs),
                const SizedBox(width: 3),
                Text('Exportar', style: _f(size: 12.5, w: FontWeight.w700, color: _K.mVerdeOs)),
              ]),
            ),
          ]),
        ],
      ]),
    );

    if (d == null || d.cuentas.isEmpty) {
      return Column(children: [selector, Expanded(child: _estado(movil: true))]);
    }

    return Column(children: [
      selector,
      Expanded(
        child: RefreshIndicator(
          color: _K.mVerde,
          onRefresh: _cargar,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            children: [
              Row(children: [
                Expanded(child: _kpiMovil('Entró', plataSigno(d.entro), _K.mVerdeOs)),
                const SizedBox(width: 8),
                Expanded(child: _kpiMovil('Salió', d.salio == 0 ? '−\$0' : plataSigno(-d.salio), _K.rojo)),
              ]),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.only(left: 2, bottom: 6),
                child: Text('CUENTAS', style: _f(size: 11, w: FontWeight.w800, color: _K.mTitulo, ls: 0.8)),
              ),
              for (final c in d.cuentas) ...[
                _tarjetaMovil(c),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ),
    ]);
  }

  Widget _kpiMovil(String t, String v, Color color) => Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _K.mBorde, width: 1.5)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t, style: _f(size: 12, w: FontWeight.w600, color: _K.mGris)),
          const SizedBox(height: 2),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
              child: Text(v, style: _f(size: 19, w: FontWeight.w800, color: color))),
        ]),
      );

  Widget _tarjetaMovil(CuentaResumen c) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _abrirExtractoMovil(c),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _K.mBorde, width: 1.5)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text([c.etiquetaTipo, if (c.tienda != null) c.tienda!.toUpperCase()].join(' · '),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: _f(size: 10.5, w: FontWeight.w700, color: _K.mGris, ls: 0.6)),
                Text(c.nombre, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: _f(size: 15, w: FontWeight.w700, color: _K.mTinta)),
              ])),
              if (c.tieneSaldo)
                Text(plataCuenta(c.deberia!), style: _f(size: 17, w: FontWeight.w800, color: _K.mTinta)),
              const Icon(Icons.chevron_right_rounded, color: _K.mGris),
            ]),
            const SizedBox(height: 6),
            if (c.tieneSaldo)
              Row(children: [
                Expanded(child: Text('Debería haber', style: _f(size: 12, color: _K.mGris))),
                Text(plataSigno(c.entro), style: _f(size: 12, w: FontWeight.w700, color: _K.mVerdeOs)),
                const SizedBox(width: 10),
                Text(c.salio == 0 ? '−\$0' : plataSigno(-c.salio),
                    style: _f(size: 12, w: FontWeight.w700, color: c.salio == 0 ? _K.mGris : _K.rojo)),
                const SizedBox(width: 14),
              ])
            else ...[
              Row(children: [
                Text(plataSigno(c.entro), style: _f(size: 12, w: FontWeight.w700, color: _K.mVerdeOs)),
                const SizedBox(width: 10),
                Text(c.salio == 0 ? '−\$0' : plataSigno(-c.salio),
                    style: _f(size: 12, w: FontWeight.w700, color: c.salio == 0 ? _K.mGris : _K.rojo)),
              ]),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: _sinSaldo(() => _ponerSaldo(c, null), movil: true),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Aviso punteado "Sin saldo inicial · Ponerlo".
Widget _sinSaldo(VoidCallback onTap, {required bool movil}) {
  return InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(10),
    child: CustomPaint(
      painter: _Punteado(color: movil ? const Color(0xFFA7F3D0) : _K.borde),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Text.rich(TextSpan(children: [
          TextSpan(text: movil ? 'Sin saldo inicial. ' : 'Sin saldo inicial: no se sabe cuánto debería haber. ',
              style: _f(size: 12, color: movil ? _K.mGris : _K.gris)),
          TextSpan(text: movil ? 'Ponerlo para saber cuánto debería haber.' : 'Ponerlo',
              style: _f(size: 12, w: FontWeight.w700, color: movil ? _K.mVerdeOs : _K.verde)),
        ])),
      ),
    ),
  );
}

class _Punteado extends CustomPainter {
  final Color color;
  const _Punteado({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(10)));
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 5), p);
        d += 9;
      }
    }
  }

  @override
  bool shouldRepaint(_Punteado old) => old.color != color;
}

class _Marco extends StatelessWidget {
  final Widget child;
  const _Marco({required this.child});

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _K.borde)),
        child: child,
      );
}

/// Una fila de la tabla del extracto: fondo blanco y raya abajo. El marco
/// redondeado lo pone el DecoratedSliver de afuera.
class _CajaTabla extends StatelessWidget {
  final Widget child;
  const _CajaTabla({required this.child});

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(bottom: BorderSide(color: Color(0xFFF0F1F3))),
        ),
        child: child,
      );
}

// ══════════════════════════════════════════════════════════════
// ¿CUÁNTO DICE LA APP DEL BANCO?
// ══════════════════════════════════════════════════════════════

class CompararSaldo extends StatefulWidget {
  final double deberia;
  final String nombre;
  final bool   movil;
  const CompararSaldo({super.key, required this.deberia, required this.nombre, required this.movil});

  @override
  State<CompararSaldo> createState() => _CompararSaldoState();
}

class _CompararSaldoState extends State<CompararSaldo> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dice = _leerPesos(_ctrl.text);
    final r = dice == null ? null : comparar(widget.deberia, dice);
    final borde = widget.movil ? _K.mBorde : _K.borde;
    final verde = widget.movil ? _K.mVerde : _K.verde;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text('¿Cuánto dice hoy la app de ${widget.nombre}?',
          style: _f(size: 12.5, w: FontWeight.w600, color: widget.movil ? _K.mGris : _K.gris)),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(
          child: TextField(
            controller: _ctrl,
            keyboardType: TextInputType.number,
            inputFormatters: [_MilesFormatter()],
            onChanged: (_) => setState(() {}),
            style: _f(size: 14, w: FontWeight.w600),
            decoration: InputDecoration(
              prefixText: '\$ ',
              hintText: '0',
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: borde, width: 1.3)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: verde, width: 1.6)),
            ),
          ),
        ),
        if (r != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: r.signo == 0 ? (widget.movil ? _K.mVerde50 : _K.verde50)
                  : r.signo < 0 ? _K.rojo50 : _K.ambar50,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(r.signo == 0 ? Icons.check_circle_rounded : Icons.error_outline_rounded, size: 16,
                  color: r.signo == 0 ? verde : r.signo < 0 ? _K.rojo : _K.ambar),
              const SizedBox(width: 5),
              Text(r.texto, style: _f(size: 13, w: FontWeight.w700,
                  color: r.signo == 0 ? verde : r.signo < 0 ? _K.rojo : _K.ambar)),
            ]),
          ),
        ],
      ]),
    ]);
  }
}

// ══════════════════════════════════════════════════════════════
// EXTRACTO EN EL CELULAR
// ══════════════════════════════════════════════════════════════

class ExtractoCuentaPagina extends StatefulWidget {
  final CuentaResumen cuenta;
  final String   periodo;        // "Esta semana · 30 nov al 3 dic"
  final DateTime desde;
  final DateTime hoy;
  final bool     mostrarTienda;
  final Future<List<MovimientoCuenta>> Function() cargar;
  /// Abre el diálogo del saldo; devuelve la cuenta recargada si se guardó.
  final Future<CuentaResumen?> Function(List<MovimientoCuenta>? movs) ponerSaldo;

  const ExtractoCuentaPagina({
    super.key,
    required this.cuenta,
    required this.periodo,
    required this.desde,
    required this.hoy,
    required this.cargar,
    required this.ponerSaldo,
    this.mostrarTienda = false,
  });

  @override
  State<ExtractoCuentaPagina> createState() => _ExtractoCuentaPaginaState();
}

class _ExtractoCuentaPaginaState extends State<ExtractoCuentaPagina> {
  late CuentaResumen _c = widget.cuenta;
  List<MovimientoCuenta>? _movs;
  String? _error;
  FiltroMovs _filtro = FiltroMovs.todo;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    try {
      final l = await widget.cargar();
      if (mounted) setState(() => _movs = l);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _saldo() async {
    final nueva = await widget.ponerSaldo(_movs);
    if (nueva != null && mounted) {
      setState(() => _c = nueva);
      _cargar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final movs = _movs == null ? null : filtrarMovs(_movs!, _filtro);
    final hijos = <Widget>[
      _resumen(c),
      const SizedBox(height: 12),
      _segmentoMovil(),
      const SizedBox(height: 6),
    ];
    if (_error != null && _movs == null) {
      hijos.add(Padding(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          Text(_error!, textAlign: TextAlign.center, style: _f(color: _K.rojo)),
          TextButton(onPressed: _cargar, child: const Text('Reintentar')),
        ]),
      ));
    } else if (movs == null) {
      hijos.add(const Padding(padding: EdgeInsets.all(30),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2.5, color: _K.mVerde))));
    } else if (movs.isEmpty) {
      hijos.add(Padding(
        padding: const EdgeInsets.all(24),
        child: Center(child: Text(_movs!.isEmpty ? 'Esta cuenta no se movió en el período.' : 'Nada con ese filtro.',
            style: _f(color: _K.mGris))),
      ));
    } else {
      // Lo más nuevo arriba, agrupado por día.
      String? grupo;
      for (final m in movs.reversed) {
        final g = grupoDiaCuenta(m.fecha, widget.hoy);
        if (g != grupo) {
          grupo = g;
          hijos.add(Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
            child: Text(g, style: _f(size: 11, w: FontWeight.w800, color: _K.mTitulo, ls: 0.8)),
          ));
        }
        hijos.add(_movMovil(m));
      }
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF0FDF4),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        foregroundColor: _K.mTinta,
        titleSpacing: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(c.nombre, style: _f(size: 16, w: FontWeight.w800, color: _K.mTinta)),
          Text(widget.periodo, style: _f(size: 12, color: _K.mGris)),
        ]),
      ),
      body: RefreshIndicator(
        color: _K.mVerde,
        onRefresh: _cargar,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 28), children: hijos),
      ),
    );
  }

  Widget _resumen(CuentaResumen c) {
    Widget linea(String t, String v, {Color color = _K.mTinta, bool fuerte = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            Expanded(child: Text(t, style: _f(size: 13, color: _K.mGris))),
            Text(v, style: _f(size: fuerte ? 18 : 13.5, w: fuerte ? FontWeight.w800 : FontWeight.w700, color: color)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _K.mBorde, width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (c.habia != null) linea('Había el ${_dia(widget.desde)}', plataCuenta(c.habia!)),
        linea('Entró', plataSigno(c.entro), color: _K.mVerdeOs),
        linea('Salió', c.salio == 0 ? '−\$0' : plataSigno(-c.salio), color: c.salio == 0 ? _K.mGris : _K.rojo),
        const Divider(height: 18, color: _K.mBorde),
        if (c.tieneSaldo) ...[
          linea('Debería haber', plataCuenta(c.deberia!), fuerte: true),
          const SizedBox(height: 10),
          CompararSaldo(key: ValueKey('cmpm_${c.deberia}'), deberia: c.deberia!, nombre: c.nombre, movil: true),
          const SizedBox(height: 8),
          InkWell(
            onTap: _saldo,
            child: Text(
              'Saldo inicial ${plataCuenta(c.saldoInicial!.monto)} el ${_dia(c.saldoInicial!.fecha)} · Cambiar',
              style: _f(size: 12, w: FontWeight.w600, color: _K.mVerdeOs)),
          ),
        ] else
          _sinSaldo(_saldo, movil: true),
      ]),
    );
  }

  Widget _segmentoMovil() {
    const ops = [(FiltroMovs.todo, 'Todo'), (FiltroMovs.entradas, 'Entradas'), (FiltroMovs.salidas, 'Salidas')];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: _K.mVerde50, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        for (final (f, t) in ops)
          Expanded(child: Semantics(
            button: true, selected: f == _filtro,
            child: GestureDetector(
              onTap: () => setState(() => _filtro = f),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: f == _filtro ? _K.mVerde : Colors.transparent,
                    borderRadius: BorderRadius.circular(9)),
                child: Text(t, style: _f(size: 12, w: FontWeight.w700,
                    color: f == _filtro ? Colors.white : _K.mVerdeOs)),
              ),
            ),
          )),
      ]),
    );
  }

  Widget _movMovil(MovimientoCuenta m) {
    final sub = [
      horaCuenta(m.fecha),
      if (m.detalle.isNotEmpty) m.detalle,
      if (widget.mostrarTienda && m.tienda.isNotEmpty) m.tienda,
      if (m.empleado.isNotEmpty) m.empleado,
    ].join(' · ');
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _K.mBorde)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text.rich(TextSpan(children: [
            TextSpan(text: m.titulo, style: _f(size: 13.5, w: FontWeight.w700, color: _K.mTinta)),
            if (m.referencia.isNotEmpty)
              TextSpan(text: '  ${m.referencia}', style: _f(size: 12.5, color: _K.mGris)),
          ])),
          const SizedBox(height: 2),
          Text(sub, style: _f(size: 12, color: _K.mGris)),
        ])),
        const SizedBox(width: 8),
        Text(plataSigno(m.monto),
            style: _f(size: 14, w: FontWeight.w800, color: m.monto > 0 ? _K.mVerdeOs : _K.rojo)),
      ]),
    );
  }
}

// ══════════════════════════════════════════════════════════════
// SALDO INICIAL
// ══════════════════════════════════════════════════════════════

/// Abre el diálogo (computador) u hoja (celular) para poner el saldo
/// inicial. Devuelve true si se guardó.
Future<bool> mostrarSaldoInicial(
  BuildContext context, {
  required CuentaResumen cuenta,
  required DateTime desdePeriodo,
  required DateTime hoy,
  required List<MovimientoCuenta>? movs,
  required CuentasService service,
  required bool ancho,
}) async {
  Widget cuerpo(BuildContext ctx) => SaldoInicialForm(
        cuenta: cuenta,
        desdePeriodo: desdePeriodo,
        hoy: hoy,
        movs: movs,
        service: service,
        movil: !ancho,
        onListo: (ok) => Navigator.of(ctx).pop(ok),
      );
  if (ancho) {
    final r = await showDialog<bool>(
          context: context,
          builder: (ctx) => Dialog(
            insetPadding: const EdgeInsets.all(24),
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: cuerpo(ctx)),
          ),
        );
    return r == true;
  }
  final r = await showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.white,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
          builder: (ctx) => Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
            child: SafeArea(top: false, child: cuerpo(ctx)),
          ),
        );
  return r == true;
}

class SaldoInicialForm extends StatefulWidget {
  final CuentaResumen cuenta;
  final DateTime desdePeriodo;
  final DateTime hoy;
  final List<MovimientoCuenta>? movs;
  final CuentasService service;
  final bool movil;
  final ValueChanged<bool> onListo;

  const SaldoInicialForm({
    super.key,
    required this.cuenta,
    required this.desdePeriodo,
    required this.hoy,
    required this.movs,
    required this.service,
    required this.movil,
    required this.onListo,
  });

  @override
  State<SaldoInicialForm> createState() => _SaldoInicialFormState();
}

class _SaldoInicialFormState extends State<SaldoInicialForm> {
  late DateTime _fecha = _soloDia(widget.desdePeriodo);
  final _monto = TextEditingController();
  final _nota = TextEditingController();
  bool _guardando = false;
  String? _error;
  List<SaldoInicialCuenta>? _historial;

  @override
  void initState() {
    super.initState();
    widget.service.historialSaldos(widget.cuenta.id).then((r) {
      if (mounted && r['success'] == true) {
        setState(() => _historial = r['data'] as List<SaldoInicialCuenta>);
      }
    });
  }

  @override
  void dispose() {
    _monto.dispose();
    _nota.dispose();
    super.dispose();
  }

  Color get _verde => widget.movil ? _K.mVerde : _K.verde;
  Color get _gris => widget.movil ? _K.mGris : _K.gris;
  Color get _borde => widget.movil ? _K.mBorde : const Color(0xFFC6C6CD);

  Future<void> _elegirDia() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _fecha,
      firstDate: DateTime(widget.hoy.year - 3),
      lastDate: widget.hoy,
      locale: const Locale('es', 'CO'),
    );
    if (d != null && mounted) setState(() => _fecha = _soloDia(d));
  }

  /// Lo que debería haber hoy con este saldo, si se puede saber sin ir al
  /// servidor.
  double? get _vistaPrevia {
    final m = _leerPesos(_monto.text);
    if (m == null) return null;
    final movs = widget.movs;
    if (movs != null) {
      return deberiaConSaldo(dia: _fecha, monto: m, desdePeriodo: widget.desdePeriodo, movs: movs);
    }
    if (_fecha == _soloDia(widget.desdePeriodo)) return m + widget.cuenta.entro - widget.cuenta.salio;
    return null;
  }

  Future<void> _guardar() async {
    final m = _leerPesos(_monto.text);
    if (m == null) {
      setState(() => _error = 'Escribe cuánto tenía la cuenta.');
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    final r = await widget.service.ponerSaldo(widget.cuenta.id,
        fecha: _iso(_fecha), monto: m, nota: _nota.text.trim());
    if (!mounted) return;
    if (r['success'] == true) {
      widget.onListo(true);
    } else {
      setState(() {
        _guardando = false;
        _error = (r['error'] ?? 'No se pudo guardar el saldo').toString();
      });
    }
  }

  InputDecoration _deco({String? hint, String? prefijo}) => InputDecoration(
        hintText: hint,
        prefixText: prefijo,
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: _borde, width: 1.2)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: _verde, width: 1.6)),
      );

  Widget _etiqueta(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t, style: _f(size: 13, w: FontWeight.w700)),
      );

  Widget _ayuda(String t) => Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Text(t, style: _f(size: 12, color: _gris)),
      );

  @override
  Widget build(BuildContext context) {
    final vista = _vistaPrevia;
    final hoy = widget.hoy;
    final diaTexto = _fecha == hoy ? 'Hoy, ${_fecha.day} ${_meses[_fecha.month]} ${_fecha.year}'
        : '${_fecha.day} ${_meses[_fecha.month]} ${_fecha.year}';
    final anteriores = _historial ?? const <SaldoInicialCuenta>[];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Saldo inicial · ${widget.cuenta.nombre}', style: _f(size: 17, w: FontWeight.w800)),
            const SizedBox(height: 3),
            Text('Lo que tenía la cuenta un día, según el banco. Desde ahí se calcula cuánto debería haber.',
                style: _f(size: 13, color: _gris)),
          ])),
          IconButton(
            tooltip: 'Cerrar',
            onPressed: _guardando ? null : () => widget.onListo(false),
            icon: Icon(Icons.close_rounded, color: _gris),
          ),
        ]),
        const SizedBox(height: 16),
        _etiqueta('Día'),
        InkWell(
          onTap: _guardando ? null : _elegirDia,
          borderRadius: BorderRadius.circular(10),
          child: InputDecorator(
            decoration: _deco(),
            child: Row(children: [
              Expanded(child: Text(diaTexto, style: _f(size: 14))),
              Icon(Icons.calendar_today_rounded, size: 16, color: _gris),
            ]),
          ),
        ),
        _ayuda('El saldo es al empezar ese día. Lo que entró y salió desde ahí se suma y se resta.'),
        const SizedBox(height: 14),
        _etiqueta('¿Cuánto tenía?'),
        TextField(
          controller: _monto,
          autofocus: !widget.movil,
          keyboardType: TextInputType.number,
          inputFormatters: [_MilesFormatter()],
          onChanged: (_) => setState(() => _error = null),
          style: _f(size: 16, w: FontWeight.w700),
          decoration: _deco(hint: '0', prefijo: '\$ '),
        ),
        _ayuda('Míralo en la app o en el extracto del banco de ese día.'),
        const SizedBox(height: 14),
        _etiqueta('Nota (opcional)'),
        TextField(
          controller: _nota,
          maxLength: 200,
          style: _f(size: 14),
          decoration: _deco(hint: 'Ej: extracto de noviembre').copyWith(counterText: ''),
        ),
        const SizedBox(height: 12),
        if (_leerPesos(_monto.text) != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: widget.movil ? _K.mVerde50 : _K.verde50,
                borderRadius: BorderRadius.circular(10)),
            child: vista == null
                ? Text('Al guardar se calcula cuánto debería haber hoy, con lo que entró y salió desde el ${_dia(_fecha)}.',
                    style: _f(size: 12.5, color: _K.tinta))
                : Text.rich(TextSpan(children: [
                    TextSpan(text: 'Con este saldo, hoy debería haber ', style: _f(size: 12.5)),
                    TextSpan(text: plataCuenta(vista), style: _f(size: 12.5, w: FontWeight.w800)),
                    TextSpan(text: '.', style: _f(size: 12.5)),
                  ])),
          ),
        const SizedBox(height: 10),
        Text('Se puede cambiar después (por ejemplo, cada mes con el extracto). Queda guardado quién lo puso y '
            'cuándo, y el anterior no se borra.', style: _f(size: 12, color: _gris)),
        if (anteriores.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('Saldos que se han puesto', style: _f(size: 12.5, w: FontWeight.w700, color: _gris)),
          const SizedBox(height: 4),
          for (final s in anteriores.take(5))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                SizedBox(width: 92, child: Text('${_dia(s.fecha)} ${s.fecha.year}', style: _f(size: 12.5))),
                Text(plataCuenta(s.monto), style: _f(size: 12.5, w: FontWeight.w700)),
                const SizedBox(width: 8),
                Expanded(child: Text(
                    [if (s.creadoPor.isNotEmpty) s.creadoPor, if (s.nota.isNotEmpty) s.nota].join(' · '),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: _f(size: 12, color: _gris))),
              ]),
            ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: _f(size: 13, w: FontWeight.w600, color: _K.rojo)),
        ],
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton(
            onPressed: _guardando ? null : () => widget.onListo(false),
            child: Text('Cancelar', style: _f(size: 14, w: FontWeight.w600, color: _K.tinta)),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: _guardando ? null : _guardar,
            style: FilledButton.styleFrom(
              backgroundColor: _verde,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: _guardando
                ? const SizedBox(width: 16, height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text('Guardar saldo', style: _f(size: 14, w: FontWeight.w700, color: Colors.white)),
          ),
        ]),
      ]),
    );
  }
}
