// Lo que muestra Formatos diarios en el computador, calculado aparte de la
// pantalla para poder probarlo: el resumen del mes, cómo cerró cada turno y
// la planilla del turno elegido (la misma del papel, por
// construirRegistroDiario).

import 'package:flutter/material.dart';

import '../../../models/sesion_historial.dart';
import '../../../services/registro_diario_builder.dart';
import '../../caja/widgets/registro_movimiento_diario.dart';

/// Cómo cerró un turno.
enum Cuadre { cuadro, sobro, falto }

Cuadre cuadreDe(double diferencia) => diferencia.abs() < 0.5
    ? Cuadre.cuadro
    : diferencia > 0
        ? Cuadre.sobro
        : Cuadre.falto;

/// Paleta análoga del verde de Formatos (aprobada en el diseño):
/// lima · esmeralda · turquesa · cian. El rojo, solo para lo que resta.
class FV {
  FV._();
  static const fondo = Color(0xFFECFDF5);
  static const borde = Color(0xFFD1FAE5);
  static const bordeFuerte = Color(0xFFA7F3D0);
  static const encabezado = Color(0xFFF0FDF8);
  static const zebra = Color(0xFFF7FDFA);
  static const tinta = Color(0xFF0F1A14);
  static const tinta2 = Color(0xFF4F5F57);
  static const tenue = Color(0xFF6B7A73);
  static const apagado = Color(0xFFA7B8B0);
  static const oscuro = Color(0xFF064E3B);
  static const verde = Color(0xFF047857);
  static const menta = Color(0xFF6EE7B7);

  // Cuadró / sobró / faltó
  static const cuadro = Color(0xFF10B981);
  static const cuadroTinta = Color(0xFF065F46);
  static const cuadroFondo = Color(0xFFD1FAE5);
  static const sobro = Color(0xFF14B8A6);
  static const sobroTinta = Color(0xFF115E59);
  static const sobroFondo = Color(0xFFCCFBF1);
  static const falto = Color(0xFFE11D48);
  static const faltoTinta = Color(0xFF9F1239);
  static const faltoFondo = Color(0xFFFFE4E6);
  static const rojo = Color(0xFFBE123C);

  // Medios de pago (escala análoga)
  static const efectivo = Color(0xFF10B981);
  static const datafono = Color(0xFF06B6D4);
  static const nequi = Color(0xFF14B8A6);
  static const transf = Color(0xFF0E7490);
  static const bono = Color(0xFF84CC16);
}

({Color punto, Color tinta, Color fondo, String texto}) estiloCuadre(Cuadre c) => switch (c) {
      Cuadre.cuadro => (punto: FV.cuadro, tinta: FV.cuadroTinta, fondo: FV.cuadroFondo, texto: 'Cuadró'),
      Cuadre.sobro => (punto: FV.sobro, tinta: FV.sobroTinta, fondo: FV.sobroFondo, texto: 'Sobró'),
      Cuadre.falto => (punto: FV.falto, tinta: FV.faltoTinta, fondo: FV.faltoFondo, texto: 'Faltó'),
    };

/// Color, nombre corto (cabecera) y nombre largo (barras) de cada medio.
({Color color, Color tinta, String corto, String largo}) estiloMedio(MedioPago m) => switch (m) {
      MedioPago.efectivo => (color: FV.efectivo, tinta: Color(0xFF065F46), corto: 'EFECTIVO', largo: 'Efectivo'),
      MedioPago.datafono => (color: FV.datafono, tinta: Color(0xFF155E75), corto: 'DATÁFONO', largo: 'Datáfono'),
      MedioPago.davivienda => (color: FV.transf, tinta: Color(0xFF164E63), corto: 'DAVIVIENDA', largo: 'Transf. Davivienda'),
      MedioPago.daviplata => (color: Color(0xFF0891B2), tinta: Color(0xFF164E63), corto: 'DAVIPLATA', largo: 'Daviplata'),
      MedioPago.bancolombia => (color: FV.transf, tinta: Color(0xFF164E63), corto: 'BANCOL.', largo: 'Transf. Bancolombia'),
      MedioPago.nequi => (color: FV.nequi, tinta: Color(0xFF115E59), corto: 'NEQUI', largo: 'Nequi'),
      MedioPago.bono => (color: FV.bono, tinta: Color(0xFF3F6212), corto: 'BONO', largo: 'Bono'),
    };

