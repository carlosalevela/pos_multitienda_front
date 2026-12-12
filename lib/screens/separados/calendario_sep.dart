// lib/screens/separados/calendario_sep.dart
//
// Calendario pequeño y verde de toda la app. Dos modos:
//  · futuro (fecha límite de un separado): pinta de hoy a la fecha elegida,
//    dice cuántos días son y no deja días pasados.
//  · pasado (buscar ventas de otro día): no deja días que no han llegado,
//    trae atajos Hoy / Ayer / Hace una semana y dice hace cuánto fue.
// Se elige con un clic (sin «Confirmar» ni «Aceptar»).

import 'package:flutter/material.dart';

import '../clientes/widgets/clientes_movil.dart' show cf;
import '../compras/pc/estilo_pc.dart' show EP;
import 'movil/separados_reglas.dart' show fechaLarga, soloDia;

const _mesesCal = ['', 'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto',
  'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'];

enum ModoCal { futuro, pasado }

/// «hace 7 días», «ayer», «hoy».
String haceCuantosDias(DateTime fecha, DateTime hoy) {
  final n = soloDia(hoy).difference(soloDia(fecha)).inDays;
  if (n == 0) return 'hoy';
  if (n == 1) return 'ayer';
  return 'hace $n días';
}

const _diasCortos = ['', 'Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
const _mesesCortos = ['', 'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

/// Para el chip del día elegido: «Hoy», «Ayer» o «Vie 4 dic».
String diaCorto(DateTime f, DateTime hoy) {
  final n = soloDia(hoy).difference(soloDia(f)).inDays;
  if (n == 0) return 'Hoy';
  if (n == 1) return 'Ayer';
  final anio = f.year == hoy.year ? '' : ' ${f.year}';
  return '${_diasCortos[f.weekday]} ${f.day} ${_mesesCortos[f.month]}$anio';
}

/// «en 7 días», «mañana», «hoy».
String enCuantosDias(DateTime fecha, DateTime hoy) {
  final n = soloDia(fecha).difference(soloDia(hoy)).inDays;
  if (n == 0) return 'hoy';
  if (n == 1) return 'mañana';
  return 'en $n días';
}

/// Abre el calendario. Con [ancla] (el rectángulo del botón en pantalla) sale
/// pegado a él; sin ancla, en el centro.
Future<DateTime?> elegirFechaSep(BuildContext context,
    {required DateTime hoy, DateTime? inicial, Rect? ancla, int maxDias = 365, ModoCal modo = ModoCal.futuro}) {
  final cal = CalendarioSep(hoy: hoy, inicial: inicial, maxDias: maxDias, modo: modo,
      onElegir: (f) => Navigator.of(context).pop(f));
  return showDialog<DateTime>(
    context: context,
    barrierColor: ancla == null ? const Color(0x6B061E14) : Colors.transparent,
    builder: (ctx) {
      final tarjeta = Material(
        type: MaterialType.transparency,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          decoration: BoxDecoration(
            color: EP.blanco,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: EP.borde),
            boxShadow: const [BoxShadow(color: Color(0x29061E14), blurRadius: 28, offset: Offset(0, 10))],
          ),
          child: cal,
        ),
      );
      if (ancla == null) return Center(child: tarjeta);
      final ancho = CalendarioSep.ancho + 32, alto = modo == ModoCal.pasado ? 470.0 : 420.0;
      final pantalla = MediaQuery.sizeOf(ctx);
      final izq = ancla.left.clamp(12.0, (pantalla.width - ancho - 12).clamp(12.0, double.infinity));
      final abajo = ancla.bottom + 6;
      final arriba = abajo + alto > pantalla.height - 12 ? (ancla.top - alto - 6).clamp(12.0, double.infinity) : abajo;
      return Stack(children: [
        Positioned(left: izq, top: arriba, child: tarjeta),
      ]);
    },
  );
}

class CalendarioSep extends StatefulWidget {
  static const ancho = 296.0;
  final DateTime hoy;
  final DateTime? inicial;
  final int maxDias;
  final ModoCal modo;
  final ValueChanged<DateTime> onElegir;
  const CalendarioSep({super.key, required this.hoy, this.inicial, this.maxDias = 365,
      this.modo = ModoCal.futuro, required this.onElegir});

  @override
  State<CalendarioSep> createState() => _CalendarioSepState();
}

class _CalendarioSepState extends State<CalendarioSep> {
  late final DateTime _hoy = soloDia(widget.hoy);
  bool get _pasado => widget.modo == ModoCal.pasado;
  // Días que se pueden elegir: [_min, _max].
  late final DateTime _min = _pasado ? _hoy.subtract(Duration(days: widget.maxDias)) : _hoy;
  late final DateTime _max = _pasado ? _hoy : _hoy.add(Duration(days: widget.maxDias));
  late DateTime? _sel = widget.inicial == null ? null : soloDia(widget.inicial!);
  late DateTime _mes = DateTime((_sel ?? _hoy).year, (_sel ?? _hoy).month);
  DateTime? _encima;

  bool get _puedeAtras => _mes.isAfter(DateTime(_min.year, _min.month));

