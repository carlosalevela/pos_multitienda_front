import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../models/sesion_caja.dart';
import '../../../models/sesion_historial.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/caja_provider.dart';
import '../../../services/thermal_printer_service.dart';
import '../../../services/windows_printer_service.dart';
import '../../../widgets/selector_cuenta_gasto.dart';
import '../../admin_inicio/dock_escritorio.dart' show IconoModulo;
import 'caja_estilo.dart';
import 'detalle_cierre_sheet.dart';

// ── Paleta ─────────────────────────────────────────────────────
class _C {
  static const surface        = Color(0xFFFFFFFF);
  static const surfaceHigh    = Color(0xFFD1FAE5);
  static const border         = Color(0xFFA7F3D0);
  static const divider        = Color(0xFFD1FAE5);
  static const textPrimary    = Color(0xFF0F1A14);
  static const textSecond     = Color(0xFF3F5249);
  static const textFaint      = Color(0xFF6B7A73);
  static const green          = Color(0xFF047857);
  static const greenContainer = Color(0xFF6EE7B7);
  static const greenOn        = Color(0xFF047857);
  static const navy           = Color(0xFF064E3B);
  static const navyText       = Color(0xFFBEC6E0);
  static const error          = Color(0xFFBA1A1A);
  static const errorContainer = Color(0xFFFFDAD6);
}

// ── Formatters ─────────────────────────────────────────────────
final _fmt = NumberFormat('#,##0', 'es_CO');
/// Plata como $100.000 (antes salía $100,000).
String _cur(double v) => '${v < 0 ? '-' : ''}\$${_fmt.format(v.abs())}';

double _abonosTodos(SesionCaja s) =>
    s.abonosTotal + s.ingresosSepEfectivo + s.ingresosSepTarjeta + s.ingresosSepTransferencia;

/// Una línea del desglose: (texto, valor, se resta).
typedef _Fila = (String, double, bool);

/// Cómo se pagaron las ventas: efectivo siempre, lo demás si hubo.
List<_Fila> _filasVentas(SesionCaja s) {
  final d = s.desglose;
  if (d == null) return const [];
  return [
    ('Efectivo', d.venta('efectivo'), false),
    if (d.venta('tarjeta') != 0) ('Tarjeta', d.venta('tarjeta'), false),
    if (d.venta('transferencia') != 0) ('Transferencia', d.venta('transferencia'), false),
    if (d.venta('bono') != 0) ('Bono', d.venta('bono'), false),
    if (d.venta('otros').abs() >= 1) ('Otros', d.venta('otros'), false),
  ];
}

List<_Fila> _filasGastos(SesionCaja s) {
  final d = s.desglose;
  if (d == null) return const [];
  return [
    ('En efectivo', d.gastosEfectivo, false),
    ('Otros medios', d.gastosOtros, false),
  ];
}

/// De dónde sale el efectivo esperado; las líneas suman el total.
List<_Fila> _filasEsperado(SesionCaja s) {
  final d = s.desglose;
  if (d == null) return const [];
  return [
    ('Base', d.pieza('base'), false),
    ('+ Ventas ef.', d.pieza('ventas'), false),
    if (d.pieza('abonos') != 0) ('+ Abonos ef.', d.pieza('abonos'), false),
    if (d.pieza('ingresos') != 0) ('+ Ingresos ef.', d.pieza('ingresos'), false),
    if (d.pieza('cambios') != 0) ('+ Cambios cobrados', d.pieza('cambios'), false),
    if (d.pieza('gastos') != 0) ('− Gastos ef.', d.pieza('gastos'), true),
    if (d.pieza('devuelto') != 0) ('− Devuelto ef.', d.pieza('devuelto'), true),
    if (d.pieza('cancelaciones') != 0) ('− Separados cancelados', d.pieza('cancelaciones'), true),
  ];
}

String _turnoNombre(DateTime ap) {
  final h = ap.toLocal().hour;
  if (h >= 6  && h < 14) return 'Turno Matutino';
  if (h >= 14 && h < 21) return 'Turno Vespertino';
  return 'Turno Nocturno';
}

String _elapsed(DateTime ap) {
  final d = DateTime.now().difference(ap.toLocal());
  final h = d.inHours;
  final m = d.inMinutes % 60;
  if (h > 0) return 'Hace ${h}h ${m}m';
  return 'Hace ${m}m';
}


// ════════════════════════════════════════════════════════════════
// Widget principal
// ════════════════════════════════════════════════════════════════

class CajaAbiertaCard extends StatelessWidget {
  final CajaProvider caja;
  final VoidCallback onCerrarCaja;

  const CajaAbiertaCard({
    super.key,
    required this.caja,
    required this.onCerrarCaja,
  });

  @override
  Widget build(BuildContext context) {
    final sesion = caja.sesionActiva!;
    final isWide = MediaQuery.of(context).size.width >= 900;

    return LayoutBuilder(builder: (context, c) {
      // Computador: el diseño nuevo, con la barra para cerrar abajo.
      if (c.maxWidth >= 900 && c.hasBoundedHeight) {
        return ColoredBox(
          color: CJ.fondo,
          child: _AbiertaEscritorio(caja: caja, sesion: sesion, onCerrar: onCerrarCaja),
        );
      }
      return _movil(context, sesion, isWide);
    });
  }

  Widget _movil(BuildContext context, SesionCaja sesion, bool isWide) {
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 32),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

        // ── Sección principal: estado + KPIs + panel cierre ──
        if (isWide)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              flex: 8,
              child: Column(children: [
                _EstadoCard(sesion: sesion),
                const SizedBox(height: 16),
                _KpiRow(sesion: sesion),
              ]),
            ),
            const SizedBox(width: 20),
            SizedBox(
              width: 300,
              child: _CierrePanel(sesion: sesion, onCerrar: onCerrarCaja),
            ),
          ])
        else
          Column(children: [
            _EstadoCard(sesion: sesion),
            const SizedBox(height: 16),
            _KpiRow(sesion: sesion),
            const SizedBox(height: 16),
            _CierrePanel(sesion: sesion, onCerrar: onCerrarCaja),
          ]),

        const SizedBox(height: 28),

        // ── Gastos del turno ─────────────────────────────────
        _GastosSection(caja: caja, sesionId: sesion.id),

        const SizedBox(height: 28),

        // ── Historial de cierres ─────────────────────────────
        _HistorialSection(caja: caja),
      ]),
    );
  }
}


// ════════════════════════════════════════════════════════════════
// Estado del Turno
// ════════════════════════════════════════════════════════════════

class _EstadoCard extends StatelessWidget {
  final SesionCaja sesion;
  const _EstadoCard({required this.sesion});

