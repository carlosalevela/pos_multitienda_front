import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../models/cliente.dart';
import '../../../models/separado.dart';
import '../../../models/tier_model.dart';
import '../../../providers/cliente_provider.dart';
import '../../../services/documento_service.dart';
import '../../../services/tier_service.dart';
import '../../../services/venta_service.dart';
import '../../../utils/file_downloader.dart' show abrirArchivo;
import 'abonar_sheet.dart';
import 'cliente_contacto.dart';
import 'cliente_detalle_movil.dart';
import 'clientes_movil.dart' show CM, cf, compactoPesos, iniciales;
import 'separado_detalle_sheet.dart';
import '../../../widgets/selector_cuenta_abono.dart';

// ─────────────────────────────────────────────────────────────
// Paleta — misma que clientes_screen.dart
// ─────────────────────────────────────────────────────────────
class _Pal {
  static const teal        = Color(0xFF0D9488);
  static const tealSurface = Color(0xFFE8F4F5);
  static const bg          = Color(0xFFF2F5F7);
  static const ink         = Color(0xFF141C22);
  static const inkMid      = Color(0xFF4A5568);
  static const inkLight    = Color(0xFF9DAAB7);
  static const success     = Color(0xFF2E9E6B);
  static const danger      = Color(0xFFE03E3E);

  static const avatarPalette = [
    [Color(0xFF0D9488), Color(0xFF02A8B0)],
    [Color(0xFF5B4CF5), Color(0xFF8B7FF8)],
    [Color(0xFFD97706), Color(0xFFF59E0B)],
    [Color(0xFF059669), Color(0xFF34D399)],
    [Color(0xFFDB2777), Color(0xFFF472B6)],
    [Color(0xFF0284C7), Color(0xFF38BDF8)],
    [Color(0xFF7C3AED), Color(0xFFA78BFA)],
    [Color(0xFFDC2626), Color(0xFFF87171)],
  ];
}

List<Color> _avatarGradient(String nombre) {
  final idx = nombre.isEmpty ? 0 : nombre.codeUnitAt(0) % _Pal.avatarPalette.length;
  return _Pal.avatarPalette[idx];
}

// ─────────────────────────────────────────────────────────────
// ENTRY POINT — llamar desde clientes_screen.dart
// ─────────────────────────────────────────────────────────────
class ClienteDetalleSheet {
  /// En el celular abre una pantalla completa (cabecera con llamar,
  /// WhatsApp y editar, y 4 pestañas); en pantallas medianas, la hoja.
  static void mostrar(
    BuildContext context, {
    required Cliente      cliente,
    required bool         esAdminOSupervisor,
    required VoidCallback onEditar,
    required VoidCallback onDesactivar,
    VoidCallback?         onReactivar,
    String                tiendaNombre = '',
  }) {
    final movil = MediaQuery.sizeOf(context).width < 600;
    final contenido = _ClienteDetalleSheetContent(
      cliente:             cliente,
      esAdminOSupervisor:  esAdminOSupervisor,
      onEditar:            onEditar,
      onDesactivar:        onDesactivar,
      onReactivar:         onReactivar,
      tiendaNombre:        tiendaNombre,
      movil:               movil,
    );
    if (movil) {
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: CM.fondo,
          body: SafeArea(child: contenido),
        ),
      ));
      return;
    }
    showModalBottomSheet(
      context:           context,
      isScrollControlled: true,
      backgroundColor:   Colors.transparent,
      builder: (_) => contenido,
    );
  }
}

// ─────────────────────────────────────────────────────────────
// CONTENIDO DEL SHEET
// ─────────────────────────────────────────────────────────────
class _ClienteDetalleSheetContent extends StatefulWidget {
  final Cliente      cliente;
  final bool         esAdminOSupervisor;
  final VoidCallback onEditar;
  final VoidCallback onDesactivar;
  final VoidCallback? onReactivar;
  final String       tiendaNombre;
  final bool         movil;

  const _ClienteDetalleSheetContent({
    required this.cliente,
    required this.esAdminOSupervisor,
    required this.onEditar,
    required this.onDesactivar,
    this.onReactivar,
    this.tiendaNombre = '',
    this.movil = false,
  });

  @override
  State<_ClienteDetalleSheetContent> createState() =>
      _ClienteDetalleSheetContentState();
}