/// Ícono propio de cada concepto del formato.
String iconoConcepto(String concepto) => switch (concepto) {
      'VENTAS EN CAJA' => 'cierre_venta',
      'INGRESOS SEPARADOS' => 'sep_etiqueta',
      'ABONOS PAGOS CLIENTES' => 'sep_abono',
      'DEVOLUCIONES' => 'devoluciones',
      'COMPRA DE BONOS' || 'BONOS REDIMIDOS' || 'BONOS + DIFERENCIA' => 'bonos',
      'DATÁFONO' => 'cierre_tarjeta',
      'TRANSFERENCIAS' => 'cierre_transferencia',
      'TOTAL EFECTIVO' => 'caja',
      'GASTOS' => 'gastos',
      'SOBRANTES' => 'sep_monedas',
      'FALTANTE' => 'cierre_alerta',
      'TOTAL EFECTIVO ENTREGADO' => 'cierre_contar',
      _ => 'cierre_recibo',
    };

DateTime? fechaDe(String s) {
  if (s.isEmpty) return null;
  try {
    return DateTime.parse(s.replaceAll(' ', 'T')).toLocal();
  } catch (_) {
    return null;
  }
}

/// El día del turno: el de apertura (un turno es de un día).
DateTime diaDelTurno(SesionHistorial s) =>
    fechaDe(s.fechaApertura) ?? fechaDe(s.fechaCierre) ?? DateTime.now();