  @override
  Widget build(BuildContext context) {
    final ap      = sesion.fecha_apertura.toLocal();
    final turno   = _turnoNombre(ap);
    final elapsed = _elapsed(ap);
    final hora    = '${ap.hour.toString().padLeft(2, '0')}:${ap.minute.toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _C.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _C.divider),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ESTADO DEL TURNO',
                style: GoogleFonts.inter(
                    fontSize: 11, fontWeight: FontWeight.w600,
                    color: _C.textFaint, letterSpacing: 0.5)),
            const SizedBox(height: 6),
            Row(children: [
              Flexible(
                child: Text(turno,
                    style: GoogleFonts.inter(
                        fontSize: 20, fontWeight: FontWeight.w600,
                        color: _C.textPrimary),
                    overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _C.greenContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 6, height: 6,
                    decoration: BoxDecoration(
                      color: _C.green,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text('EN CURSO',
                      style: GoogleFonts.inter(
                          fontSize: 10, fontWeight: FontWeight.w700,
                          color: _C.greenOn, letterSpacing: 0.5)),
                ]),
              ),
            ]),
            const SizedBox(height: 5),
            Row(children: [
              const Icon(Icons.schedule_rounded, size: 14, color: _C.textFaint),
              const SizedBox(width: 4),
              Flexible(
              child: Text('Iniciado hoy a las $hora  •  $elapsed',
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(fontSize: 13, color: _C.textSecond))),
            ]),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('Base Inicial',
              style: GoogleFonts.inter(
                  fontSize: 11, fontWeight: FontWeight.w600, color: _C.textFaint)),
          const SizedBox(height: 3),
          Text(_cur(sesion.saldo_inicial),
              style: GoogleFonts.inter(
                  fontSize: 22, fontWeight: FontWeight.w700, color: _C.textPrimary)),
        ]),
      ]),
    );
  }
}


// ════════════════════════════════════════════════════════════════
// Fila de 3 KPIs
// ════════════════════════════════════════════════════════════════

class _KpiRow extends StatelessWidget {
  final SesionCaja sesion;
  const _KpiRow({required this.sesion});

  @override
  Widget build(BuildContext context) {
    final hayGastos = sesion.gastosTotal > 0;

    // Usar MediaQuery en vez de LayoutBuilder: SingleChildScrollView pasa ancho
    // infinito a sus hijos, lo que hace que LayoutBuilder nunca active el modo móvil.
    final screenW = MediaQuery.of(context).size.width;
    if (screenW < 480) return _buildMobileKpi(hayGastos);
    return _buildRow(hayGastos);
  }

  // Mismo alto en las tarjetas de una fila aunque tengan distintas líneas.
  Widget _buildMobileKpi(bool hayGastos) => Column(children: [
    IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: _KpiCard(
        icon: Icons.payments_rounded,
        iconBg: _C.greenContainer,
        iconColor: _C.green,
        topRight: '${sesion.numTransacciones} ventas',
        topRightBg: _C.greenContainer.withValues(alpha: 0.5),
        topRightColor: _C.greenOn,
        label: 'Ventas del Turno',
        value: _cur(sesion.ventasTotal),
        filas: _filasVentas(sesion),
        valueColor: _C.textPrimary,
        cardBg: _C.surface,
        leftBorder: _C.green,
      )),
      const SizedBox(width: 12),
      Expanded(child: _KpiCard(
        icon: Icons.swap_horiz_rounded,
        iconBg: _C.surfaceHigh,
        iconColor: _C.textSecond,
        topRight: 'Egresos',
        topRightBg: _C.surfaceHigh,
        topRightColor: _C.textFaint,
        label: 'Gastos del Turno',
        value: hayGastos ? '-${_cur(sesion.gastosTotal)}' : _cur(0),
        filas: _filasGastos(sesion),
        valueColor: hayGastos ? _C.error : _C.textPrimary,
        cardBg: _C.surface,
        leftBorder: _C.textFaint,
      )),
    ])),
    const SizedBox(height: 12),
    _KpiCard(
      icon: Icons.account_balance_wallet_rounded,
      iconBg: Colors.white.withValues(alpha: 0.12),
      iconColor: _C.navyText,
      topRight: 'Lo que debe haber',
      topRightBg: Colors.white.withValues(alpha: 0.1),
      topRightColor: _C.navyText,
      label: 'Efectivo Esperado',
      value: _cur(sesion.montoEsperado),
      filas: _filasEsperado(sesion),
      valueColor: Colors.white,
      labelColor: _C.navyText,
      cardBg: _C.navy,
      leftBorder: _C.navy,
    ),
  ]);

  Widget _buildRow(bool hayGastos) => IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Ventas del Turno
      Expanded(child: _KpiCard(
        icon: Icons.payments_rounded,
        iconBg: _C.greenContainer,
        iconColor: _C.green,
        topRight: '${sesion.numTransacciones} transacciones',
        topRightBg: _C.greenContainer.withValues(alpha: 0.5),
        topRightColor: _C.greenOn,
        label: 'Ventas del Turno',
        value: _cur(sesion.ventasTotal),
        filas: _filasVentas(sesion),
        valueColor: _C.textPrimary,
        cardBg: _C.surface,
        leftBorder: _C.green,
      )),
      const SizedBox(width: 12),
      // Gastos / Egresos
      Expanded(child: _KpiCard(
        icon: Icons.swap_horiz_rounded,
        iconBg: _C.surfaceHigh,
        iconColor: _C.textSecond,
        topRight: 'Egresos del turno',
        topRightBg: _C.surfaceHigh,
        topRightColor: _C.textFaint,
        label: 'Gastos del Turno',
        value: hayGastos ? '-${_cur(sesion.gastosTotal)}' : _cur(0),
        filas: _filasGastos(sesion),
        valueColor: hayGastos ? _C.error : _C.textPrimary,
        cardBg: _C.surface,
        leftBorder: _C.textFaint,
      )),
      const SizedBox(width: 12),
      // Efectivo Esperado (dark card)
      Expanded(child: _KpiCard(
        icon: Icons.account_balance_wallet_rounded,
        iconBg: Colors.white.withValues(alpha: 0.12),
        iconColor: _C.navyText,
        topRight: 'Lo que debe haber',
        topRightBg: Colors.white.withValues(alpha: 0.1),
        topRightColor: _C.navyText,
        label: 'Efectivo Esperado',
        value: _cur(sesion.montoEsperado),
        filas: _filasEsperado(sesion),
        valueColor: Colors.white,
        labelColor: _C.navyText,
        cardBg: _C.navy,
        leftBorder: _C.navy,
      )),
    ]));
}

class _KpiCard extends StatelessWidget {
  final IconData icon;
  final Color    iconBg, iconColor;
  final String   topRight;
  final Color    topRightBg, topRightColor;
  final String   label, value;
  final Color    valueColor, cardBg, leftBorder;
  final Color?   labelColor;
  final List<_Fila> filas;

  const _KpiCard({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.topRight,
    required this.topRightBg,
    required this.topRightColor,
    required this.label,
    required this.value,
    required this.valueColor,
    required this.cardBg,
    required this.leftBorder,
    this.labelColor,
    this.filas = const [],
  });