class _ClienteDetalleSheetContentState
    extends State<_ClienteDetalleSheetContent>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  List<TierModel>            _tiers           = [];
  bool                       _cargandoTiers   = false;
  List<Map<String, dynamic>> _ventasCliente   = [];
  bool                       _cargandoVentas  = false;
  Map<String, dynamic>?      _creditosData;
  bool                       _cargandoCreditos = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: widget.movil ? 4 : 6, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ClienteProvider>().cargarDetalleCliente(widget.cliente.id);
      _cargarTiers();
      _cargarVentasCliente();
      if (widget.cliente.limiteCredito > 0) _cargarCreditos();
    });
  }

  Future<void> _cargarTiers() async {
    setState(() => _cargandoTiers = true);
    final res = await TierService().getTiers();
    if (!mounted) return;
    setState(() {
      _cargandoTiers = false;
      if (res['success'] == true) {
        _tiers = List<TierModel>.from(res['data'] as List);
      }
    });
  }

  Future<void> _cargarVentasCliente() async {
    setState(() => _cargandoVentas = true);
    try {
      final list = await VentaService().listarVentas(
        clienteId: widget.cliente.id,
      );
      if (mounted) setState(() { _ventasCliente = list; _cargandoVentas = false; });
    } catch (_) {
      if (mounted) setState(() => _cargandoVentas = false);
    }
  }

  Future<void> _cargarCreditos() async {
    setState(() => _cargandoCreditos = true);
    final res = await VentaService().getCreditosCliente(widget.cliente.id);
    if (!mounted) return;
    setState(() {
      _cargandoCreditos = false;
      if (res['success'] == true) _creditosData = res['data'] as Map<String, dynamic>;
    });
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    context.read<ClienteProvider>().limpiarDetalleCliente();
    super.dispose();
  }

  // ── Abonar ────────────────────────────────────────────────
  void _mostrarAbonar(Separado sep) {
    final fmt = NumberFormat.currency(locale: 'es_CO', symbol: '\$', decimalDigits: 0);
    AbonarSheet.mostrar(
      context,
      separado:  sep,
      fmt:       fmt,
      onAbonado: () {
        if (mounted) {
          context.read<ClienteProvider>().cargarDetalleCliente(widget.cliente.id);
        }
      },
    );
  }

  // ── Ver recibos de abono guardados ────────────────────────
  Future<void> _verRecibosAbono(Separado sep) async {
    final archivos = await DocumentoService.instance.listar(TipoDocumento.abono);
    final filtrados = archivos
        .where((f) => f.path.contains('abono_${sep.id}_'))
        .toList();

    if (!mounted) return;

    if (filtrados.isEmpty) {
      _showSnack('No hay recibos guardados para SEP-${sep.id}', _Pal.inkLight);
      return;
    }

    if (filtrados.length == 1) {
      final err = await abrirArchivo(filtrados.first.path);
      if (err != null) _showSnack(err, _Pal.danger);
      return;
    }

    // Mostrar lista de recibos
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Recibos de abono — SEP-${sep.id}',
            style: GoogleFonts.plusJakartaSans(
                fontSize: 15, fontWeight: FontWeight.w700)),
        content: SizedBox(
          width: 340,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount:  filtrados.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final f    = filtrados[i];
              final mod  = f.lastModifiedSync().toLocal();
              final hora = '${mod.day}/${mod.month}/${mod.year} '
                  '${mod.hour.toString().padLeft(2,'0')}:'
                  '${mod.minute.toString().padLeft(2,'0')}';
              return ListTile(
                dense: true,
                leading: const Icon(Icons.picture_as_pdf_rounded,
                    color: Color(0xFF0D9488), size: 20),
                title: Text('Abono ${i + 1}',
                    style: GoogleFonts.plusJakartaSans(
                        fontSize: 13, fontWeight: FontWeight.w600)),
                subtitle: Text(hora,
                    style: GoogleFonts.plusJakartaSans(fontSize: 11)),
                onTap: () async {
                  Navigator.pop(ctx);
                  final err = await abrirArchivo(f.path);
                  if (err != null) _showSnack(err, _Pal.danger);
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cerrar',
                style: GoogleFonts.plusJakartaSans(color: _Pal.inkMid)),
          ),
        ],
      ),
    );
  }

  // ── Ver detalle completo / Cambiar producto ───────────────
  void _verDetalle(Separado sep) {
    final fmt = NumberFormat.currency(locale: 'es_CO', symbol: '\$', decimalDigits: 0);
    SeparadoDetalleSheet.mostrar(
      context,
      separado:        sep,
      fmt:             fmt,
      mostrarAcciones: widget.esAdminOSupervisor,
      onAbonar:        () => _mostrarAbonar(sep),
      onCancelar:      () => _confirmarCancelar(sep),
      onProductoCambiado: (_) {
        if (mounted) {
          context.read<ClienteProvider>()
              .cargarDetalleCliente(widget.cliente.id);
        }
      },
    );
  }

  // ── Cancelar ──────────────────────────────────────────────
  Future<void> _confirmarCancelar(Separado sep) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _ConfirmDialog(
        titulo:  '¿Cancelar separado?',
        mensaje: 'Los ${sep.detalles.length} '
                 'producto${sep.detalles.length != 1 ? 's' : ''} vuelven al stock. '
                 '${sep.abonoAcumulado > 0 ? 'No se le devuelve plata: lo abonado '
                     '(\$${NumberFormat('#,##0', 'es_CO').format(sep.abonoAcumulado)}) '
                     'le queda en un bono a su nombre para otra compra. ' : ''}'
                 'Esta acción no se puede deshacer.',
        accion:  'Cancelar separado',
        color:   _Pal.danger,
      ),
    );
    if (ok != true || !mounted) return;
    final prov   = context.read<ClienteProvider>();
    final result = await prov.cancelarSeparado(sep.id);
    if (!mounted) return;
    _showSnack(
      result ? (prov.mensajeCancelacion ?? 'Separado cancelado')
             : (prov.error ?? 'Error al cancelar'),
      result ? _Pal.success : _Pal.danger,
    );
  }

  void _showSnack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg,
          style: GoogleFonts.plusJakartaSans(fontSize: 13)),
      backgroundColor: color,
      behavior:        SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.all(16),
    ));
  }

  @override
  Widget build(BuildContext context) {
    if (widget.movil) return _buildMovil(context);
    final gradient  = _avatarGradient(widget.cliente.nombre);
    final iniciales = [
      widget.cliente.nombre.isNotEmpty   ? widget.cliente.nombre[0]   : '',
      widget.cliente.apellido.isNotEmpty ? widget.cliente.apellido[0] : '',
    ].join().toUpperCase();

    return Consumer<ClienteProvider>(
      builder: (_, prov, __) => Container(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.92),
        decoration: const BoxDecoration(
          color:        Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [

          // Handle
          Center(
            child: Container(
              width:  36, height: 4,
              margin: const EdgeInsets.only(top: 12),
              decoration: BoxDecoration(
                color:        const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Avatar + nombre
          _AvatarHeader(
            cliente:    widget.cliente,
            gradient:   gradient,
            iniciales:  iniciales,
          ),

          // TabBar
          _DetalleTabBar(
            controller:      _tabCtrl,
            separadosCount:  prov.separadosActivos.length,
            historialCount:  prov.historialCliente.length,
            ventasCount:     _ventasCliente.length,
            tieneTier:       widget.cliente.tierInfo != null,
            tieneCredito:    widget.cliente.limiteCredito > 0,
            deudaCredito:    (_creditosData?['deuda_total'] as num?)?.toDouble() ?? 0,
          ),

          const Divider(height: 1, color: Color(0xFFEBEFF3)),

          // Contenido
          Flexible(
            child: prov.cargandoDetalle
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(40),
                      child: CircularProgressIndicator(
                          color: _Pal.teal, strokeWidth: 2.5),
                    ),
                  )
                : TabBarView(
                    controller: _tabCtrl,
                    children: [

                      // Tab 1 — Información
                      SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                        child: Column(children: [
                          _InfoCard(cliente: widget.cliente),
                          if (widget.esAdminOSupervisor) ...[
                            const SizedBox(height: 16),
                            _AccionesBotones(
                              onEditar:     widget.onEditar,
                              onDesactivar: widget.onDesactivar,
                            ),
                          ],
                        ]),
                      ),

                      // Tab 2 — Separados activos
                      prov.separadosActivos.isEmpty
                          ? const _TabVacio(
                              icon:    Icons.inventory_2_outlined,
                              mensaje: 'Sin separados activos',
                              sub:     'Los separados activos de este cliente\naparecerán aquí.',
                            )
                          : _SeparadosTab(
                              separados:     prov.separadosActivos,
                              esAdmin:       widget.esAdminOSupervisor,
                              onAbonar:      _mostrarAbonar,
                              onCancelar:    _confirmarCancelar,
                              onVerRecibos:  _verRecibosAbono,
                              onVerDetalle:  _verDetalle,
                            ),

                      // Tab 3 — Historial
                      prov.historialCliente.isEmpty
                          ? const _TabVacio(
                              icon:    Icons.history_rounded,
                              mensaje: 'Sin historial',
                              sub:     'Los separados completados y cancelados\naparecerán aquí.',
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                              itemCount: prov.historialCliente.length,
                              itemBuilder: (_, i) =>
                                  _HistorialCard(separado: prov.historialCliente[i]),
                            ),

                      // Tab 4 — Fidelización
                      _TabFidelizacion(
                        cliente:        widget.cliente,
                        tiers:          _tiers,
                        cargandoTiers:  _cargandoTiers,
                      ),

                      // Tab 5 — Compras (historial de ventas)
                      _TabCompras(
                        ventas:          _ventasCliente,
                        cargando:        _cargandoVentas,
                        onRefresh:       _cargarVentasCliente,
                      ),

                      // Tab 6 — Crédito
                      _TabCredito(
                        cliente:          widget.cliente,
                        creditosData:     _creditosData,
                        cargando:         _cargandoCreditos,
                        onRefresh:        _cargarCreditos,
                        onSnack:          _showSnack,
                      ),
                    ],
                  ),
          ),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// CELULAR: cabecera y 4 pestañas
// ─────────────────────────────────────────────────────────────

extension _Movil on _ClienteDetalleSheetContentState {
  Widget _buildMovil(BuildContext context) {
    final c = widget.cliente;
    return Consumer<ClienteProvider>(builder: (_, prov, _) {
      final deudaCredito = (_creditosData?['deuda_total'] as num?)?.toDouble()
          ?? c.saldos?.credito ?? 0;
      final deudaSeparados = prov.cargandoDetalle
          ? (c.saldos?.separados ?? 0)
          : prov.separadosActivos.fold<double>(0, (a, s) => a + s.saldoPendiente);
      final debe = deudaSeparados + deudaCredito;
      final activos = prov.separadosActivos;
      final historial = prov.historialCliente;
      return Column(children: [
        _CabeceraMovil(
          cliente: c,
          debe: debe,
          puedeEditar: widget.esAdminOSupervisor,
          onVolver: () => Navigator.of(context).maybePop(),
          onLlamar: () => llamarCliente(context, c),
          onWhatsApp: () => escribirWhatsApp(context,
              c.copyWith(saldos: SaldosCliente(
                separados: deudaSeparados,
                separadosActivos: activos.length,
                proximoVencimiento: c.saldos?.proximoVencimiento,
                credito: deudaCredito,
              )), widget.tiendaNombre),
          onEditar: widget.onEditar,
        ),
        Container(
          color: Colors.white,
          child: TabBar(
            controller: _tabCtrl,
            labelColor: CM.verdeOs,
            unselectedLabelColor: CM.gris,
            indicatorColor: CM.verde,
            indicatorWeight: 2.5,
            labelPadding: EdgeInsets.zero,
            labelStyle: cf(size: 12.5, w: FontWeight.w800),
            unselectedLabelStyle: cf(size: 12.5, w: FontWeight.w600),
            tabs: [
              _tab('Separados', activos.length),
              _tab('Crédito', deudaCredito > 0 ? 1 : 0),
              _tab('Compras', _ventasCliente.length),
              const Tab(text: 'Datos'),
            ],
          ),
        ),
        const Divider(height: 1, color: CM.borde),
        Expanded(
          child: prov.cargandoDetalle
              ? const Center(child: CircularProgressIndicator(color: CM.verde))
              : TabBarView(controller: _tabCtrl, children: [
                  SeparadosMovil(
                    activos: activos,
                    historial: historial,
                    hoy: DateTime.now(),
                    esAdmin: widget.esAdminOSupervisor,
                    onAbonar: _mostrarAbonar,
                    onRecibos: _verRecibosAbono,
                    onDetalle: _verDetalle,
                    onCancelar: _confirmarCancelar,
                  ),
                  CreditoMovil(
                    cliente: c,
                    datos: _creditosData,
                    cargando: _cargandoCreditos,
                    onAbonar: _abonarCreditoMovil,
                    onRefrescar: _cargarCreditos,
                  ),
                  ComprasMovil(
                    ventas: _ventasCliente,
                    cargando: _cargandoVentas,
                    onRefrescar: _cargarVentasCliente,
                  ),
                  DatosMovil(
                    cliente: c,
                    tiers: _tiers,
                    puedeEditar: widget.esAdminOSupervisor,
                    onEditar: widget.onEditar,
                    onDesactivar: widget.onDesactivar,
                    onReactivar: widget.onReactivar,
                  ),
                ]),
        ),
      ]);
    });
  }

  void _abonarCreditoMovil(Map<String, dynamic> venta) {
    final saldo = (venta['saldo_pendiente'] as num?)?.toDouble() ?? 0;
    if (saldo <= 0) return;
    showModalBottomSheet(
      context:            context,
      isScrollControlled: true,
      backgroundColor:    Colors.transparent,
      builder: (ctx) => AbonarCreditoSheet(
        ventaId:        venta['id'] as int,
        numeroFactura:  '${venta['numero_factura'] ?? 'Venta ${venta['id']}'}',
        saldoPendiente: saldo,
        tiendaId:       venta['tienda_id'] as int?,
        onAbonar: (monto, metodo, cuenta) async {
          final res = await VentaService().abonarCredito(
              ventaId: venta['id'] as int, monto: monto, metodo: metodo, cuentaDestino: cuenta);
          if (!ctx.mounted) return;
          Navigator.pop(ctx);
          _showSnack(
            res['success'] == true
                ? 'Abono registrado correctamente'
                : (res['error'] ?? 'Error al registrar abono'),
            res['success'] == true ? _Pal.success : _Pal.danger,
          );
          if (res['success'] == true) _cargarCreditos();
        },
      ),
    );
  }

  Tab _tab(String t, int n) => Tab(
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(t),
          if (n > 0) ...[
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: CM.borde, borderRadius: BorderRadius.circular(8)),
              child: Text('$n', style: cf(size: 10, w: FontWeight.w800, color: CM.verdeOs)),
            ),
          ],
        ]),
      );
}

