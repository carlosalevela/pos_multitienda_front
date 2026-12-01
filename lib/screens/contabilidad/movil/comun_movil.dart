// Piezas comunes de las pestañas de Contabilidad en el celular (Finanzas,
// Productos, Clientes y Tiendas): el período con flechas, la carga con turnos
// (una respuesta vieja no pisa a la nueva) y las tarjetas.

import 'package:flutter/material.dart';

import '../../../core/api_client.dart';
import '../../../utils/range_picker.dart';
import '../../clientes/widgets/clientes_movil.dart' show CM, cf;

// ── Período ───────────────────────────────────────────────────

enum TipoPeriodo { semana, mes, anio, rango }

const _meses = ['', 'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio',
  'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];

String isoFecha(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String fechaCorta(DateTime d) => '${d.day} ${_meses[d.month].substring(0, 3)}';

class Periodo {
  final TipoPeriodo tipo;
  final DateTime desde, hasta;
  const Periodo(this.tipo, this.desde, this.hasta);

  /// El período de tipo [t] que contiene a [ref] (sin pasar de hoy).
  factory Periodo.de(TipoPeriodo t, DateTime ref, DateTime hoy, {Periodo? rango}) {
    DateTime d, h;
    switch (t) {
      case TipoPeriodo.semana:
        d = DateTime(ref.year, ref.month, ref.day - (ref.weekday - 1));
        h = DateTime(d.year, d.month, d.day + 6);
      case TipoPeriodo.mes:
        d = DateTime(ref.year, ref.month, 1);
        h = DateTime(ref.year, ref.month + 1, 0);
      case TipoPeriodo.anio:
        d = DateTime(ref.year, 1, 1);
        h = DateTime(ref.year, 12, 31);
      case TipoPeriodo.rango:
        d = rango?.desde ?? ref;
        h = rango?.hasta ?? ref;
    }
    return Periodo(t, d, h.isAfter(hoy) ? hoy : h);
  }

  int get dias => hasta.difference(desde).inDays + 1;

  /// El período anterior (paso -1) o siguiente (paso 1).
  Periodo mover(int paso, DateTime hoy) => switch (tipo) {
        TipoPeriodo.semana => Periodo.de(tipo, DateTime(desde.year, desde.month, desde.day + 7 * paso), hoy),
        TipoPeriodo.mes => Periodo.de(tipo, DateTime(desde.year, desde.month + paso, 1), hoy),
        TipoPeriodo.anio => Periodo.de(tipo, DateTime(desde.year + paso, 1, 1), hoy),
        TipoPeriodo.rango => () {
            final d = DateTime(desde.year, desde.month, desde.day + dias * paso);
            final h = DateTime(d.year, d.month, d.day + dias - 1);
            return Periodo(tipo, d, h.isAfter(hoy) ? hoy : h);
          }(),
      };

  bool puedeSiguiente(DateTime hoy) => !mover(1, hoy).desde.isAfter(hoy);

  String titulo(DateTime hoy) => switch (tipo) {
        TipoPeriodo.mes => '${_meses[desde.month][0].toUpperCase()}${_meses[desde.month].substring(1)} ${desde.year}',
        TipoPeriodo.anio => '${desde.year}',
        _ => '${fechaCorta(desde)} – ${fechaCorta(hasta)}${hasta.year != hoy.year ? ' ${hasta.year}' : ''}',
      };

  Map<String, String> get params => {'fecha_ini': isoFecha(desde), 'fecha_fin': isoFecha(hasta)};
}

DateTime hoyLocal([DateTime? h]) {
  final x = h ?? DateTime.now();
  return DateTime(x.year, x.month, x.day);
}

/// Segmento de períodos + fila con flechas y el nombre del período.
class SelectorPeriodo extends StatelessWidget {
  final Periodo periodo;
  final DateTime hoy;
  final ValueChanged<Periodo> onCambio;
  final List<TipoPeriodo> tipos;
  final Widget? arriba;   // p. ej. otro segmento encima

  const SelectorPeriodo({super.key, required this.periodo, required this.hoy, required this.onCambio,
      this.tipos = TipoPeriodo.values, this.arriba});

  static const _nombres = {
    TipoPeriodo.semana: 'Semana', TipoPeriodo.mes: 'Mes', TipoPeriodo.anio: 'Año', TipoPeriodo.rango: 'Rango',
  };

  Future<void> _rango(BuildContext context) async {
    final r = await showDateRangePicker(
      context: context,
      initialDateRange: DateTimeRange(start: periodo.desde, end: periodo.hasta),
      firstDate: DateTime(hoy.year - 3),
      lastDate: hoy,
      locale: const Locale('es', 'CO'),
      builder: (ctx, child) => rangePickerDialog(ctx, child!),
    );
    if (r != null) onCambio(Periodo(TipoPeriodo.rango, r.start, r.end));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Column(children: [
        ?arriba,
        if (arriba != null) const SizedBox(height: 7),
        segmentoMovil(
          [for (final t in tipos) _nombres[t]!],
          tipos.indexOf(periodo.tipo),
          (i) {
            final t = tipos[i];
            if (t == TipoPeriodo.rango) {
              _rango(context);
            } else {
              onCambio(Periodo.de(t, periodo.hasta, hoy));
            }
          },
          suave: arriba != null,
        ),
        const SizedBox(height: 8),
        Row(children: [
          _flecha(Icons.chevron_left_rounded, 'Anterior', () => onCambio(periodo.mover(-1, hoy))),
          Expanded(child: InkWell(
            onTap: periodo.tipo == TipoPeriodo.rango ? () => _rango(context) : null,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Flexible(child: Text(periodo.titulo(hoy), overflow: TextOverflow.ellipsis,
                    style: cf(size: 13.5, w: FontWeight.w800, color: CM.oscuro))),
                if (periodo.tipo == TipoPeriodo.rango) ...[
                  const SizedBox(width: 4),
                  const Icon(Icons.calendar_today_rounded, size: 13, color: CM.verdeOs),
                ],
              ]),
            ),
          )),
          _flecha(Icons.chevron_right_rounded, 'Siguiente',
              periodo.puedeSiguiente(hoy) ? () => onCambio(periodo.mover(1, hoy)) : null),
        ]),
      ]),
    );
  }

  Widget _flecha(IconData i, String tip, VoidCallback? f) => Semantics(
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
}

