// lib/screens/caja/widgets/detalle_cierre_pc.dart
//
// Resumen de un cierre ya hecho, en el computador. Arriba la cuenta de la
// caja en una sola línea (Base + Entró − Salió = Debía haber, contra lo que
// contó) y el resultado grande; abajo cómo pagaron, lo que pasó en el turno y
// los datos del turno con la nota.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../models/sesion_historial.dart';
import '../../../widgets/tablero_pc.dart';

/// Cómo quedó la caja.
enum EstadoCierre { sobro, falto, exacto }

/// Las cifras de la cuenta, armadas igual que el servidor:
/// lo que debía haber = base + lo que entró en efectivo − lo que salió.
class CuentaCierre {
  final double base;
  final double entro;
  final double salio;
  final double debia;
  final double conto;
  const CuentaCierre(this.base, this.entro, this.salio, this.debia, this.conto);

  double get diferencia => conto - debia;
  EstadoCierre get estado => diferencia.abs() < 1 ? EstadoCierre.exacto : (diferencia > 0 ? EstadoCierre.sobro : EstadoCierre.falto);

  factory CuentaCierre.de(SesionHistorial s) {
    final salio = s.gastosTotal + math.max(0.0, s.devolucionesEfectivo) + s.cancelacionesEfectivo;
    final entro = s.montoFinalSistema - s.saldoInicial + salio;
    return CuentaCierre(s.saldoInicial, entro, salio, s.montoFinalSistema, s.montoFinalReal);
  }
}

const _dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const _meses = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
const _mesesCortos = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

DateTime? _fecha(String raw) {
  if (raw.isEmpty) return null;
  return DateTime.tryParse(raw.replaceAll(' ', 'T'))?.toLocal();
}

String _hora(DateTime? d) {
  if (d == null) return '—';
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'a. m.' : 'p. m.'}';
}

String _duracion(DateTime? a, DateTime? b) {
  if (a == null || b == null || b.isBefore(a)) return '';
  final m = b.difference(a).inMinutes;
  return m < 60 ? 'duró $m min' : 'duró ${m ~/ 60} h ${m % 60} min';
}

class DetalleCierrePc extends StatelessWidget {
  final SesionHistorial sesion;
  final bool cargando;
  final bool enviandoWa;
  final VoidCallback onFormato;
  final VoidCallback onWhatsApp;
  final VoidCallback onPdf;
  const DetalleCierrePc({
    super.key,
    required this.sesion,
    required this.onFormato,
    required this.onWhatsApp,
    required this.onPdf,
    this.cargando = false,
    this.enviandoWa = false,
  });

  @override
  Widget build(BuildContext context) {
    final tam = MediaQuery.of(context).size;
    final s = sesion;
    final cuenta = CuentaCierre.de(s);
    return Dialog(
      key: const Key('cierre_pc'),
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: math.min(1400, tam.width - 32),
        height: tam.height - 32,
        child: FondoPuntos(
          child: Column(children: [
            if (cargando) const LinearProgressIndicator(minHeight: 2, color: TPc.verde, backgroundColor: TPc.borde),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _arriba(context),
                  const SizedBox(height: 12),
                  _Cuenta(cuenta),
                  const SizedBox(height: 12),
                  Expanded(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      SizedBox(width: 380, child: _ComoPagaron(s)),
                      const SizedBox(width: 12),
                      Expanded(child: _LoQuePaso(s)),
                      const SizedBox(width: 12),
                      SizedBox(width: 320, child: _DatosTurno(s)),
                    ]),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _arriba(BuildContext context) {
    final cierre = _fecha(sesion.fechaCierre);
    final dia = cierre == null ? '' : '${_dias[cierre.weekday - 1]} ${cierre.day} de ${_meses[cierre.month - 1]}';
    final quien = [dia, sesion.empleadoNombre, sesion.tiendaNombre].where((t) => t.trim().isNotEmpty).join(' · ');
    return Row(children: [
      BotonBlancoT(
        key: const Key('cierre_volver'),
        texto: '← Volver',
        color: TPc.verde,
        onTap: () => Navigator.of(context).pop(),
      ),
      const SizedBox(width: 12),
      const IconoPropio('cierre_recibo', tam: 36, fondo: TPc.fondo, radio: 11),
      const SizedBox(width: 9),
      Flexible(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Cierre #${sesion.id}', style: fT(17, FontWeight.w800, TPc.tinta)),
          Text(quien, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11.5, FontWeight.w500, TPc.tintaTenue)),
        ]),
      ),
      const SizedBox(width: 12),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(color: TPc.rojoFondo, borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 7, height: 7, decoration: const BoxDecoration(color: TPc.rojoVivo, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text('CAJA CERRADA', style: fT(11.5, FontWeight.w800, TPc.rojo)),
        ]),
      ),
      const Spacer(),
      BotonBlancoT(
        key: const Key('cierre_formato'),
        texto: 'Ver formato diario',
        icono: const IconoPropio('cierre_contar', tam: 24, fondo: TPc.fondo, radio: 7, sombra: false),
        onTap: onFormato,
      ),
      const SizedBox(width: 8),
      BotonBlancoT(
        key: const Key('cierre_whatsapp'),
        texto: enviandoWa ? 'Enviando…' : 'Enviar por WhatsApp',
        icono: const Icon(Icons.chat_bubble_outline_rounded, size: 17, color: TPc.verde),
        color: TPc.verde,
        borde: TPc.bordeFuerte,
        onTap: enviandoWa ? null : onWhatsApp,
      ),
      const SizedBox(width: 8),
      _BotonVerde(key: const Key('cierre_pdf'), texto: 'Guardar PDF', icono: Icons.download_rounded, onTap: onPdf),
    ]);
  }
}