class _CabeceraMovil extends StatelessWidget {
  final Cliente cliente;
  final double debe;
  final bool puedeEditar;
  final VoidCallback onVolver, onLlamar, onWhatsApp, onEditar;

  const _CabeceraMovil({required this.cliente, required this.debe, required this.puedeEditar,
      required this.onVolver, required this.onLlamar, required this.onWhatsApp, required this.onEditar});

  @override
  Widget build(BuildContext context) {
    final c = cliente;
    final tier = c.tierInfo;
    Widget accion(String t, IconData i, Color col, VoidCallback f) => Expanded(
          child: OutlinedButton.icon(
            onPressed: f,
            icon: Icon(i, size: 17, color: col),
            label: Text(t, maxLines: 1, style: cf(size: 12.5, w: FontWeight.w800, color: col)),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 42),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              side: const BorderSide(color: CM.borde2, width: 1.5),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        );
    Widget dato(String t, String v, {Color col = CM.oscuro, Color bg = Colors.white, Color borde = CM.borde}) =>
        Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borde, width: 1.5)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: cf(size: 10.5, w: FontWeight.w600, color: CM.gris2)),
              const SizedBox(height: 2),
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                  child: Text(v, style: cf(size: 16, w: FontWeight.w800, color: col))),
            ]),
          ),
        );
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(6, 4, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          IconButton(tooltip: 'Volver', onPressed: onVolver,
              icon: const Icon(Icons.arrow_back_rounded, color: CM.verdeOs)),
          Text('Cliente', style: cf(size: 15, w: FontWeight.w800, color: CM.oscuro)),
        ]),
        Padding(
          padding: const EdgeInsets.only(left: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(
                width: 54, height: 54,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.activo ? CM.borde : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(16)),
                child: Text(iniciales(c), style: cf(size: 19, w: FontWeight.w800,
                    color: c.activo ? CM.verdeOs : CM.gris2)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.nombreCompleto, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: cf(size: 18, w: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text([
                    if (c.telefono.isNotEmpty) telefonoBonito(c.telefono),
                    if ((c.cedulaNit ?? '').isNotEmpty) 'C.C. ${c.cedulaNit}',
                    if (!c.activo) 'Inactivo',
                  ].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: cf(size: 12, color: CM.gris)),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              accion('Llamar', Icons.phone_outlined, CM.verdeOs, onLlamar),
              const SizedBox(width: 8),
              accion('WhatsApp', Icons.chat_outlined, const Color(0xFF15803D), onWhatsApp),
              if (puedeEditar) ...[
                const SizedBox(width: 8),
                accion('Editar', Icons.edit_outlined, CM.verdeOs, onEditar),
              ],
            ]),
            const SizedBox(height: 10),
            Row(children: [
              debe > 0
                  ? dato('Debe', pesosCO(debe), col: CM.rojo, bg: const Color(0xFFFFF1F2),
                      borde: const Color(0xFFFECDD3))
                  : dato('Debe', 'Al día', col: CM.verdeOs),
              const SizedBox(width: 8),
              dato('Compró', compactoPesos(c.totalAcumulado)),
              const SizedBox(width: 8),
              dato('Nivel', tier?.nombre ?? '—', col: const Color(0xFF334155)),
            ]),
          ]),
        ),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// AVATAR HEADER
// ─────────────────────────────────────────────────────────────
class _AvatarHeader extends StatelessWidget {
  final Cliente      cliente;
  final List<Color>  gradient;
  final String       iniciales;

  const _AvatarHeader({
    required this.cliente,
    required this.gradient,
    required this.iniciales,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width:   double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            gradient[0].withOpacity(0.07),
            gradient[1].withOpacity(0.02),
          ],
          begin: Alignment.topLeft,
          end:   Alignment.bottomRight,
        ),
      ),
      child: Row(children: [
        Container(
          width:  56, height: 56,
          decoration: BoxDecoration(
            gradient:     LinearGradient(colors: gradient),
            borderRadius: BorderRadius.circular(17),
            boxShadow: [
              BoxShadow(
                color:      gradient[0].withOpacity(0.30),
                blurRadius: 12,
                offset:     const Offset(0, 4),
              ),
            ],
          ),
          child: Center(
            child: Text(iniciales,
                style: GoogleFonts.plusJakartaSans(
                    color:      Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize:   19)),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(cliente.nombreCompleto,
                  style: GoogleFonts.plusJakartaSans(
                      fontSize:   17,
                      fontWeight: FontWeight.w800,
                      color:      _Pal.ink)),
              const SizedBox(height: 5),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: cliente.activo
                      ? _Pal.teal.withOpacity(0.10)
                      : const Color(0xFFF0F0F0),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: cliente.activo
                        ? _Pal.teal.withOpacity(0.25)
                        : const Color(0xFFE0E0E0),
                  ),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(
                    cliente.activo
                        ? Icons.check_circle_rounded
                        : Icons.remove_circle_rounded,
                    size:  11,
                    color: cliente.activo ? _Pal.teal : _Pal.inkLight,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    cliente.activo ? 'Activo' : 'Inactivo',
                    style: GoogleFonts.plusJakartaSans(
                        fontSize:   10,
                        fontWeight: FontWeight.w700,
                        color: cliente.activo ? _Pal.teal : _Pal.inkLight),
                  ),
                ]),
              ),
            ],
          ),
        ),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// TAB BAR
// ─────────────────────────────────────────────────────────────
class _DetalleTabBar extends StatelessWidget {
  final TabController controller;
  final int           separadosCount;
  final int           historialCount;
  final int           ventasCount;
  final bool          tieneTier;
  final bool          tieneCredito;
  final double        deudaCredito;

  const _DetalleTabBar({
    required this.controller,
    required this.separadosCount,
    required this.historialCount,
    required this.ventasCount,
    required this.tieneTier,
    required this.tieneCredito,
    required this.deudaCredito,
  });

  Widget _badge(int count, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
        color: color, borderRadius: BorderRadius.circular(10)),
    child: Text('$count',
        style: const TextStyle(
            color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800)),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      child: TabBar(
        controller:           controller,
        isScrollable:         true,
        tabAlignment:         TabAlignment.start,
        labelColor:           _Pal.teal,
        unselectedLabelColor: _Pal.inkLight,
        indicatorColor:       _Pal.teal,
        indicatorWeight:      2.5,
        labelStyle:           GoogleFonts.plusJakartaSans(
            fontSize: 11, fontWeight: FontWeight.w700),
        unselectedLabelStyle: GoogleFonts.plusJakartaSans(
            fontSize: 11, fontWeight: FontWeight.w600),
        tabs: [
          const Tab(text: 'Información'),
          Tab(
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Text('Separados'),
              if (separadosCount > 0) ...[
                const SizedBox(width: 5),
                _badge(separadosCount, _Pal.teal),
              ],
            ]),
          ),
          Tab(
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Text('Historial'),
              if (historialCount > 0) ...[
                const SizedBox(width: 5),
                _badge(historialCount, _Pal.inkLight),
              ],
            ]),
          ),
          Tab(
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(tieneTier ? Icons.star_rounded : Icons.star_outline_rounded,
                  size: 14),
              const SizedBox(width: 4),
              const Text('Fideliz.'),
            ]),
          ),
          Tab(
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Text('Compras'),
              if (ventasCount > 0) ...[
                const SizedBox(width: 5),
                _badge(ventasCount, _Pal.teal),
              ],
            ]),
          ),
          Tab(
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.handshake_rounded, size: 14),
              const SizedBox(width: 4),
              const Text('Crédito'),
              if (tieneCredito && deudaCredito > 0) ...[
                const SizedBox(width: 5),
                _badge(1, const Color(0xFF7C3AED)),
              ],
            ]),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// INFO CARD
