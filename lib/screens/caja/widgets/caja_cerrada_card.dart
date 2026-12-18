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
import 'caja_abierta_card.dart' show abrirCajonManual, BotonFranja, CierresCajaPc, FranjaCaja;
import 'caja_estilo.dart';
import 'caja_helpers.dart' show buildBanner;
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

  static const _green          = Color(0xFF047857);
  static const _greenContainer = Color(0xFF6EE7B7);
  static const _surface        = Color(0xFFFFFFFF);
  static const _border         = Color(0xFFA7F3D0);
  static const _surfaceLow     = Color(0xFFF0FDF8);
  static const _textPrimary    = Color(0xFF0F1A14);
  static const _textSecond     = Color(0xFF3F5249);
  static const _textFaint      = Color(0xFF6B7A73);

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
                color: Color(0xFF064E3B),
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

class _CerradaEscritorio extends StatelessWidget {
  final CajaCerradaCard p;
  const _CerradaEscritorio({required this.p});

  @override
  Widget build(BuildContext context) => AbrirCajaPc(
        caja: p.caja,
        auth: p.auth,
        ctrl: p.saldoCtrl,
        onCajaAbierta: p.onCajaAbierta,
        builder: (context, tarjeta, revisa) => _armar(context, tarjeta, revisa),
      );

  Widget _armar(BuildContext context, Widget tarjeta, Widget revisa) {
    final auth = p.auth;
    final caja = p.caja;
    final ahora = DateTime.now();
    return LayoutBuilder(builder: (context, c) {
      // Si cabe, todo en una sola vista sin bajar; si no, se baja con la rueda.
      final lleno = c.maxWidth >= 1000 && c.maxHeight >= 560;
      final lado = c.maxWidth >= 1100 ? 28.0 : 20.0;
      final fila = Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(flex: 3, child: tarjeta),
        const SizedBox(width: 14),
        Expanded(
          flex: 2,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            revisa,
            const SizedBox(height: 14),
            Expanded(child: CierresCajaPc(caja: caja)),
          ]),
        ),
      ]);
      final columna = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: lleno ? MainAxisSize.max : MainAxisSize.min,
        children: [
          FranjaCaja(
            titulo: auth.tiendaNombre.isNotEmpty ? 'Caja · ${auth.tiendaNombre}' : 'Caja',
            abierta: false,
            subtitulo: 'ábrela para empezar a vender · ${fechaLarga(ahora)}',
            botones: [
              if (p.ultimoResumen != null)
                BotonFranja('Formato del día', key: const Key('caja_formato_dia'), icono: Icons.table_chart_outlined,
                    onTap: () => p._mostrarRegistro(context, p.ultimoResumen!, p.ultimoMontoFinal)),
            ],
          ),
          if (caja.successMsg.isNotEmpty) ...[
            const SizedBox(height: 12),
            buildBanner(caja.successMsg, isError: false, onClose: caja.limpiarMensajes),
          ],
          const SizedBox(height: 14),
          if (lleno) Expanded(child: fila) else SizedBox(height: 540, child: fila),
        ],
      );
      final cuerpo = Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1400),
          child: Padding(padding: EdgeInsets.fromLTRB(lado, 14, lado, 14), child: columna),
        ),
      );
      return lleno ? cuerpo : SingleChildScrollView(child: cuerpo);
    });
  }
}

/// La tarjeta para abrir la caja y la de «Revisa tus equipos», con su estado
/// (impresora, cajón, lector, conteo por billetes). La usan la pantalla Caja y
/// el inicio del cajero: cada una las acomoda con [builder].
class AbrirCajaPc extends StatefulWidget {
  final CajaProvider caja;
  final AuthProvider auth;
  final TextEditingController ctrl;
  final VoidCallback? onCajaAbierta;

  /// En el inicio: el saludo va a la izquierda con la fecha y el aviso de
  /// «Caja cerrada», y todo un poco más junto para que quepa con lo demás.
  final bool enInicio;
  final Widget Function(BuildContext context, Widget tarjeta, Widget revisa) builder;

  const AbrirCajaPc({
    super.key,
    required this.caja,
    required this.auth,
    required this.ctrl,
    required this.builder,
    this.onCajaAbierta,
    this.enInicio = false,
  });

