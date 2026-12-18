import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../providers/caja_provider.dart';
import '../../providers/auth_provider.dart';
import 'widgets/caja_estilo.dart';
import 'widgets/caja_helpers.dart';
import 'widgets/caja_cerrada_card.dart';
import 'widgets/caja_abierta_card.dart';
import 'widgets/historial_admin_tab.dart';
import 'widgets/corte_caja_dialog.dart';


class CajaScreen extends StatefulWidget {
  const CajaScreen({super.key});

  @override
  State<CajaScreen> createState() => _CajaScreenState();
}


class _CajaScreenState extends State<CajaScreen>
    with SingleTickerProviderStateMixin {
  final _saldoCtrl    = TextEditingController();
  bool  _cargandoCierre = false;

  late AnimationController _fadeCtrl;
  late Animation<double>   _fadeAnim;

  @override
  void initState() {
    super.initState();

    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 450));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _fadeCtrl.forward();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final auth    = context.read<AuthProvider>();
      final rol     = auth.rol;
      final esAdmin = rol == 'admin' || rol == 'supervisor' || rol == 'superadmin';

      if (!esAdmin) {
        final caja = context.read<CajaProvider>();
        await caja.verificarSesion(auth.tiendaId);
        unawaited(caja.cargarMisCierres(auth.tiendaId));
      }
    });
  }

  @override
  void dispose() {
    _saldoCtrl.dispose();
    _fadeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final caja    = context.watch<CajaProvider>();
    final auth    = context.watch<AuthProvider>();
    final rol     = auth.rol;
    final esAdmin = rol == 'admin' || rol == 'supervisor' || rol == 'superadmin';
    // En el celular el título ya está en la barra de la app; las tarjetas de
    // caja abierta / cerrada muestran el estado.
    final movil = MediaQuery.sizeOf(context).width < 600;

    return LayoutBuilder(builder: (context, c) {
      // Cajero en el computador: pantalla completa con el diseño nuevo
      // (trae su propio encabezado y la barra de abajo).
      if (!esAdmin && c.maxWidth >= 900) {
        return FadeTransition(
          opacity: _fadeAnim,
          child: ColoredBox(
            color: CJ.fondo,
            child: SizedBox.expand(child: caja.cargando && caja.sesionActiva == null
                ? buildLoadingState()
                : caja.cajaAbierta
                    ? CajaAbiertaCard(caja: caja, onCerrarCaja: () => _abrirCorteCaja(caja))
                    : CajaCerradaCard(
                        caja: caja,
                        auth: auth,
                        saldoCtrl: _saldoCtrl,
                        onCajaAbierta: () {},
                        ultimoResumen: caja.ultimoResumenCierre,
                        ultimoMontoFinal: caja.ultimoMontoFinalReal,
                      )),
          ),
        );
      }
      return _general(context, caja, auth, rol, esAdmin, movil);
    });
  }

  Widget _general(BuildContext context, CajaProvider caja, AuthProvider auth,
      String rol, bool esAdmin, bool movil) {
    return FadeTransition(
      opacity: _fadeAnim,
      child: Container(
        color: const Color(0xFFECFDF5),
        child: Padding(
          padding: movil ? const EdgeInsets.fromLTRB(12, 12, 12, 0) : const EdgeInsets.fromLTRB(28, 24, 28, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [

              if (!movil) ...[
                _buildHeader(caja, esAdmin),
                const SizedBox(height: 16),
              ],

              // Mensajes globales (admin y cajero cerrada)
              if (!caja.cajaAbierta) ...[
                if (caja.successMsg.isNotEmpty)
                  buildBanner(caja.successMsg,
                      isError: false, onClose: caja.limpiarMensajes),
                if (caja.errorMsg.isNotEmpty)
                  buildBanner(caja.errorMsg,
                      isError: true, onClose: caja.limpiarMensajes),
              ],

              Expanded(
                child: esAdmin
                    // ── Admin/Supervisor/Superadmin ──────────────────────
                    ? _buildAdminView(rol)
                    // ── Cajero ───────────────────────────────────────────
                    : caja.cargando
                        ? buildLoadingState()
                        : caja.cajaAbierta
                            ? CajaAbiertaCard(
                                caja: caja,
                                onCerrarCaja: () => _abrirCorteCaja(caja),
                              )
                            : Center(
                                child: CajaCerradaCard(
                                  caja: caja,
                                  auth: auth,
                                  saldoCtrl: _saldoCtrl,
                                  onCajaAbierta: () {},
                                  ultimoResumen: caja.ultimoResumenCierre,
                                  ultimoMontoFinal: caja.ultimoMontoFinalReal,
                                ),
                              ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Vista admin ─────────────────────────────────────────────
  Widget _buildAdminView(String rol) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // Chip de sección
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFD1FAE5)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.history_rounded, size: 15, color: Color(0xFF0F172A)),
          const SizedBox(width: 6),
          Text('Historial de turnos',
              style: GoogleFonts.inter(
                  fontWeight: FontWeight.w700, fontSize: 13,
                  color: const Color(0xFF0F172A))),
        ]),
      ),
      const SizedBox(height: 14),
      Expanded(
        child: HistorialAdminTab(esSuperadmin: rol == 'superadmin'),
      ),
    ]);
  }

  // ── Header ──────────────────────────────────────────────────
  Widget _buildHeader(CajaProvider caja, bool esAdmin) {
    final abierta = caja.cajaAbierta && !caja.cargando && !esAdmin;

    return Row(children: [
      Container(
        width: 44, height: 44,
        decoration: BoxDecoration(
          color: esAdmin
              ? const Color(0xFFD1FAE5)
              : abierta
                  ? const Color(0xFF6EE7B7)
                  : const Color(0xFFFEF3C7),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          esAdmin
              ? Icons.history_rounded
              : abierta
                  ? Icons.lock_open_rounded
                  : Icons.point_of_sale_rounded,
          color: esAdmin
              ? const Color(0xFF3F5249)
              : abierta
                  ? const Color(0xFF047857)
                  : const Color(0xFFB45309),
          size: 22,
        ),
      ),
      const SizedBox(width: 14),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Caja',
            style: GoogleFonts.inter(
                fontSize: 22, fontWeight: FontWeight.w700,
                color: const Color(0xFF0F1A14), letterSpacing: -0.3)),
        Text(
          esAdmin
              ? 'Historial de turnos'
              : abierta
                  ? 'Sesión activa'
                  : 'Sin sesión activa',
          style: GoogleFonts.inter(
              fontSize: 13, fontWeight: FontWeight.w500,
              color: esAdmin
                  ? const Color(0xFF6B7A73)
                  : abierta
                      ? const Color(0xFF047857)
                      : const Color(0xFF6B7A73)),
        ),
      ]),
    ]);
  }

  // ── Abrir diálogo de corte ───────────────────────────────────
  // Primero el aviso de «cuenta todo el efectivo»; después el cierre, que
  // trae el resumen del turno él mismo (si no carga, lo dice y deja salir).
  Future<void> _abrirCorteCaja(CajaProvider caja) async {
    if (_cargandoCierre) return;
    _cargandoCierre = true;
    try {
      // Primero se deja la base y se saca lo demás; devuelve la base que quedó.
      final base = await mostrarAvisoAntesDeContar(context);
      if (base == null || !mounted) return;
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => CorteCajaDialog(baseQueda: base),
      );
      if (!mounted) return;
      unawaited(caja.cargarMisCierres(context.read<AuthProvider>().tiendaId));
    } finally {
      _cargandoCierre = false;
    }
  }
}
