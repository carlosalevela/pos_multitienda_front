import 'dart:async' show StreamSubscription, unawaited;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../models/resumen_cierre.dart';
import '../../../services/registro_diario_builder.dart';
import '../../../providers/caja_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../services/thermal_printer_service.dart';
import '../../../services/windows_printer_service.dart';
import '../../../services/barcode_service.dart';
import 'caja_abierta_card.dart' show abrirCajonManual;
import 'caja_estilo.dart';
import 'caja_helpers.dart' show buildBanner;
import 'detalle_cierre_sheet.dart';
import 'registro_movimiento_diario.dart';

class CajaCerradaCard extends StatelessWidget {
  final CajaProvider          caja;
  final AuthProvider          auth;
  final TextEditingController saldoCtrl;
  final VoidCallback?         onCajaAbierta;
  final ResumenCierre?        ultimoResumen;
  final double                ultimoMontoFinal;

  const CajaCerradaCard({
    super.key,
    required this.caja,
    required this.auth,
    required this.saldoCtrl,
    this.onCajaAbierta,
    this.ultimoResumen,
    this.ultimoMontoFinal = 0,
  });

  static const _green          = Color(0xFF006C49);
  static const _greenContainer = Color(0xFF6CF8BB);
  static const _surface        = Color(0xFFFFFFFF);
  static const _border         = Color(0xFFC6C6CD);
  static const _surfaceLow     = Color(0xFFF2F4F6);
  static const _textPrimary    = Color(0xFF191C1E);
  static const _textSecond     = Color(0xFF45464D);
  static const _textFaint      = Color(0xFF76777D);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth >= 900) return _CerradaEscritorio(p: this);
      return _movil(context);
    });
  }

  Widget _movil(BuildContext context) {
    return Container(
      width: 420,
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 24, offset: const Offset(0, 8)),
        ],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [

        // Cabecera
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 32),
          decoration: const BoxDecoration(
            color: _surfaceLow,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(children: [
            Container(
              width: 64, height: 64,
              decoration: BoxDecoration(
                color: _greenContainer,
                borderRadius: BorderRadius.circular(32),
              ),
              child: const Icon(Icons.point_of_sale_rounded,
                  size: 32, color: _green),
            ),
            const SizedBox(height: 16),
            Text('Apertura de Caja',
                style: GoogleFonts.inter(
                    fontSize: 22, fontWeight: FontWeight.w700,
                    color: _textPrimary)),
            const SizedBox(height: 6),
            Text(
              'Ingresa el monto inicial para comenzar el turno.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                  fontSize: 13, color: _textSecond)),
          ]),
        ),

        // Formulario
        Padding(
          padding: const EdgeInsets.all(28),
          child: Column(children: [
            // Label
            Align(
              alignment: Alignment.centerLeft,
              child: Text('MONTO INICIAL / BASE',
                  style: GoogleFonts.inter(
                      fontSize: 11, fontWeight: FontWeight.w700,
                      color: _textFaint, letterSpacing: 0.5)),
            ),
            const SizedBox(height: 8),
            // Input
            Container(
              decoration: BoxDecoration(
                color: _surfaceLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border, width: 1.5),
              ),
              child: Row(children: [
                const SizedBox(width: 16),
                Text('\$',
                    style: GoogleFonts.inter(
                        fontSize: 20, fontWeight: FontWeight.w700,
                        color: _textFaint)),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: saldoCtrl,
                    keyboardType: TextInputType.number,
                    // Con puntos de miles: antes «200.000» abría la caja con $200.
                    inputFormatters: const [MontoFormatter()],
                    style: GoogleFonts.inter(
                        fontSize: 20, fontWeight: FontWeight.w700,
                        color: _textPrimary),
                    decoration: InputDecoration(
                      hintText: '0',
                      hintStyle: GoogleFonts.inter(
                          fontSize: 20, color: _border,
                          fontWeight: FontWeight.w700),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 0, vertical: 16),
                    ),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 24),
            // Botón Abrir
            SizedBox(
              width: double.infinity, height: 52,
              child: ElevatedButton(
                onPressed: caja.procesando ? null : () async {
                  final base = leerMonto(saldoCtrl.text);
                  if (base == null) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Escribe con cuánto efectivo empiezas (si no hay nada, escribe 0).'),
                      behavior: SnackBarBehavior.floating,
                    ));
                    return;
                  }
                  final ok = await caja.abrirCaja(
                    tiendaId:     auth.tiendaId,
                    saldoInicial: base,
                  );
                  if (ok) {
                    saldoCtrl.clear();
                    unawaited(_abrirCajon());
                    onCajaAbierta?.call();
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: _green,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: _greenContainer,
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: caja.procesando
                    ? const SizedBox(
                        width: 20, height: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : Text('ABRIR CAJA',
                        style: GoogleFonts.inter(
                            fontWeight: FontWeight.w700, fontSize: 15)),
              ),
            ),
            if (ultimoResumen != null) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity, height: 46,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.table_chart_outlined, size: 16),
                  label: Text('Ver Formato de Movimiento Diario',
                      style: GoogleFonts.inter(
                          fontWeight: FontWeight.w600, fontSize: 13)),
                  onPressed: () => _mostrarRegistro(context, ultimoResumen!, ultimoMontoFinal),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _textSecond,
                    side: const BorderSide(color: _border, width: 1.5),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ]),
        ),
      ]),
    );
  }

  void _mostrarRegistro(BuildContext context, ResumenCierre r, double montoFinalReal) {
    // El mismo constructor del cierre y de Formatos Diarios.
    final data = construirRegistroDiario(
        sesionDesdeResumen(r, montoFinal: montoFinalReal), observaciones: '');

    showDialog(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        backgroundColor: const Color(0xFFE9ECEF),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: SizedBox(
          width: 900,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 14),
              decoration: const BoxDecoration(
                color: Color(0xFF131B2E),
                borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
              ),
              child: Row(children: [
                const Icon(Icons.table_chart_outlined,
                    color: Colors.white70, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Registro de Movimiento Diario',
                      style: GoogleFonts.inter(
                          color: Colors.white,
                          fontSize: 14, fontWeight: FontWeight.w700)),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded,
                      color: Colors.white60, size: 20),
                  visualDensity: VisualDensity.compact,
                ),
              ]),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Material(
                  elevation: 4,
                  borderRadius: BorderRadius.circular(2),
                  child: RegistroMovimientoDiario(data: data),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

Future<void> _abrirCajon() async {
  try {
    if (ThermalPrinterService.isWebUsbSupported) {
      if (!await ThermalPrinterService.hasCashDrawer()) return;
      final dev = await ThermalPrinterService.getOrRequestDevice();
      if (dev != null) await ThermalPrinterService.kickDrawer(dev);
    } else if (!kIsWeb && await ThermalPrinterService.hasCashDrawer()) {
      final bytes = await ThermalPrinterService.buildDrawerBytes();
      await WindowsPrinterService.printRaw(bytes);
    }
  } catch (_) {}
}


// ════════════════════════════════════════════════════════════════
// Computador: caja cerrada (abrir turno)
// ════════════════════════════════════════════════════════════════

class _CerradaEscritorio extends StatefulWidget {
  final CajaCerradaCard p;
  const _CerradaEscritorio({required this.p});

  @override
  State<_CerradaEscritorio> createState() => _CerradaEscritorioState();
}

class _CerradaEscritorioState extends State<_CerradaEscritorio> {
  String? _impresora;          // nombre, o null si no hay
  bool _revisandoImpresora = true;
  bool _hayCajon = false;
  String? _codigoLeido;
  StreamSubscription<String>? _lector;
  String? _error;

  CajaProvider get caja => widget.p.caja;
  TextEditingController get ctrl => widget.p.saldoCtrl;

  @override
  void initState() {
    super.initState();
    ctrl.addListener(_alEscribir);
    _lector = BarcodeService.instance.onBarcode.listen((c) {
      if (mounted) setState(() => _codigoLeido = c);
    });
    _revisarEquipos();
  }

  @override
  void dispose() {
    ctrl.removeListener(_alEscribir);
    _lector?.cancel();
    super.dispose();
  }

  void _alEscribir() {
    if (mounted) setState(() => _error = null);
  }

  Future<void> _revisarEquipos() async {
    String? nombre;
    bool cajon = false;
    try {
      if (!kIsWeb) {
        nombre = await WindowsPrinterService.getSavedName();
      } else if (ThermalPrinterService.isWebUsbSupported) {
        nombre = (await ThermalPrinterService.getAutoDevice()) != null ? 'Impresora USB' : null;
      }
      cajon = await ThermalPrinterService.hasCashDrawer();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _impresora = (nombre == null || nombre.isEmpty) ? null : nombre;
      _hayCajon = cajon;
      _revisandoImpresora = false;
    });
  }

  Future<void> _probarImpresora() async {
    bool ok = false;
    try {
      final bytes = await ThermalPrinterService.buildTestPage();
      if (!kIsWeb) {
        ok = await WindowsPrinterService.printRaw(bytes);
      } else {
        final dev = await ThermalPrinterService.getOrRequestDevice();
        if (dev != null) {
          await ThermalPrinterService.printBytes(dev, bytes);
          ok = true;
        }
      }
    } catch (_) {}
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok ? 'Se mandó una hoja de prueba a la impresora'
          : 'La impresora no respondió. Revisa que esté prendida y con papel.'),
      backgroundColor: ok ? CJ.verde : const Color(0xFFBE123C),
      behavior: SnackBarBehavior.floating,
    ));
    if (ok) _revisarEquipos();
  }

  Future<void> _abrir() async {
    final monto = leerMonto(ctrl.text);
    if (monto == null) {
      setState(() => _error = 'Escribe con cuánto efectivo empiezas (si no hay nada, escribe 0).');
      return;
    }
    final ok = await caja.abrirCaja(tiendaId: widget.p.auth.tiendaId, saldoInicial: monto);
    if (!mounted) return;
    if (ok) {
      ctrl.clear();
      unawaited(_abrirCajon());
      widget.p.onCajaAbierta?.call();
    } else {
      setState(() => _error = caja.errorMsg.isNotEmpty ? caja.errorMsg : 'No se pudo abrir la caja.');
      caja.limpiarMensajes();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = widget.p.auth;
    final ahora = DateTime.now();
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(26, 20, 26, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 14, runSpacing: 10,
          children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              const IconoTile(Icons.lock_outline_rounded, fondo: CJ.verde, color: CJ.blanco, lado: 42),
              const SizedBox(width: 14),
              Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(auth.tiendaNombre.isNotEmpty ? 'Caja · ${auth.tiendaNombre}' : 'Caja',
                    style: ct(21, w: FontWeight.w800, h: 1.1)),
                Text(_capitalizar(fechaLarga(ahora)), style: ct(13, color: CJ.gris)),
              ]),
            ]),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: CJ.ambarFondo,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: CJ.ambarBorde),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 8, height: 8, decoration: const BoxDecoration(color: CJ.ambar2, shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Text('Cerrada · ábrela para empezar a vender', style: ct(13, w: FontWeight.w600, color: CJ.ambar)),
              ]),
            ),
            if (widget.p.ultimoResumen != null)
              BotonBorde('Formato del día', icono: Icons.table_chart_outlined,
                  onTap: () => widget.p._mostrarRegistro(context, widget.p.ultimoResumen!, widget.p.ultimoMontoFinal)),
          ],
        ),
        if (caja.successMsg.isNotEmpty) ...[
          const SizedBox(height: 14),
          buildBanner(caja.successMsg, isError: false, onClose: caja.limpiarMensajes),
        ],
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _tarjetaAbrir(auth, ahora)),
          const SizedBox(width: 16),
          SizedBox(
            width: 380,
            child: Column(children: [
              _revisa(),
              const SizedBox(height: 16),
              SeccionCaja(
                icono: const IconoTile(Icons.schedule_rounded, fondo: CJ.azulFondo, color: CJ.azul),
                titulo: 'Mis últimos cierres',
                child: ListaCierres(
                  cierres: caja.misCierres,
                  cargando: caja.cargandoCierres,
                  onTap: (s) => showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => DetalleCierreSheet(sesion: s),
                  ),
                ),
              ),
            ]),
          ),
        ]),
      ]),
    );
  }

  Widget _tarjetaAbrir(AuthProvider auth, DateTime ahora) {
    final monto = leerMonto(ctrl.text);
    final previo = caja.ultimoCierreTienda;
    final cerro = previo == null ? null : fechaDe(previo.fechaCierre);
    Widget paso(String n, String t) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(children: [
            Container(
              width: 26, height: 26, alignment: Alignment.center,
              decoration: BoxDecoration(color: CJ.menta.withValues(alpha: .18), shape: BoxShape.circle),
              child: Text(n, style: ct(13, w: FontWeight.w800, color: CJ.menta)),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(t, style: ct(14, color: CJ.mentaTexto))),
          ]),
        );

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: CJ.blanco,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CJ.borde),
      ),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            width: 300,
            color: CJ.oscuro,
            padding: const EdgeInsets.fromLTRB(24, 26, 24, 26),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(auth.nombre.isNotEmpty ? '${saludo(ahora)}, ${primerNombre(auth.nombre)}' : saludo(ahora),
                  style: ct(24, w: FontWeight.w800, color: CJ.blanco, h: 1.15)),
              const SizedBox(height: 8),
              Text('Antes de vender, cuenta el efectivo con el que empiezas.',
                  style: ct(14, color: CJ.mentaTexto, h: 1.45)),
              const SizedBox(height: 8),
              paso('1', 'Cuenta billetes y monedas del cajón'),
              paso('2', 'Escribe el total a la derecha'),
              paso('3', 'Abre la caja y empieza a vender'),
            ]),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(26, 24, 26, 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Abrir caja', style: ct(18, w: FontWeight.w800)),
                Text('Este valor es la base del turno.', style: ct(13, color: CJ.gris)),
                const SizedBox(height: 18),
                Text('Efectivo en el cajón al empezar', style: ct(13, w: FontWeight.w600, color: CJ.tinta2)),
                const SizedBox(height: 6),
                TextField(
                  key: const Key('caja_base'),
                  controller: ctrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: const [MontoFormatter()],
                  onSubmitted: (_) => _abrir(),
                  style: ct(26, w: FontWeight.w800),
                  decoration: InputDecoration(
                    prefixIcon: Padding(
                      padding: const EdgeInsets.only(left: 16, right: 6),
                      child: Text('\$', style: ct(24, w: FontWeight.w800, color: CJ.gris)),
                    ),
                    prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                    hintText: '0',
                    hintStyle: ct(26, w: FontWeight.w800, color: CJ.borde2),
                    contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: _error != null ? const Color(0xFFBE123C) : CJ.borde2, width: 1.5)),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: CJ.verde, width: 2)),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 6),
                  Text(_error!, style: ct(12.5, w: FontWeight.w600, color: const Color(0xFFBE123C))),
                ],
                if (previo != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F8F7),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(children: [
                      const IconoTile(Icons.schedule_rounded, fondo: CJ.azulFondo, color: CJ.azul, lado: 28),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text.rich(TextSpan(children: [
                          const TextSpan(text: 'El turno anterior abrió con '),
                          TextSpan(text: plata(previo.saldoInicial), style: ct(13, w: FontWeight.w700)),
                          TextSpan(text: ' de base'
                              '${previo.empleadoNombre.isNotEmpty ? ' · cerró ${primerNombre(previo.empleadoNombre)}' : ''}'
                              '${cerro != null ? ', ${cuandoCerro(cerro).replaceFirst(' · ', ' ').toLowerCase()}' : ''}'),
                        ]), style: ct(13, color: CJ.tinta2, h: 1.35)),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        key: const Key('caja_usar_base'),
                        onPressed: () => ctrl.text = MontoFormatter.formatear(previo.saldoInicial.round().toString()),
                        child: Text('Usar ese valor', style: ct(13, w: FontWeight.w700, color: CJ.verde)),
                      ),
                    ]),
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    key: const Key('caja_abrir'),
                    onPressed: caja.procesando ? null : _abrir,
                    icon: caja.procesando
                        ? const SizedBox(width: 18, height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: CJ.blanco))
                        : const Icon(Icons.lock_open_rounded, size: 19),
                    label: Text(monto == null ? 'Abrir caja' : 'Abrir caja con ${plata(monto)}',
                        style: ct(15, w: FontWeight.w800, color: CJ.blanco)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CJ.verde, foregroundColor: CJ.blanco, elevation: 0,
                      disabledBackgroundColor: CJ.verde.withValues(alpha: .5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _revisa() {
    final lector = _codigoLeido != null;
    final listos = (_impresora != null ? 1 : 0) + (_hayCajon ? 1 : 0) + (lector ? 1 : 0);
    Widget fila(IconData icono, bool ok, String titulo, String detalle, Widget? boton, {bool primera = false}) =>
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          decoration: BoxDecoration(border: primera ? null : const Border(top: BorderSide(color: CJ.linea))),
          child: Row(children: [
            IconoTile(icono, fondo: ok ? CJ.verdeFondo : CJ.ambarFondo, color: ok ? CJ.verde : CJ.ambar2, lado: 34),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, style: ct(13.5, w: FontWeight.w700)),
                Text(detalle, style: ct(12, color: CJ.gris)),
              ]),
            ),
            if (boton != null) boton,
          ]),
        );

    return SeccionCaja(
      titulo: 'Antes de abrir, revisa',
      derecha: ChipCaja('$listos de 3 listos',
          fondo: listos == 3 ? CJ.verdeFondo : CJ.ambarFondo, color: listos == 3 ? CJ.verde : CJ.ambar),
      child: Column(children: [
        fila(Icons.print_outlined, _impresora != null, 'Impresora de recibos',
            _revisandoImpresora ? 'Revisando…'
                : _impresora != null ? 'Elegida · $_impresora' : 'No hay impresora elegida (se elige en Configuración)',
            _impresora == null ? null : BotonBorde('Probar', alto: 34, onTap: _probarImpresora),
            primera: true),
        fila(Icons.inbox_outlined, _hayCajon, 'Cajón de dinero',
            _hayCajon ? 'Ábrelo para contar la base' : 'No está activado en esta impresora',
            _hayCajon ? BotonBorde('Abrir cajón', alto: 34, onTap: () => abrirCajonManual(context)) : null),
        fila(Icons.qr_code_scanner_rounded, lector, 'Lector de códigos',
            lector ? 'Funciona · leyó $_codigoLeido' : 'Pásalo por cualquier producto para probarlo', null),
      ]),
    );
  }
}

String _capitalizar(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