// ─────────────────────────────────────────────────────────────
class _InfoCard extends StatelessWidget {
  final Cliente cliente;
  const _InfoCard({required this.cliente});

  @override
  Widget build(BuildContext context) {
    return Container(
      width:   double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color:        const Color(0xFFF8FAFB),
        borderRadius: BorderRadius.circular(16),
        border:       Border.all(color: const Color(0xFFEBEFF3)),
      ),
      child: Column(children: [
        if (cliente.cedulaNit?.isNotEmpty ?? false)
          _InfoRow(Icons.badge_outlined,       'Cédula',     cliente.cedulaNit!),
        if (cliente.telefono.isNotEmpty)
          _InfoRow(Icons.phone_rounded,        'Teléfono',   cliente.telefono),
        if (cliente.email.isNotEmpty)
          _InfoRow(Icons.email_outlined,       'Email',      cliente.email),
        if (cliente.direccion.isNotEmpty)
          _InfoRow(Icons.location_on_outlined, 'Dirección',  cliente.direccion,
              isLast: true),
      ]),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String   label;
  final String   value;
  final bool     isLast;
  const _InfoRow(this.icon, this.label, this.value, {this.isLast = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width:  32, height: 32,
          decoration: BoxDecoration(
            color:        _Pal.teal.withOpacity(0.08),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 15, color: _Pal.teal),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 10, color: _Pal.inkLight,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(value,
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 13, color: _Pal.ink,
                    fontWeight: FontWeight.w600)),
          ]),
        ),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// BOTONES EDITAR / DESACTIVAR
// ─────────────────────────────────────────────────────────────
class _AccionesBotones extends StatelessWidget {
  final VoidCallback onEditar;
  final VoidCallback onDesactivar;
  const _AccionesBotones({required this.onEditar, required this.onDesactivar});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Expanded(
        child: OutlinedButton.icon(
          onPressed: onEditar,
          icon:  const Icon(Icons.edit_rounded, size: 16),
          label: Text('Editar',
              style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700, fontSize: 13)),
          style: OutlinedButton.styleFrom(
            foregroundColor: _Pal.teal,
            side:    const BorderSide(color: _Pal.teal),
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape:   RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13)),
          ),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: ElevatedButton.icon(
          onPressed: onDesactivar,
          icon:  const Icon(Icons.person_off_rounded, size: 16),
          label: Text('Desactivar',
              style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700, fontSize: 13)),
          style: ElevatedButton.styleFrom(
            backgroundColor: _Pal.danger,
            foregroundColor: Colors.white,
            elevation:       0,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13)),
          ),
        ),
      ),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────
// TAB VACÍO
// ─────────────────────────────────────────────────────────────
class _TabVacio extends StatelessWidget {
  final IconData icon;
  final String   mensaje;
  final String   sub;
  const _TabVacio({
    required this.icon,
    required this.mensaje,
    required this.sub,
  });

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width:  64, height: 64,
          decoration: BoxDecoration(
            color:        _Pal.teal.withOpacity(0.08),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(icon, size: 30, color: _Pal.teal.withOpacity(0.5)),
        ),
        const SizedBox(height: 14),
        Text(mensaje,
            style: GoogleFonts.plusJakartaSans(
                fontSize: 15, fontWeight: FontWeight.w700, color: _Pal.ink)),
        const SizedBox(height: 6),
        Text(sub,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
                fontSize: 12, color: _Pal.inkLight)),
      ]),
    ),
  );
}

// ─────────────────────────────────────────────────────────────
// SEPARADO CARD
// ─────────────────────────────────────────────────────────────
class _SeparadoCard extends StatelessWidget {
  final Separado     separado;
  final bool         esAdmin;
  final VoidCallback onAbonar;
  final VoidCallback onCancelar;
  final VoidCallback onVerRecibos;
  final VoidCallback onVerDetalle;

  const _SeparadoCard({
    required this.separado,
    required this.esAdmin,
    required this.onAbonar,
    required this.onCancelar,
    required this.onVerRecibos,
    required this.onVerDetalle,
  });

  static final _fmt    = NumberFormat.currency(
      locale: 'es_CO', symbol: '\$', decimalDigits: 0);
  static final _fmtFec = DateFormat('dd MMM yyyy', 'es');

  Color get _progresoColor {
    final p = separado.progreso;
    if (p >= 1.0) return _Pal.success;
    if (p >= 0.5) return _Pal.teal;
    return const Color(0xFFD97706);
  }

  @override
  Widget build(BuildContext context) {
    final sep     = separado;
    final vencido = sep.fechaLimite != null &&
        DateTime.tryParse(sep.fechaLimite!)?.isBefore(DateTime.now()) == true;

    return Container(
      margin:  const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color:        Colors.white,
        borderRadius: BorderRadius.circular(16),
        border:       Border.all(
          color: vencido
              ? _Pal.danger.withOpacity(0.35)
              : const Color(0xFFEBEFF3),
        ),
        boxShadow: [
          BoxShadow(
            color:      Colors.black.withOpacity(0.04),
            blurRadius: 8, offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

        // Cabecera
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color:        _Pal.teal.withOpacity(0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text('SEP-${sep.id}',
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 11, fontWeight: FontWeight.w800,
                    color: _Pal.teal)),
          ),
          const SizedBox(width: 8),
          if (sep.fechaLimite != null) ...[
            Icon(
              vencido ? Icons.warning_rounded : Icons.event_rounded,
              size:  13,
              color: vencido ? _Pal.danger : _Pal.inkLight,
            ),
            const SizedBox(width: 3),
            Text(
              _fmtFec.format(DateTime.parse(sep.fechaLimite!)),
              style: GoogleFonts.plusJakartaSans(
                  fontSize: 11, fontWeight: FontWeight.w600,
                  color: vencido ? _Pal.danger : _Pal.inkLight),
            ),
          ],
          const Spacer(),
          if (sep.empleadoNombre != null)
            Text(sep.empleadoNombre!,
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 10, color: _Pal.inkLight)),
        ]),

        const SizedBox(height: 10),

