// Contabilidad › Ventas en el celular: maneja las dos partes (Ventas del día
// y Vendedores), la fecha o el período, la carga y anular.
// Cada carga lleva un turno: si se cambia de tienda o de fecha mientras
// carga, la respuesta vieja se descarta.

import 'package:flutter/material.dart';

import '../../../core/api_client.dart';
import '../../../services/venta_service.dart';
import '../../../theme/app_colors.dart';
import '../../../utils/range_picker.dart';
import '../../clientes/widgets/clientes_movil.dart' show CM, cf;
import 'comun_movil.dart' show alAparecer;
import 'vendedores_movil.dart';
import 'ventas_movil.dart';

enum PeriodoVendedores { semana, mes, rango }

const _meses = ['', 'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio',
  'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
const _dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String _corta(DateTime d) => '${d.day} ${_meses[d.month].substring(0, 3)}';

class VentasContaMovil extends StatefulWidget {
  final int? tiendaId;
  final bool puedeAnular;
  /// Vendedores es solo para administrador y supervisor.
  final bool conVendedores;
  /// Para pruebas: "hoy" fijo.
  final DateTime? hoy;
  const VentasContaMovil({super.key, required this.tiendaId, required this.puedeAnular,
      this.conVendedores = true, this.hoy});

  @override
  State<VentasContaMovil> createState() => _VentasContaMovilState();
}

class _VentasContaMovilState extends State<VentasContaMovil> {
  final _servicio = VentaService();
  int _parte = 0;   // 0 = ventas, 1 = vendedores

  // Ventas del día
  late DateTime _dia;
  List<Map<String, dynamic>> _ventas = [];
  bool _cargandoV = false, _errorV = false;
  int _turnoV = 0;
  FiltroVenta _filtro = FiltroVenta.todas;
  String _busqueda = '';

  // Vendedores
  PeriodoVendedores _periodo = PeriodoVendedores.mes;
  late DateTime _desde, _hasta;
  List<Map<String, dynamic>> _empleados = [];
  bool _cargandoE = false, _errorE = false;
  int _turnoE = 0;
  bool _vendedoresCargados = false;

  DateTime get _hoy {
    final h = widget.hoy ?? DateTime.now();
    return DateTime(h.year, h.month, h.day);
  }

  @override
  void initState() {
    super.initState();
    _dia = _hoy;
    _desde = DateTime(_hoy.year, _hoy.month, 1);
    _hasta = _hoy;
    alAparecer(this, _cargarVentas);
  }

  @override
  void didUpdateWidget(VentasContaMovil old) {
    super.didUpdateWidget(old);
    if (old.tiendaId != widget.tiendaId) {
      alAparecer(this, () {
        _filtro = FiltroVenta.todas;
        _cargarVentas();
        _vendedoresCargados = false;
        if (_parte == 1) _cargarVendedores();
      });
    }
  }

  // ── Carga ──

  Future<void> _cargarVentas() async {
    final t = ++_turnoV;
    setState(() { _cargandoV = true; _errorV = false; _ventas = []; });
    try {
      final vs = await _servicio.listarVentas(tiendaId: widget.tiendaId, fecha: _iso(_dia), lanzarError: true);
      if (!mounted || t != _turnoV) return;
      setState(() { _ventas = vs; _cargandoV = false; });
    } catch (_) {
      if (!mounted || t != _turnoV) return;
      setState(() { _errorV = true; _cargandoV = false; });
    }
  }

  Future<void> _cargarVendedores() async {
    final t = ++_turnoE;
    _vendedoresCargados = true;
    setState(() { _cargandoE = true; _errorE = false; _empleados = []; });
    try {
      final r = await ApiClient.instance.get('/contabilidad/reportes/ventas-por-empleado/', queryParameters: {
        'fecha_ini': _iso(_desde),
        'fecha_fin': _iso(_hasta),
        if (widget.tiendaId != null) 'tienda_id': '${widget.tiendaId}',
      });
      if (!mounted || t != _turnoE) return;
      final es = ((r.data as Map)['empleados'] as List? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map)).toList();
      setState(() { _empleados = es; _cargandoE = false; });
    } catch (_) {
      if (!mounted || t != _turnoE) return;
      setState(() { _errorE = true; _cargandoE = false; });
    }
  }

  // ── Ventas: fecha ──

  void _irDia(DateTime d) {
    setState(() => _dia = d);
    _cargarVentas();
  }

  Future<void> _elegirDia() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _dia,
      firstDate: DateTime(_hoy.year - 3),
      lastDate: _hoy,
      locale: const Locale('es', 'CO'),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(colorScheme: const ColorScheme.light(
            primary: AppColors.secondary, onPrimary: Colors.white)),
        child: child!,
      ),
    );
    if (d != null && mounted) _irDia(d);
  }

  String get _tituloDia {
    final esHoy = _dia == _hoy;
    final t = '${_dias[_dia.weekday - 1]} ${_dia.day} de ${_meses[_dia.month]}';
    return esHoy ? 'Hoy · $t' : t[0].toUpperCase() + t.substring(1);
  }

  // ── Vendedores: período ──

  void _ponerPeriodo(PeriodoVendedores p, DateTime ref) {
    final DateTime d, h;
    switch (p) {
      case PeriodoVendedores.semana:
        d = DateTime(ref.year, ref.month, ref.day - (ref.weekday - 1));
        h = DateTime(d.year, d.month, d.day + 6);
      case PeriodoVendedores.mes:
        d = DateTime(ref.year, ref.month, 1);
        h = DateTime(ref.year, ref.month + 1, 0);
      case PeriodoVendedores.rango:
        d = _desde;
        h = _hasta;
    }
    setState(() { _periodo = p; _desde = d; _hasta = h.isAfter(_hoy) ? _hoy : h; });
    _cargarVendedores();
  }

  void _pasoPeriodo(int paso) {
    switch (_periodo) {
      case PeriodoVendedores.semana:
        _ponerPeriodo(_periodo, DateTime(_desde.year, _desde.month, _desde.day + 7 * paso));
      case PeriodoVendedores.mes:
        _ponerPeriodo(_periodo, DateTime(_desde.year, _desde.month + paso, 1));
      case PeriodoVendedores.rango:
        final n = _hasta.difference(_desde).inDays + 1;
        final d = DateTime(_desde.year, _desde.month, _desde.day + n * paso);
        final h = DateTime(d.year, d.month, d.day + n - 1);
        setState(() { _desde = d; _hasta = h.isAfter(_hoy) ? _hoy : h; });
        _cargarVendedores();
    }
  }

  bool get _puedeSiguientePeriodo => switch (_periodo) {
        PeriodoVendedores.semana => !DateTime(_desde.year, _desde.month, _desde.day + 7).isAfter(_hoy),
        PeriodoVendedores.mes => !DateTime(_desde.year, _desde.month + 1, 1).isAfter(_hoy),
        PeriodoVendedores.rango => !DateTime(_desde.year, _desde.month,
            _desde.day + _hasta.difference(_desde).inDays + 1).isAfter(_hoy),
      };

  Future<void> _elegirRango() async {
    final r = await showDateRangePicker(
      context: context,
      initialDateRange: DateTimeRange(start: _desde, end: _hasta),
      firstDate: DateTime(_hoy.year - 3),
      lastDate: _hoy,
      locale: const Locale('es', 'CO'),
      builder: (ctx, child) => rangePickerDialog(ctx, child!),
    );
    if (r == null || !mounted) return;
    setState(() { _periodo = PeriodoVendedores.rango; _desde = r.start; _hasta = r.end; });
    _cargarVendedores();
  }

  String get _tituloPeriodo => switch (_periodo) {
        PeriodoVendedores.mes => '${_meses[_desde.month][0].toUpperCase()}${_meses[_desde.month].substring(1)} ${_desde.year}',
        _ => '${_corta(_desde)} – ${_corta(_hasta)}',
      };

  // ── Detalle y anular ──

  Future<void> _abrir(Map<String, dynamic> v) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) {
        var anulando = false;
        return StatefulBuilder(builder: (ctx, set) => ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .88),
          child: SafeArea(child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(child: Container(width: 40, height: 4, margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(2)))),
              DetalleVentaMovil(
                venta: v,
                puedeAnular: widget.puedeAnular,
                anulando: anulando,
                onAnular: () async {
                  final ok = await _confirmarAnular(ctx, v);
                  if (!ok) return;
                  set(() => anulando = true);
                  final r = await _servicio.anularVenta(v['id'] as int);
                  if (!mounted) return;
                  set(() => anulando = false);
                  final m = ScaffoldMessenger.of(context);
                  if (r['success'] == true) {
                    if (ctx.mounted) Navigator.of(ctx).pop();
                    m.showSnackBar(SnackBar(backgroundColor: CM.verde,
                        content: Text('Venta ${v['numero_factura']} anulada. El stock volvió al inventario.')));
                    _cargarVentas();
                  } else {
                    m.showSnackBar(SnackBar(backgroundColor: CM.rojo,
                        content: Text('${r['error'] ?? 'No se pudo anular'}')));
                  }
                },
              ),
            ]),
          )),
        ));
      },
    );
  }

  Future<bool> _confirmarAnular(BuildContext ctx, Map<String, dynamic> v) async =>
      await showDialog<bool>(
        context: ctx,
        builder: (d) => AlertDialog(
          title: Text('¿Anular ${v['numero_factura']}?', style: cf(size: 16, w: FontWeight.w800)),
          content: Text('Los productos vuelven al inventario y la venta deja de contar. No se puede deshacer.',
              style: cf(size: 13, color: CM.gris, h: 1.4)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('No')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: CM.rojo),
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Sí, anular'),
            ),
          ],
        ),
      ) ??
      false;

  // ── Pantalla ──

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.conVendedores) Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
        child: _segmento(['Ventas', 'Vendedores'], _parte, (i) {
          setState(() => _parte = i);
          if (i == 1 && !_vendedoresCargados) _cargarVendedores();
        }),
      ),
      if (_parte == 0)
        _encabezado(
          titulo: _tituloDia,
          puedeSiguiente: _dia.isBefore(_hoy),
          onAnterior: () => _irDia(DateTime(_dia.year, _dia.month, _dia.day - 1)),
          onSiguiente: () => _irDia(DateTime(_dia.year, _dia.month, _dia.day + 1)),
          onTocar: _elegirDia,
        )
      else ...[
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: _segmento(['Semana', 'Mes', 'Rango'], _periodo.index, (i) {
            final p = PeriodoVendedores.values[i];
            if (p == PeriodoVendedores.rango) {
              _elegirRango();
            } else {
              _ponerPeriodo(p, _hasta);
            }
          }, suave: true),
        ),
        _encabezado(
          titulo: _tituloPeriodo,
          puedeSiguiente: _puedeSiguientePeriodo,
          onAnterior: () => _pasoPeriodo(-1),
          onSiguiente: () => _pasoPeriodo(1),
          onTocar: _periodo == PeriodoVendedores.rango ? _elegirRango : null,
        ),
      ],
      Container(height: 1, color: CM.borde),
      Expanded(
        child: ColoredBox(
          color: CM.fondo,
          child: RefreshIndicator(
            color: CM.verde,
            onRefresh: _parte == 0 ? _cargarVentas : _cargarVendedores,
            child: _parte == 0
                ? VentasMovil(
                    ventas: _ventas, cargando: _cargandoV, error: _errorV,
                    filtro: _filtro, busqueda: _busqueda,
                    onFiltro: (f) => setState(() => _filtro = f),
                    onBuscar: (q) => setState(() => _busqueda = q),
                    onAbrir: _abrir, onReintentar: _cargarVentas,
                  )
                : VendedoresMovil(empleados: _empleados, cargando: _cargandoE, error: _errorE,
                    onReintentar: _cargarVendedores),
          ),
        ),
      ),
    ]);
  }

  /// Fila de flechas y fecha.
  Widget _encabezado({required String titulo, required bool puedeSiguiente,
      required VoidCallback onAnterior, required VoidCallback onSiguiente, VoidCallback? onTocar}) =>
      _FilaFecha(titulo: titulo, puedeSiguiente: puedeSiguiente,
          onAnterior: onAnterior, onSiguiente: onSiguiente, onTocar: onTocar);

  Widget _segmento(List<String> ops, int sel, ValueChanged<int> onSel, {bool suave = false}) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: suave ? const Color(0xFFF8FAFC) : const Color(0xFFECFDF5),
            borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          for (final (i, t) in ops.indexed)
            Expanded(child: Semantics(
              button: true, selected: i == sel,
              child: GestureDetector(
                onTap: () => onSel(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: i == sel ? CM.verde : Colors.transparent,
                      borderRadius: BorderRadius.circular(9)),
                  child: Text(t, style: cf(size: 12, w: FontWeight.w700,
                      color: i == sel ? Colors.white : CM.verdeOs)),
                ),
              ),
            )),
        ]),
      );
}

