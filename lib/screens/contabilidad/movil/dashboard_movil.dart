// Dashboard de contabilidad en el celular: maneja el período, la fecha y la
// carga. Día, mes y año usan el panel nuevo (una sola consulta); semana y
// rango siguen con la vista de rango de siempre.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../models/panel_contabilidad.dart';
import '../../../providers/contabilidad_provider.dart';
import '../../../theme/app_colors.dart';
import '../../../utils/range_picker.dart';
import '../../clientes/widgets/clientes_movil.dart' show CM;
import '../tabs/tab_rango.dart';
import 'panel_movil.dart';

class DashboardMovil extends StatefulWidget {
  final ContabilidadProvider cont;
  final NumberFormat fmt;
  final int? tiendaId;
  /// Para pruebas: "hoy" fijo.
  final DateTime? hoy;

  const DashboardMovil({super.key, required this.cont, required this.fmt, required this.tiendaId, this.hoy});

  @override
  State<DashboardMovil> createState() => _DashboardMovilState();
}

class _DashboardMovilState extends State<DashboardMovil> {
  VistaMovil _vista = VistaMovil.dia;
  late DateTime _fecha;
  late DateTime _rangoIni, _rangoFin;

  DateTime get _hoy {
    final h = widget.hoy ?? DateTime.now();
    return DateTime(h.year, h.month, h.day);
  }

  @override
  void initState() {
    super.initState();
    _fecha = _hoy;
    _rangoIni = _hoy.subtract(Duration(days: _hoy.weekday - 1));
    _rangoFin = _hoy;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _cargar();
    });
  }

  @override
  void didUpdateWidget(DashboardMovil old) {
    super.didUpdateWidget(old);
    // Otra tienda: se recarga con el mismo período y la misma fecha.
    if (old.tiendaId != widget.tiendaId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _cargar();
      });
    }
  }

  TipoPanel? get _tipo => switch (_vista) {
        VistaMovil.dia => TipoPanel.dia,
        VistaMovil.mes => TipoPanel.mes,
        VistaMovil.anio => TipoPanel.anio,
        _ => null,
      };

  Future<void> _cargar() async {
    final t = _tipo;
    if (t == null) return;   // semana y rango: TabRango carga sola
    await widget.cont.cargarPanel(tipo: t, fecha: _fecha, tiendaId: widget.tiendaId);
  }

  void _ir(VistaMovil v, DateTime f) {
    setState(() { _vista = v; _fecha = f; });
    _cargar();
  }

  Future<void> _elegirVista(VistaMovil v) async {
    if (v == VistaMovil.semana) {
      setState(() {
        _vista = v;
        _rangoIni = _hoy.subtract(Duration(days: _hoy.weekday - 1));
        _rangoFin = _hoy;
      });
      return;
    }
    if (v == VistaMovil.rango) {
      final r = await showDateRangePicker(
        context: context,
        initialDateRange: DateTimeRange(start: _rangoIni, end: _rangoFin),
        firstDate: DateTime(_hoy.year - 2),
        lastDate: _hoy,
        locale: const Locale('es', 'CO'),
        builder: (ctx, child) => rangePickerDialog(ctx, child!),
      );
      if (r == null || !mounted) return;
      setState(() { _vista = v; _rangoIni = r.start; _rangoFin = r.end; });
      return;
    }
    // Al pasar de un período a otro se queda en la fecha que se estaba viendo.
    _ir(v, _fecha.isAfter(_hoy) ? _hoy : _fecha);
  }

  DateTime _mover(int paso) => switch (_vista) {
        VistaMovil.mes => DateTime(_fecha.year, _fecha.month + paso, 1),
        VistaMovil.anio => DateTime(_fecha.year + paso, 1, 1),
        _ => DateTime(_fecha.year, _fecha.month, _fecha.day + paso),
      };

  bool get _puedeSiguiente => !_mover(1).isAfter(_hoy);

  Future<void> _elegirDia() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _fecha.isAfter(_hoy) ? _hoy : _fecha,
      firstDate: DateTime(_hoy.year - 2),
      lastDate: _hoy,
      locale: const Locale('es', 'CO'),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(colorScheme: const ColorScheme.light(
            primary: AppColors.secondary, onPrimary: Colors.white)),
        child: child!,
      ),
    );
    if (d != null && mounted) _ir(VistaMovil.dia, d);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.cont;
    final tipo = _tipo;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      EncabezadoPanelMovil(
        vista: _vista,
        titulo: tituloPeriodo(_vista, _fecha, _hoy),
        puedeSiguiente: _puedeSiguiente,
        onVista: _elegirVista,
        onAnterior: () => _ir(_vista, _mover(-1)),
        onSiguiente: () => _ir(_vista, _mover(1)),
        onTocarFecha: _vista == VistaMovil.dia ? _elegirDia : null,
      ),
      Container(height: 1, color: CM.borde),
      Expanded(
        child: tipo == null
            ? Padding(
                padding: const EdgeInsets.all(12),
                child: TabRango(cont: c, fmt: widget.fmt, tiendaId: widget.tiendaId,
                    fechaIni: _rangoIni, fechaFin: _rangoFin),
              )
            : ColoredBox(
                color: CM.fondo,
                child: RefreshIndicator(
                  color: CM.verde,
                  onRefresh: _cargar,
                  child: PanelMovil(
                    // Solo se muestra si es del período pedido (por si llega tarde).
                    panel: c.panel?.tipo == tipo ? c.panel : null,
                    cargando: c.cargandoPanel,
                    error: c.errorPanel,
                    onReintentar: _cargar,
                    onAbrirDia: (d) => _ir(VistaMovil.dia, d),
                    onAbrirMes: (m) => _ir(VistaMovil.mes, DateTime(_fecha.year, m, 1)),
                  ),
                ),
              ),
      ),
    ]);
  }
}
