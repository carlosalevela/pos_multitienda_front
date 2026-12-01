// Dashboard de contabilidad en el celular: maneja el período, la fecha y la
// carga. Día, semana, mes, año y rango usan el mismo panel (una consulta).

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../models/panel_contabilidad.dart';
import '../../../providers/contabilidad_provider.dart';
import '../../../theme/app_colors.dart';
import '../../../utils/range_picker.dart';
import '../../clientes/widgets/clientes_movil.dart' show CM;
import 'comun_movil.dart' show alAparecer;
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
    alAparecer(this, _cargar);
  }

  @override
  void didUpdateWidget(DashboardMovil old) {
    super.didUpdateWidget(old);
    // Otra tienda: se recarga con el mismo período y la misma fecha.
    if (old.tiendaId != widget.tiendaId) {
      alAparecer(this, _cargar);
    }
  }

  TipoPanel get _tipo => switch (_vista) {
        VistaMovil.dia => TipoPanel.dia,
        VistaMovil.semana => TipoPanel.semana,
        VistaMovil.mes => TipoPanel.mes,
        VistaMovil.anio => TipoPanel.anio,
        VistaMovil.rango => TipoPanel.rango,
      };

  Future<void> _cargar() => _vista == VistaMovil.rango
      ? widget.cont.cargarPanel(tipo: TipoPanel.rango, fecha: _rangoIni, hasta: _rangoFin,
          tiendaId: widget.tiendaId)
      : widget.cont.cargarPanel(tipo: _tipo, fecha: _fecha, tiendaId: widget.tiendaId);

  void _ir(VistaMovil v, DateTime f) {
    setState(() { _vista = v; _fecha = f; });
    _cargar();
  }

  Future<void> _elegirRango() async {
    final r = await showDateRangePicker(
      context: context,
      initialDateRange: DateTimeRange(start: _rangoIni, end: _rangoFin),
      firstDate: DateTime(_hoy.year - 2),
      lastDate: _hoy,
      locale: const Locale('es', 'CO'),
      builder: (ctx, child) => rangePickerDialog(ctx, child!),
    );
    if (r == null || !mounted) return;
    setState(() { _vista = VistaMovil.rango; _rangoIni = r.start; _rangoFin = r.end; });
    _cargar();
  }

  Future<void> _elegirVista(VistaMovil v) async {
    if (v == VistaMovil.rango) return _elegirRango();
    // Al pasar de un período a otro se queda en la fecha que se estaba viendo.
    _ir(v, _fecha.isAfter(_hoy) ? _hoy : _fecha);
  }

  int get _diasRango => _rangoFin.difference(_rangoIni).inDays + 1;

  DateTime _mover(int paso) => switch (_vista) {
        VistaMovil.mes => DateTime(_fecha.year, _fecha.month + paso, 1),
        VistaMovil.anio => DateTime(_fecha.year + paso, 1, 1),
        VistaMovil.semana => DateTime(_fecha.year, _fecha.month, _fecha.day + 7 * paso - (_fecha.weekday - 1)),
        VistaMovil.rango => DateTime(_rangoIni.year, _rangoIni.month, _rangoIni.day + _diasRango * paso),
        VistaMovil.dia => DateTime(_fecha.year, _fecha.month, _fecha.day + paso),
      };

  bool get _puedeSiguiente => !_mover(1).isAfter(_hoy);

  void _paso(int p) {
    if (_vista == VistaMovil.rango) {
      final n = _diasRango;
      final ini = _mover(p);
      var fin = DateTime(ini.year, ini.month, ini.day + n - 1);
      if (fin.isAfter(_hoy)) fin = _hoy;
      setState(() { _rangoIni = ini; _rangoFin = fin; });
      _cargar();
      return;
    }
    _ir(_vista, _mover(p));
  }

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
    // En la semana, escoger cualquier día abre la semana de ese día.
    if (d != null && mounted) _ir(_vista == VistaMovil.semana ? VistaMovil.semana : VistaMovil.dia, d);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.cont;
    final tipo = _tipo;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      EncabezadoPanelMovil(
        vista: _vista,
        titulo: _vista == VistaMovil.rango
            ? tituloPeriodo(_vista, _rangoIni, _hoy, hasta: _rangoFin)
            : tituloPeriodo(_vista, _fecha, _hoy),
        puedeSiguiente: _puedeSiguiente,
        onVista: _elegirVista,
        onAnterior: () => _paso(-1),
        onSiguiente: () => _paso(1),
        onTocarFecha: switch (_vista) {
          VistaMovil.dia || VistaMovil.semana => _elegirDia,
          VistaMovil.rango => _elegirRango,
          _ => null,
        },
      ),
      Container(height: 1, color: CM.borde),
      Expanded(
        child: ColoredBox(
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