class _FilaFecha extends StatelessWidget {
  final String titulo;
  final bool puedeSiguiente;
  final VoidCallback onAnterior, onSiguiente;
  final VoidCallback? onTocar;
  const _FilaFecha({required this.titulo, required this.puedeSiguiente,
      required this.onAnterior, required this.onSiguiente, this.onTocar});

  @override
  Widget build(BuildContext context) {
    // Mismo estilo que la fila de fecha del Dashboard.
    Widget flecha(IconData i, String tip, VoidCallback? f) => Semantics(
          button: true, label: tip,
          child: InkWell(
            onTap: f,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 36, height: 36,
              decoration: BoxDecoration(border: Border.all(color: CM.borde),
                  borderRadius: BorderRadius.circular(10), color: Colors.white),
              child: Icon(i, size: 20, color: f == null ? CM.borde2 : CM.verdeOs),
            ),
          ),
        );
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Row(children: [
        flecha(Icons.chevron_left_rounded, 'Anterior', onAnterior),
        Expanded(child: InkWell(
          onTap: onTocar,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(child: Text(titulo, overflow: TextOverflow.ellipsis,
                  style: cf(size: 13.5, w: FontWeight.w800, color: CM.oscuro))),
              if (onTocar != null) ...[
                const SizedBox(width: 4),
                const Icon(Icons.calendar_today_rounded, size: 13, color: CM.verdeOs),
              ],
            ]),
          ),
        )),
        flecha(Icons.chevron_right_rounded, 'Siguiente', puedeSiguiente ? onSiguiente : null),
      ]),
    );
  }
}
