// lib/screens/separados/separados_screen.dart

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'dart:io';

import 'dart:async';

import '../../models/alerta_separado.dart';
import '../../models/producto.dart';
import '../../models/separado.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cliente_provider.dart';
import '../../providers/config_provider.dart';
import '../../services/barcode_service.dart';
import '../../services/cliente_service.dart';
import '../../services/documento_service.dart';
import '../../services/inventario_service.dart';
import '../../widgets/tablero_pc.dart' show FondoPuntos;
import '../clientes/widgets/abonar_sheet.dart';
import '../clientes/widgets/cliente_contacto.dart' show abrirWhatsAppNumero;
import '../clientes/widgets/recibo_abono.dart' show reimprimirAbono;
import '../clientes/widgets/separado_detalle_sheet.dart';
import 'movil/separados_movil_screen.dart';
import 'pc/cambiar_separado_pc.dart';
import 'pc/separados_tablero.dart';
import 'recibo_separado.dart';

// ── Paleta (verde+blanco como los dashboards) ─────────────────
const _kGreen      = Color(0xFF34D399);   // mint — igual que dashboard
const _kGreenDark  = Color(0xFF065F46);   // verde oscuro para texto/iconos
const _kGreenLight = Color(0xFFECFDF5);
const _kSurface    = Color(0xFFECFDF5);
const _kCard       = Colors.white;
const _kBorder     = Color(0xFFE2E8F0);
const _kText       = Color(0xFF0F1A14);
const _kTextSub    = Color(0xFF3F5249);
const _kTextMuted  = Color(0xFF6B7A73);
const _kRed        = Color(0xFFBA1A1A);
const _kRedLight   = Color(0xFFFFDAD6);
const _kAmber      = Color(0xFFF59E0B);
const _kAmberLight = Color(0xFFFEF3C7);

final _fmt = NumberFormat.currency(
    locale: 'es_CO', symbol: '\$', decimalDigits: 0);

enum _SepTab { activos, historial, abonos, vencimientos }

/// En el celular (menos de 600 de ancho) usa el diseño móvil; si no, el de
/// escritorio de siempre.
class SeparadosScreen extends StatelessWidget {
  const SeparadosScreen({super.key});

  @override
  Widget build(BuildContext context) => MediaQuery.sizeOf(context).width < 600
      ? const SeparadosMovilScreen()
      : const SeparadosEscritorio();
}

class SeparadosEscritorio extends StatefulWidget {
  const SeparadosEscritorio({super.key});

  /// Separado que se abre solo al entrar (p. ej. desde «Abonar» en el inicio).
  static int? abrirAlEntrar;

  @override
  State<SeparadosEscritorio> createState() => _SeparadosScreenState();
}

class _SeparadosScreenState extends State<SeparadosEscritorio> {
  _SepTab _tab         = _SepTab.activos;
  String  _busqueda    = '';
  String  _filtroEstado = 'todos';
  bool    _enviandoWa  = false;