        // Productos
        ...sep.detalles.map((d) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [
            const Icon(Icons.circle, size: 5, color: _Pal.inkLight),
            const SizedBox(width: 7),
            Expanded(
              child: Text(d.productoNombre,
                  style: GoogleFonts.plusJakartaSans(
                      fontSize: 12, color: _Pal.inkMid)),
            ),
            Text(
              '×${d.cantidad % 1 == 0 ? d.cantidad.toInt() : d.cantidad}  '
              '${_fmt.format(d.subtotal)}',
              style: GoogleFonts.plusJakartaSans(
                  fontSize: 11, color: _Pal.inkMid),
            ),
          ]),
        )),

        const SizedBox(height: 10),

        // Totales
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Total',
                  style: GoogleFonts.plusJakartaSans(
                      fontSize: 10, color: _Pal.inkLight)),
              Text(_fmt.format(sep.total),
                  style: GoogleFonts.plusJakartaSans(
                      fontSize: 14, fontWeight: FontWeight.w800,
                      color: _Pal.ink)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('Abonado',
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 10, color: _Pal.inkLight)),
            Text(_fmt.format(sep.abonoAcumulado),
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 13, fontWeight: FontWeight.w700,
                    color: _Pal.success)),
          ]),
          const SizedBox(width: 16),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('Saldo',
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 10, color: _Pal.inkLight)),
            Text(_fmt.format(sep.saldoPendiente),
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 13, fontWeight: FontWeight.w700,
                    color: _Pal.danger)),
          ]),
        ]),

        const SizedBox(height: 10),

        // Barra de progreso
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value:           sep.progreso,
            minHeight:       6,
            backgroundColor: const Color(0xFFEBEFF3),
            valueColor:      AlwaysStoppedAnimation(_progresoColor),
          ),
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerRight,
          child: Text('${(sep.progreso * 100).toStringAsFixed(0)}% pagado',
              style: GoogleFonts.plusJakartaSans(
                  fontSize: 10, color: _Pal.inkLight)),
        ),

        const SizedBox(height: 10),

        // Botones
        Row(children: [
          Expanded(
            child: ElevatedButton.icon(
              onPressed: onAbonar,
              icon:  const Icon(Icons.add_rounded, size: 15),
              label: Text('Abonar',
                  style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w700, fontSize: 12)),
              style: ElevatedButton.styleFrom(
                backgroundColor: _Pal.teal,
                foregroundColor: Colors.white,
                elevation:       0,
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Ver detalles / cambiar producto
          Tooltip(
            message: 'Ver detalles / cambiar producto',
            child: OutlinedButton(
              onPressed: onVerDetalle,
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF2563EB),
                side: BorderSide(
                    color: const Color(0xFF2563EB).withOpacity(0.4)),
                padding: const EdgeInsets.symmetric(
                    vertical: 10, horizontal: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: const Icon(Icons.open_in_new_rounded, size: 16),
            ),
          ),
          const SizedBox(width: 8),
          // Botón Ver recibos de abono
          Tooltip(
            message: 'Ver recibos de abono',
            child: OutlinedButton(
              onPressed: onVerRecibos,
              style: OutlinedButton.styleFrom(
                foregroundColor: _Pal.teal,
                side:    BorderSide(color: _Pal.teal.withOpacity(0.4)),
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                shape:   RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: const Icon(Icons.receipt_long_rounded, size: 16),
            ),
          ),
          if (esAdmin) ...[
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: onCancelar,
              icon:  const Icon(Icons.cancel_outlined, size: 15),
              label: Text('Cancelar',
                  style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w700, fontSize: 12)),
              style: OutlinedButton.styleFrom(
                foregroundColor: _Pal.danger,
                side:    BorderSide(color: _Pal.danger.withOpacity(0.5)),
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape:   RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ]),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// HISTORIAL CARD
// ─────────────────────────────────────────────────────────────
class _HistorialCard extends StatelessWidget {
  final Separado separado;
  const _HistorialCard({required this.separado});

  static final _fmt    = NumberFormat.currency(
      locale: 'es_CO', symbol: '\$', decimalDigits: 0);
  static final _fmtFec = DateFormat('dd MMM yyyy · HH:mm', 'es');

  @override
  Widget build(BuildContext context) {
    final sep       = separado;
    final cancelado = sep.esCancelado;

    return Container(
      margin:  const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color:        cancelado ? const Color(0xFFFAFAFA) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border:       Border.all(color: const Color(0xFFEBEFF3)),
      ),
      child: Row(children: [
        Container(
          width:  40, height: 40,
          decoration: BoxDecoration(
            color: cancelado
                ? const Color(0xFFF0F0F0)
                : _Pal.success.withOpacity(0.10),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            cancelado ? Icons.cancel_rounded : Icons.check_circle_rounded,
            size:  20,
            color: cancelado ? _Pal.inkLight : _Pal.success,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('SEP-${sep.id}',
                  style: GoogleFonts.plusJakartaSans(
                      fontSize: 13, fontWeight: FontWeight.w700,
                      color: cancelado ? _Pal.inkLight : _Pal.ink)),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: cancelado
                      ? const Color(0xFFF0F0F0)
                      : _Pal.success.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  cancelado ? 'Cancelado' : 'Pagado',
                  style: GoogleFonts.plusJakartaSans(
                      fontSize: 9, fontWeight: FontWeight.w700,
                      color: cancelado ? _Pal.inkLight : _Pal.success),
                ),
              ),
            ]),
            const SizedBox(height: 3),
            Text(
              '${sep.detalles.length} producto${sep.detalles.length != 1 ? 's' : ''}',
              style: GoogleFonts.plusJakartaSans(
                  fontSize: 11, color: _Pal.inkLight),
            ),
            const SizedBox(height: 2),
            Text(_fmtFec.format(sep.createdAt),
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 10, color: _Pal.inkLight)),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(_fmt.format(sep.total),
              style: GoogleFonts.plusJakartaSans(
                  fontSize: 14, fontWeight: FontWeight.w800,
                  color: cancelado ? _Pal.inkLight : _Pal.ink)),
          if (!cancelado)
            Text('Abonado: ${_fmt.format(sep.abonoAcumulado)}',
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 10, color: _Pal.success)),
        ]),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// TAB COMPRAS — historial de ventas del cliente
// ─────────────────────────────────────────────────────────────
class _TabCompras extends StatelessWidget {
  final List<Map<String, dynamic>> ventas;
  final bool     cargando;
  final VoidCallback onRefresh;

  const _TabCompras({
    required this.ventas,
    required this.cargando,
    required this.onRefresh,
  });

  static final _fmt     = NumberFormat('#,##0', 'es_CO');
  static final _fmtDate = DateFormat('d MMM yyyy', 'es');
  static final _fmtHora = DateFormat('HH:mm', 'es');

  static double _toDouble(dynamic v) {
    if (v == null) return 0.0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }

  @override
  Widget build(BuildContext context) {
    if (cargando) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(40),
          child: CircularProgressIndicator(color: _Pal.teal, strokeWidth: 2.5),
        ),
      );
    }

    if (ventas.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 64, height: 64,
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Icon(Icons.shopping_bag_outlined,
                  size: 30, color: Color(0xFF94A3B8)),
            ),
            const SizedBox(height: 16),
            Text('Sin compras registradas',
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 14, fontWeight: FontWeight.w700,
                    color: _Pal.inkMid)),
            const SizedBox(height: 6),
            Text('Las ventas asociadas a este cliente\naparecerán aquí.',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 12, color: _Pal.inkLight)),
          ],
        ),
      );
    }

    final completadas = ventas.where((v) => v['estado'] == 'completada').length;
    final totalGastado = ventas
        .where((v) => v['estado'] == 'completada')
        .fold<double>(0, (s, v) => s + _toDouble(v['total']));

    return RefreshIndicator(
      color: _Pal.teal,
      onRefresh: () async => onRefresh(),
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        itemCount: ventas.length + 1,
        itemBuilder: (_, i) {
          if (i == 0) {
            // ── KPIs ──────────────────────────────────
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(children: [
                Expanded(child: _kpiCard(
                  '\$${_fmt.format(totalGastado)}',
                  'Total gastado',
                  _Pal.teal, _Pal.tealSurface,
                  Icons.payments_rounded,
                )),
                const SizedBox(width: 10),
                Expanded(child: _kpiCard(
                  '$completadas',
                  'Compras realizadas',
                  const Color(0xFF2E9E6B),
                  const Color(0xFFDCFCE7),
                  Icons.receipt_rounded,
                )),
              ]),
            );
          }

          // ── Tarjeta de venta ───────────────────────
          final v       = ventas[i - 1];
          final id      = v['id'] as int;
          final nroFact = v['numero_factura'] as String? ?? '#$id';
          final total   = _toDouble(v['total']);
          final metodo  = v['metodo_pago'] as String? ?? '';
          final estado  = v['estado'] as String? ?? 'completada';
          final anulada = estado == 'anulada';
          final createdAt = v['created_at'] as String?;
          DateTime? dt;
          try {
            dt = createdAt != null ? DateTime.parse(createdAt).toLocal() : null;
          } catch (_) {}

          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: anulada ? const Color(0xFFFFF8F7) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: anulada
                      ? _Pal.danger.withValues(alpha: 0.2)
                      : const Color(0xFFEBEFF3),
                ),
              ),
              child: Row(children: [
                Container(
                  width: 40, height: 40,
                  decoration: BoxDecoration(
                    color: anulada ? const Color(0xFFFFDAD6) : _Pal.tealSurface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(_iconMetodo(metodo), size: 18,
                      color: anulada ? _Pal.danger : _Pal.teal),
                ),
                const SizedBox(width: 12),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Text(nroFact,
                          style: GoogleFonts.plusJakartaSans(
                              fontSize: 13, fontWeight: FontWeight.w700,
                              color: anulada ? _Pal.inkLight : _Pal.ink)),
                      const Spacer(),
                      Text('\$${_fmt.format(total)}',
                          style: GoogleFonts.plusJakartaSans(
                              fontSize: 14, fontWeight: FontWeight.w800,
                              color: anulada ? _Pal.inkLight : _Pal.teal)),
                    ]),
                    const SizedBox(height: 4),
                    Row(children: [
                      if (dt != null) ...[
                        Expanded(
                          child: Text('${_fmtDate.format(dt)} · ${_fmtHora.format(dt)}',
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11, color: _Pal.inkLight)),
                        ),
                      ],
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: anulada
                              ? const Color(0xFFFFDAD6)
                              : const Color(0xFFDCFCE7),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          anulada ? 'Anulada' : 'Completada',
                          style: GoogleFonts.plusJakartaSans(
                              fontSize: 9, fontWeight: FontWeight.w800,
                              color: anulada ? _Pal.danger
                                  : const Color(0xFF2E9E6B)),
                        ),
                      ),
                    ]),
                  ],
                )),
              ]),
            ),
          );
        },
      ),
    );
  }

  Widget _kpiCard(String value, String label, Color color, Color bg, IconData icon) =>
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFEBEFF3)),
        ),
        child: Row(children: [
          Container(
            width: 32, height: 32,
            decoration: BoxDecoration(color: bg,
                borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: GoogleFonts.plusJakartaSans(
                  fontSize: 14, fontWeight: FontWeight.w800, color: color)),
              Text(label, style: GoogleFonts.plusJakartaSans(
                  fontSize: 9, color: _Pal.inkLight),
                  maxLines: 2, overflow: TextOverflow.ellipsis),
            ],
          )),
        ]),
      );

  IconData _iconMetodo(String m) {
    return switch (m) {
      'efectivo'      => Icons.payments_outlined,
      'tarjeta'       => Icons.credit_card_outlined,
      'transferencia' => Icons.account_balance_outlined,
      'mixto'         => Icons.swap_horiz_rounded,
      _               => Icons.shopping_bag_outlined,
    };
  }
}