// ── La cuenta ───────────────────────────────────────────────
class _Cuenta extends StatelessWidget {
  final CuentaCierre c;
  const _Cuenta(this.c);

  @override
  Widget build(BuildContext context) {
    final est = c.estado;
    final titulo = switch (est) {
      EstadoCierre.sobro => 'La caja cuadró con sobrante',
      EstadoCierre.falto => 'A la caja le faltó plata',
      EstadoCierre.exacto => 'La caja cuadró exacto',
    };
    return Container(
      key: const Key('cierre_cuenta'),
      clipBehavior: Clip.antiAlias,
      decoration: tarjetaT(),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        CabezaT(
          icono: 'cierre_contar',
          fondo: TPc.fondo,
          titulo: titulo,
          extra: Text('solo cuenta el efectivo; tarjeta y transferencia no entran al cajón', style: fT(11.5, FontWeight.w700, TPc.verde)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(children: [
            Expanded(
              child: Row(children: [
                Expanded(child: _caja('Base', pesosT(c.base), 'con lo que abrió')),
                _signo('+'),
                Expanded(child: _caja('Entró en efectivo', pesosT(c.entro), 'ventas y abonos')),
                _signo('−'),
                Expanded(child: _caja('Salió', pesosT(c.salio), 'gastos y devoluciones', vc: c.salio > 0 ? TPc.tinta : TPc.tintaTenue)),
                _signo('='),
                Expanded(child: _caja('Debía haber', pesosT(c.debia), 'según el sistema', fondo: Colors.white)),
                Container(
                  width: 1,
                  height: 64,
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  child: CustomPaint(painter: _PunteadaVertical()),
                ),
                Expanded(child: _caja('Contaste', pesosT(c.conto), 'lo que había en el cajón', fuerte: true, fondo: Colors.white, borde: TPc.verdeClaro)),
              ]),
            ),
            const SizedBox(width: 16),
            SizedBox(width: 250, child: _Resultado(c)),
          ]),
        ),
      ]),
    );
  }

  Widget _caja(String t, String v, String nota, {bool fuerte = false, Color fondo = TPc.suave, Color borde = TPc.borde, Color vc = TPc.tinta}) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(14), border: Border.all(color: borde)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: fEtiqueta()),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(v, style: fT(fuerte ? 22 : 19, FontWeight.w800, vc, espacio: -.4)),
          ),
          Text(nota, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11, FontWeight.w500, TPc.tintaSuave)),
        ]),
      );

  Widget _signo(String s) => Container(
        width: 26,
        height: 26,
        margin: const EdgeInsets.symmetric(horizontal: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: TPc.bordeFuerte, width: 1.5)),
        child: Text(s, style: fT(15, FontWeight.w800, TPc.verde, alto: 1)),
      );
}