  final _searchCtrl = TextEditingController();
  StreamSubscription<String>? _barcodeSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _cargarTodo();
      final id = SeparadosEscritorio.abrirAlEntrar;
      SeparadosEscritorio.abrirAlEntrar = null;
      if (id != null) _onBarcode('$id');
    });
    _barcodeSub = BarcodeService.instance.onBarcode.listen(_onBarcode);
  }

  @override
  void dispose() {
    _barcodeSub?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _onBarcode(String code) async {
    if (!mounted) return;
    // Con un separado u otra ventana abierta, el escaneo es de esa ventana.
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final id = int.tryParse(code.trim().toUpperCase().replaceFirst('SEP-', ''));
    if (id == null) return;

    // Buscar primero en la lista ya cargada
    final prov = context.read<ClienteProvider>();
    Separado? sep = prov.separados.where((s) => s.id == id).firstOrNull;

    // Si no está en memoria, buscarlo en el backend
    sep ??= await ClienteService().getSeparado(id);

    if (!mounted) return;
    if (sep == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Separado no encontrado'),
        backgroundColor: _kRed,
        duration: Duration(seconds: 2),
      ));
      return;
    }
    _verDetalle(sep);
  }

  Future<void> _enviarRecordatorios(AuthProvider auth) async {
    int dias = 3;
    final confirm = await showDialog<int>(
      context: context,
      builder: (ctx) => _RecordatorioDialog(diasInicial: dias),
    );
    if (confirm == null) return;

    setState(() => _enviandoWa = true);
    final tid = auth.tiendaId > 0 ? auth.tiendaId : null;
    final res = await ClienteService().enviarRecordatoriosSeparados(
      dias: confirm,
      tiendaId: tid,
    );
    if (!mounted) return;
    setState(() => _enviandoWa = false);

    final data = res['data'] as Map? ?? {};
    final enviados     = data['enviados']       ?? 0;
    final sinTelefono  = (data['sin_telefono']  as List?)?.length ?? 0;
    final errores      = (data['errores']       as List?)?.length ?? 0;
    final mensaje      = data['mensaje']        as String?;

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(res['success'] == true
          ? (mensaje ?? '✅ $enviados enviados · $sinTelefono sin teléfono · $errores errores')
          : '❌ ${res['error']}'),
      backgroundColor: res['success'] == true ? _kGreenDark : _kRed,
      duration: const Duration(seconds: 4),
    ));
  }

  Future<void> _cargarTodo() async {
    if (!mounted) return;
    final auth = context.read<AuthProvider>();
    final prov = context.read<ClienteProvider>();
    final tid  = auth.tiendaId > 0 ? auth.tiendaId : null;
    await Future.wait([
      prov.cargarSeparados(tiendaId: tid),
      prov.cargarAlertas(tiendaId: tid),
      prov.cargarAbonosPorFecha(
          fecha: DateFormat('yyyy-MM-dd').format(DateTime.now()),
          tiendaId: tid),
    ]);
  }

  /// En un computador ancho va el tablero (activos, panel e historial a la
  /// vez), que necesita todos los separados cargados.
  bool get _esTablero => MediaQuery.sizeOf(context).width >= 900;

  Future<void> _cargarTab() async {
    if (!mounted) return;
    if (_esTablero) return _cargarTodo();
    final auth = context.read<AuthProvider>();
    final prov = context.read<ClienteProvider>();
    final tid  = auth.tiendaId > 0 ? auth.tiendaId : null;
    switch (_tab) {
      case _SepTab.activos:
        await prov.cargarSeparados(tiendaId: tid, estado: 'activo');
      case _SepTab.historial:
        await prov.cargarSeparados(
            tiendaId: tid,
            estado: _filtroEstado == 'todos' ? null : _filtroEstado);
      case _SepTab.abonos:
        await prov.cargarAbonosPorFecha(
            fecha: DateFormat('yyyy-MM-dd').format(DateTime.now()),
            tiendaId: tid);
      case _SepTab.vencimientos:
        await prov.cargarAlertas(tiendaId: tid);
    }
  }

  // ════════════════════════════════════════════════════════════
  // BUILD
  // ════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final prov = context.watch<ClienteProvider>();

    if (_esTablero) {
      final admin = auth.rol == 'admin' || auth.rol == 'supervisor';
      return FondoPuntos(
        child: SeparadosTablero(
          separados: prov.separados,
          cargando: prov.cargando,
          error: prov.error,
          onRefrescar: _cargarTodo,
          onAbonar: _abrirAbono,
          onDetalle: _verDetalle,
          onRecordar: _recordar,
          onImprimir: _imprimir,
          onReimprimirAbono: (s, a, c) => reimprimirAbono(context, s, a, copias: c),
          onCambiar: (s) => _cambiar(s, auth),
          onRecordarTodos: admin ? () => _enviarRecordatorios(auth) : null,
          enviandoRecordatorios: _enviandoWa,
        ),
      );
    }

    return Container(
      color: _kSurface,
      child: Column(children: [
        _buildHeader(auth, prov),
        _buildTabBar(prov),
        Expanded(child: _buildContent()),
      ]),
    );
  }

  // ════════════════════════════════════════════════════════════
  // HEADER
  // ════════════════════════════════════════════════════════════
  Widget _buildHeader(AuthProvider auth, ClienteProvider prov) {
    return LayoutBuilder(builder: (_, lbc) {
      final isNarrow = lbc.maxWidth < 500;
      return Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 16, 14),
        decoration: const BoxDecoration(
          color: _kCard,
          border: Border(bottom: BorderSide(color: _kBorder)),
        ),
        child: Row(children: [
          Container(
            width: 36, height: 36,
            decoration: BoxDecoration(
              color: _kGreen,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.bookmark_rounded,
                color: Colors.white, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Separados',
                  style: GoogleFonts.inter(
                      fontSize: 15, fontWeight: FontWeight.w700,
                      color: _kText)),
              Text(auth.tiendaNombre.isNotEmpty
                      ? auth.tiendaNombre : 'Mi Tienda',
                  style: GoogleFonts.inter(
                      fontSize: 11, color: _kTextMuted)),
            ]),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: 'Crea separados desde el POS → "Separar Pedido"',
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: _kGreen.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _kGreen.withValues(alpha: 0.3)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.info_outline_rounded, size: 14, color: _kGreenDark),
                const SizedBox(width: 5),
                Text('Desde POS',
                    style: GoogleFonts.inter(
                        fontSize: 11, fontWeight: FontWeight.w600,
                        color: _kGreenDark)),
              ]),
            ),
          ),
          const SizedBox(width: 8),
          if (isNarrow)
            IconButton(
              icon: const Icon(Icons.refresh_rounded, size: 18),
              onPressed: _cargarTodo,
              style: IconButton.styleFrom(
                foregroundColor: _kGreenDark,
                backgroundColor: _kGreenLight,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
            )
          else
            TextButton.icon(
              icon: const Icon(Icons.refresh_rounded, size: 15),
              label: Text('Actualizar',
                  style: GoogleFonts.inter(
                      fontSize: 12, fontWeight: FontWeight.w600)),
              onPressed: _cargarTodo,
              style: TextButton.styleFrom(
                foregroundColor: _kGreenDark,
                backgroundColor: _kGreenLight,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
            ),
          if (auth.rol == 'admin' || auth.rol == 'supervisor') ...[
            const SizedBox(width: 8),
            _enviandoWa
                ? const SizedBox(
                    width: 20, height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : Tooltip(
                    message: 'Enviar recordatorios por WhatsApp',
                    child: IconButton(
                      icon: const Icon(Icons.chat_rounded, size: 20),
                      onPressed: () => _enviarRecordatorios(auth),
                      style: IconButton.styleFrom(
                        foregroundColor: const Color(0xFF25D366),
                        backgroundColor: const Color(0xFF25D366).withValues(alpha: 0.1),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
          ],
        ]),
      );
    });
  }

  // ════════════════════════════════════════════════════════════
  // TAB BAR HORIZONTAL
  // ════════════════════════════════════════════════════════════
  Widget _buildTabBar(ClienteProvider prov) {
    return Container(
      color: _kCard,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            _tabItem(_SepTab.activos,      Icons.bookmark_added_rounded, 'Activos',
                badge: _activosCount(prov)),
            _tabItem(_SepTab.historial,    Icons.history_rounded,        'Historial'),
            _tabItem(_SepTab.abonos,       Icons.payments_rounded,       'Abonos',
                badge: _abonosHoy(prov)),
            _tabItem(_SepTab.vencimientos, Icons.event_busy_rounded,     'Vencimientos',
                badge: prov.totalAlertas, badgeError: true),
          ]),
          const Divider(height: 1, color: _kBorder),
        ],
      ),
    );
  }

  Widget _tabItem(_SepTab tab, IconData icon, String label,
      {int badge = 0, bool badgeError = false}) {
    final active = _tab == tab;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _tab = tab;
            _busqueda = '';
            _searchCtrl.clear();
          });
          _cargarTab();
        },
        child: Container(
          color: Colors.transparent,
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 15,
                    color: active ? _kGreenDark : _kTextMuted),
                const SizedBox(width: 5),
                Text(label,
                    style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        color: active ? _kGreenDark : _kTextMuted)),
                if (badge > 0) ...[
                  const SizedBox(width: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: badgeError ? _kRed : _kGreenDark,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('$badge',
                        style: GoogleFonts.inter(
                            color: Colors.white, fontSize: 9,
                            fontWeight: FontWeight.w800)),
                  ),
                ],
              ]),
              const SizedBox(height: 8),
              // Indicador activo
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 2,
                width: active ? 32 : 0,
                decoration: BoxDecoration(
                  color: _kGreenDark,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ════════════════════════════════════════════════════════════
  // CONTENIDO POR SECCIÓN
  // ════════════════════════════════════════════════════════════
  Widget _buildContent() {
    return switch (_tab) {
      _SepTab.activos      => _buildActivos(),
      _SepTab.historial    => _buildHistorial(),
      _SepTab.abonos       => _buildAbonos(),
      _SepTab.vencimientos => _buildVencimientos(),
    };
  }

  // ── 1. ACTIVOS ──────────────────────────────────────────────
  Widget _buildActivos() {
    final prov = context.watch<ClienteProvider>();
    final lista = prov.separados
        .where((s) => s.esActivo)
        .where((s) => _busqueda.isEmpty ||
            s.clienteNombre.toLowerCase().contains(_busqueda.toLowerCase()))
        .toList();

    return Column(children: [
      _pageHeader(
        icon:    Icons.bookmark_added_rounded,
        title:   'Separados activos',
        subtitle: '${lista.length} pendiente${lista.length != 1 ? 's' : ''}',
        actions: [
          _searchField(),
        ],
      ),
      Expanded(
        child: prov.cargando
            ? _loading()
            : lista.isEmpty
                ? _empty(
                    icon:  Icons.bookmark_border_rounded,
                    title: _busqueda.isEmpty
                        ? 'Sin separados activos'
                        : 'Sin resultados',
                    sub: _busqueda.isEmpty
                        ? 'Los separados creados en el POS aparecerán aquí'
                        : 'Intenta con otro nombre')
                : RefreshIndicator(
                    color: _kGreen,
                    onRefresh: _cargarTab,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                      itemCount:    lista.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: 8),
                      itemBuilder: (_, i) =>
                          _separadoCard(lista[i], mostrarEstado: false),
                    ),
                  ),
      ),
    ]);
  }

  // ── 2. HISTORIAL ───────────────────────────────────────────
  Widget _buildHistorial() {
    final prov  = context.watch<ClienteProvider>();
    final lista = prov.separados
        .where((s) =>
            (_filtroEstado == 'todos' || s.estado == _filtroEstado) &&
            (_busqueda.isEmpty ||
                s.clienteNombre
                    .toLowerCase()
                    .contains(_busqueda.toLowerCase())))
        .toList();

    return Column(children: [
      _pageHeader(
        icon:    Icons.history_rounded,
        title:   'Historial',
        subtitle: '${lista.length} resultado${lista.length != 1 ? 's' : ''}',
        actions: [_searchField()],
      ),

      // Chips de estado
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Row(children: [
          for (final e in [
            ('todos',     'Todos',     Colors.transparent),
            ('activo',    'Activos',   _kGreenDark),
            ('pagado',    'Pagados',   const Color(0xFF1D4ED8)),
            ('cancelado', 'Cancelados', _kRed),
          ])
            _estadoChip(e.$1, e.$2, e.$3),
        ]),
      ),

      Expanded(
        child: prov.cargando
            ? _loading()
            : lista.isEmpty
                ? _empty(
                    icon:  Icons.history_rounded,
                    title: 'Sin resultados',
                    sub:   'Cambia los filtros o busca otro cliente')
                : RefreshIndicator(
                    color: _kGreen,
                    onRefresh: _cargarTab,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                      itemCount: lista.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: 8),
                      itemBuilder: (_, i) =>
                          _separadoCard(lista[i], mostrarEstado: true),
                    ),
                  ),
      ),
    ]);
  }

  Widget _estadoChip(String valor, String label, Color color) {
    final active = _filtroEstado == valor;
    return GestureDetector(
      onTap: () {
        setState(() => _filtroEstado = valor);
        _cargarTab();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: active
              ? (valor == 'todos' ? _kGreenDark : color)
              : _kSurface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: active
                ? (valor == 'todos' ? _kGreenDark : color)
                : _kBorder),
        ),
        child: Text(label,
            style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: active ? Colors.white : _kTextSub)),
      ),
    );
  }

  // ── 3. ABONOS ───────────────────────────────────────────────
  Widget _buildAbonos() {
    final prov  = context.watch<ClienteProvider>();
    final lista = prov.abonosPorFecha;

    final totalHoy = lista.fold<double>(
        0, (s, a) => s + ((a['monto'] as num?)?.toDouble() ?? 0));

    return Column(children: [
      _pageHeader(
        icon:    Icons.payments_rounded,
        title:   'Abonos',
        subtitle: 'Recibidos hoy · ${DateFormat('d MMM yyyy', 'es').format(DateTime.now())}',
      ),

      // KPI total
      if (lista.isNotEmpty)
        Container(
          margin: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _kGreen,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(children: [
            Container(
              width: 42, height: 42,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.attach_money_rounded,
                  color: Colors.white, size: 22),
            ),
            const SizedBox(width: 14),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Total recibido hoy',
                  style: GoogleFonts.inter(
                      fontSize: 12, color: Colors.white70)),
              Text(_fmt.format(totalHoy),
                  style: GoogleFonts.inter(
                      fontSize: 22, fontWeight: FontWeight.w700,
                      color: Colors.white)),
            ]),
            const Spacer(),
            Text('${lista.length} abono${lista.length != 1 ? 's' : ''}',
                style: GoogleFonts.inter(
                    fontSize: 12, color: Colors.white70)),
          ]),
        ),

      Expanded(
        child: prov.cargando
            ? _loading()
            : lista.isEmpty
                ? _empty(
                    icon:  Icons.payments_outlined,
                    title: 'Sin abonos hoy',
                    sub:   'Los abonos registrados hoy aparecerán aquí')
                : RefreshIndicator(
                    color: _kGreen,
                    onRefresh: _cargarTab,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                      itemCount: lista.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: 8),
                      itemBuilder: (_, i) => _abonoCard(lista[i]),
                    ),
                  ),
      ),
    ]);
  }

  Widget _abonoCard(Map<String, dynamic> a) {
    final monto    = (a['monto'] as num?)?.toDouble() ?? 0;
    final cliente  = a['cliente_nombre'] as String? ?? '—';
    final metodo   = a['metodo_pago']    as String? ?? 'efectivo';
    final hora     = a['created_at'] != null
        ? DateFormat('HH:mm').format(DateTime.parse(a['created_at'] as String).toLocal())
        : '';
    final sepId    = a['separado_id'] as int?;
    final empNombre = a['empleado_nombre'] as String? ?? '';

    final metodoIcon = switch (metodo) {
      'tarjeta'       => Icons.credit_card_rounded,
      'transferencia' => Icons.swap_horiz_rounded,
      _               => Icons.payments_rounded,
    };
    final metodoLabel = switch (metodo) {
      'tarjeta'       => 'Tarjeta',
      'transferencia' => 'Transferencia',
      _               => 'Efectivo',
    };

    return GestureDetector(
      onTap: () => _verDetalleAbono(
        cliente:    cliente,
        sepId:      sepId,
        monto:      monto,
        metodo:     metodoLabel,
        hora:       hora,
        empNombre:  empNombre,
        createdAt:  a['created_at'] as String?,
      ),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _kBorder),
        ),
        child: Row(children: [
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(
              color: _kGreenLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(metodoIcon, size: 18, color: _kGreenDark),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(cliente,
                  style: GoogleFonts.inter(
                      fontSize: 13, fontWeight: FontWeight.w700,
                      color: _kText)),
              Text(
                'SEP-${sepId ?? '?'}  ·  $hora',
                style: GoogleFonts.inter(
                    fontSize: 11, color: _kTextMuted)),
            ],
          )),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(_fmt.format(monto),
                style: GoogleFonts.inter(
                    fontSize: 15, fontWeight: FontWeight.w800,
                    color: _kGreenDark)),
            Container(
              margin: const EdgeInsets.only(top: 3),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: _kGreenLight,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(metodoLabel,
                  style: GoogleFonts.inter(
                      fontSize: 9, fontWeight: FontWeight.w700,
                      color: _kGreenDark)),
            ),
          ]),
          const SizedBox(width: 8),
          const Icon(Icons.chevron_right_rounded, size: 16, color: _kTextMuted),
        ]),
      ),
    );
  }

  Future<void> _verDetalleAbono({
    required String  cliente,
    required int?    sepId,
    required double  monto,
    required String  metodo,
    required String  hora,
    required String  empNombre,
    required String? createdAt,
  }) async {
    // Buscar recibos PDF guardados para este separado
    List<File> recibos = [];
    if (sepId != null) {
      final todos = await DocumentoService.instance.listar(TipoDocumento.abono);
      recibos = todos.where((f) => f.path.contains('abono_${sepId}_')).toList();
    }

    if (!mounted) return;

    String fechaStr = '—';
    if (createdAt != null) {
      try {
        final dt = DateTime.parse(createdAt).toLocal();
        fechaStr = DateFormat('d MMM yyyy · HH:mm', 'es').format(dt);
      } catch (_) {}
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        contentPadding: EdgeInsets.zero,
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          // Header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            decoration: BoxDecoration(
              color: _kGreenLight,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
            ),
            child: Row(children: [
              Container(
                width: 44, height: 44,
                decoration: BoxDecoration(
                  color: _kGreenDark,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.payments_rounded,
                    color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Detalle de abono',
                      style: GoogleFonts.inter(
                          fontSize: 15, fontWeight: FontWeight.w700,
                          color: _kGreenDark)),
                  if (sepId != null)
                    Text('SEP-$sepId',
                        style: GoogleFonts.inter(
                            fontSize: 12, color: _kGreenDark)),
                ],
              )),
              Text(_fmt.format(monto),
                  style: GoogleFonts.inter(
                      fontSize: 20, fontWeight: FontWeight.w800,
                      color: _kGreenDark)),
            ]),
          ),
          // Cuerpo
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Column(children: [
              _detalleRow(Icons.person_outline_rounded, 'Cliente',   cliente),
              _detalleRow(Icons.credit_card_outlined,  'Método',    metodo),
              _detalleRow(Icons.schedule_rounded,      'Fecha',     fechaStr),
              if (empNombre.isNotEmpty)
                _detalleRow(Icons.badge_outlined,      'Empleado',  empNombre),
            ]),
          ),
          // Botón PDF (si hay recibos)
          if (recibos.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: SizedBox(
                width: double.infinity, height: 44,
                child: ElevatedButton.icon(
                  icon:  const Icon(Icons.picture_as_pdf_rounded, size: 17),
                  label: Text(
                    recibos.length == 1
                        ? 'Ver recibo PDF'
                        : 'Ver ${recibos.length} recibos PDF',
                    style: GoogleFonts.inter(
                        fontWeight: FontWeight.w700, fontSize: 13)),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    if (recibos.length == 1) {
                      await Process.run('cmd', ['/c', 'start', '', recibos.first.path]);
                    } else {
                      await _abrirListaRecibos(recibos, sepId!);
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kGreenDark,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Text(
                'Sin recibo PDF guardado',
                style: GoogleFonts.inter(
                    fontSize: 11, color: _kTextMuted,
                    fontStyle: FontStyle.italic),
                textAlign: TextAlign.center,
              ),
            ),
        ]),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cerrar',
                style: GoogleFonts.inter(color: _kTextMuted)),
          ),
        ],
      ),
    );
  }

  Widget _detalleRow(IconData icon, String label, String valor) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(children: [
      Icon(icon, size: 15, color: _kTextMuted),
      const SizedBox(width: 8),
      Text('$label:',
          style: GoogleFonts.inter(
              fontSize: 12, color: _kTextMuted, fontWeight: FontWeight.w600)),
      const SizedBox(width: 6),
      Expanded(
        child: Text(valor,
            style: GoogleFonts.inter(
                fontSize: 12, color: _kText, fontWeight: FontWeight.w600),
            overflow: TextOverflow.ellipsis),
      ),
    ]),
  );

  Future<void> _abrirListaRecibos(List<File> recibos, int sepId) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Recibos SEP-$sepId',
            style: GoogleFonts.inter(
                fontSize: 15, fontWeight: FontWeight.w700)),
        content: SizedBox(
          width: 320,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount:  recibos.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final f   = recibos[i];
              final mod = f.lastModifiedSync().toLocal();
              final ts  = DateFormat('d MMM · HH:mm', 'es').format(mod);
              return ListTile(
                dense: true,
                leading: const Icon(Icons.picture_as_pdf_rounded,
                    color: _kGreenDark, size: 20),
                title: Text('Abono ${i + 1}',
                    style: GoogleFonts.inter(
                        fontSize: 13, fontWeight: FontWeight.w600)),
                subtitle: Text(ts,
                    style: GoogleFonts.inter(fontSize: 11, color: _kTextMuted)),
                onTap: () async {
                  Navigator.pop(ctx);
                  await Process.run('cmd', ['/c', 'start', '', f.path]);
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cerrar',
                style: GoogleFonts.inter(color: _kTextMuted)),
          ),
        ],
      ),
    );
  }

  // ── 4. VENCIMIENTOS ────────────────────────────────────────
  Widget _buildVencimientos() {
    final prov     = context.watch<ClienteProvider>();
    final vencidos  = prov.vencidos;
    final porVencer = prov.porVencer;

    return Column(children: [
      _pageHeader(
        icon:    Icons.event_busy_rounded,
        title:   'Vencimientos',
        subtitle: '${vencidos.length + porVencer.length} alerta${(vencidos.length + porVencer.length) != 1 ? 's' : ''}',
      ),
      Expanded(
        child: prov.cargando
            ? _loading()
            : (vencidos.isEmpty && porVencer.isEmpty)
                ? _empty(
                    icon:  Icons.check_circle_rounded,
                    title: 'Sin vencimientos',
                    sub:   'No hay separados vencidos ni próximos a vencer',
                    color: _kGreenDark)
                : RefreshIndicator(
                    color: _kGreen,
                    onRefresh: _cargarTab,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                      children: [
                        if (vencidos.isNotEmpty) ...[
                          _alertaSeccion('VENCIDOS', vencidos.length,
                              _kRed, _kRedLight),
                          const SizedBox(height: 8),
                          ...vencidos.map((a) =>
                              _alertaCard(a, isVencido: true)),
                          const SizedBox(height: 20),
                        ],
                        if (porVencer.isNotEmpty) ...[
                          _alertaSeccion('POR VENCER', porVencer.length,
                              _kAmber, _kAmberLight),
                          const SizedBox(height: 8),
                          ...porVencer.map((a) =>
                              _alertaCard(a, isVencido: false)),
                        ],
                      ],
                    ),
                  ),
      ),
    ]);
  }

  Widget _alertaSeccion(String label, int count, Color color, Color bg) =>
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(children: [
        Icon(
          label.startsWith('V') ? Icons.warning_rounded : Icons.schedule_rounded,
          size: 15, color: color),
        const SizedBox(width: 8),
        Text(label,
            style: GoogleFonts.inter(
                fontSize: 11, fontWeight: FontWeight.w800,
                color: color, letterSpacing: 0.5)),
        const Spacer(),
        Text('$count',
            style: GoogleFonts.inter(
                fontSize: 12, fontWeight: FontWeight.w700, color: color)),
      ]),
    );

  Widget _alertaCard(AlertaSeparado a, {required bool isVencido}) {
    final color = isVencido ? _kRed : _kAmber;
    final bg    = isVencido ? _kRedLight : _kAmberLight;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
      ),
      child: Row(children: [
        Container(
          width: 42, height: 42,
          decoration: BoxDecoration(
            color: bg, borderRadius: BorderRadius.circular(11)),
          child: Center(
            child: Text(a.cliente.isNotEmpty
                    ? a.cliente[0].toUpperCase() : '?',
                style: GoogleFonts.inter(
                    color: color, fontWeight: FontWeight.w800,
                    fontSize: 17)),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(a.cliente,
                style: GoogleFonts.inter(
                    fontSize: 13, fontWeight: FontWeight.w700,
                    color: _kText)),
            Text(a.etiquetaDias,
                style: GoogleFonts.inter(
                    fontSize: 11, color: color,
                    fontWeight: FontWeight.w600)),
          ],
        )),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(_fmt.format(a.saldoPendiente),
              style: GoogleFonts.inter(
                  fontSize: 14, fontWeight: FontWeight.w800,
                  color: color)),
          Text('saldo',
              style: GoogleFonts.inter(
                  fontSize: 10, color: _kTextMuted)),
        ]),
        const SizedBox(width: 12),
        GestureDetector(
          onTap: () => _abrirAbonoDeAlerta(a),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: _kGreenDark,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text('Abonar',
                style: GoogleFonts.inter(
                    color: Colors.white, fontSize: 12,
                    fontWeight: FontWeight.w700)),
          ),
        ),

      ]),
    );
  }

  // ════════════════════════════════════════════════════════════
  // TARJETA DE SEPARADO (shared)
  // ════════════════════════════════════════════════════════════
  Widget _separadoCard(Separado s, {required bool mostrarEstado}) {
    final estadoColor = switch (s.estado) {
      'pagado'    => const Color(0xFF1D4ED8),
      'cancelado' => _kTextMuted,
      _           => _kGreenDark,
    };
    final estadoBg = switch (s.estado) {
      'pagado'    => const Color(0xFFEFF6FF),
      'cancelado' => _kSurface,
      _           => _kGreenLight,
    };

    return GestureDetector(
      onTap: () => _verDetalle(s),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _kBorder),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 6, offset: const Offset(0, 2)),
          ],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [

          // Encabezado
          Row(children: [
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(
                color: estadoBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: Text(s.clienteNombre.isNotEmpty
                        ? s.clienteNombre[0].toUpperCase() : '?',
                    style: GoogleFonts.inter(
                        color: estadoColor, fontWeight: FontWeight.w800,
                        fontSize: 17)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.clienteNombre,
                    style: GoogleFonts.inter(
                        fontSize: 14, fontWeight: FontWeight.w700,
                        color: _kText)),
                Text('Separado #${s.id}  ·  ${_fechaCorta(s.createdAt)}',
                    style: GoogleFonts.inter(
                        fontSize: 11, color: _kTextMuted)),
              ],
            )),
            if (mostrarEstado)
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: estadoBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                      color: estadoColor.withValues(alpha: 0.25)),
                ),
                child: Text(s.estado.toUpperCase(),
                    style: GoogleFonts.inter(
                        fontSize: 10, fontWeight: FontWeight.w700,
                        color: estadoColor, letterSpacing: 0.4)),
              )
            else if (s.esActivo)
              GestureDetector(
                onTap: () => _abrirAbono(s),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: _kGreenDark,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text('Abonar',
                      style: GoogleFonts.inter(
                          color: Colors.white, fontSize: 12,
                          fontWeight: FontWeight.w700)),
                ),
              ),
          ]),

          const SizedBox(height: 12),

          // Barra de progreso
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Abonado ${_fmt.format(s.abonoAcumulado)}',
                    style: GoogleFonts.inter(
                        fontSize: 11, color: _kTextMuted)),
                Text('Total ${_fmt.format(s.total)}',
                    style: GoogleFonts.inter(
                        fontSize: 11, color: _kTextMuted)),
              ],
            ),
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value:           s.progreso,
                minHeight:       6,
                backgroundColor: _kBorder,
                color:           estadoColor,
              ),
            ),
          ]),

          const SizedBox(height: 10),

          // Saldo + fecha límite
          Row(children: [
            if (s.saldoPendiente > 0) ...[
              const Icon(Icons.pending_rounded, size: 13, color: _kAmber),
              const SizedBox(width: 5),
              Text('Saldo: ${_fmt.format(s.saldoPendiente)}',
                  style: GoogleFonts.inter(
                      fontSize: 12, fontWeight: FontWeight.w600,
                      color: _kAmber)),
            ] else ...[
              const Icon(Icons.check_circle_rounded,
                  size: 13, color: _kGreenDark),
              const SizedBox(width: 5),
              Text('Saldado',
                  style: GoogleFonts.inter(
                      fontSize: 12, fontWeight: FontWeight.w600,
                      color: _kGreenDark)),
            ],
            const Spacer(),
            if (s.fechaLimite != null) ...[
              const Icon(Icons.event_rounded, size: 12, color: _kTextMuted),
              const SizedBox(width: 4),
              Text('Límite: ${_fechaLimiteLabel(s.fechaLimite!)}',
                  style: GoogleFonts.inter(
                      fontSize: 11, color: _kTextMuted)),
            ],
          ]),
        ]),
      ),
    );
  }

  // ════════════════════════════════════════════════════════════
  // WIDGETS REUTILIZABLES
  // ════════════════════════════════════════════════════════════
  Widget _pageHeader({
    required IconData icon,
    required String   title,
    required String   subtitle,
    List<Widget>      actions = const [],
  }) =>
    Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
      color: _kCard,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 36, height: 36,
            decoration: BoxDecoration(
              color: _kGreenLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: _kGreenDark),
          ),
          const SizedBox(width: 10),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: GoogleFonts.inter(
                      fontSize: 17, fontWeight: FontWeight.w700,
                      color: _kText)),
              Text(subtitle,
                  style: GoogleFonts.inter(
                      fontSize: 11, color: _kTextMuted)),
            ],
          )),
          if (actions.isEmpty) const SizedBox.shrink(),
        ]),
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 10),
          ...actions,
        ],
        const SizedBox(height: 10),
        const Divider(color: _kBorder, height: 1),
      ]),
    );

  Widget _searchField() => SizedBox(
    width: double.infinity,
    child: TextField(
      controller: _searchCtrl,
      style: GoogleFonts.inter(fontSize: 13, color: _kText),
      decoration: InputDecoration(
        hintText:   'Buscar cliente…',
        hintStyle:  GoogleFonts.inter(fontSize: 12, color: _kTextMuted),
        prefixIcon: const Icon(Icons.search_rounded,
            size: 17, color: _kTextMuted),
        suffixIcon: _busqueda.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.close_rounded,
                    size: 14, color: _kTextMuted),
                onPressed: () {
                  _searchCtrl.clear();
                  setState(() => _busqueda = '');
                })
            : null,
        filled:     true, fillColor: _kSurface,
        isDense:    true,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _kBorder)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _kBorder)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _kGreen, width: 1.5)),
        contentPadding: const EdgeInsets.symmetric(
            horizontal: 12, vertical: 10),
      ),
      onChanged: (v) => setState(() => _busqueda = v),
    ),
  );

  Widget _loading() => Center(
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      const SizedBox(
        width: 36, height: 36,
        child: CircularProgressIndicator(
            color: _kGreen, strokeWidth: 2.5)),
      const SizedBox(height: 12),
      Text('Cargando…',
          style: GoogleFonts.inter(
              color: _kTextMuted, fontSize: 13)),
    ]),
  );

  Widget _empty({
    required IconData icon,
    required String   title,
    required String   sub,
    Color             color = _kTextMuted,
  }) =>
    Center(
      child: Column(mainAxisAlignment: MainAxisAlignment.center,
          children: [
        Container(
          width: 72, height: 72,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(icon, size: 36, color: color),
        ),
        const SizedBox(height: 14),
        Text(title,
            style: GoogleFonts.inter(
                color: _kTextSub, fontSize: 16,
                fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(sub,
            style: GoogleFonts.inter(
                color: _kTextMuted, fontSize: 13)),
      ]),
    );

  // ════════════════════════════════════════════════════════════
  // ACCIONES
  // ════════════════════════════════════════════════════════════

  void _verDetalle(Separado s) {
    final puedeCancelar = context.read<AuthProvider>().esAdminOSupervisor;
    SeparadoDetalleSheet.mostrar(context, separado: s, fmt: _fmt,
        mostrarAcciones: s.esActivo,
        onAbonar: s.esActivo ? () => _abrirAbono(s) : null,
        // Antes no se pasaba: el botón Cancelar cerraba y no hacía nada.
        onCancelar: s.esActivo && puedeCancelar ? () => _cancelar(s) : null);
  }

  Future<void> _cancelar(Separado s) async {
    final f = NumberFormat('#,##0', 'es_CO');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('¿Cancelar SEP-${s.id}?',
            style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 16)),
        content: Text(
            'Los productos vuelven al stock. '
            '${s.abonoAcumulado > 0 ? 'No se le devuelve plata: lo abonado (\$${f.format(s.abonoAcumulado)}) '
                'le queda en un bono a su nombre para otra compra. ' : ''}'
            'No se puede deshacer.',
            style: GoogleFonts.inter(fontSize: 13, color: _kTextMuted)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false),
              child: Text('Volver', style: GoogleFonts.inter(color: _kTextMuted))),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, true),
            style: ElevatedButton.styleFrom(backgroundColor: _kRed, elevation: 0),
            child: Text('Cancelar separado',
                style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final prov = context.read<ClienteProvider>();
    final hecho = await prov.cancelarSeparado(s.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(hecho
          ? (prov.mensajeCancelacion ?? 'Separado cancelado.')
          : (prov.error ?? 'No se pudo cancelar.')),
      backgroundColor: hecho ? _kGreenDark : _kRed,
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 8),
    ));
    if (hecho) await _cargarTab();
  }

  void _recordar(Separado s) {
    final nombre = s.clienteNombre.trim().split(' ').first;
    final tienda = context.read<AuthProvider>().tiendaNombre;
    final dias = s.fechaLimite == null ? null : DateTime.tryParse(s.fechaLimite!);
    const meses = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto',
        'septiembre', 'octubre', 'noviembre', 'diciembre'];
    final cuando = dias == null ? '' : ' La fecha límite es el ${dias.day} de ${meses[dias.month - 1]}.';
    abrirWhatsAppNumero(context, s.clienteTelefono ?? '', s.clienteNombre,
        mensaje: 'Hola $nombre, te saludamos de $tienda. Te recordamos que tu separado #${s.id} '
            'tiene un saldo de ${_fmt.format(s.saldoPendiente)}.$cuando ¿Cuándo puedes pasar a abonar? Gracias.');
  }

  Future<void> _imprimir(Separado s) async {
    final auth = context.read<AuthProvider>();
    final cfg = context.read<ConfigProvider>();
    final copias = await copiasGuardadas();
    await imprimirReciboSeparado(s, empresa: auth.empresaNombre, cfg: cfg, copias: copias);
  }

  /// «Cambiar» del tablero: corregir cómo pagó (solo admin), el producto
  /// (admin y supervisor) o darle más días (todos).
  Future<void> _cambiar(Separado s, AuthProvider auth) async {
    final svc = ClienteService();
    final aviso = await mostrarCambiarSeparado(
      context,
      separado: s,
      puedePago: auth.esAdmin || auth.esSuperadmin,
      // El cajero también: ya hace cambios de producto en ventas.
      puedeProducto: auth.esAdmin || auth.esSuperadmin || auth.esSupervisor || auth.esCajero,
      cuentas: context.read<ConfigProvider>().cuentas,
      servicios: ServiciosCambioSep(
        pago: ({required abonoId, required metodo, cuentaId, motivo = '', soloVer = false}) => svc.cambiarPagoAbono(
            separadoId: s.id, abonoId: abonoId, metodo: metodo, cuentaId: cuentaId, motivo: motivo, soloVer: soloVer),
        producto: ({required detalle, required nuevo, required motivo}) async {
          final r = await svc.cambiarProductoSeparado(
            separadoId: s.id,
            detalleId: detalle.id,
            nuevoProductoId: nuevo.id,
            nuevaCantidad: detalle.cantidad,
            nuevoPrecio: nuevo.precio,
            motivo: motivo,
          );
          return r['success'] == true ? null : '${r['error'] ?? 'No se pudo cambiar el producto'}';
        },
        fecha: (f, motivo) async {
          final r = await svc.cambiarFechaLimite(s.id, f, motivo: motivo);
          return r['success'] == true ? null : '${r['error'] ?? 'No se pudo cambiar la fecha'}';
        },
        buscarProductos: (q) async {
          final r = await InventarioService().buscarProductoPos(q: q, tiendaId: s.tienda);
          return (r['data'] as List<Producto>?) ?? const [];
        },
      ),
    );
    if (aviso == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('✅ $aviso'),
      backgroundColor: _kGreenDark,
      duration: const Duration(seconds: 5),
    ));
    await _cargarTodo();
  }

  void _abrirAbono(Separado s) {
    AbonarSheet.mostrar(context,
        separado:  s,
        fmt:       _fmt,
        onAbonado: _cargarTab);
  }

  Future<void> _abrirAbonoDeAlerta(AlertaSeparado a) async {
    final prov = context.read<ClienteProvider>();
    // Busca en la lista local; si no está, carga desde API para tener total real
    Separado? sep = prov.separados.cast<Separado?>().firstWhere(
      (s) => s!.id == a.id,
      orElse: () => null,
    );
    sep ??= await prov.cargarSeparadoPorId(a.id);
    if (sep == null || !mounted) return;
    _abrirAbono(sep);
  }

  // ════════════════════════════════════════════════════════════
  // HELPERS
  // ════════════════════════════════════════════════════════════
  int _activosCount(ClienteProvider p) =>
      p.separados.where((s) => s.esActivo).length;

  int _abonosHoy(ClienteProvider p) => p.abonosPorFecha.length;

  String _fechaCorta(DateTime d) =>
      DateFormat('d MMM yyyy', 'es').format(d);

  String _fechaLimiteLabel(String fechaStr) {
    try {
      final d = DateTime.parse(fechaStr);
      return DateFormat('d MMM', 'es').format(d);
    } catch (_) {
      return fechaStr;
    }
  }
}

