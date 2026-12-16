// «¿Qué día quieres ver?»: atajos a la izquierda y el mes en cuadrícula,
// con lo vendido en cada día y un punto naranja si el cierre no cuadró.

import 'package:flutter/material.dart';

import '../../../widgets/tablero_pc.dart';
import 'comun_reportes_pc.dart';

typedef DiaVentas = ({double total, int cantidad, double descuadre});
typedef CargarMes = Future<Map<String, DiaVentas>> Function(DateTime mes);

String claveDia(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

Future<DateTime?> elegirFechaPc(BuildContext context,
    {required DateTime inicial, required CargarMes cargarMes, DateTime? hoy}) {
  return showDialog<DateTime>(
    context: context,
    barrierColor: const Color(0x8C0F1A14),
    builder: (_) => ElegirFechaPc(inicial: inicial, cargarMes: cargarMes, hoy: hoy),
  );
}

class ElegirFechaPc extends StatefulWidget {
  final DateTime inicial;
  final CargarMes cargarMes;
  final DateTime? hoy;
  const ElegirFechaPc({super.key, required this.inicial, required this.cargarMes, this.hoy});

  @override
  State<ElegirFechaPc> createState() => _ElegirFechaPcState();
}

class _ElegirFechaPcState extends State<ElegirFechaPc> {
  late DateTime _sel;
  late DateTime _mes;
  final Map<String, Map<String, DiaVentas>> _datos = {};
  bool _cargando = false;

  DateTime get _hoy {
    final h = widget.hoy ?? DateTime.now();
    return DateTime(h.year, h.month, h.day);
  }

  String _claveMes(DateTime m) => '${m.year}-${m.month}';

  @override
  void initState() {
    super.initState();
    _sel = DateTime(widget.inicial.year, widget.inicial.month, widget.inicial.day);
    _mes = DateTime(_sel.year, _sel.month);
    _cargar(_mes);
  }

  Future<void> _cargar(DateTime mes) async {
    if (_datos.containsKey(_claveMes(mes))) return;
    setState(() => _cargando = true);
    final r = await widget.cargarMes(mes);
    if (!mounted) return;
    setState(() {
      _datos[_claveMes(mes)] = r;
      _cargando = false;
    });
  }

  DiaVentas? _dia(DateTime d) => _datos[_claveMes(DateTime(d.year, d.month))]?[claveDia(d)];

  void _irMes(int delta) {
    final m = DateTime(_mes.year, _mes.month + delta);
    if (m.isAfter(DateTime(_hoy.year, _hoy.month))) return;
    if (m.isBefore(DateTime(2024))) return;
    setState(() => _mes = m);
    _cargar(m);
  }

  void _elegir(DateTime d) {
    setState(() {
      _sel = d;
      if (d.month != _mes.month || d.year != _mes.year) _mes = DateTime(d.year, d.month);
    });
    _cargar(DateTime(d.year, d.month));
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900, maxHeight: 620),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            decoration: const BoxDecoration(color: TPc.filaSuave, border: Border(bottom: BorderSide(color: TPc.borde))),
            child: Row(children: [
              const IconoPropio('sep_tiempo', tam: 44, radio: 12, sombra: false),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('¿Qué día quieres ver?', style: fT(18, FontWeight.w800, TPc.tinta)),
                  Text('Elige un atajo o toca un día del calendario', style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
                ]),
              ),
              CerrarR(onTap: () => Navigator.pop(context)),
            ]),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 230, child: _izquierda()),
                const SizedBox(width: 18),
                Expanded(child: _calendario()),
              ]),
            ),
          ),
          _pie(),
        ]),
      ),
    );
  }

  Widget _izquierda() {
    final atajos = [
      ('Hoy', _hoy),
      ('Ayer', _hoy.subtract(const Duration(days: 1))),
      ('Antier', _hoy.subtract(const Duration(days: 2))),
      ('Hace una semana', _hoy.subtract(const Duration(days: 7))),
    ];
    final mes = _datos[_claveMes(_mes)] ?? const {};
    final vendido = mes.values.fold(0.0, (s, d) => s + d.total);
    final abiertos = mes.values.where((d) => d.cantidad > 0).length;
    final noCuadraron = mes.values.where((d) => d.descuadre.abs() >= 1).length;
    final esteMes = _mes.year == _hoy.year && _mes.month == _hoy.month;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: const Color(0xFFF7FEFA),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: TPc.borde),
        ),
        child: Column(children: [
          for (final (t, d) in atajos)
            Builder(builder: (_) {
              final on = mismoDia(d, _sel);
              return Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Material(
                  color: on ? TPc.verde : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    key: Key('fecha_atajo_$t'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _elegir(d),
                    child: SizedBox(
                      height: 38,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(children: [
                          Expanded(child: Text(t, style: fT(13.5, FontWeight.w700, on ? Colors.white : TPc.tinta))),
                          Text('${diasR[d.weekday]} ${d.day}',
                              style: fT(12, FontWeight.w600, on ? TPc.borde : TPc.tintaTenue)),
                        ]),
                      ),
                    ),
                  ),
                ),
              );
            }),
        ]),
      ),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(13), border: Border.all(color: TPc.borde)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${mesesLargos[_mes.month].toUpperCase()}${esteMes ? ' HASTA HOY' : ''}', style: fEtiqueta(TPc.tintaSuave)),
          const SizedBox(height: 10),
          _resumen('cierre_venta', TPc.fondo, 'Vendido', pesosCortos(vendido), TPc.verde),
          const SizedBox(height: 10),
          _resumen('reportes', TPc.ambarSuave, 'Días abiertos', '$abiertos', TPc.tinta),
          const SizedBox(height: 10),
          _resumen('cierre_alerta', TPc.ambarFondo, 'No cuadraron',
              noCuadraron == 0 ? 'ninguno' : '$noCuadraron ${noCuadraron == 1 ? 'día' : 'días'}',
              noCuadraron == 0 ? TPc.tinta : RC.ambarTinta),
        ]),
      ),
    ]);
  }

  Widget _resumen(String ic, Color fondo, String k, String v, Color tinta) => Row(children: [
        IconoPropio(ic, tam: 32, fondo: fondo, sombra: false, radio: 9),
        const SizedBox(width: 10),
        Expanded(child: Text(k, style: fT(12.5, FontWeight.w500, TPc.tintaSuave))),
        Text(v, style: fT(13.5, FontWeight.w800, tinta)),
      ]);

  Widget _flecha(IconData ic, VoidCallback? onTap, String clave) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: Key(clave),
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10), border: Border.all(color: TPc.borde, width: 1.5)),
            child: Icon(ic, size: 20, color: onTap == null ? TPc.tintaTenue.withValues(alpha: .4) : TPc.tinta),
          ),
        ),
      );

  Widget _calendario() {
    final primero = DateTime(_mes.year, _mes.month);
    final diasMes = DateTime(_mes.year, _mes.month + 1, 0).day;
    final vacios = primero.weekday - 1;
    final celdas = ((vacios + diasMes + 6) ~/ 7) * 7;
    final puedeSiguiente = DateTime(_mes.year, _mes.month + 1).isBefore(DateTime(_hoy.year, _hoy.month + 1));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text('${mesesLargos[_mes.month]} ${_mes.year}', style: fT(17, FontWeight.w800, TPc.tinta))),
        if (_cargando)
          const Padding(
            padding: EdgeInsets.only(right: 10),
            child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: TPc.verde)),
          ),
        _flecha(Icons.chevron_left_rounded, () => _irMes(-1), 'fecha_mes_antes'),
        const SizedBox(width: 8),
        _flecha(Icons.chevron_right_rounded, puedeSiguiente ? () => _irMes(1) : null, 'fecha_mes_despues'),
      ]),
      const SizedBox(height: 8),
      Container(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(13), border: Border.all(color: TPc.borde)),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          Container(
            color: TPc.filaSuave,
            child: Row(children: [
              for (final d in const ['LUN', 'MAR', 'MIÉ', 'JUE', 'VIE', 'SÁB', 'DOM'])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                    child: Text(d, style: fEtiqueta(TPc.tintaSuave)),
                  ),
                ),
            ]),
          ),
          Container(height: 1, color: TPc.borde),
          Container(
            color: const Color(0xFFE3F5EC),
            child: Column(children: [
              for (var f = 0; f < celdas ~/ 7; f++) ...[
                if (f > 0) const SizedBox(height: 1),
                Row(children: [
                  for (var c = 0; c < 7; c++) ...[
                    if (c > 0) const SizedBox(width: 1),
                    Expanded(child: _celda(f * 7 + c - vacios + 1, diasMes)),
                  ],
                ]),
              ],
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 8),
      Row(children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: r'$914 mil', style: fT(11.5, FontWeight.w800, TPc.verde)),
          TextSpan(text: ' = lo vendido ese día', style: fT(11.5, FontWeight.w500, TPc.tintaSuave)),
        ])),
        const SizedBox(width: 16),
        Container(width: 9, height: 9, decoration: const BoxDecoration(color: TPc.ambarVivo, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text('el cierre no cuadró', style: fT(11.5, FontWeight.w500, TPc.tintaSuave)),
      ]),
    ]);
  }

  Widget _celda(int n, int diasMes) {
    if (n < 1 || n > diasMes) return Container(height: 56, color: const Color(0xFFFAFDFB));
    final d = DateTime(_mes.year, _mes.month, n);
    final futuro = d.isAfter(_hoy);
    final sel = mismoDia(d, _sel);
    final hoy = mismoDia(d, _hoy);
    final datos = _dia(d);
    final fondo = sel ? TPc.verde : (futuro ? const Color(0xFFFAFDFB) : Colors.white);
    final tintaNum = sel ? Colors.white : (futuro ? const Color(0xFFB6C4BD) : TPc.tinta);
    Widget? abajo;
    if (!futuro) {
      if (datos != null && datos.total > 0) {
        abajo = Text(pesosCortos(datos.total),
            maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(12, FontWeight.w700, sel ? TPc.borde : TPc.verde));
      } else if (_datos.containsKey(_claveMes(_mes))) {
        abajo = Text('sin ventas', style: fT(11.5, FontWeight.w500, sel ? TPc.borde : TPc.tintaTenue));
      }
    }
    final descuadre = datos != null && datos.descuadre.abs() >= 1;
    final contenido = Container(
      height: 56,
      padding: const EdgeInsets.fromLTRB(9, 7, 9, 7),
      decoration: BoxDecoration(
        color: fondo,
        border: hoy && !sel ? Border.all(color: TPc.verdeVivo, width: 2) : null,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
        Row(children: [
          Text('$n', style: fT(14, FontWeight.w800, tintaNum)),
          if (hoy) ...[
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(color: sel ? Colors.white : TPc.verdeVivo, borderRadius: BorderRadius.circular(99)),
              child: Text('HOY', style: fT(9.5, FontWeight.w800, sel ? TPc.verde : Colors.white)),
            ),
          ],
          const Spacer(),
          if (descuadre)
            Container(
              key: Key('fecha_descuadre_$n'),
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: TPc.ambarVivo,
                shape: BoxShape.circle,
                border: Border.all(color: fondo, width: 2),
              ),
            ),
        ]),
        abajo ?? const SizedBox.shrink(),
      ]),
    );
    if (futuro) return contenido;
    return Material(
      color: fondo,
      child: InkWell(key: Key('fecha_dia_$n'), onTap: () => _elegir(d), child: contenido),
    );
  }

  Widget _pie() {
    final datos = _dia(_sel);
    final partes = <InlineSpan>[];
    if (datos == null || datos.cantidad == 0) {
      partes.add(TextSpan(
          text: _datos.containsKey(_claveMes(DateTime(_sel.year, _sel.month))) ? 'No hubo ventas ese día' : 'Cargando…',
          style: fT(12.5, FontWeight.w500, TPc.tintaSuave)));
    } else {
      partes.addAll([
        TextSpan(text: 'Vendieron ', style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
        TextSpan(text: pesosT(datos.total), style: fT(12.5, FontWeight.w800, TPc.tinta)),
        TextSpan(
            text: ' en ${datos.cantidad} ${datos.cantidad == 1 ? 'venta' : 'ventas'}',
            style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
      ]);
      if (datos.descuadre.abs() >= 1) {
        final sobran = datos.descuadre > 0;
        partes.add(TextSpan(
            text: ' · ${sobran ? 'sobran +' : 'faltan −'}${pesosT(datos.descuadre.abs())}',
            style: fT(12.5, FontWeight.w800, sobran ? RC.ambarTinta : TPc.rojo)));
      }
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
      decoration: const BoxDecoration(color: Color(0xFFF7FEFA), border: Border(top: BorderSide(color: TPc.borde))),
      child: Row(children: [
        const IconoPropio('reportes', tam: 38, fondo: TPc.ambarSuave, sombra: false, radio: 10),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Elegiste el ${diaLargo(_sel)}', key: const Key('fecha_elegida'), style: fT(14, FontWeight.w800, TPc.tinta)),
            Text.rich(TextSpan(children: partes), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
        SizedBox(
          width: 120,
          child: BotonR('Cancelar', lleno: false, alto: 42, onTap: () => Navigator.pop(context)),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 150,
          child: BotonR('Ver este día',
              alto: 42, clave: const Key('fecha_ver'), onTap: () => Navigator.pop(context, _sel)),
        ),
      ]),
    );
  }
}