  @override
  Widget build(BuildContext context) {
    final lColor = labelColor ?? _C.textSecond;
    final oscura = cardBg == _C.navy;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: leftBorder, width: 4)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: iconColor),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: topRightBg,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(topRight,
                style: GoogleFonts.inter(
                    fontSize: 10, fontWeight: FontWeight.w600,
                    color: topRightColor),
                maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ]),
        const SizedBox(height: 12),
        Text(label,
            style: GoogleFonts.inter(
                fontSize: 12, fontWeight: FontWeight.w500, color: lColor)),
        const SizedBox(height: 3),
        Text(value,
            style: GoogleFonts.inter(
                fontSize: 26, fontWeight: FontWeight.w700, color: valueColor)),
        if (filas.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            height: 1,
            color: oscura ? Colors.white.withValues(alpha: 0.12) : _C.divider,
          ),
          const SizedBox(height: 6),
          for (final (t, v, resta) in filas)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                Expanded(child: Text(t,
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(fontSize: 12, color: lColor))),
                Text(resta ? '-${_cur(v)}' : _cur(v),
                    style: GoogleFonts.inter(
                        fontSize: 12, fontWeight: FontWeight.w600,
                        color: oscura
                            ? (resta ? const Color(0xFFFFB4AB) : Colors.white)
                            : (resta ? _C.error : _C.textPrimary))),
              ]),
            ),
        ],
      ]),
    );
  }
}


// ════════════════════════════════════════════════════════════════
// Panel Cierre de Caja
// ════════════════════════════════════════════════════════════════

class _CierrePanel extends StatelessWidget {
  final SesionCaja sesion;
  final VoidCallback onCerrar;
  const _CierrePanel({required this.sesion, required this.onCerrar});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _C.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _C.border, width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(
              color: _C.green,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(Icons.lock_open_rounded, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 12),
          Text('Cierre de Caja',
              style: GoogleFonts.inter(
                  fontSize: 18, fontWeight: FontWeight.w600, color: _C.textPrimary)),
        ]),
        const SizedBox(height: 14),
        Text(
          'Finaliza tu jornada laboral. Asegúrate de contar el efectivo físico antes de proceder con el cierre.',
          style: GoogleFonts.inter(fontSize: 13, color: _C.textSecond, height: 1.5),
        ),
        const SizedBox(height: 20),
        _CierreRow('Ventas Totales',   _cur(sesion.ventasTotal)),
        // Todos los abonos (también el inicial de cada separado) y por
        // cualquier medio; antes faltaba el inicial y no cuadraba con el
        // desglose del efectivo.
        if (_abonosTodos(sesion) > 0)
          _CierreRow('Abonos (todos los medios)', _cur(_abonosTodos(sesion))),
        _CierreRow('Efectivo esperado', _cur(sesion.montoEsperado)),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity, height: 52,
          child: ElevatedButton.icon(
            icon: const Icon(Icons.point_of_sale_rounded, size: 18),
            label: Text('CERRAR CAJA AHORA',
                style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 14)),
            onPressed: onCerrar,
            style: ElevatedButton.styleFrom(
              backgroundColor: _C.green,
              foregroundColor: Colors.white,
              elevation: 2,
              shadowColor: _C.green.withValues(alpha: 0.3),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity, height: 44,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.shopping_bag_outlined, size: 16),
            label: Text('Abrir Cajón',
                style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 13)),
            onPressed: () => abrirCajonManual(context),
            style: OutlinedButton.styleFrom(
              foregroundColor: _C.textSecond,
              side: BorderSide(color: _C.border),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
      ]),
    );
  }
}

class _CierreRow extends StatelessWidget {
  final String label, value;
  const _CierreRow(this.label, this.value);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(children: [
      Text(label,
          style: GoogleFonts.inter(fontSize: 14, color: _C.textSecond)),
      const Spacer(),
      Text(value,
          style: GoogleFonts.inter(
              fontSize: 14, fontWeight: FontWeight.w700, color: _C.textPrimary)),
    ]),
  );
}


// ════════════════════════════════════════════════════════════════
// Historial de Cierres (tabla)
// ════════════════════════════════════════════════════════════════

class _HistorialSection extends StatelessWidget {
  final CajaProvider caja;
  const _HistorialSection({required this.caja});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Historial de Cierres',
              style: GoogleFonts.inter(
                  fontSize: 20, fontWeight: FontWeight.w600, color: _C.textPrimary)),
          Text('Tus últimos turnos registrados',
              style: GoogleFonts.inter(fontSize: 13, color: _C.textFaint)),
        ]),
        const Spacer(),
      ]),
      const SizedBox(height: 12),
      const Divider(color: _C.divider),
      const SizedBox(height: 4),

      // Antes leía caja.historial, que en el cajero nunca se cargaba:
      // siempre decía "Sin cierres registrados aún".
      Container(
        decoration: BoxDecoration(
          color: _C.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _C.divider),
        ),
        child: ListaCierres(
          cierres: caja.misCierres,
          cargando: caja.cargandoCierres,
          onTap: (s) => _verDetalleCierre(context, s),
        ),
      ),
    ]);
  }
}

// ════════════════════════════════════════════════════════════════
// Gastos del Turno
// ════════════════════════════════════════════════════════════════

class _GastosSection extends StatefulWidget {
  final CajaProvider caja;
  final int          sesionId;
  const _GastosSection({required this.caja, required this.sesionId});
  @override
  State<_GastosSection> createState() => _GastosSectionState();
}

class _GastosSectionState extends State<_GastosSection> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.caja.cargarGastosSesion(widget.sesionId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final gastos   = widget.caja.gastosSesion;
    final total    = widget.caja.gastosTotalSesion;
    final cargando = widget.caja.cargandoGastos;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Gastos del Turno',
                style: GoogleFonts.inter(
                    fontSize: 20, fontWeight: FontWeight.w600, color: _C.textPrimary)),
            Text('Egresos registrados en este turno',
                style: GoogleFonts.inter(fontSize: 13, color: _C.textFaint)),
          ]),
        ),
        const SizedBox(width: 12),
        ElevatedButton.icon(
          icon: const Icon(Icons.add_rounded, size: 16),
          label: Text('Registrar Gasto',
              style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 13)),
          onPressed: () => showDialog(
            context: context,
            barrierDismissible: false,
            builder: (_) => _RegistrarGastoDialog(
              caja:     widget.caja,
              sesionId: widget.sesionId,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: _C.green,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          ),
        ),
      ]),
      const SizedBox(height: 12),
      const Divider(color: _C.divider),
      const SizedBox(height: 4),

      if (cargando)
        const Center(
          child: Padding(
            padding: EdgeInsets.all(40),
            child: CircularProgressIndicator(color: _C.green, strokeWidth: 2),
          ),
        )
      else if (gastos.isEmpty)
        Container(
          padding: const EdgeInsets.all(40),
          alignment: Alignment.center,
          child: Column(children: [
            const Icon(Icons.receipt_long_rounded, size: 40, color: _C.border),
            const SizedBox(height: 12),
            Text('Sin gastos registrados aún',
                style: GoogleFonts.inter(fontSize: 14, color: _C.textFaint)),
          ]),
        )
      else ...[
        _GastosTable(gastos: gastos),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: _C.errorContainer,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(children: [
            const Icon(Icons.arrow_downward_rounded, size: 16, color: _C.error),
            const SizedBox(width: 8),
            Text('Total Gastos del Turno',
                style: GoogleFonts.inter(
                    fontSize: 14, fontWeight: FontWeight.w600, color: _C.error)),
            const Spacer(),
            Text(_cur(total),
                style: GoogleFonts.inter(
                    fontSize: 16, fontWeight: FontWeight.w700, color: _C.error)),
          ]),
        ),
      ],
    ]);
  }
}