  void _elegir(DateTime f) {
    setState(() => _sel = f);
    widget.onElegir(f);
  }
  bool get _puedeAdelante => DateTime(_mes.year, _mes.month + 1).isBefore(DateTime(_max.year, _max.month + 1));

  @override
  Widget build(BuildContext context) {
    final muestra = _encima ?? _sel;
    final primero = DateTime(_mes.year, _mes.month);
    final vacios = primero.weekday - 1; // lunes primero
    final diasMes = DateTime(_mes.year, _mes.month + 1, 0).day;
    return SizedBox(
      width: CalendarioSep.ancho,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_pasado) ...[
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final (t, d) in [('Hoy', 0), ('Ayer', 1), ('Hace una semana', 7)])
              _atajo(t, _hoy.subtract(Duration(days: d))),
          ]),
          const SizedBox(height: 12),
        ],
        Row(children: [
          _flecha(Icons.chevron_left_rounded, 'cal_atras',
              _puedeAtras ? () => setState(() => _mes = DateTime(_mes.year, _mes.month - 1)) : null),
          Expanded(child: Text('${_mesesCal[_mes.month]} ${_mes.year}', key: const Key('cal_mes'),
              textAlign: TextAlign.center, style: cf(size: 14, w: FontWeight.w800))),
          _flecha(Icons.chevron_right_rounded, 'cal_adelante',
              _puedeAdelante ? () => setState(() => _mes = DateTime(_mes.year, _mes.month + 1)) : null),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          for (final d in ['L', 'M', 'X', 'J', 'V', 'S', 'D'])
            Expanded(child: Text(d, textAlign: TextAlign.center, style: cf(size: 11, w: FontWeight.w800, color: EP.gris3))),
        ]),
        const SizedBox(height: 4),
        MouseRegion(
          onExit: (_) => setState(() => _encima = null),
          child: GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 3,
            childAspectRatio: 1.12,
            children: [
              for (var i = 0; i < vacios; i++) const SizedBox(),
              for (var d = 1; d <= diasMes; d++) _dia(DateTime(_mes.year, _mes.month, d), muestra),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          key: const Key('cal_resumen'),
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
          decoration: BoxDecoration(color: muestra == null ? EP.grisFondo : EP.verdeFondo, borderRadius: BorderRadius.circular(10)),
          child: muestra == null
              ? Text(_pasado ? 'Toca el día de la venta.' : 'Toca el día en que vence.', style: cf(size: 12.5, color: EP.gris))
              : Text.rich(TextSpan(style: cf(size: 12.5, color: EP.verde, h: 1.4), children: [
                  TextSpan(text: _pasado ? 'Ventas del ' : 'Vence el '),
                  TextSpan(text: fechaLarga(muestra), style: cf(size: 12.5, w: FontWeight.w800, color: EP.verde)),
                  TextSpan(text: ' · ${_pasado ? haceCuantosDias(muestra, _hoy) : enCuantosDias(muestra, _hoy)}'),
                ])),
        ),
      ]),
    );
  }

  Widget _atajo(String t, DateTime f) {
    final on = _sel == f;
    return InkWell(
      key: Key('cal_atajo_${t.toLowerCase().replaceAll(' ', '_')}'),
      borderRadius: BorderRadius.circular(999),
      onTap: () => _elegir(f),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: on ? EP.verde : EP.blanco,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: on ? EP.verde : EP.borde, width: 1.5),
        ),
        child: Text(t, style: cf(size: 12, w: FontWeight.w700, color: on ? Colors.white : EP.gris)),
      ),
    );
  }

  Widget _flecha(IconData i, String key, VoidCallback? f) => SizedBox(
        width: 30, height: 30,
        child: IconButton(
          key: Key(key),
          padding: EdgeInsets.zero,
          onPressed: f,
          style: IconButton.styleFrom(backgroundColor: EP.grisFondo,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
          icon: Icon(i, size: 18, color: f == null ? EP.borde : EP.gris),
        ),
      );

  Widget _dia(DateTime f, DateTime? muestra) {
    final bloqueado = f.isBefore(_min) || f.isAfter(_max);
    final esHoy = f == _hoy;
    final elegido = muestra != null && f == muestra;
    final enRango = !_pasado && muestra != null && f.isAfter(_hoy) && f.isBefore(muestra);
    final fondo = elegido ? EP.verde : enRango ? EP.verdeFondo : Colors.transparent;
    final tinta = bloqueado ? EP.borde : elegido ? Colors.white : (enRango || esHoy) ? EP.verde : EP.tinta;
    return MouseRegion(
      cursor: bloqueado ? SystemMouseCursors.basic : SystemMouseCursors.click,
      onEnter: bloqueado ? null : (_) => setState(() => _encima = f),
      child: GestureDetector(
        key: Key('cal_dia_${f.month}_${f.day}'),
        onTap: bloqueado ? null : () => _elegir(f),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: fondo,
            borderRadius: BorderRadius.circular(enRango ? 0 : 8),
            border: esHoy && !elegido ? Border.all(color: EP.verde, width: 1.5) : null,
          ),
          child: Text('${f.day}', style: cf(size: 13, w: elegido || esHoy ? FontWeight.w800 : FontWeight.w600, color: tinta)),
        ),
      ),
    );
  }
}