Widget segmentoMovil(List<String> ops, int sel, ValueChanged<int> onSel, {bool suave = false}) => Container(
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
                child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: cf(size: 12, w: FontWeight.w700, color: i == sel ? Colors.white : CM.verdeOs)),
              ),
            ),
          )),
      ]),
    );

// ── Carga con turnos ──────────────────────────────────────────

/// Pide varias cosas a la vez; si mientras tanto se pidió otra carga, el
/// resultado viejo se descarta. [estado] lleva cargando / error / datos.
class Cargador<T> {
  int _turno = 0;
  bool cargando = false, error = false;
  T? datos;

  Future<void> cargar(State s, Future<T> Function() pedir) async {
    final t = ++_turno;
    // ignore: invalid_use_of_protected_member
    s.setState(() { cargando = true; error = false; datos = null; });
    try {
      final r = await pedir();
      if (!s.mounted || t != _turno) return;
      // ignore: invalid_use_of_protected_member
      s.setState(() { datos = r; cargando = false; });
    } catch (e) {
      debugPrint('❌ contabilidad móvil: $e');
      if (!s.mounted || t != _turno) return;
      // ignore: invalid_use_of_protected_member
      s.setState(() { error = true; cargando = false; });
    }
  }
}

/// GET que devuelve el JSON como mapa (lanza si falla).
Future<Map<String, dynamic>> getMapa(String ruta, [Map<String, dynamic>? params]) async {
  final r = await ApiClient.instance.get(ruta, queryParameters: params);
  return Map<String, dynamic>.from(r.data as Map);
}

Future<List<dynamic>> getLista(String ruta, [Map<String, dynamic>? params]) async {
  final r = await ApiClient.instance.get(ruta, queryParameters: params);
  return r.data as List<dynamic>;
}

double numD(dynamic v) => v is num ? v.toDouble() : double.tryParse('${v ?? 0}') ?? 0.0;
int numI(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? 0}') ?? 0;

// ── Piezas de la vista ────────────────────────────────────────

Widget cajaMovil(Widget child, {EdgeInsets padding = const EdgeInsets.all(12)}) => Container(
      padding: padding,
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
          border: Border.all(color: CM.borde, width: 1.5)),
      child: child,
    );

Widget tituloCaja(String t, {String? sub}) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: Text(t, style: cf(size: 13, w: FontWeight.w800, color: CM.oscuro))),
        if (sub != null)
          Flexible(child: Text(sub, textAlign: TextAlign.right, style: cf(size: 11, w: FontWeight.w600, color: CM.gris2))),
      ]),
    );

Widget avisoMovil(String texto, {String? negrita, bool ok = false, VoidCallback? onTap}) {
  final w = Container(
    padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
    decoration: BoxDecoration(
      color: ok ? const Color(0xFFECFDF5) : const Color(0xFFFFF7ED),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: ok ? CM.borde2 : const Color(0xFFFED7AA), width: 1.5),
    ),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(ok ? Icons.check_circle_rounded : Icons.warning_amber_rounded, size: 17,
          color: ok ? CM.verdeOs : CM.ambar),
      const SizedBox(width: 8),
      Expanded(child: Text.rich(TextSpan(style: cf(size: 12.5, h: 1.35,
          color: ok ? const Color(0xFF065F46) : const Color(0xFF7C2D12)), children: [
        if (negrita != null) TextSpan(text: '$negrita ', style: cf(size: 12.5, w: FontWeight.w800, h: 1.35,
            color: ok ? const Color(0xFF065F46) : const Color(0xFF9A3412))),
        TextSpan(text: texto),
      ]))),
      if (onTap != null) const Icon(Icons.chevron_right_rounded, size: 18, color: CM.ambar),
    ]),
  );
  return onTap == null ? w : InkWell(onTap: onTap, borderRadius: BorderRadius.circular(12), child: w);
}