// ── Tabla de gastos ────────────────────────────────────────────

class _GastosTable extends StatelessWidget {
  final List<Map<String, dynamic>> gastos;
  const _GastosTable({required this.gastos});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(children: [
          Expanded(flex: 2, child: _th('HORA')),
          Expanded(flex: 3, child: _th('CATEGORÍA')),
          Expanded(flex: 4, child: _th('DESCRIPCIÓN')),
          Expanded(flex: 2, child: _th('MÉTODO')),
          Expanded(flex: 2, child: _th('MONTO', right: true)),
        ]),
      ),
      ...gastos.map((g) => _GastoRow(gasto: g)),
    ]);
  }

  Widget _th(String t, {bool right = false}) => Text(t,
      textAlign: right ? TextAlign.right : TextAlign.left,
      style: GoogleFonts.inter(
          fontSize: 11, fontWeight: FontWeight.w600,
          color: _C.textFaint, letterSpacing: 0.5));
}

class _GastoRow extends StatelessWidget {
  final Map<String, dynamic> gasto;
  const _GastoRow({required this.gasto});

  @override
  Widget build(BuildContext context) {
    String hora = '—';
    try {
      final dt  = DateTime.parse(gasto['created_at']?.toString() ?? '');
      final loc = dt.toLocal();
      hora = '${loc.hour.toString().padLeft(2, '0')}:${loc.minute.toString().padLeft(2, '0')}';
    } catch (_) {}

    final monto      = double.tryParse(gasto['monto']?.toString() ?? '0') ?? 0;
    final categoria  = gasto['categoria']?.toString() ?? '';
    final descripcion = gasto['descripcion']?.toString() ?? '';
    final metodo     = gasto['metodo_pago']?.toString() ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: _C.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _C.divider),
      ),
      child: Row(children: [
        Expanded(flex: 2, child: Text(hora,
            style: GoogleFonts.inter(fontSize: 13, color: _C.textFaint))),
        Expanded(flex: 3, child: _CategoriaBadge(categoria: categoria)),
        Expanded(flex: 4, child: Text(
          descripcion.isEmpty ? '—' : descripcion,
          style: GoogleFonts.inter(fontSize: 13, color: _C.textSecond),
          overflow: TextOverflow.ellipsis,
        )),
        Expanded(flex: 2, child: _MetodoBadge(metodo: metodo)),
        Expanded(flex: 2, child: Text(
          '-${_cur(monto)}',
          textAlign: TextAlign.right,
          style: GoogleFonts.inter(
              fontSize: 13, fontWeight: FontWeight.w700, color: _C.error),
        )),
      ]),
    );
  }
}

class _CategoriaBadge extends StatelessWidget {
  final String categoria;
  const _CategoriaBadge({required this.categoria});

  String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 110),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: _C.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        categoria.isEmpty ? '—' : _cap(categoria),
        style: GoogleFonts.inter(
            fontSize: 11, fontWeight: FontWeight.w600, color: _C.textSecond),
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _MetodoBadge extends StatelessWidget {
  final String metodo;
  const _MetodoBadge({required this.metodo});

  Color _bg() {
    switch (metodo) {
      case 'efectivo':      return const Color(0xFFD5E3FD);
      case 'transferencia': return _C.greenContainer;
      default:              return _C.surfaceHigh;
    }
  }

  Color _fg() {
    switch (metodo) {
      case 'efectivo':      return const Color(0xFF0D1C2F);
      case 'transferencia': return _C.greenOn;
      default:              return _C.textSecond;
    }
  }

  String _label() {
    switch (metodo) {
      case 'efectivo':      return 'Efectivo';
      case 'transferencia': return 'Transf.';
      case 'tarjeta':       return 'Tarjeta';
      default:              return metodo;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 80),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: _bg(), borderRadius: BorderRadius.circular(12)),
      child: Text(_label(),
          style: GoogleFonts.inter(
              fontSize: 11, fontWeight: FontWeight.w600, color: _fg()),
          overflow: TextOverflow.ellipsis),
    );
  }
}


// ════════════════════════════════════════════════════════════════
// Diálogo Registrar Gasto
// ════════════════════════════════════════════════════════════════

class _RegistrarGastoDialog extends StatefulWidget {
  final CajaProvider caja;
  final int          sesionId;
  const _RegistrarGastoDialog({required this.caja, required this.sesionId});
  @override
  State<_RegistrarGastoDialog> createState() => _RegistrarGastoDialogState();
}

class _RegistrarGastoDialogState extends State<_RegistrarGastoDialog> {
  final _formKey   = GlobalKey<FormState>();
  final _montoCtrl = TextEditingController();
  final _descCtrl  = TextEditingController();
  bool    _guardando = false;
  String? _error;

  String _categoria  = 'Insumos';
  String _metodoPago = 'efectivo';
  int?   _cuentaId;
  int    _cuentasDelMetodo = 0;

  static const _categorias = [
    'Insumos', 'Transporte', 'Mantenimiento', 'Publicidad', 'Otros',
  ];
  static const _metodos = [
    ('efectivo',      'Efectivo'),
    ('transferencia', 'Transferencia'),
    ('tarjeta',       'Tarjeta'),
  ];