// ── Diálogo de confirmación de recordatorios ──────────────
class _RecordatorioDialog extends StatefulWidget {
  final int diasInicial;
  const _RecordatorioDialog({required this.diasInicial});

  @override
  State<_RecordatorioDialog> createState() => _RecordatorioDialogState();
}

class _RecordatorioDialogState extends State<_RecordatorioDialog> {
  late int _dias;

  @override
  void initState() {
    super.initState();
    _dias = widget.diasInicial;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(children: [
        const Icon(Icons.chat_rounded, color: Color(0xFF25D366), size: 22),
        const SizedBox(width: 8),
        Text('Recordatorios WhatsApp',
            style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700)),
      ]),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Se enviará un mensaje a los clientes con separados activos que venzan en los próximos:',
            style: GoogleFonts.inter(fontSize: 13, color: _kTextSub),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [1, 2, 3, 5, 7].map((d) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: ChoiceChip(
                label: Text('$d d'),
                selected: _dias == d,
                onSelected: (_) => setState(() => _dias = d),
                selectedColor: _kGreen,
                labelStyle: GoogleFonts.inter(
                  fontSize: 12, fontWeight: FontWeight.w600,
                  color: _dias == d ? Colors.white : _kText,
                ),
              ),
            )).toList(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancelar', style: GoogleFonts.inter(color: _kTextMuted)),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.send_rounded, size: 16),
          label: Text('Enviar', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
          onPressed: () => Navigator.pop(context, _dias),
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF25D366)),
        ),
      ],
    );
  }
}