class _PunteadaVertical extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = TPc.bordeFuerte;
    for (var y = 0.0; y < s.height; y += 8) {
      c.drawRect(Rect.fromLTWH(0, y, 1, math.min(4, s.height - y)), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _Resultado extends StatelessWidget {
  final CuentaCierre c;
  const _Resultado(this.c);

  @override
  Widget build(BuildContext context) {
    final est = c.estado;
    final falto = est == EstadoCierre.falto;
    final fondo = falto ? TPc.rojoFondo : TPc.fondo;
    final acento = falto ? TPc.rojoVivo : TPc.verdeVivo;
    final texto = falto ? TPc.rojo : TPc.verde;
    final borde = falto ? TPc.rojoBorde : TPc.bordeFuerte;
    final palabra = switch (est) { EstadoCierre.sobro => 'SOBRÓ', EstadoCierre.falto => 'FALTÓ', EstadoCierre.exacto => 'CUADRÓ EXACTO' };
    final valor = switch (est) {
      EstadoCierre.sobro => '+${pesosT(c.diferencia)}',
      EstadoCierre.falto => '−${pesosT(c.diferencia.abs())}',
      EstadoCierre.exacto => r'$0',
    };
    final nota = switch (est) {
      EstadoCierre.sobro => 'contaste más de lo que debía haber',
      EstadoCierre.falto => 'contaste menos de lo que debía haber',
      EstadoCierre.exacto => 'contaste justo lo que debía haber',
    };
    return Container(
      key: const Key('cierre_resultado'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(16), border: Border.all(color: borde, width: 1.5)),
      child: Stack(children: [
        Positioned(right: -24, top: -24, width: 120, height: 120, child: ClipOval(child: Rayas(acento.withValues(alpha: .15)))),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(children: [
            IconoPropio(falto ? 'cierre_alerta' : 'cierre_listo', tam: 44, radio: 13),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(palabra, style: fT(11, FontWeight.w800, texto, espacio: .5)),
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(valor, style: fT(28, FontWeight.w800, texto, espacio: -.6))),
                Text(nota, maxLines: 2, style: fT(11, FontWeight.w500, TPc.tintaSuave)),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

// ── Cómo pagaron ────────────────────────────────────────────
class _ComoPagaron extends StatelessWidget {
  final SesionHistorial s;
  const _ComoPagaron(this.s);

  @override
  Widget build(BuildContext context) {
    final filas = <(String, Color, String, double, bool)>[
      ('cierre_efectivo', TPc.fondo, 'Efectivo', s.medioEfectivo, true),
      ('cierre_tarjeta', TPc.azulFondo, 'Tarjeta', s.medioTarjeta, false),
      ('cierre_transferencia', TPc.tealFondo, 'Transferencia', s.medioTransferencia, false),
      ('cierre_moneda', TPc.ambarSuave, 'Bonos', s.medioBono, false),
      ('cierre_recibo', TPc.moradoFondo, 'A crédito (fiado)', s.medioOtros, false),
    ];
    final total = s.ventasTotal;
    return Container(
      key: const Key('cierre_pagos'),
      clipBehavior: Clip.antiAlias,
      decoration: tarjetaT(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CabezaT(icono: 'cierre_venta', fondo: TPc.fondo, titulo: 'Cómo pagaron', derecha: '${s.numTransacciones} ${s.numTransacciones == 1 ? 'venta' : 'ventas'}'),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 2, 16, 0), children: [
            for (final f in filas) _fila(f, total),
          ]),
        ),
        Container(
          margin: const EdgeInsets.fromLTRB(16, 6, 16, 14),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(color: TPc.suave, borderRadius: BorderRadius.circular(11)),
          child: Row(children: [
            Text('Vendieron en el turno', style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
            const Spacer(),
            Text(pesosT(total), style: fT(13, FontWeight.w800, TPc.tinta)),
          ]),
        ),
      ]),
    );
  }

  Widget _fila((String, Color, String, double, bool) f, double total) {
    final (icono, fondo, nombre, valor, cajon) = f;
    final apagado = valor <= 0;
    final pct = total <= 0 ? 0 : (valor / total * 100).round();
    return Opacity(
      opacity: apagado ? .5 : 1,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: TPc.filaSuave))),
        child: Row(children: [
          IconoPropio(icono, tam: 30, fondo: fondo, radio: 9),
          const SizedBox(width: 11),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Text(nombre, style: fT(12.5, FontWeight.w800, TPc.tinta)),
                if (!apagado && !cajon) ...[
                  const SizedBox(width: 6),
                  Text('no entra al cajón', style: fT(10.5, FontWeight.w500, TPc.tintaTenue)),
                ],
                const Spacer(),
                Text(apagado ? '—' : pesosT(valor), style: fT(12.5, FontWeight.w800, TPc.tinta)),
              ]),
              if (!apagado) ...[
                const SizedBox(height: 4),
                Row(children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: SizedBox(
                        height: 6,
                        child: Stack(children: [
                          const Positioned.fill(child: ColoredBox(color: TPc.fondo)),
                          FractionallySizedBox(
                            widthFactor: (pct / 100).clamp(0.0, 1.0),
                            child: ColoredBox(color: cajon ? TPc.verde : TPc.verdeClaro),
                          ),
                        ]),
                      ),
                    ),
                  ),
                  SizedBox(width: 38, child: Text('$pct%', textAlign: TextAlign.right, style: fT(11, FontWeight.w800, TPc.tintaSuave))),
                ]),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}

// ── Lo que pasó en el turno ─────────────────────────────────
class _LoQuePaso extends StatelessWidget {
  final SesionHistorial s;
  const _LoQuePaso(this.s);

  @override
  Widget build(BuildContext context) {
    final abre = _fecha(s.fechaApertura);
    final cierra = _fecha(s.fechaCierre);
    // (hora, ícono, fondo, título, detalle, monto, tipo: base|entra|fuera|sale|nada|fin)
    final pasos = <(String, String, Color, String, String, String, String)>[
      (_hora(abre), 'cierre_sacar', TPc.fondo, 'Abrió la caja', 'con la base en el cajón', pesosT(s.saldoInicial), 'base'),
      if (s.medioEfectivo > 0) ('', 'cierre_efectivo', TPc.fondo, 'Ventas en efectivo', 'entra al cajón', '+ ${pesosT(s.medioEfectivo)}', 'entra'),
      if (s.abonosEfectivo + s.abonosCreditoEfectivo > 0)
        ('', 'sep_abono', TPc.fondo, 'Abonos en efectivo', '${s.numAbonos} ${s.numAbonos == 1 ? 'abono' : 'abonos'} · entra al cajón',
            '+ ${pesosT(s.abonosEfectivo + s.abonosCreditoEfectivo)}', 'entra'),
      if (s.ingresosManual > 0) ('', 'cierre_moneda', TPc.ambarSuave, 'Metieron plata a la caja', 'entra al cajón', '+ ${pesosT(s.ingresosManual)}', 'entra'),
      if (s.devolucionesEfectivo < 0)
        ('', 'cierre_cambio', TPc.fondo, 'Cambios que pagaron diferencia', 'entra al cajón', '+ ${pesosT(-s.devolucionesEfectivo)}', 'entra'),
      if (s.medioTarjeta > 0) ('', 'cierre_tarjeta', TPc.azulFondo, 'Ventas con tarjeta', 'no entra al cajón', pesosT(s.medioTarjeta), 'fuera'),
      if (s.medioTransferencia > 0)
        ('', 'cierre_transferencia', TPc.tealFondo, 'Ventas por transferencia', 'no entra al cajón', pesosT(s.medioTransferencia), 'fuera'),
      if (s.abonosTarjeta + s.abonosTransferencia > 0)
        ('', 'cierre_transferencia', TPc.tealFondo, 'Abonos con tarjeta o transferencia', 'no entra al cajón',
            pesosT(s.abonosTarjeta + s.abonosTransferencia), 'fuera'),
      if (s.gastosTotal > 0)
        ('', 'cierre_sacar', TPc.rojoFondo, 'Gastos', '${s.numGastos} ${s.numGastos == 1 ? 'gasto' : 'gastos'} · sale del cajón', '− ${pesosT(s.gastosTotal)}', 'sale'),
      if (s.devolucionesEfectivo > 0)
        ('', 'cierre_cambio', TPc.rojoFondo, 'Devoluciones en efectivo', 'sale del cajón', '− ${pesosT(s.devolucionesEfectivo)}', 'sale'),
      if (s.cancelacionesEfectivo > 0)
        ('', 'sep_cancelado', TPc.rojoFondo, 'Separados cancelados', 'se devolvió plata', '− ${pesosT(s.cancelacionesEfectivo)}', 'sale'),
      if (s.gastosTotal <= 0 && s.devolucionesEfectivo <= 0 && s.cancelacionesEfectivo <= 0)
        ('', 'cierre_mensaje', TPc.suave, 'Gastos y devoluciones', 'no hubo', r'$0', 'nada'),
      (_hora(cierra), 'cierre_contar', TPc.fondo, 'Cerró la caja', 'contó el cajón', pesosT(s.montoFinalReal), 'fin'),
    ];
    return Container(
      key: const Key('cierre_paso'),
      clipBehavior: Clip.antiAlias,
      decoration: tarjetaT(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CabezaT(icono: 'sep_tiempo', fondo: TPc.azulFondo, titulo: 'Lo que pasó en el turno', derecha: _duracion(abre, cierra)),
        Expanded(
          child: ListView(padding: const EdgeInsets.symmetric(vertical: 6), children: [
            for (final (i, p) in pasos.indexed) _paso(p, i == 0, i == pasos.length - 1),
          ]),
        ),
      ]),
    );
  }

  Widget _paso((String, String, Color, String, String, String, String) p, bool primero, bool ultimo) {
    final (hora, icono, fondo, titulo, detalle, monto, tipo) = p;
    final color = switch (tipo) { 'entra' => TPc.verde, 'sale' => TPc.rojo, 'fuera' || 'nada' => TPc.tintaTenue, _ => TPc.tinta };
    final resaltar = tipo == 'base' || tipo == 'fin';
    return Container(
      height: 47,
      color: resaltar ? TPc.suave : null,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 74,
          child: Align(alignment: Alignment.centerRight, child: Text(hora, style: fT(11.5, FontWeight.w800, TPc.tintaSuave))),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 34,
          child: Stack(alignment: Alignment.center, children: [
            Column(children: [
              Expanded(child: Container(width: 2, color: primero ? Colors.transparent : TPc.borde)),
              Expanded(child: Container(width: 2, color: ultimo ? Colors.transparent : TPc.borde)),
            ]),
            IconoPropio(icono, tam: 30, fondo: fondo, radio: 9),
          ]),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(13, FontWeight.w800, tipo == 'nada' ? TPc.tintaTenue : TPc.tinta)),
            Text(detalle, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11, FontWeight.w500, TPc.tintaTenue)),
          ]),
        ),
        Align(alignment: Alignment.centerRight, child: Text(monto, style: fT(13.5, FontWeight.w800, color))),
      ]),
    );
  }
}