  @override
  void dispose() {
    _montoCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  InputDecoration _deco(String hint, {String? prefix}) => InputDecoration(
    hintText: hint,
    prefixText: prefix,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _C.border)),
    enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _C.border)),
    focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _C.green, width: 2)),
    errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _C.error)),
    focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _C.error, width: 2)),
  );

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_metodoPago != 'efectivo' && _cuentasDelMetodo > 0 && _cuentaId == null) {
      setState(() => _error = _metodoPago == 'tarjeta'
          ? 'Elige con qué tarjeta se pagó.'
          : 'Elige de qué cuenta salió la plata.');
      return;
    }
    setState(() { _guardando = true; _error = null; });

    // «46.500» es cuarenta y seis mil quinientos (antes se leía 46,5).
    final monto = leerMonto(_montoCtrl.text) ?? 0;

    final tiendaId = context.read<AuthProvider>().tiendaId;

    final ok = await widget.caja.registrarGasto(
      sesionId:    widget.sesionId,
      tiendaId:    tiendaId,
      categoria:   _categoria.toLowerCase(),
      descripcion: _descCtrl.text.trim(),
      monto:       monto,
      metodoPago:  _metodoPago,
      cuentaId:    _metodoPago == 'efectivo' ? null : _cuentaId,
    );

    if (mounted) {
      setState(() {
        _guardando = false;
        if (!ok) {
          _error = widget.caja.errorMsg.isNotEmpty
              ? widget.caja.errorMsg
              : 'Error al registrar gasto';
        }
      });
      if (ok) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SizedBox(
        width: 420,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [

                // ── Encabezado ─────────────────────────
                Row(children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _C.greenContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.receipt_long_rounded,
                        size: 18, color: _C.green),
                  ),
                  const SizedBox(width: 12),
                  Text('Registrar Gasto',
                      style: GoogleFonts.inter(
                          fontSize: 17, fontWeight: FontWeight.w700,
                          color: _C.textPrimary)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close_rounded,
                        size: 18, color: _C.textFaint),
                    onPressed: _guardando ? null : () => Navigator.pop(context),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ]),
                const SizedBox(height: 16),
                const Divider(height: 1, color: _C.divider),
                const SizedBox(height: 20),

                // ── Categoría ──────────────────────────
                Text('Categoría',
                    style: GoogleFonts.inter(
                        fontSize: 12, fontWeight: FontWeight.w600,
                        color: _C.textSecond)),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: _categoria,
                  decoration: _deco(''),
                  items: _categorias
                      .map((c) => DropdownMenuItem(value: c, child: Text(c,
                          style: GoogleFonts.inter(fontSize: 13))))
                      .toList(),
                  onChanged: (v) { if (v != null) _categoria = v; },
                ),
                const SizedBox(height: 14),

                // ── Monto ──────────────────────────────
                Text('Monto',
                    style: GoogleFonts.inter(
                        fontSize: 12, fontWeight: FontWeight.w600,
                        color: _C.textSecond)),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _montoCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: const [MontoFormatter()],
                  decoration: _deco('0', prefix: '\$ '),
                  style: GoogleFonts.inter(fontSize: 14),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Ingresa el monto';
                    final n = leerMonto(v);
                    if (n == null || n <= 0) return 'Monto inválido';
                    return null;
                  },
                ),
                const SizedBox(height: 14),

                // ── Descripción ────────────────────────
                Text('Descripción (opcional)',
                    style: GoogleFonts.inter(
                        fontSize: 12, fontWeight: FontWeight.w600,
                        color: _C.textSecond)),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _descCtrl,
                  decoration: _deco('Ej: Pago de gasolina...'),
                  style: GoogleFonts.inter(fontSize: 14),
                  maxLines: 2,
                ),
                const SizedBox(height: 14),

                // ── Método de pago ─────────────────────
                Text('Método de pago',
                    style: GoogleFonts.inter(
                        fontSize: 12, fontWeight: FontWeight.w600,
                        color: _C.textSecond)),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: _metodoPago,
                  decoration: _deco(''),
                  items: _metodos
                      .map((m) => DropdownMenuItem(
                          value: m.$1,
                          child: Text(m.$2,
                              style: GoogleFonts.inter(fontSize: 13))))
                      .toList(),
                  onChanged: (v) { if (v != null) setState(() => _metodoPago = v); },
                ),
                if (_metodoPago == 'efectivo')
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('Sale del cajón: se descuenta del efectivo del cierre.',
                        style: GoogleFonts.inter(fontSize: 12, color: _C.textSecond)),
                  )
                else
                  SelectorCuentaGasto(
                    tiendaId: context.read<AuthProvider>().tiendaId,
                    metodo:   _metodoPago,
                    valor:    _cuentaId,
                    onCambio: (v) => setState(() { _cuentaId = v; _error = null; }),
                    onCuantas: (n) => _cuentasDelMetodo = n,
                  ),
                const SizedBox(height: 24),

                // ── Error servidor ─────────────────────
                if (_error != null) ...[
                  Text(_error!,
                      style: GoogleFonts.inter(
                          fontSize: 12, color: _C.error)),
                  const SizedBox(height: 10),
                ],

                // ── Botón ──────────────────────────────
                SizedBox(
                  width: double.infinity, height: 48,
                  child: ElevatedButton(
                    onPressed: _guardando ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _C.green,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: _C.green.withValues(alpha: 0.5),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    child: _guardando
                        ? const SizedBox(
                            width: 20, height: 20,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2))
                        : Text('Registrar Gasto',
                            style: GoogleFonts.inter(
                                fontWeight: FontWeight.w700, fontSize: 14)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


// ════════════════════════════════════════════════════════════════
// Computador: caja abierta (rediseño)
// ════════════════════════════════════════════════════════════════

/// Abre el cajón de la plata (impresora térmica) y avisa si salió.
Future<bool> abrirCajonManual(BuildContext context) async {
  bool abierto = false;
  try {
    if (ThermalPrinterService.isWebUsbSupported) {
      final device = await ThermalPrinterService.getAutoDevice();
      if (device != null && await ThermalPrinterService.hasCashDrawer()) {
        await ThermalPrinterService.kickDrawer(device);
        abierto = true;
      }
    } else if (!kIsWeb && await ThermalPrinterService.hasCashDrawer()) {
      final bytes = await ThermalPrinterService.buildDrawerBytes();
      abierto = await WindowsPrinterService.printRaw(bytes);
    }
  } catch (_) {}
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(abierto ? 'Cajón abierto' : 'No hay cajón configurado en esta impresora',
          style: GoogleFonts.inter(color: Colors.white)),
      backgroundColor: abierto ? _C.green : _C.textFaint,
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(16),
    ));
  }
  return abierto;
}

/// Abre la ventana para registrar un gasto del turno.
Future<void> mostrarRegistrarGasto(BuildContext context, CajaProvider caja, int sesionId) =>
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RegistrarGastoDialog(caja: caja, sesionId: sesionId),
    );

void _verDetalleCierre(BuildContext context, SesionHistorial s) => DetalleCierreSheet.mostrar(context, s);

/// Las piezas de lo que debe haber, con nombres que entiende el cajero.
List<_Fila> _piezasDebeHaber(SesionCaja s) {
  final d = s.desglose;
  if (d == null) {
    return [
      ('Base al abrir', s.saldo_inicial, false),
      if (s.gastosTotal != 0) ('− Gastos', s.gastosTotal, true),
    ];
  }
  return [
    ('Base al abrir', d.pieza('base'), false),
    ('+ Ventas en efectivo', d.pieza('ventas'), false),
    if (d.pieza('abonos') != 0) ('+ Abonos en efectivo', d.pieza('abonos'), false),
    if (d.pieza('ingresos') != 0) ('+ Otros ingresos', d.pieza('ingresos'), false),
    if (d.pieza('cambios') != 0) ('+ Cambios cobrados', d.pieza('cambios'), false),
    if (d.pieza('gastos') != 0) ('− Gastos en efectivo', d.pieza('gastos'), true),
    if (d.pieza('devuelto') != 0) ('− Devuelto en efectivo', d.pieza('devuelto'), true),
    if (d.pieza('cancelaciones') != 0) ('− Separados cancelados', d.pieza('cancelaciones'), true),
  ];
}