// ─────────────────────────────────────────────────────────────
// TAB FIDELIZACIÓN
// ─────────────────────────────────────────────────────────────
class _TabFidelizacion extends StatelessWidget {
  final Cliente        cliente;
  final List<TierModel> tiers;
  final bool           cargandoTiers;

  const _TabFidelizacion({
    required this.cliente,
    required this.tiers,
    required this.cargandoTiers,
  });

  static final _fmtCop = NumberFormat.currency(
      locale: 'es_CO', symbol: '\$', decimalDigits: 0);

  Color _tierColor(String hex) =>
      Color(int.parse(hex.replaceFirst('#', '0xFF')));

  @override
  Widget build(BuildContext context) {
    if (cargandoTiers) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Center(
            child: Padding(
              padding: EdgeInsets.all(40),
              child: CircularProgressIndicator(color: _Pal.teal, strokeWidth: 2.5),
            ),
          ),
        ]),
      );
    }

    final tierActual = cliente.tierInfo;
    final acumulado  = cliente.totalAcumulado;

    // Encuentra el modelo completo del tier actual y el siguiente
    TierModel? modelActual;
    TierModel? modelSiguiente;
    if (tierActual != null && tiers.isNotEmpty) {
      final sorted = [...tiers]..sort((a, b) =>
          a.umbralMin.compareTo(b.umbralMin));
      try {
        modelActual = sorted.firstWhere((t) => t.id == tierActual.id);
      } catch (_) {}
      if (modelActual != null) {
        final idx = sorted.indexOf(modelActual);
        if (idx + 1 < sorted.length) modelSiguiente = sorted[idx + 1];
      }
    }

    // Barra de progreso
    double progreso = 0;
    double falta    = 0;
    if (modelActual != null) {
      final min = modelActual.umbralMin;
      final max = modelSiguiente?.umbralMin ?? modelActual.umbralMax;
      if (max != null && max > min) {
        progreso = ((acumulado - min) / (max - min)).clamp(0.0, 1.0);
        falta    = (max - acumulado).clamp(0, double.infinity);
      } else {
        progreso = 1.0; // nivel máximo
      }
    } else if (tiers.isNotEmpty) {
      // Aún sin tier — buscar el primer umbral
      final sorted = [...tiers]..sort((a, b) =>
          a.umbralMin.compareTo(b.umbralMin));
      final primero = sorted.first;
      if (primero.umbralMin > 0) {
        progreso = (acumulado / primero.umbralMin).clamp(0.0, 1.0);
        falta    = (primero.umbralMin - acumulado).clamp(0, double.infinity);
      }
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

        // ── Banner tier actual ──────────────────────────
        if (tierActual != null) ...[
          _TierBanner(
            tier:      tierActual,
            tierColor: _tierColor(tierActual.colorHex),
          ),
          const SizedBox(height: 16),
        ] else ...[
          Container(
            width:   double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color:        const Color(0xFFF8FAFB),
              borderRadius: BorderRadius.circular(16),
              border:       Border.all(color: const Color(0xFFEBEFF3)),
            ),
            child: Row(children: [
              Container(
                width:  44, height: 44,
                decoration: BoxDecoration(
                  color:        _Pal.inkLight.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.star_outline_rounded,
                    size: 22, color: _Pal.inkLight),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Sin tier asignado',
                      style: GoogleFonts.plusJakartaSans(
                          fontSize: 14, fontWeight: FontWeight.w700,
                          color: _Pal.inkMid)),
                  const SizedBox(height: 2),
                  Text('Acumula compras para alcanzar el primer nivel',
                      style: GoogleFonts.plusJakartaSans(
                          fontSize: 11, color: _Pal.inkLight)),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 16),
        ],

        // ── Total acumulado ─────────────────────────────
        Container(
          width:   double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color:        _Pal.teal.withOpacity(0.06),
            borderRadius: BorderRadius.circular(14),
            border:       Border.all(color: _Pal.teal.withOpacity(0.15)),
          ),
          child: Row(children: [
            Container(
              width:  38, height: 38,
              decoration: BoxDecoration(
                color:        _Pal.teal.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.account_balance_wallet_outlined,
                  size: 18, color: _Pal.teal),
            ),
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Total acumulado',
                  style: GoogleFonts.plusJakartaSans(
                      fontSize: 11, color: _Pal.teal,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(_fmtCop.format(acumulado),
                  style: GoogleFonts.plusJakartaSans(
                      fontSize: 20, fontWeight: FontWeight.w800,
                      color: _Pal.teal)),
            ]),
          ]),
        ),

        const SizedBox(height: 16),

        // ── Progreso al siguiente tier ──────────────────
        if (modelSiguiente != null || (tierActual == null && tiers.isNotEmpty)) ...[
          Text(
            modelSiguiente != null
                ? 'Progreso hacia "${modelSiguiente.nombre}"'
                : 'Progreso hacia "${([...tiers]..sort((a, b) => a.umbralMin.compareTo(b.umbralMin))).first.nombre}"',
            style: GoogleFonts.plusJakartaSans(
                fontSize: 12, fontWeight: FontWeight.w700,
                color: _Pal.inkMid),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value:           progreso,
              minHeight:       10,
              backgroundColor: const Color(0xFFEBEFF3),
              valueColor:      const AlwaysStoppedAnimation(_Pal.teal),
            ),
          ),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('${(progreso * 100).toStringAsFixed(0)}% completado',
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 11, color: _Pal.inkLight)),
            if (falta > 0)
              Text('Faltan ${_fmtCop.format(falta)}',
                  style: GoogleFonts.plusJakartaSans(
                      fontSize: 11, fontWeight: FontWeight.w600,
                      color: _Pal.inkMid)),
          ]),
          const SizedBox(height: 16),
        ] else if (tierActual != null && modelSiguiente == null) ...[
          Container(
            width:   double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color:        const Color(0xFFFFF8E7),
              borderRadius: BorderRadius.circular(12),
              border:       Border.all(color: const Color(0xFFFFE082)),
            ),
            child: Row(children: [
              const Icon(Icons.emoji_events_rounded,
                  size: 18, color: Color(0xFFD4AF37)),
              const SizedBox(width: 8),
              Expanded(
                child: Text('¡Nivel máximo alcanzado!',
                    style: GoogleFonts.plusJakartaSans(
                        fontSize: 12, fontWeight: FontWeight.w700,
                        color: const Color(0xFF8B6F1E))),
              ),
            ]),
          ),
          const SizedBox(height: 16),
        ],

        // ── Lista de todos los tiers ────────────────────
        if (tiers.isNotEmpty) ...[
          Text('Niveles de fidelización',
              style: GoogleFonts.plusJakartaSans(
                  fontSize: 12, fontWeight: FontWeight.w700,
                  color: _Pal.inkMid)),
          const SizedBox(height: 8),
          ...([...tiers]..sort((a, b) => a.umbralMin.compareTo(b.umbralMin)))
              .map((t) {
            final esCurrent = t.id == tierActual?.id;
            final tColor    = _tierColor(t.colorHex);
            return Container(
              margin:  const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color:        esCurrent ? tColor.withOpacity(0.08) : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border:       Border.all(
                  color: esCurrent ? tColor.withOpacity(0.40) : const Color(0xFFEBEFF3),
                  width: esCurrent ? 1.5 : 1,
                ),
              ),
              child: Row(children: [
                Container(
                  width:  32, height: 32,
                  decoration: BoxDecoration(
                    color:        tColor.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(Icons.star_rounded, size: 16, color: tColor),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text(t.nombre,
                          style: GoogleFonts.plusJakartaSans(
                              fontSize: 13, fontWeight: FontWeight.w700,
                              color: esCurrent ? tColor : _Pal.ink)),
                      if (esCurrent) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color:        tColor,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text('Actual',
                              style: GoogleFonts.plusJakartaSans(
                                  fontSize: 9, fontWeight: FontWeight.w700,
                                  color: Colors.white)),
                        ),
                      ],
                    ]),
                    Text(
                      t.umbralMax != null
                          ? 'Desde ${_fmtCop.format(t.umbralMin)} hasta ${_fmtCop.format(t.umbralMax!)}'
                          : 'Desde ${_fmtCop.format(t.umbralMin)}',
                      style: GoogleFonts.plusJakartaSans(
                          fontSize: 10, color: _Pal.inkLight),
                    ),
                  ]),
                ),
                Text('${t.descuentoPct.toStringAsFixed(0)}% desc.',
                    style: GoogleFonts.plusJakartaSans(
                        fontSize: 12, fontWeight: FontWeight.w700,
                        color: esCurrent ? tColor : _Pal.inkMid)),
              ]),
            );
          }),
        ],
      ]),
    );
  }
}