// ── Datos del turno ─────────────────────────────────────────
class _DatosTurno extends StatelessWidget {
  final SesionHistorial s;
  const _DatosTurno(this.s);

  String _cuando(String raw) {
    final d = _fecha(raw);
    return d == null ? '—' : '${d.day} ${_mesesCortos[d.month - 1]} · ${_hora(d)}';
  }

  @override
  Widget build(BuildContext context) {
    final filas = [
      ('Cajero', s.empleadoNombre.isEmpty ? '—' : s.empleadoNombre),
      ('Tienda', s.tiendaNombre.isEmpty ? '—' : s.tiendaNombre),
      ('Abrió', _cuando(s.fechaApertura)),
      ('Cerró', _cuando(s.fechaCierre)),
      ('Ventas', '${s.numTransacciones}'),
      ('Devoluciones', '${s.numDevoluciones}'),
      ('Gastos', '${s.numGastos}'),
    ];
    return Container(
      key: const Key('cierre_datos'),
      clipBehavior: Clip.antiAlias,
      decoration: tarjetaT(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const CabezaT(icono: 'cierre_recibo', fondo: TPc.fondo, titulo: 'Datos del turno'),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 12), children: [
            for (final (a, b) in filas)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 7),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: TPc.filaSuave))),
                child: Row(children: [
                  Text(a, style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(b, textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(12.5, FontWeight.w800, TPc.tinta))),
                ]),
              ),
            if (s.observaciones.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                key: const Key('cierre_nota'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: TPc.ambarFondo,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: TPc.ambarBorde),
                ),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const IconoPropio('cierre_escribir', tam: 26, radio: 8),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('NOTA DEL CIERRE', style: fEtiqueta(TPc.ambarOscuro)),
                      const SizedBox(height: 2),
                      Text(s.observaciones.trim(), style: fT(12, FontWeight.w500, TPc.tinta)),
                    ]),
                  ),
                ]),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}

class _BotonVerde extends StatelessWidget {
  final String texto;
  final IconData icono;
  final VoidCallback? onTap;
  const _BotonVerde({super.key, required this.texto, required this.icono, this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: Ink(
          height: 44,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [TPc.verde, TPc.verdeVivo]),
            borderRadius: BorderRadius.circular(13),
            boxShadow: const [BoxShadow(color: Color(0x40047857), blurRadius: 18, offset: Offset(0, 8))],
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icono, color: Colors.white, size: 18),
                const SizedBox(width: 8),
                Text(texto, style: fT(14.5, FontWeight.w800, Colors.white)),
              ]),
            ),
          ),
        ),
      );
}