class _AbiertaEscritorio extends StatelessWidget {
  final CajaProvider caja;
  final SesionCaja sesion;
  final VoidCallback onCerrar;
  const _AbiertaEscritorio({required this.caja, required this.sesion, required this.onCerrar});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      // Si cabe, todo en una sola vista sin bajar; si no, se baja con la rueda.
      final lleno = c.maxWidth >= 1000 && c.maxHeight >= 560;
      final lado = c.maxWidth >= 1100 ? 28.0 : 20.0;
      final abajo = Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: _GastosEscritorio(caja: caja, sesionId: sesion.id)),
        const SizedBox(width: 12),
        Expanded(child: CierresCajaPc(caja: caja)),
      ]);
      final columna = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: lleno ? MainAxisSize.max : MainAxisSize.min,
        children: [
          _franja(context),
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: _HeroDebeHaber(sesion: sesion)),
              const SizedBox(width: 12),
              Expanded(child: _VendidoTurno(sesion: sesion)),
              const SizedBox(width: 12),
              Expanded(child: _SeparadosCambios(sesion: sesion)),
            ]),
          ),
          const SizedBox(height: 12),
          if (lleno) Expanded(child: abajo) else SizedBox(height: 300, child: abajo),
          const SizedBox(height: 12),
          _consejo(),
        ],
      );
      final cuerpo = Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1400),
          child: Padding(padding: EdgeInsets.fromLTRB(lado, 14, lado, 12), child: columna),
        ),
      );
      return lleno ? cuerpo : SingleChildScrollView(child: cuerpo);
    });
  }

  Widget _franja(BuildContext context) {
    final ap = sesion.fecha_apertura.toLocal();
    final quien = sesion.empleadoNombre.isNotEmpty ? ' · turno de ${primerNombre(sesion.empleadoNombre)}' : '';
    return FranjaCaja(
      titulo: sesion.tiendaNombre.isNotEmpty ? 'Caja · ${sesion.tiendaNombre}' : 'Caja',
      abierta: true,
      subtitulo: 'desde ${_articulo(ap)}${desdeCuando(ap)} · llevas ${duracion(DateTime.now().difference(ap))}$quien',
      botones: [
        BotonFranja('Abrir cajón', key: const Key('caja_abrir_cajon'), icono: Icons.inbox_outlined,
            onTap: () => abrirCajonManual(context)),
        SizedBox(
          height: 42,
          child: ElevatedButton.icon(
            key: const Key('caja_cerrar'),
            onPressed: onCerrar,
            icon: const Icon(Icons.lock_outline_rounded, size: 18),
            label: Text('Cerrar caja', style: ct(14.5, w: FontWeight.w800, color: CJ.oscuro)),
            style: ElevatedButton.styleFrom(
              backgroundColor: CJ.blanco, foregroundColor: CJ.oscuro, elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _consejo() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: CJ.blanco,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: CJ.mentaClara),
        ),
        child: Row(children: [
          const Icon(Icons.lightbulb_outline_rounded, size: 17, color: CJ.ambar2),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: '¿Terminaste el turno? ', style: ct(12.5, w: FontWeight.w700)),
                const TextSpan(text: 'Toca «Cerrar caja»: cuentas el efectivo del cajón y la app te dice si cuadra.'),
              ]),
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: ct(12.5, color: CJ.tinta2),
            ),
          ),
        ]),
      );
}

/// Franja verde de arriba de la caja en el computador (abierta y cerrada).
class FranjaCaja extends StatelessWidget {
  final String titulo, subtitulo;
  final bool abierta;
  final List<Widget> botones;
  const FranjaCaja({super.key, required this.titulo, required this.subtitulo,
      required this.abierta, this.botones = const []});

  @override
  Widget build(BuildContext context) => Container(
        key: const Key('caja_franja'),
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF064E3B), Color(0xFF047857), Color(0xFF059669)],
            stops: [0, .6, 1],
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [BoxShadow(color: Color(0x1F064E3B), blurRadius: 14, offset: Offset(0, 4))],
        ),
        child: Row(children: [
          const IconoModulo(icono: 'caja', fondo: Color(0x24FFFFFF), tam: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: ct(20, w: FontWeight.w800, color: CJ.blanco, ls: -.3, h: 1.2)),
              const SizedBox(height: 4),
              Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                  decoration: BoxDecoration(color: const Color(0x29FFFFFF), borderRadius: BorderRadius.circular(99)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 7, height: 7, decoration: BoxDecoration(
                        color: abierta ? const Color(0xFF4ADE80) : const Color(0xFFFBBF24), shape: BoxShape.circle)),
                    const SizedBox(width: 6),
                    Text(abierta ? 'Abierta' : 'Cerrada', style: ct(12, w: FontWeight.w700, color: CJ.blanco)),
                  ]),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(subtitulo, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: ct(13, color: CJ.mentaClara)),
                ),
              ]),
            ]),
          ),
          for (final b in botones) ...[const SizedBox(width: 10), b],
        ]),
      );
}

/// Botón con borde blanco para la franja verde.
class BotonFranja extends StatelessWidget {
  final String texto;
  final IconData icono;
  final VoidCallback? onTap;
  const BotonFranja(this.texto, {super.key, required this.icono, this.onTap});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 42,
        child: OutlinedButton.icon(
          onPressed: onTap,
          icon: Icon(icono, size: 18),
          label: Text(texto, style: ct(14, w: FontWeight.w700, color: CJ.blanco)),
          style: OutlinedButton.styleFrom(
            foregroundColor: CJ.blanco,
            side: const BorderSide(color: Color(0x59FFFFFF), width: 1.5),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      );
}

// ── Piezas comunes de la caja en el computador ───────────────────

/// Tarjeta blanca de las de abajo y de arriba (radio 16, borde menta).
Widget _tarjetaPc({required Widget child, Key? key}) => Container(
      key: key,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: CJ.blanco,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CJ.mentaTexto),
      ),
      child: child,
    );

/// Encabezado con ícono, nombre, valor grande y una línea de detalle.
Widget _cabezaPc(String icono, String nombre, String valor, String detalle, {Key? keyValor}) =>
    Row(children: [
      IconoModulo(icono: icono, fondo: const Color(0xFFD1FAE5), tam: 36),
      const SizedBox(width: 11),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(nombre, style: ct(12, w: FontWeight.w600, color: CJ.gris2)),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(valor, key: keyValor, style: ct(24, w: FontWeight.w800, ls: -.5, h: 1.1)),
          ),
          const SizedBox(height: 3),
          Text(detalle, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(11.5, color: CJ.tinta2)),
        ]),
      ),
    ]);

/// Una línea «nombre … valor» con raya arriba (menos la primera).
Widget _filaPc(String nombre, String valor, {bool primera = false, Color? color, Widget? marca, String? extra}) =>
    Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: primera ? null : const Border(top: BorderSide(color: CJ.verdeFondo)),
      ),
      child: Row(children: [
        if (marca != null) ...[marca, const SizedBox(width: 8)],
        Expanded(
          child: Row(children: [
            Flexible(child: Text(nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(13, color: CJ.tinta2))),
            if (extra != null) ...[const SizedBox(width: 6), Text(extra, style: ct(11.5, color: CJ.gris2))],
          ]),
        ),
        const SizedBox(width: 10),
        Text(valor, style: ct(13.5, w: FontWeight.w700, color: color ?? CJ.tinta)),
      ]),
    );

/// Cajita clara donde van las filas.
Widget _cajitaPc(List<Widget> filas, {Color fondo = const Color(0xFFF8FDFB)}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CJ.verdeFondo),
      ),
      child: Column(children: filas),
    );

/// Título de las tarjetas de abajo: emoji + texto, y algo a la derecha.
Widget _tituloPc(String emoji, String texto, {Widget? derecha}) => SizedBox(
      height: 32,
      child: Row(children: [
        Text(emoji, style: const TextStyle(fontSize: 14)),
        const SizedBox(width: 7),
        Text(texto, style: ct(14, w: FontWeight.w800)),
        const Spacer(),
        ?derecha,
      ]),
    );