class _TierBanner extends StatelessWidget {
  final TierInfo tierInfo;
  final Color    tierColor;

  const _TierBanner({
    required TierInfo tier,
    required this.tierColor,
  }) : tierInfo = tier;

  @override
  Widget build(BuildContext context) {
    return Container(
      width:   double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [tierColor, tierColor.withOpacity(0.75)],
          begin:  Alignment.topLeft,
          end:    Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(children: [
        Container(
          width:  52, height: 52,
          decoration: BoxDecoration(
            color:        Colors.white.withOpacity(0.20),
            borderRadius: BorderRadius.circular(15),
          ),
          child: const Icon(Icons.star_rounded, size: 28, color: Colors.white),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Nivel actual',
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 11, color: Colors.white.withOpacity(0.80),
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(tierInfo.nombre,
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 20, fontWeight: FontWeight.w800,
                    color: Colors.white)),
          ]),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color:        Colors.white.withOpacity(0.20),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(children: [
            Text('${tierInfo.descuentoPct.toStringAsFixed(0)}%',
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 18, fontWeight: FontWeight.w800,
                    color: Colors.white)),
            Text('descuento',
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 9, color: Colors.white.withOpacity(0.80),
                    fontWeight: FontWeight.w600)),
          ]),
        ),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// CONFIRM DIALOG
// ─────────────────────────────────────────────────────────────
class _ConfirmDialog extends StatelessWidget {
  final String titulo;
  final String mensaje;
  final String accion;
  final Color  color;

  const _ConfirmDialog({
    required this.titulo,
    required this.mensaje,
    required this.accion,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(titulo,
          style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w800, fontSize: 16)),
      content: Text(mensaje,
          style: GoogleFonts.plusJakartaSans(
              fontSize: 13, color: _Pal.inkMid)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text('Volver',
              style: GoogleFonts.plusJakartaSans(color: _Pal.inkLight)),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: color,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10)),
          ),
          child: Text(accion,
              style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────
// TAB CRÉDITO
// ─────────────────────────────────────────────────────────────
class _TabCredito extends StatelessWidget {
  final Cliente              cliente;
  final Map<String, dynamic>? creditosData;
  final bool                 cargando;
  final VoidCallback         onRefresh;
  final void Function(String, Color) onSnack;

  const _TabCredito({
    required this.cliente,
    required this.creditosData,
    required this.cargando,
    required this.onRefresh,
    required this.onSnack,
  });

  static final _fmt = NumberFormat('#,##0', 'es_CO');

  @override
  Widget build(BuildContext context) {
    if (cliente.limiteCredito <= 0) {
      return const _TabVacio(
        icon:    Icons.handshake_outlined,
        mensaje: 'Sin crédito habilitado',
        sub:     'Edita el cliente y asigna un\nlímite de crédito para habilitar el fiado.',
      );
    }

    if (cargando) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(40),
          child: CircularProgressIndicator(color: Color(0xFF7C3AED), strokeWidth: 2.5),
        ),
      );
    }

    final data    = creditosData;
    final ventas  = data == null
        ? <Map<String, dynamic>>[]
        : List<Map<String, dynamic>>.from(data['ventas'] as List);
    final limite  = (data?['limite_credito'] as num?)?.toDouble() ?? cliente.limiteCredito;
    final deuda   = (data?['deuda_total']    as num?)?.toDouble() ?? 0;
    final disponible = limite - deuda;
    final pct     = limite > 0 ? (deuda / limite).clamp(0.0, 1.0) : 0.0;

    return RefreshIndicator(
      onRefresh: () async => onRefresh(),
      color: const Color(0xFF7C3AED),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          // Resumen
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F3FF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF7C3AED).withOpacity(0.2)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.handshake_rounded, size: 16, color: Color(0xFF7C3AED)),
                const SizedBox(width: 8),
                Text('Crédito', style: GoogleFonts.plusJakartaSans(
                    fontSize: 13, fontWeight: FontWeight.w700,
                    color: const Color(0xFF5B21B6))),
              ]),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: pct,
                  backgroundColor: const Color(0xFFEDE9FE),
                  valueColor: AlwaysStoppedAnimation(
                    pct > 0.85 ? const Color(0xFFDC2626) : const Color(0xFF7C3AED)),
                  minHeight: 7,
                ),
              ),
              const SizedBox(height: 10),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                _statChip('Deuda', '\$${_fmt.format(deuda)}',
                    deuda > 0 ? const Color(0xFFDC2626) : const Color(0xFF7C3AED)),
                _statChip('Disponible', '\$${_fmt.format(disponible)}',
                    const Color(0xFF059669)),
                _statChip('Límite', '\$${_fmt.format(limite)}',
                    const Color(0xFF5B21B6)),
              ]),
            ]),
          ),

          const SizedBox(height: 16),

          if (ventas.isEmpty)
            const _TabVacio(
              icon:    Icons.receipt_long_outlined,
              mensaje: 'Sin ventas a crédito',
              sub:     'Las ventas al fiado aparecerán aquí.',
            )
          else
            ...ventas.map((v) => _CreditoCard(
              venta:    v,
              onAbonar: () => _mostrarAbonar(context, v),
            )),
        ],
      ),
    );
  }

  Widget _statChip(String label, String value, Color color) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: GoogleFonts.plusJakartaSans(
          fontSize: 10, color: _Pal.inkLight)),
      Text(value, style: GoogleFonts.plusJakartaSans(
          fontSize: 13, fontWeight: FontWeight.w700, color: color)),
    ],
  );

  void _mostrarAbonar(BuildContext context, Map<String, dynamic> venta) {
    final saldo = (venta['saldo_pendiente'] as num).toDouble();
    if (saldo <= 0) return;
    showModalBottomSheet(
      context:            context,
      isScrollControlled: true,
      backgroundColor:    Colors.transparent,
      builder: (_) => AbonarCreditoSheet(
        ventaId:        venta['id'] as int,
        numeroFactura:  venta['numero_factura'] as String,
        saldoPendiente: saldo,
        tiendaId:       venta['tienda_id'] as int?,
        onAbonar: (monto, metodo, cuenta) async {
          final res = await VentaService().abonarCredito(
              ventaId: venta['id'] as int, monto: monto, metodo: metodo, cuentaDestino: cuenta);
          if (!context.mounted) return;
          Navigator.pop(context);
          onSnack(
            res['success'] == true
                ? 'Abono registrado correctamente'
                : (res['error'] ?? 'Error al registrar abono'),
            res['success'] == true ? _Pal.success : _Pal.danger,
          );
          if (res['success'] == true) onRefresh();
        },
      ),
    );
  }
}

// ─── Tarjeta de venta a crédito ──────────────────────────────
class _CreditoCard extends StatelessWidget {
  final Map<String, dynamic> venta;
  final VoidCallback         onAbonar;

  const _CreditoCard({required this.venta, required this.onAbonar});

  static final _fmt     = NumberFormat('#,##0', 'es_CO');
  static final _fmtDate = DateFormat('dd/MM/yyyy', 'es');

  @override
  Widget build(BuildContext context) {
    final saldo    = (venta['saldo_pendiente'] as num).toDouble();
    final total    = (venta['total']           as num).toDouble();
    final pagado   = (venta['total_pagado']    as num).toDouble();
    final fecha    = DateTime.tryParse(venta['fecha'] as String? ?? '')?.toLocal();
    final estadoOk = saldo <= 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: estadoOk
              ? const Color(0xFF059669).withOpacity(0.3)
              : const Color(0xFF7C3AED).withOpacity(0.2)),
        boxShadow: [
          BoxShadow(
            color:  Colors.black.withOpacity(0.04),
            blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(venta['numero_factura'] as String,
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 13, fontWeight: FontWeight.w700, color: _Pal.ink)),
            if (fecha != null) ...[
              const SizedBox(height: 2),
              Text(_fmtDate.format(fecha),
                  style: GoogleFonts.plusJakartaSans(
                      fontSize: 11, color: _Pal.inkLight)),
            ],
            const SizedBox(height: 6),
            Row(children: [
              Text('Total: \$${_fmt.format(total)}',
                  style: GoogleFonts.plusJakartaSans(
                      fontSize: 11, color: _Pal.inkMid)),
              const SizedBox(width: 10),
              if (pagado > 0)
                Text('Pagado: \$${_fmt.format(pagado)}',
                    style: GoogleFonts.plusJakartaSans(
                        fontSize: 11, color: const Color(0xFF059669))),
            ]),
          ]),
        ),
        const SizedBox(width: 12),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: estadoOk
                  ? const Color(0xFFECFDF5)
                  : const Color(0xFFF5F3FF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              estadoOk ? 'Pagado' : '\$${_fmt.format(saldo)}',
              style: GoogleFonts.plusJakartaSans(
                  fontSize: 12, fontWeight: FontWeight.w700,
                  color: estadoOk
                      ? const Color(0xFF059669)
                      : const Color(0xFF7C3AED)),
            ),
          ),
          if (!estadoOk) ...[
            const SizedBox(height: 8),
            GestureDetector(
              onTap: onAbonar,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFF7C3AED),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('Abonar',
                    style: GoogleFonts.plusJakartaSans(
                        fontSize: 11, fontWeight: FontWeight.w700,
                        color: Colors.white)),
              ),
            ),
          ],
        ]),
      ]),
    );
  }
}

