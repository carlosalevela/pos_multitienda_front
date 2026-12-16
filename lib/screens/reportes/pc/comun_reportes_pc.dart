// Piezas comunes de Reportes en el computador: íconos por forma de pago,
// colores por tipo de fila, fechas en palabras y las tarjetas blancas.

import 'package:flutter/material.dart';

import '../../../widgets/tablero_pc.dart';
import 'datos_reporte.dart';

class RC {
  static const rosaFondo = Color(0xFFFDF2F8);
  static const tealTinta = Color(0xFF0F766E);
  static const ambarTinta = Color(0xFF92400E);
  static const azulTinta = Color(0xFF0369A1);
  static const filaAnulada = Color(0xFFFFFBFB);
  static const sombra = [BoxShadow(color: Color(0x47062820), blurRadius: 60, offset: Offset(0, 24))];
}

/// Ícono propio y su fondo según la forma de pago.
(String, Color) iconoMedio(String medio, {String cuenta = ''}) {
  final c = cuenta.toLowerCase();
  return switch (medio) {
    'efectivo' => ('cierre_efectivo', TPc.fondo),
    'tarjeta' => ('cierre_tarjeta', TPc.azulFondo),
    'transferencia' => ('cierre_transferencia', c.contains('nequi') ? RC.rosaFondo : TPc.ambarFondo),
    'bono' => ('bonos', TPc.tealFondo),
    'mixto' => ('cierre_cambio', TPc.filaSuave),
    'anulada' => ('cierre_alerta', TPc.rojoFondo),
    'gasto' => ('gastos', TPc.rojoFondo),
    'cambio' => ('devoluciones', TPc.fondo),
    'credito' => ('sep_cobrar', TPc.ambarFondo),
    _ => ('cierre_recibo', TPc.filaSuave),
  };
}

/// Color de la etiqueta de cada tipo de fila (tinta, fondo).
(Color, Color) colorTipo(TipoMov t) => switch (t) {
      TipoMov.venta => (TPc.tintaSuave, TPc.filaSuave),
      TipoMov.abono => (RC.ambarTinta, TPc.ambarSuave),
      TipoMov.bono => (RC.tealTinta, TPc.tealFondo),
      TipoMov.cambio => (TPc.verde, TPc.borde),
      TipoMov.gasto => (TPc.rojo, TPc.rojoSuave),
      TipoMov.anulada => (TPc.rojo, TPc.rojoSuave),
    };

const mesesR = ['', 'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const mesesLargos = ['', 'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto', 'Septiembre',
  'Octubre', 'Noviembre', 'Diciembre'];
const diasR = ['', 'lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
const diasLargos = ['', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];

/// «mié 16 dic».
String diaCorto(DateTime d) => '${diasR[d.weekday]} ${d.day} ${mesesR[d.month]}';

/// «martes 15 dic».
String diaLargo(DateTime d) => '${diasLargos[d.weekday]} ${d.day} ${mesesR[d.month]}';

/// «3:12 p. m.»
String horaR(DateTime? d) {
  if (d == null) return '';
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'a. m.' : 'p. m.'}';
}

bool mismoDia(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// «$914 mil», «$1,2 millones».
String pesosCortos(double v) {
  if (v.abs() >= 1000000) {
    final m = (v / 1000000);
    var t = m.toStringAsFixed(m >= 10 ? 0 : 1).replaceAll('.', ',');
    if (t.endsWith(',0')) t = t.substring(0, t.length - 2);
    return '\$$t millones';
  }
  if (v.abs() >= 1000) return '\$${(v / 1000).round()} mil';
  return pesosT(v);
}

/// Tarjeta blanca con borde verde clarito.
class CajaR extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color color;
  final Color borde;
  const CajaR({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(14, 12, 14, 12),
      this.color = Colors.white, this.borde = TPc.borde});

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borde),
        ),
        child: child,
      );
}

/// Título de una tarjeta.
Text tituloR(String t) => Text(t, style: fT(14, FontWeight.w800, TPc.tinta));

/// Pastilla con puntito («Abierta»).
class PastillaR extends StatelessWidget {
  final String texto;
  final Color tinta, fondo;
  final Color? punto;
  final Color? borde;
  const PastillaR(this.texto, {super.key, this.tinta = TPc.verde, this.fondo = TPc.borde, this.punto, this.borde});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: fondo,
          borderRadius: BorderRadius.circular(99),
          border: borde == null ? null : Border.all(color: borde!),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (punto != null) ...[
            Container(width: 7, height: 7, decoration: BoxDecoration(color: punto, shape: BoxShape.circle)),
            const SizedBox(width: 5),
          ],
          Text(texto, style: fT(11.5, FontWeight.w800, tinta)),
        ]),
      );
}

/// Botón verde lleno o con borde, con ícono propio opcional.
class BotonR extends StatelessWidget {
  final String texto;
  final String? icono;
  final VoidCallback? onTap;
  final bool lleno;
  final double alto;
  final Key? clave;
  final bool cargando;
  const BotonR(this.texto, {super.key, this.icono, this.onTap, this.lleno = true, this.alto = 44, this.clave,
      this.cargando = false});

  @override
  Widget build(BuildContext context) {
    final activo = onTap != null && !cargando;
    return Opacity(
      opacity: activo || cargando ? 1 : .5,
      child: Material(
        color: lleno ? TPc.verde : Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: clave,
          borderRadius: BorderRadius.circular(12),
          onTap: activo ? onTap : null,
          child: Container(
            height: alto,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: lleno
                ? null
                : BoxDecoration(
                    borderRadius: BorderRadius.circular(12), border: Border.all(color: TPc.borde, width: 1.5)),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (cargando)
                SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: lleno ? Colors.white : TPc.verde))
              else if (icono != null)
                IconoPropio(icono!, tam: lleno ? 26 : 24, fondo: lleno ? Colors.white : Colors.transparent,
                    sombra: false, radio: 7),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(texto,
                      maxLines: 1,
                      style: fT(13.5, lleno ? FontWeight.w800 : FontWeight.w700, lleno ? Colors.white : TPc.tinta)),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// La X de cerrar de las ventanas.
class CerrarR extends StatelessWidget {
  final VoidCallback onTap;
  const CerrarR({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: const Key('rep_cerrar'),
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            width: 34,
            height: 34,
            decoration:
                BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: TPc.borde)),
            child: const Icon(Icons.close_rounded, size: 18, color: TPc.tintaSuave),
          ),
        ),
      );
}

/// Recuadro pequeño con ícono, etiqueta y valor («CLIENTE · Julieta»).
class DatoR extends StatelessWidget {
  final String icono, etiqueta, valor;
  final Color fondoIcono;
  const DatoR(this.icono, this.etiqueta, this.valor, {super.key, this.fondoIcono = TPc.fondo});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: const Color(0xFFF7FEFA),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: TPc.borde),
        ),
        child: Row(children: [
          IconoPropio(icono, tam: 32, fondo: fondoIcono, sombra: false, radio: 9),
          const SizedBox(width: 9),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(etiqueta, style: fEtiqueta()),
              Text(valor,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(13, FontWeight.w700, TPc.tinta)),
            ]),
          ),
        ]),
      );
}

/// Etiqueta en mayúscula de una sección dentro de una ventana.
Widget seccionR(String t, {String derecha = '', Color colorDerecha = TPc.tintaSuave}) => Row(children: [
      Expanded(child: Text(t, style: fEtiqueta(TPc.tintaSuave))),
      if (derecha.isNotEmpty) Text(derecha, style: fT(11, FontWeight.w800, colorDerecha, espacio: .3)),
    ]);