class _HeroDebeHaber extends StatelessWidget {
  final SesionCaja sesion;
  const _HeroDebeHaber({required this.sesion});

  @override
  Widget build(BuildContext context) {
    final piezas = _piezasDebeHaber(sesion);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [Color(0xFFD1FAE5), Color(0xFFECFDF5)], stops: [0, .7],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CJ.mentaClara, width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const IconoModulo(icono: 'caja', fondo: CJ.blanco, tam: 36),
          const SizedBox(width: 11),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('DEBE HABER EN EL CAJÓN', style: ct(12, w: FontWeight.w800, color: CJ.verde, ls: .5)),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(plata(sesion.montoEsperado),
                    key: const Key('caja_debe_haber'),
                    style: ct(28, w: FontWeight.w800, color: CJ.oscuro, ls: -.8, h: 1.1)),
              ),
              const SizedBox(height: 3),
              Text('solo efectivo · tarjeta y transferencia no van aquí',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(11.5, color: CJ.tinta2)),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        _cajitaPc([
          for (var i = 0; i < piezas.length; i++)
            _filaPc(
              piezas[i].$1,
              piezas[i].$3 ? '−${plata(piezas[i].$2.abs())}' : plata(piezas[i].$2),
              primera: i == 0,
              color: piezas[i].$3 ? CJ.ambar2 : CJ.tinta,
            ),
        ], fondo: const Color(0xCCFFFFFF)),
      ]),
    );
  }
}

class _VendidoTurno extends StatelessWidget {
  final SesionCaja sesion;
  const _VendidoTurno({required this.sesion});

  @override
  Widget build(BuildContext context) {
    final d = sesion.desglose;
    final total = sesion.ventasTotal;
    final n = sesion.numTransacciones;
    final bono = d?.venta('bono') ?? sesion.ventasBono;
    final metodos = <(String, double, Color)>[
      ('Efectivo', d?.venta('efectivo') ?? sesion.ventasEfectivo, CJ.verde),
      ('Tarjeta', d?.venta('tarjeta') ?? sesion.ventasTarjeta, const Color(0xFF0EA5E9)),
      ('Transferencia', d?.venta('transferencia') ?? sesion.ventasTransferencia, const Color(0xFF0D9488)),
      ('Bono', bono, const Color(0xFFDB2777)),
      if ((d?.venta('otros') ?? 0).abs() >= 1) ('Otros', d!.venta('otros'), const Color(0xFF94A3B8)),
    ];
    final conPlata = [for (final m in metodos) if (m.$2 > 0) m];
    String pct(double v) => total <= 0 ? '0%' : '${(v / total * 100).round()}%';
    final detalle = n == 0
        ? 'todavía no hay ventas en este turno'
        : '$n venta${n == 1 ? '' : 's'} · promedio ${plata(total / n)}';

    return _tarjetaPc(
      key: const Key('caja_vendido'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _cabezaPc('vender', 'Vendido en el turno', plata(total), detalle),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            height: 10,
            child: conPlata.isEmpty
                ? const ColoredBox(color: CJ.linea, child: SizedBox.expand())
                : Row(children: [
                    for (var i = 0; i < conPlata.length; i++) ...[
                      if (i > 0) const SizedBox(width: 2),
                      Expanded(
                        flex: (conPlata[i].$2 / total * 1000).round().clamp(1, 1000),
                        child: ColoredBox(color: conPlata[i].$3, child: const SizedBox.expand()),
                      ),
                    ],
                  ]),
          ),
        ),
        const SizedBox(height: 4),
        for (final (nombre, valor, color) in metodos)
          _filaPc(
            nombre, plata(valor),
            extra: pct(valor),
            color: valor == 0 ? CJ.gris2 : CJ.tinta,
            marca: Container(width: 9, height: 9,
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
          ),
        if (bono > 0) ...[
          const Spacer(),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Incluye ${plata(bono)} pagados con bono', style: ct(11.5, color: CJ.gris2)),
          ),
        ],
      ]),
    );
  }
}

/// Lo que entró aparte de las ventas: separados y cambios.
class _SeparadosCambios extends StatelessWidget {
  final SesionCaja sesion;
  const _SeparadosCambios({required this.sesion});

  @override
  Widget build(BuildContext context) {
    final s = sesion;
    final abonos = s.abonosTotal;
    final pagados = s.ingresosSepEfectivo + s.ingresosSepTarjeta + s.ingresosSepTransferencia;
    final cobrados = s.cambiosCobrarEf + s.cambiosCobrarTar + s.cambiosCobrarTra;
    final devuelto = (s.desglose?.pieza('devuelto') ?? 0).abs() + s.cambiosDevTar + s.cambiosDevTra;
    final total = abonos + pagados + cobrados - devuelto;
    Color tono(double v) => v == 0 ? CJ.gris2 : CJ.tinta;

    return _tarjetaPc(
      key: const Key('caja_separados_cambios'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _cabezaPc('separados', 'Separados y cambios', plata(total), 'lo que entró aparte de las ventas'),
        const SizedBox(height: 10),
        _cajitaPc([
          _filaPc('Abonos a separados (${s.numAbonos})', plata(abonos), primera: true, color: tono(abonos)),
          _filaPc('Separados pagados (${s.numIngresosSep})', plata(pagados), color: tono(pagados)),
          _filaPc('Cambios cobrados al cliente', plata(cobrados), color: tono(cobrados)),
          _filaPc('Devuelto al cliente', devuelto == 0 ? plata(0) : '−${plata(devuelto)}',
              color: devuelto == 0 ? CJ.gris2 : CJ.ambar2),
        ]),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('El efectivo de aquí ya está sumado en «Debe haber».',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(11.5, color: CJ.gris2)),
        ),
      ]),
    );
  }
}

/// «Mis últimos cierres» del computador (caja abierta y cerrada).
class CierresCajaPc extends StatelessWidget {
  final CajaProvider caja;
  const CierresCajaPc({super.key, required this.caja});

  @override
  Widget build(BuildContext context) {
    final cierres = caja.misCierres;
    Widget cuerpo;
    if (caja.cargandoCierres && cierres.isEmpty) {
      cuerpo = const Center(child: SizedBox(width: 22, height: 22,
          child: CircularProgressIndicator(strokeWidth: 2, color: CJ.verde)));
    } else if (cierres.isEmpty) {
      cuerpo = _vacioPc('🔒', 'Todavía no tienes cierres', 'Cuando cierres la caja, aquí vas a ver si cuadró.');
    } else {
      cuerpo = ListView.builder(
        key: const Key('caja_cierres_lista'),
        padding: EdgeInsets.zero,
        itemCount: cierres.length,
        itemBuilder: (_, i) {
          final s = cierres[i];
          final d = fechaDe(s.fechaCierre) ?? fechaDe(s.fechaApertura);
          final (t, f, c) = estadoCierre(s.diferencia);
          return InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _verDetalleCierre(context, s),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 7),
              decoration: BoxDecoration(
                border: i == 0 ? null : const Border(top: BorderSide(color: CJ.linea)),
              ),
              child: Row(children: [
                Container(
                  width: 28, height: 28,
                  decoration: BoxDecoration(color: CJ.linea, borderRadius: BorderRadius.circular(8)),
                  child: const Icon(Icons.lock_outline_rounded, size: 15, color: CJ.verde),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d == null ? 'Cierre #${s.id}' : cuandoCerro(d),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(13, w: FontWeight.w700)),
                    Text('Vendido ${plata(s.ventasTotal)}', style: ct(11.5, color: CJ.gris2)),
                  ]),
                ),
                ChipCaja(t, fondo: f, color: c),
              ]),
            ),
          );
        },
      );
    }
    return _tarjetaPc(
      key: const Key('caja_mis_cierres'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _tituloPc('📋', 'Mis últimos cierres',
            derecha: cierres.isEmpty ? null : Text('toca uno para ver el detalle', style: ct(12, color: CJ.gris2))),
        const SizedBox(height: 4),
        Expanded(child: cuerpo),
      ]),
    );
  }
}