// ─── Sheet de abono a crédito ─────────────────────────────────
class AbonarCreditoSheet extends StatefulWidget {
  final int    ventaId;
  final String numeroFactura;
  final double saldoPendiente;
  final int?   tiendaId;
  final Future<void> Function(double monto, String metodo, int? cuenta) onAbonar;

  const AbonarCreditoSheet({
    super.key,
    required this.ventaId,
    required this.numeroFactura,
    required this.saldoPendiente,
    required this.onAbonar,
    this.tiendaId,
  });

  @override
  State<AbonarCreditoSheet> createState() => _AbonarCreditoSheetState();
}

class _AbonarCreditoSheetState extends State<AbonarCreditoSheet> {
  final _montoCtrl = TextEditingController();
  String _metodo   = 'efectivo';
  bool   _loading  = false;
  int?   _cuenta;
  bool   _hayCuentas = false;

  bool get _faltaCuenta => _metodo != 'efectivo' && _hayCuentas && _cuenta == null;

  static final _fmt = NumberFormat('#,##0', 'es_CO');

  @override
  void dispose() {
    _montoCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirmar() async {
    if (_loading) return;
    final monto = double.tryParse(_montoCtrl.text.trim());
    if (monto == null || monto <= 0) return;
    if (monto > widget.saldoPendiente) return;
    if (_faltaCuenta) return;
    setState(() => _loading = true);
    await widget.onAbonar(monto, _metodo, _metodo == 'efectivo' ? null : _cuenta);
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    const purple = Color(0xFF7C3AED);
    const purpleDark = Color(0xFF5B21B6);

    return Container(
      padding: EdgeInsets.fromLTRB(24, 8, 24, 24 + bottom),
      decoration: const BoxDecoration(
        color:        Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Center(
          child: Container(
            width: 36, height: 4,
            margin: const EdgeInsets.only(top: 12, bottom: 20),
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              borderRadius: BorderRadius.circular(2)),
          ),
        ),
        Row(children: [
          const Icon(Icons.handshake_rounded, color: purple, size: 22),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Abonar crédito',
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 17, fontWeight: FontWeight.w800, color: purpleDark)),
            Text(widget.numeroFactura,
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 12, color: _Pal.inkLight)),
          ]),
        ]),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFF5F3FF),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Saldo pendiente',
                  style: GoogleFonts.plusJakartaSans(fontSize: 12, color: _Pal.inkMid)),
              Text('\$${_fmt.format(widget.saldoPendiente)}',
                  style: GoogleFonts.plusJakartaSans(
                      fontSize: 14, fontWeight: FontWeight.w700, color: purple)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Monto
        TextField(
          controller:  _montoCtrl,
          keyboardType: TextInputType.number,
          autofocus:   true,
          style: GoogleFonts.plusJakartaSans(fontSize: 15, color: _Pal.ink),
          decoration: InputDecoration(
            labelText:  'Monto a abonar',
            prefixText: '\$ ',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: purple, width: 1.5)),
          ),
          onSubmitted: (_) => _confirmar(),
        ),
        const SizedBox(height: 12),
        // Método
        Row(children: [
          for (final (val, label, icon) in [
            ('efectivo',      'Efectivo',   Icons.payments_rounded),
            ('tarjeta',       'Tarjeta',    Icons.credit_card_rounded),
            ('transferencia', 'Transfer.',  Icons.account_balance_rounded),
          ]) ...[
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _metodo = val),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: _metodo == val
                        ? purple.withOpacity(0.08)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _metodo == val ? purple : const Color(0xFFE2E8F0),
                      width: _metodo == val ? 1.5 : 1),
                  ),
                  child: Column(children: [
                    Icon(icon, size: 16,
                        color: _metodo == val ? purpleDark : _Pal.inkLight),
                    const SizedBox(height: 2),
                    Text(label, style: GoogleFonts.plusJakartaSans(
                        fontSize: 10, fontWeight: FontWeight.w600,
                        color: _metodo == val ? purpleDark : _Pal.inkLight)),
                  ]),
                ),
              ),
            ),
          ],
        ]),
        if (_metodo != 'efectivo') ...[
          const SizedBox(height: 12),
          SelectorCuentaAbono(
            tiendaId: widget.tiendaId,
            color: purple,
            onCambio: (c) => setState(() => _cuenta = c),
            onHayCuentas: (h) => setState(() => _hayCuentas = h),
          ),
        ],
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity, height: 48,
          child: ElevatedButton(
            onPressed: _loading || _faltaCuenta ? null : _confirmar,
            style: ElevatedButton.styleFrom(
              backgroundColor: purple,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
            child: _loading
                ? const SizedBox(
                    width: 20, height: 20,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2.5))
                : Text('Registrar abono',
                    style: GoogleFonts.plusJakartaSans(
                        fontSize: 15, fontWeight: FontWeight.w700)),
          ),
        ),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Tab de separados activos con banner de deuda vencida
// ─────────────────────────────────────────────────────────────
class _SeparadosTab extends StatelessWidget {
  final List<Separado>              separados;
  final bool                        esAdmin;
  final void Function(Separado)     onAbonar;
  final void Function(Separado)     onCancelar;
  final Future<void> Function(Separado) onVerRecibos;
  final void Function(Separado)     onVerDetalle;

  const _SeparadosTab({
    required this.separados,
    required this.esAdmin,
    required this.onAbonar,
    required this.onCancelar,
    required this.onVerRecibos,
    required this.onVerDetalle,
  });

  @override
  Widget build(BuildContext context) {
    final hoy = DateTime.now();
    final hoyDate = DateTime(hoy.year, hoy.month, hoy.day);

    // Compute overdue info from separados
    final vencidos = separados.where((s) {
      if (s.fechaLimite == null) return false;
      final lim = DateTime.tryParse(s.fechaLimite!);
      return lim != null && hoyDate.isAfter(lim);
    }).toList();

    int maxDias = 0;
    double totalVencido = 0;
    for (final s in vencidos) {
      final lim = DateTime.tryParse(s.fechaLimite!)!;
      final dias = hoyDate.difference(lim).inDays;
      if (dias > maxDias) maxDias = dias;
      totalVencido += s.saldoPendiente;
    }

    final fmt = NumberFormat('#,##0', 'es_CO');
    final hayVencidos = vencidos.isNotEmpty;

    return ListView.builder(
      padding: EdgeInsets.fromLTRB(16, hayVencidos ? 0 : 12, 16, 24),
      itemCount: separados.length + (hayVencidos ? 1 : 0),
      itemBuilder: (_, i) {
        // Header de deuda vencida al inicio
        if (hayVencidos && i == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                border: Border.all(color: const Color(0xFFFCA5A5)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Icon(Icons.warning_amber_rounded,
                        size: 15, color: Color(0xFFDC2626)),
                    const SizedBox(width: 6),
                    Text(
                      '${vencidos.length} separado${vencidos.length != 1 ? 's' : ''} vencido${vencidos.length != 1 ? 's' : ''}',
                      style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFFDC2626)),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  Row(children: [
                    Expanded(
                      child: _DeudaItem(
                        label: 'Total vencido',
                        valor: '\$${fmt.format(totalVencido)}',
                      ),
                    ),
                    Expanded(
                      child: _DeudaItem(
                        label: 'Más antiguo',
                        valor: 'hace $maxDias día${maxDias != 1 ? 's' : ''}',
                      ),
                    ),
                  ]),
                ],
              ),
            ),
          );
        }

        final idx = hayVencidos ? i - 1 : i;
        final sep = separados[idx];
        return _SeparadoCard(
          separado:    sep,
          esAdmin:     esAdmin,
          onAbonar:    () => onAbonar(sep),
          onCancelar:  () => onCancelar(sep),
          onVerRecibos: () => onVerRecibos(sep),
          onVerDetalle: () => onVerDetalle(sep),
        );
      },
    );
  }
}

class _DeudaItem extends StatelessWidget {
  final String label;
  final String valor;
  const _DeudaItem({required this.label, required this.valor});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label,
          style: GoogleFonts.inter(
              fontSize: 10, color: const Color(0xFF6B7A73))),
      const SizedBox(height: 2),
      Text(valor,
          style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: const Color(0xFFDC2626))),
    ],
  );
}