Widget notaMovil(String t, {Color fondo = const Color(0xFFF8FAFC), Color color = CM.gris2}) => Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(9, 7, 9, 7),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(9)),
      child: Text(t, style: cf(size: 11, color: color, h: 1.4)),
    );

/// Fila de lista: [rank] o [icono] a la izquierda, título/detalle y valor.
Widget filaMovil({String? rank, IconData? icono, Color? fondoIcono, Color? colorIcono, required String titulo,
    String? detalle, String? valor, String? sub, Color? colorValor, Color? colorSub, Widget? extra,
    Widget? cola, bool ultimo = false, VoidCallback? onTap}) {
  final w = Container(
    padding: const EdgeInsets.symmetric(vertical: 8),
    decoration: ultimo ? null : const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9)))),
    child: Row(children: [
      if (rank != null || icono != null) ...[
        Container(
          width: 28, height: 28, alignment: Alignment.center,
          decoration: BoxDecoration(color: fondoIcono ?? const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(8)),
          child: icono != null ? Icon(icono, size: 15, color: colorIcono ?? CM.verdeOs)
              : Text(rank!, style: cf(size: 10.5, w: FontWeight.w800, color: colorIcono ?? CM.verdeOs)),
        ),
        const SizedBox(width: 10),
      ],
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 12.5, w: FontWeight.w700)),
        if (detalle != null)
          Text(detalle, maxLines: 2, overflow: TextOverflow.ellipsis, style: cf(size: 11, color: CM.gris2)),
        ?extra,
      ])),
      const SizedBox(width: 8),
      if (valor != null)
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(valor, style: cf(size: 12.5, w: FontWeight.w800, color: colorValor ?? CM.tinta)),
          if (sub != null) Text(sub, style: cf(size: 10.5, w: FontWeight.w700, color: colorSub ?? CM.verdeOs)),
        ]),
      ?cola,
      if (onTap != null && cola == null)
        const Padding(padding: EdgeInsets.only(left: 4),
            child: Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFF94A3B8))),
    ]),
  );
  return onTap == null ? w : InkWell(onTap: onTap, child: w);
}

/// Cargando / error / vacío para toda la pestaña (desplazable para
/// "deslizar para actualizar").
Widget estadoMovil({required bool cargando, required bool error, required VoidCallback onReintentar}) {
  if (cargando) return const Center(child: CircularProgressIndicator(color: CM.verde));
  return ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 24),
    children: [
      const Icon(Icons.cloud_off_rounded, size: 40, color: CM.borde2),
      const SizedBox(height: 10),
      Text('No se pudo cargar', textAlign: TextAlign.center, style: cf(size: 15, w: FontWeight.w800)),
      const SizedBox(height: 4),
      Text(error ? 'Revisa la conexión e intenta de nuevo.' : '', textAlign: TextAlign.center,
          style: cf(size: 12.5, color: CM.gris)),
      const SizedBox(height: 14),
      Center(child: FilledButton.icon(
        onPressed: onReintentar,
        style: FilledButton.styleFrom(backgroundColor: CM.verde),
        icon: const Icon(Icons.refresh_rounded, size: 18),
        label: Text('Reintentar', style: cf(size: 13, w: FontWeight.w700, color: Colors.white)),
      )),
    ],
  );
}

/// Lista de piezas con separación, desplazable (para deslizar y actualizar).
Widget listaMovil(List<Widget> hijos) => ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
      itemCount: hijos.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) => hijos[i],
    );

/// Hoja desde abajo con una lista de (texto, valor).
void hojaListaMovil(BuildContext context, String titulo, List<(String, String)> filas) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .8),
      child: SafeArea(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 8),
        Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(
            color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(2)))),
        Padding(padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
            child: Text(titulo, style: cf(size: 16, w: FontWeight.w800))),
        Flexible(child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(18, 0, 18, 16), children: [
          for (final (i, (k, v)) in filas.indexed) filaMovil(titulo: k, valor: v.isEmpty ? null : v, ultimo: i == filas.length - 1),
        ])),
      ])),
    ),
  );
}

// ── Mantener viva una pestaña ─────────────────────────────────

/// Las pestañas de Contabilidad no se destruyen al pasar a otra: así no
/// vuelven a pedir todo ni pierden el período escogido. Si cambia la tienda
/// estando en otra pestaña, igual se recargan (siguen en el árbol).
class MantenerVivo extends StatefulWidget {
  final Widget child;
  const MantenerVivo({super.key, required this.child});
  @override
  State<MantenerVivo> createState() => _MantenerVivoState();
}

class _MantenerVivoState extends State<MantenerVivo> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// Corre [f] apenas termine de construirse la pantalla (sin esperar al
/// siguiente cuadro: con la app quieta ese cuadro puede tardar y la pestaña
/// se quedaba "cargando").
void alAparecer(State s, VoidCallback f) => Future.microtask(() {
      if (s.mounted) f();
    });