/// Aviso centrado cuando una lista está vacía.
Widget _vacioPc(String emoji, String titulo, String texto) => Center(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(emoji, style: const TextStyle(fontSize: 24)),
          const SizedBox(height: 6),
          Text(titulo, style: ct(13, w: FontWeight.w700, color: CJ.tinta2)),
          const SizedBox(height: 3),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Text(texto, textAlign: TextAlign.center, style: ct(12, color: CJ.gris2, h: 1.45)),
          ),
        ]),
      ),
    );

/// «la» 1:37 / «las» 9:02 si abrió hoy; nada si fue otro día («el 12 dic…»).
String _articulo(DateTime ap) {
  if (desdeCuando(ap) != horaCorta(ap)) return '';
  return ap.hour % 12 == 1 ? 'la ' : 'las ';
}

(Color, Color) _colorCategoria(String c) {
  switch (c.toLowerCase()) {
    case 'insumos':       return (CJ.ambarFondo, CJ.ambar);
    case 'transporte':    return (CJ.tarjetaF, const Color(0xFF1E40AF));
    case 'publicidad':    return (CJ.transfF, const Color(0xFF5B21B6));
    case 'mantenimiento': return (CJ.azulFondo, CJ.azul);
    default:              return (CJ.linea, CJ.gris);
  }
}

String _capital(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

class _GastosEscritorio extends StatefulWidget {
  final CajaProvider caja;
  final int sesionId;
  const _GastosEscritorio({required this.caja, required this.sesionId});

  @override
  State<_GastosEscritorio> createState() => _GastosEscritorioState();
}

class _GastosEscritorioState extends State<_GastosEscritorio> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.caja.cargarGastosSesion(widget.sesionId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final gastos = widget.caja.gastosSesion;
    double efectivo = 0, total = 0;
    for (final g in gastos) {
      final m = double.tryParse(g['monto']?.toString() ?? '0') ?? 0;
      total += m;
      if (g['metodo_pago']?.toString() == 'efectivo') efectivo += m;
    }
    const cols = [72.0, 0.0, 108.0, 96.0, 90.0];
    Widget fila(List<Widget> celdas) => Row(children: [
          for (var i = 0; i < celdas.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            cols[i] == 0 ? Expanded(child: celdas[i]) : SizedBox(width: cols[i], child: celdas[i]),
          ],
        ]);

    final boton = SizedBox(
      height: 32,
      child: ElevatedButton.icon(
        key: const Key('caja_registrar_gasto'),
        onPressed: () => mostrarRegistrarGasto(context, widget.caja, widget.sesionId),
        icon: const Icon(Icons.add_rounded, size: 16),
        label: Text('Registrar gasto', style: ct(12.5, w: FontWeight.w700, color: CJ.blanco)),
        style: ElevatedButton.styleFrom(
          backgroundColor: CJ.verde, foregroundColor: CJ.blanco, elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        ),
      ),
    );

    Widget cuerpo;
    if (widget.caja.cargandoGastos && gastos.isEmpty) {
      cuerpo = const Center(child: SizedBox(width: 22, height: 22,
          child: CircularProgressIndicator(strokeWidth: 2, color: CJ.verde)));
    } else if (gastos.isEmpty) {
      cuerpo = _vacioPc('🧾', 'No has registrado gastos',
          'Si pagas algo con plata del cajón (un domicilio, insumos…), regístralo aquí para que la caja cuadre.');
    } else {
      cuerpo = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: fila([
            for (final h in ['HORA', 'QUÉ SE PAGÓ', 'TIPO', 'CÓMO', 'VALOR'])
              Text(h, textAlign: h == 'VALOR' ? TextAlign.right : TextAlign.left,
                  style: ct(11, w: FontWeight.w700, color: CJ.gris2, ls: .3)),
          ]),
        ),
        Expanded(
          child: ListView.builder(
            key: const Key('caja_gastos_lista'),
            padding: EdgeInsets.zero,
            itemCount: gastos.length,
            itemBuilder: (_, i) {
              final g = gastos[i];
              final cuando = fechaDe(g['created_at']?.toString() ?? '');
              final cat = g['categoria']?.toString() ?? '';
              final (fondo, color) = _colorCategoria(cat);
              final desc = (g['descripcion']?.toString() ?? '').trim();
              return Container(
                padding: const EdgeInsets.symmetric(vertical: 7),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: CJ.linea))),
                child: fila([
                  Text(cuando == null ? '—' : horaCorta(cuando), style: ct(12.5, color: CJ.gris)),
                  Text(desc.isEmpty ? _capital(cat) : desc, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: ct(13, w: FontWeight.w600)),
                  Align(alignment: Alignment.centerLeft,
                      child: ChipCaja(_capital(cat.isEmpty ? 'otros' : cat), fondo: fondo, color: color)),
                  Text(_capital(g['metodo_pago']?.toString() ?? ''), style: ct(12.5, color: CJ.gris)),
                  Text(plata(double.tryParse(g['monto']?.toString() ?? '0') ?? 0),
                      textAlign: TextAlign.right, style: ct(13, w: FontWeight.w700)),
                ]),
              );
            },
          ),
        ),
        Container(
          padding: const EdgeInsets.only(top: 8),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: CJ.mentaTexto))),
          child: Row(children: [
            Expanded(
              child: Text.rich(TextSpan(children: [
                const TextSpan(text: 'Del cajón salieron '),
                TextSpan(text: plata(efectivo), style: ct(12.5, w: FontWeight.w700)),
                const TextSpan(text: ' en efectivo'),
              ]), style: ct(12.5, color: CJ.gris)),
            ),
            Text('Total  ', style: ct(12.5, w: FontWeight.w700)),
            Text(plata(total), style: ct(14, w: FontWeight.w800)),
          ]),
        ),
      ]);
    }

    return _tarjetaPc(
      key: const Key('caja_gastos'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _tituloPc('💸', 'Gastos del turno', derecha: Row(mainAxisSize: MainAxisSize.min, children: [
          if (gastos.isNotEmpty) ...[
            ChipCaja('${gastos.length}', fondo: CJ.linea, color: CJ.gris),
            const SizedBox(width: 8),
          ],
          boton,
        ])),
        const SizedBox(height: 4),
        Expanded(child: cuerpo),
      ]),
    );
  }
}