  @override
  State<AbrirCajaPc> createState() => _AbrirCajaPcState();
}

class _AbrirCajaPcState extends State<AbrirCajaPc> {
  String? _impresora;          // nombre, o null si no hay
  bool _revisandoImpresora = true;
  bool _hayCajon = false;
  String? _codigoLeido;
  StreamSubscription<String>? _lector;
  String? _error;
  bool _probadaImpresora = false;
  bool _probadoCajon = false;

  /// Billetes para contar la base (el resto se pone en «Monedas»).
  static const _denominaciones = [100000, 50000, 20000, 10000, 5000, 2000];
  final Map<int, TextEditingController> _billetes = {
    for (final d in _denominaciones) d: TextEditingController(),
  };
  final _monedas = TextEditingController();

  CajaProvider get caja => widget.caja;
  TextEditingController get ctrl => widget.ctrl;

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
    for (final c in _billetes.values) {
      c.dispose();
    }
    _monedas.dispose();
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
    setState(() => _probadaImpresora = ok);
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
    final ok = await caja.abrirCaja(tiendaId: widget.auth.tiendaId, saldoInicial: monto);
    if (!mounted) return;
    if (ok) {
      ctrl.clear();
      _borrarConteo();
      unawaited(_abrirCajon());
      widget.onCajaAbierta?.call();
    } else {
      setState(() => _error = caja.errorMsg.isNotEmpty ? caja.errorMsg : 'No se pudo abrir la caja.');
      caja.limpiarMensajes();
    }
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _tarjetaAbrir(widget.auth, DateTime.now()), _revisa());

  Widget _tarjetaAbrir(AuthProvider auth, DateTime ahora) {
    final monto = leerMonto(ctrl.text);
    final previo = caja.ultimoCierreTienda;
    final cerro = previo == null ? null : fechaDe(previo.fechaCierre);
    final cielo = ahora.hour < 12 ? '☀️' : ahora.hour < 19 ? '🌤️' : '🌙';
    final ultimo = caja.misCierres.isNotEmpty ? caja.misCierres.first : null;
    final inicio = widget.enInicio;
    // La base que dejó el turno anterior en el cajón (los cierres viejos no la
    // guardaban: entonces se usa con la que abrió).
    final dejo = previo == null ? null : (previo.baseQueda ?? previo.saldoInicial);
    final quien = previo == null || previo.empleadoNombre.isEmpty ? 'el turno anterior' : primerNombre(previo.empleadoNombre);

    Widget chip(String texto, {Key? key, required VoidCallback onTap, bool fuerte = false}) => Material(
          color: fuerte ? CJ.verdeFondo : CJ.blanco,
          shape: StadiumBorder(side: BorderSide(color: fuerte ? CJ.mentaClara : CJ.mentaTexto)),
          child: InkWell(
            key: key,
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Text(texto, style: ct(12.5, w: FontWeight.w700, color: fuerte ? CJ.verde : CJ.tinta2)),
            ),
          ),
        );

    Widget dato(String emoji, String t, String v, {Color color = CJ.tinta}) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Container(
                width: 34, height: 34, alignment: Alignment.center,
                decoration: BoxDecoration(color: CJ.verdeFondo, borderRadius: BorderRadius.circular(10)),
                child: Text(emoji, style: const TextStyle(fontSize: 16)),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(12, color: CJ.gris2)),
                  const SizedBox(height: 3),
                  Text(v, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: ct(14, w: FontWeight.w800, color: color)),
                ]),
              ),
            ]),
          ),
        );
    const raya = SizedBox(height: 34, child: VerticalDivider(width: 1, color: CJ.mentaTexto));

    final formulario = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text('¿Con cuánto efectivo empiezas?', textAlign: TextAlign.center,
          style: ct(13.5, w: FontWeight.w700, color: CJ.tinta2)),
      const SizedBox(height: 10),
      DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [BoxShadow(color: CJ.verdeFondo, spreadRadius: 5)],
        ),
        child: TextField(
          key: const Key('caja_base'),
          controller: ctrl,
          textAlign: TextAlign.center,
          keyboardType: TextInputType.number,
          inputFormatters: const [MontoFormatter()],
          onSubmitted: (_) => _abrir(),
          style: ct(32, w: FontWeight.w800, ls: -.5),
          decoration: InputDecoration(
            filled: true,
            fillColor: CJ.blanco,
            prefixIcon: Padding(
              padding: const EdgeInsets.only(left: 22, right: 4),
              child: Text('\$', style: ct(30, w: FontWeight.w800, color: CJ.gris2)),
            ),
            prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
            suffixIcon: const SizedBox(width: 40),
            suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
            hintText: '0',
            hintStyle: ct(32, w: FontWeight.w800, color: CJ.borde2),
            contentPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: _error != null ? const Color(0xFFBE123C) : const Color(0xFF059669), width: 2)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: CJ.verde, width: 2.4)),
          ),
        ),
      ),
      if (_error != null) ...[
        const SizedBox(height: 8),
        Text(_error!, textAlign: TextAlign.center,
            style: ct(12.5, w: FontWeight.w600, color: const Color(0xFFBE123C))),
      ],
      if (dejo != null && monto != null) ...[
        const SizedBox(height: 10),
        _comparaBase(quien, dejo, monto),
      ],
      SizedBox(height: inicio ? 10 : 14),
      Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
        if (dejo != null)
          chip('↺ Igual a lo que dejó $quien · ${plata(dejo)}',
              key: const Key('caja_usar_base'), fuerte: true,
              onTap: () => ctrl.text = MontoFormatter.formatear(dejo.round().toString())),
        chip('🧮 Contar por billetes', key: const Key('caja_contar_billetes'), onTap: _abrirConteo),
      ]),
      SizedBox(height: inicio ? 14 : 24),
      DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          boxShadow: const [BoxShadow(color: Color(0x2E047857), blurRadius: 16, offset: Offset(0, 6))],
        ),
        child: SizedBox(
          height: inicio ? 54 : 56,
          child: ElevatedButton.icon(
            key: const Key('caja_abrir'),
            iconAlignment: inicio ? IconAlignment.end : IconAlignment.start,
            onPressed: caja.procesando ? null : _abrir,
            icon: caja.procesando
                ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: CJ.blanco))
                : Icon(inicio ? Icons.arrow_forward_rounded : Icons.lock_open_rounded, size: 20),
            label: Text(monto == null ? 'Abrir caja' : 'Abrir caja con ${plata(monto)}',
                style: ct(16.5, w: FontWeight.w800, color: CJ.blanco)),
            style: ElevatedButton.styleFrom(
              backgroundColor: CJ.verde, foregroundColor: CJ.blanco, elevation: 0,
              disabledBackgroundColor: CJ.verde.withValues(alpha: .5),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            ),
          ),
        ),
      ),
      SizedBox(height: inicio ? 8 : 10),
      Text(inicio ? 'Al abrir, el cajón se abre solo y ya puedes vender.' : 'Al abrir, el cajón se abre solo.',
          textAlign: TextAlign.center, style: ct(12, color: CJ.gris2)),
    ]);

    return Container(
      key: const Key('caja_tarjeta_abrir'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: CJ.blanco,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CJ.mentaClara, width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // ── El cielo con el saludo ──
        Container(
          height: inicio ? 96 : 112,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: [Color(0xFFA7F3D0), Color(0xFFD1FAE5), Color(0xFFECFDF5)],
              stops: [0, .55, 1],
            ),
          ),
          child: Stack(children: [
            Positioned(right: 36, top: 14, child: Text(cielo, style: const TextStyle(fontSize: 40))),
            if (inicio)
              Padding(
                padding: const EdgeInsets.fromLTRB(26, 0, 110, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(_mayuscula(fechaLarga(ahora)), style: ct(12.5, w: FontWeight.w700, color: CJ.verde)),
                    const SizedBox(height: 3),
                    Text(auth.nombre.isNotEmpty ? '${saludo(ahora)}, ${primerNombre(auth.nombre)}' : saludo(ahora),
                        key: const Key('cajero_saludo'),
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: ct(23, w: FontWeight.w800, color: CJ.oscuro, ls: -.4)),
                    const SizedBox(height: 5),
                    Row(children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                        decoration: BoxDecoration(color: CJ.blanco, borderRadius: BorderRadius.circular(99)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Container(width: 7, height: 7,
                              decoration: const BoxDecoration(color: Color(0xFFF59E0B), shape: BoxShape.circle)),
                          const SizedBox(width: 6),
                          Text('Caja cerrada', style: ct(12, w: FontWeight.w700, color: const Color(0xFF92400E))),
                        ]),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text('Ábrela aquí mismo para empezar a vender.',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(13, color: CJ.tinta2)),
                      ),
                    ]),
                  ],
                ),
              )
            else
              Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(auth.nombre.isNotEmpty ? '${saludo(ahora)}, ${primerNombre(auth.nombre)}' : saludo(ahora),
                      style: ct(23, w: FontWeight.w800, color: CJ.oscuro, ls: -.4)),
                  const SizedBox(height: 6),
                  Text(dejo == null
                      ? 'Cuenta el efectivo del cajón y abre tu turno.'
                      : 'Cuenta la base que quedó en el cajón y abre tu turno.', style: ct(14, color: CJ.tinta2)),
                ]),
              ),
          ]),
        ),
        // ── El formulario, centrado ──
        Expanded(
          child: LayoutBuilder(builder: (_, c) => SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: c.maxHeight),
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: inicio ? 8 : 16),
                      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: formulario),
                    ),
                  ),
                ),
              )),
        ),
        // ── Cómo quedó el turno anterior ──
        if (previo != null)
          Container(
            key: const Key('caja_turno_anterior'),
            padding: EdgeInsets.symmetric(vertical: inicio ? 11 : 13),
            decoration: const BoxDecoration(
              color: Color(0xFFF8FDFB),
              border: Border(top: BorderSide(color: CJ.mentaTexto)),
            ),
            child: Row(children: [
              dato('💵', previo.baseQueda != null ? 'Base que dejó en el cajón' : 'Base del turno anterior',
                  plata(dejo ?? previo.saldoInicial)),
              raya,
              if (ultimo != null) ...[
                Builder(builder: (_) {
                  final (t, _, color) = estadoCierre(ultimo.diferencia);
                  return dato('📋', 'Cómo cerró', t, color: color);
                }),
                raya,
              ],
              dato('🕐', previo.empleadoNombre.isNotEmpty ? 'Cerró ${primerNombre(previo.empleadoNombre)}' : 'Cerró',
                  cerro == null ? '—' : cuandoCerro(cerro)),
            ]),
          ),
      ]),
    );
  }

  /// Lo que dejó el turno anterior contra lo que cuenta quien abre.
  Widget _comparaBase(String quien, double dejo, double cuenta) {
    final dif = cuenta - dejo;
    final igual = dif.abs() < 1;
    final color = igual ? CJ.verde : dif < 0 ? CJ.ambar : CJ.azul;
    final fondo = igual ? CJ.verdeFondo : dif < 0 ? CJ.ambarClaro : const Color(0xFFF0F9FF);
    Widget celda(String t, String v, {Color c = CJ.tinta}) => Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(11.5, color: CJ.tinta2)),
            FittedBox(fit: BoxFit.scaleDown, child: Text(v, style: ct(14.5, w: FontWeight.w800, color: c))),
          ]),
        );
    return Container(
      key: const Key('caja_compara_base'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(12)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          celda('Dejó $quien', plata(dejo)),
          celda('Cuentas tú', plata(cuenta)),
          celda('Diferencia', igual ? '\$0' : '${dif < 0 ? '−' : '+'} ${plata(dif.abs())}', c: color),
        ]),
        if (!igual) ...[
          const SizedBox(height: 4),
          Text(dif < 0
                  ? 'Hay menos de lo que dejó. Vuelve a contar; si sigue igual, avísale al administrador.'
                  : 'Hay más de lo que dejó. Vuelve a contar; si sigue igual, avísale al administrador.',
              textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: ct(12, w: FontWeight.w600, color: color)),
        ],
      ]),
    );
  }

  /// Contar por billetes, en una ventana aparte (es opcional).
  Future<void> _abrirConteo() => showDialog<void>(
        context: context,
        builder: (dCtx) => StatefulBuilder(
          builder: (dCtx, refrescar) => Dialog(
            backgroundColor: CJ.blanco,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    const Text('🧮', style: TextStyle(fontSize: 20)),
                    const SizedBox(width: 10),
                    Expanded(child: Text('Contar por billetes', style: ct(17, w: FontWeight.w800))),
                    IconButton(
                      onPressed: () => Navigator.pop(dCtx),
                      icon: const Icon(Icons.close_rounded, color: CJ.gris2),
                    ),
                  ]),
                  Text('Escribe cuántos hay de cada uno. La app suma sola.', style: ct(13, color: CJ.gris2)),
                  const SizedBox(height: 14),
                  _contarBilletes(() => refrescar(() {})),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      key: const Key('caja_conteo_listo'),
                      onPressed: () => Navigator.pop(dCtx),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CJ.verde, foregroundColor: CJ.blanco, elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                      ),
                      child: Text('Listo · usar ${plata(_totalConteo)}',
                          style: ct(15, w: FontWeight.w800, color: CJ.blanco)),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );

  // ── Contar por billetes: suma y pone el total arriba ──
  double get _totalConteo {
    double t = 0;
    for (final d in _denominaciones) {
      t += d * (int.tryParse(_billetes[d]!.text) ?? 0);
    }
    return t + (leerMonto(_monedas.text) ?? 0);
  }

  void _alContar() {
    final hay = _billetes.values.any((c) => c.text.isNotEmpty) || _monedas.text.isNotEmpty;
    if (hay) ctrl.text = MontoFormatter.formatear(_totalConteo.round().toString());
    setState(() {});
  }

  void _borrarConteo() {
    for (final c in _billetes.values) {
      c.clear();
    }
    _monedas.clear();
    setState(() {});
  }

  Widget _contarBilletes([VoidCallback? refrescar]) {
    InputDecoration caja0() => InputDecoration(
          isDense: true,
          filled: true,
          fillColor: CJ.blanco,
          contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: CJ.borde2, width: 1.5)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: CJ.verde, width: 1.8)),
        );
    Widget celda({required String nombre, required Widget campo, required double valor, bool x = true}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: CJ.linea,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: CJ.borde),
          ),
          child: Row(children: [
            SizedBox(width: 72, child: Text(nombre, maxLines: 1, style: ct(13, w: FontWeight.w700))),
            if (x) Text('×  ', style: ct(12, color: CJ.gris2)),
            campo,
            const SizedBox(width: 8),
            Expanded(
              child: x
                  ? Text(plata(valor), textAlign: TextAlign.right, maxLines: 1,
                      style: ct(13, w: FontWeight.w700, color: valor > 0 ? CJ.tinta2 : CJ.gris2))
                  : const SizedBox(),
            ),
          ]),
        );
    final celdas = <Widget>[
      for (final d in _denominaciones)
        celda(
          nombre: plata(d.toDouble()),
          valor: d * (int.tryParse(_billetes[d]!.text) ?? 0).toDouble(),
          campo: SizedBox(
            width: 46,
            child: TextField(
              key: Key('caja_billete_$d'),
              controller: _billetes[d],
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
              onChanged: (_) {
                _alContar();
                refrescar?.call();
              },
              style: ct(13.5, w: FontWeight.w700),
              decoration: caja0().copyWith(hintText: '0', hintStyle: ct(13.5, color: CJ.borde2)),
            ),
          ),
        ),
      celda(
        nombre: 'Monedas',
        x: false,
        valor: leerMonto(_monedas.text) ?? 0,
        campo: SizedBox(
          width: 88,
          child: TextField(
            key: const Key('caja_monedas'),
            controller: _monedas,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            inputFormatters: const [MontoFormatter()],
            onChanged: (_) {
              _alContar();
              refrescar?.call();
            },
            style: ct(13.5, w: FontWeight.w700),
            decoration: caja0().copyWith(hintText: '\$ 0', hintStyle: ct(13.5, color: CJ.borde2)),
          ),
        ),
      ),
      InkWell(
        key: const Key('caja_borrar_conteo'),
        onTap: () {
          _borrarConteo();
          refrescar?.call();
        },
        borderRadius: BorderRadius.circular(11),
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: CJ.borde2, width: 1.5),
          ),
          child: Text('Borrar conteo', style: ct(12.5, w: FontWeight.w700, color: CJ.verde)),
        ),
      ),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Text('O cuenta por billetes', style: ct(13, w: FontWeight.w700, color: CJ.tinta2)),
        const Spacer(),
        Text.rich(TextSpan(children: [
          const TextSpan(text: 'suma '),
          TextSpan(text: plata(_totalConteo), style: ct(12.5, w: FontWeight.w800, color: CJ.verde)),
          const TextSpan(text: ' y lo pone en la casilla'),
        ]), style: ct(12.5, color: CJ.gris2)),
      ]),
      const SizedBox(height: 8),
      for (var i = 0; i < celdas.length; i += 2) ...[
        if (i > 0) const SizedBox(height: 6),
        Row(children: [
          Expanded(child: celdas[i]),
          const SizedBox(width: 6),
          Expanded(child: i + 1 < celdas.length ? celdas[i + 1] : const SizedBox()),
        ]),
      ],
    ]);
  }

  Widget _revisa() {
    final lector = _codigoLeido != null;
    final junto = widget.enInicio; // en el inicio va más junto para que quepa con lo demás
    final listos = (_probadaImpresora ? 1 : 0) + (_probadoCajon ? 1 : 0) + (lector ? 1 : 0);
    Widget fila(IconData icono, bool ok, String titulo, String detalle, Widget? derecha, {bool primera = false}) =>
        Container(
          padding: EdgeInsets.symmetric(vertical: junto ? 6 : 10),
          decoration: BoxDecoration(border: primera ? null : const Border(top: BorderSide(color: CJ.linea))),
          child: Row(children: [
            IconoTile(icono, fondo: ok ? CJ.mentaTexto : CJ.ambarFondo, color: ok ? CJ.verde : CJ.ambar2, lado: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, style: ct(13.5, w: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(detalle, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(12, color: CJ.gris2)),
              ]),
            ),
            if (derecha != null) ...[const SizedBox(width: 8), derecha],
          ]),
        );

    return Container(
      key: const Key('caja_revisa'),
      padding: EdgeInsets.fromLTRB(18, junto ? 12 : 16, 18, junto ? 4 : 8),
      decoration: BoxDecoration(
        color: CJ.blanco,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CJ.mentaTexto),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('🧰', style: TextStyle(fontSize: 15)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Revisa tus equipos', style: ct(15, w: FontWeight.w800)),
              const SizedBox(height: 3),
              Text('Pruébalos antes del primer cliente.', style: ct(12.5, color: CJ.gris2)),
            ]),
          ),
          ChipCaja('$listos de 3', fondo: listos == 3 ? CJ.mentaTexto : CJ.ambarFondo,
              color: listos == 3 ? CJ.verde : CJ.ambar),
        ]),
        const SizedBox(height: 6),
        fila(Icons.print_outlined, _probadaImpresora, 'Impresora de recibos',
            _revisandoImpresora ? 'Revisando…'
                : _impresora != null ? _impresora! : 'No hay impresora elegida (se elige en Configuración)',
            _impresora == null ? null
                : _probadaImpresora ? const ChipLista()
                : BotonProbar(key: const Key('caja_probar_impresora'), onTap: _probarImpresora),
            primera: true),
        fila(Icons.inbox_outlined, _probadoCajon, 'Cajón de dinero',
            _hayCajon ? 'Se abre con la impresora' : 'No está activado en esta impresora',
            !_hayCajon ? null
                : _probadoCajon ? const ChipLista()
                : BotonProbar(key: const Key('caja_probar_cajon'), onTap: () async {
                    final ok = await abrirCajonManual(context);
                    if (mounted) setState(() => _probadoCajon = ok);
                  })),
        fila(Icons.qr_code_scanner_rounded, lector, 'Lector de códigos',
            lector ? 'Funciona · leyó $_codigoLeido' : 'Pásalo por un producto para probarlo',
            lector ? const ChipLista() : null),
      ]),
    );
  }
}

String _mayuscula(String t) => t.isEmpty ? t : '${t[0].toUpperCase()}${t.substring(1)}';