const diasCortos = ['', 'LUN', 'MAR', 'MIÉ', 'JUE', 'VIE', 'SÁB', 'DOM'];
const diasLargosF = ['', 'Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];
const mesesF = ['', 'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto',
  'septiembre', 'octubre', 'noviembre', 'diciembre'];

String _dos(int n) => n.toString().padLeft(2, '0');

/// «7:22 p. m.»
String horaF(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${_dos(d.minute)} ${d.hour < 12 ? 'a. m.' : 'p. m.'}';
}

/// «8:01 – 7:22 p. m.»
String horasTurno(SesionHistorial s) {
  final a = fechaDe(s.fechaApertura), c = fechaDe(s.fechaCierre);
  if (a == null) return '';
  if (c == null) return horaF(a);
  // La apertura sin «a. m.»: así cabe en la fila (los turnos abren de día).
  return '${a.hour % 12 == 0 ? 12 : a.hour % 12}:${_dos(a.minute)} – ${horaF(c)}';
}

/// «Domingo 14 de diciembre»
String tituloDia(DateTime d) => '${diasLargosF[d.weekday]} ${d.day} de ${mesesF[d.month]}';

/// «$1.234.567»
String plataF(num v) {
  final r = v.round();
  final n = r.abs().toString();
  final b = StringBuffer(r < 0 ? '−\$' : r'$');
  for (var i = 0; i < n.length; i++) {
    if (i > 0 && (n.length - i) % 3 == 0) b.write('.');
    b.write(n[i]);
  }
  return b.toString();
}

/// «$1,2 M», «$850 mil», «$900»: corto para que quepa en el resumen del mes.
String plataCorta(double v) {
  if (v.abs() >= 1000000) {
    var t = (v / 1000000).toStringAsFixed(1).replaceAll('.', ',');
    if (t.endsWith(',0')) t = t.substring(0, t.length - 2);
    return '\$$t M';
  }
  if (v.abs() >= 1000) return '\$${(v / 1000).round()} mil';
  return plataF(v);
}

/// «Ginna Montilla» → «GM»
String iniciales(String nombre) {
  final p = nombre.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
  if (p.isEmpty) return '?';
  return (p.first[0] + (p.length > 1 ? p[1][0] : '')).toUpperCase();
}

/// Ventas de productos del turno (sin contar la venta de bonos).
int ventasDelTurno(SesionHistorial s) =>
    (s.numTransacciones - s.numCompraBonos).clamp(0, 1 << 30);

// ── El mes ─────────────────────────────────────────────────

class ResumenMes {
  final int turnos;
  final double vendido;
  final int sinCuadrar;
  final Map<Cuadre, int> porCuadre;
  const ResumenMes(this.turnos, this.vendido, this.sinCuadrar, this.porCuadre);
}

ResumenMes resumenMes(List<SesionHistorial> turnos) {
  final por = {for (final c in Cuadre.values) c: 0};
  var vendido = 0.0;
  for (final t in turnos) {
    vendido += t.ventasTotal;
    final c = cuadreDe(t.diferencia);
    por[c] = por[c]! + 1;
  }
  return ResumenMes(turnos.length, vendido, por[Cuadre.sobro]! + por[Cuadre.falto]!, por);
}

/// Solo los turnos de [mes] (por si el servidor aún no filtra por fechas),
/// del más nuevo al más viejo.
List<SesionHistorial> turnosDelMes(List<SesionHistorial> todos, DateTime mes) {
  final l = todos.where((s) {
    final d = diaDelTurno(s);
    return d.year == mes.year && d.month == mes.month;
  }).toList()
    ..sort((a, b) => diaDelTurno(b).compareTo(diaDelTurno(a)));
  return l;
}

// ── El turno elegido ───────────────────────────────────────

class FilaVista {
  final String signo;
  final String concepto;
  final int cantidad;
  final List<double?> montos; // una por columna visible
  final bool vacia;
  final bool subtotal;
  final bool total;
  const FilaVista({
    required this.signo,
    required this.concepto,
    required this.cantidad,
    required this.montos,
    required this.vacia,
    this.subtotal = false,
    this.total = false,
  });
  bool get resta => concepto == 'GASTOS' || concepto == 'FALTANTE';
  bool get sobrante => concepto == 'SOBRANTES';
}

class Entrada {
  final MedioPago medio;
  final double valor;
  const Entrada(this.medio, this.valor);
}

class VistaTurno {
  final SesionHistorial turno;
  final RegistroMovimientoData registro;

  /// Columnas con movimiento (sin TOTAL, que siempre va al final).
  final List<MedioPago> columnas;
  final List<MedioPago> sinMovimiento;
  final List<FilaVista> filas;
  final List<Entrada> entro;

  VistaTurno._(this.turno, this.registro, this.columnas, this.sinMovimiento, this.filas, this.entro);

  Cuadre get cuadre => cuadreDe(turno.diferencia);
  double get debiaHaber => turno.montoFinalSistema;
  double get contaron => turno.montoFinalReal;
  double get diferencia => turno.diferencia;
  double get entroTotal => entro.fold(0.0, (a, e) => a + e.valor);
  int get numVentas => ventasDelTurno(turno);
  double get vendido => (turno.ventasTotal - turno.compraBonasTotal).clamp(0, double.infinity).toDouble();
  double get abonos => turno.abonosTotal;
  int get numAbonos => turno.numAbonos + turno.numIngresosSep;
  double get gastos => turno.gastosTotal;
  int get numGastos => turno.numGastos;

  /// «mantenimiento» (la categoría del primer gasto), si hay.
  String get gastoPrincipal {
    if (turno.gastosDetalle.isEmpty) return '';
    final g = turno.gastosDetalle.first;
    return (g['categoria'] ?? g['descripcion'] ?? '').toString().replaceAll('_', ' ');
  }

  factory VistaTurno.de(SesionHistorial full) {
    final r = construirRegistroDiario(full);
    final todas = [...r.filas, if (r.totalGeneral != null) r.totalGeneral!, r.totalEntregado];

    final columnas = [
      for (final m in MedioPago.values)
        if (todas.any((f) => (f.montos[m] ?? 0) != 0)) m,
    ];
    if (!columnas.contains(MedioPago.efectivo)) columnas.insert(0, MedioPago.efectivo);
    final sinMov = MedioPago.values.where((m) => !columnas.contains(m)).toList();

    final filas = [
      for (final f in todas)
        FilaVista(
          signo: f.concepto.startsWith('TOTAL') ? '=' : f.signo,
          concepto: f.concepto,
          cantidad: f.cantidad,
          montos: [
            for (final m in columnas)
              (f.montos[m] ?? 0) == 0 && !(f.concepto.startsWith('TOTAL') && m == MedioPago.efectivo)
                  ? null
                  : (f.montos[m] ?? 0),
            f.total == 0 && !f.concepto.startsWith('TOTAL') ? null : f.total,
          ],
          vacia: !f.concepto.startsWith('TOTAL') && f.cantidad == 0 && f.total == 0,
          subtotal: f.concepto == 'TOTAL EFECTIVO',
          total: f.concepto == 'TOTAL EFECTIVO ENTREGADO',
        ),
    ];

    // Por dónde entró la plata: el efectivo del turno y lo que llegó por
    // datáfono y transferencias. El bono no es plata que entra.
    FilaRegistro? fila(String c) => r.filas.where((f) => f.concepto == c).firstOrNull;
    final entro = <MedioPago, double>{};
    final efectivo = fila('TOTAL EFECTIVO')?.montos[MedioPago.efectivo] ?? 0;
    if (efectivo > 0) entro[MedioPago.efectivo] = efectivo;
    for (final c in const ['DATÁFONO', 'TRANSFERENCIAS', 'COMPRA DE BONOS', 'BONOS + DIFERENCIA', 'DEVOLUCIONES']) {
      fila(c)?.montos.forEach((m, v) {
        if (m == MedioPago.efectivo || m == MedioPago.bono) return;
        entro[m] = (entro[m] ?? 0) + v;
      });
    }
    final lista = [
      for (final e in entro.entries)
        if (e.value > 0.5) Entrada(e.key, e.value),
    ]..sort((a, b) => b.valor.compareTo(a.valor));

    return VistaTurno._(full, r, columnas, sinMov, filas, lista);
  }
}
