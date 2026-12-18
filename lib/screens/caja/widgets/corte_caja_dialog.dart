import 'dart:async' show unawaited;
import 'dart:typed_data' show Uint8List;
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/caja_provider.dart';
import '../../../providers/config_provider.dart';
import '../../../services/thermal_printer_service.dart';
import '../../../services/windows_printer_service.dart';
import '../../../models/contabilidad_models.dart';
import '../../../models/resumen_cierre.dart';
import 'registro_movimiento_diario.dart';
import '../../../models/sesion_caja.dart';
import '../../../models/sesion_historial.dart';
import '../../../services/caja_service.dart';
import '../../../services/contabilidad_service.dart';
import '../../../services/cuenta_bancaria_service.dart';
import '../../../services/documento_service.dart';
import '../../../services/formato_captura.dart';
import '../../../services/registro_diario_builder.dart';
import '../../../services/update_service.dart';
import 'caja_estilo.dart';
import 'cierre_todo_listo.dart';
import '../../../services/biometria_service.dart';
import 'pdf/cierre_pdf.dart';
import 'vista_ticket.dart';

part 'corte_caja_pc.dart';

// ════════════════════════════════════════════════════════════════
// Antes de contar: dejar la base y sacar lo demás
// ════════════════════════════════════════════════════════════════

/// Base fija del cajón: cada turno empieza y termina con ella. El que cierra
/// la deja en billetes pequeños y entrega solo lo demás.
const baseCaja = 100000.0;

/// Sale al tocar «Cerrar caja». Abre el cajón y pide dejar la base de
/// [baseCaja] y sacar lo demás, que es lo único que se cuenta. Devuelve la
/// base que de verdad quedó (menos si no alcanzó el sencillo), o null si el
/// cajero dice «Todavía no».
Future<double?> mostrarAvisoAntesDeContar(BuildContext context, {Future<void> Function()? abrirCajon}) =>
    showDialog<double>(
      context: context,
      builder: (_) => _AvisoContar(abrirCajon: abrirCajon ?? _kickCajonCierre),
    );

class _AvisoContar extends StatefulWidget {
  final Future<void> Function() abrirCajon;
  const _AvisoContar({required this.abrirCajon});
  @override
  State<_AvisoContar> createState() => _AvisoContarState();
}

class _AvisoContarState extends State<_AvisoContar> {
  bool _listo = false;
  bool _noAlcanzo = false;
  final _baseCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    // El cajón se abre ya: antes solo se abría al terminar y no había cómo
    // sacar la plata para contarla.
    unawaited(widget.abrirCajon());
    _baseCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _baseCtrl.dispose();
    super.dispose();
  }

  double? get _dejada => leerMonto(_baseCtrl.text);
  bool get _baseValida => !_noAlcanzo || (_dejada != null && _dejada! < baseCaja);
  double get _base => _noAlcanzo ? (_dejada ?? 0) : baseCaja;
  bool get _puede => _listo && _baseValida;

  void _seguir() {
    if (_puede) Navigator.pop(context, _base);
  }

  Widget _estado(String t, {Color color = CJ.verde, Color fondo = CJ.blanco, Color borde = CJ.borde2,
          VoidCallback? onTap, Key? key}) =>
      Material(
        color: Colors.transparent,
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(99),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: fondo, borderRadius: BorderRadius.circular(99), border: Border.all(color: borde)),
            child: Text(t, style: ct(13, w: FontWeight.w800, color: color)),
          ),
        ),
      );

  Widget _paso({
    required Widget numero,
    required String icono,
    required String titulo,
    required String sub,
    required Widget estado,
    required Color borde,
    required Color fondo,
    Widget? extra,
    bool angosto = false,
  }) {
    final textos = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(titulo, maxLines: angosto ? 2 : 1, overflow: TextOverflow.ellipsis, style: ct(16.5, w: FontWeight.w800)),
      const SizedBox(height: 3),
      Text(sub, maxLines: angosto ? 3 : 1, overflow: TextOverflow.ellipsis, style: ct(13.5, color: CJ.tinta2, h: 1.4)),
    ]);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: fondo, borderRadius: BorderRadius.circular(16), border: Border.all(color: borde, width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          numero,
          const SizedBox(width: 16),
          _fichaIcono(icono, lado: 48, fondo: CJ.blanco),
          const SizedBox(width: 16),
          Expanded(child: textos),
          if (!angosto) ...[const SizedBox(width: 12), estado],
        ]),
        if (angosto) Padding(padding: const EdgeInsets.only(top: 10), child: Align(alignment: Alignment.centerLeft, child: estado)),
        if (extra != null) Padding(padding: EdgeInsets.only(left: angosto ? 0 : 98, top: 12), child: extra),
      ]),
    );
  }

  Widget _numero(int n, Color borde) => Container(
        width: 34, height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: CJ.blanco, shape: BoxShape.circle, border: Border.all(color: borde, width: 2)),
        child: Text('$n', style: ct(14, w: FontWeight.w800, color: CJ.oscuro)),
      );

  Widget _hecho() => Container(
        width: 34, height: 34,
        decoration: const BoxDecoration(color: Color(0xFF10B981), shape: BoxShape.circle),
        child: const Icon(Icons.check_rounded, size: 20, color: CJ.blanco),
      );

  Widget _ejemplo() {
    const sugerida = [(20000, 2), (10000, 4), (5000, 2), (2000, 5)];
    return Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
      Text('Por ejemplo:', style: ct(12.5, w: FontWeight.w700, color: const Color(0xFF0F766E))),
      for (final (v, n) in sugerida)
        Container(
          height: 34,
          padding: const EdgeInsets.fromLTRB(7, 0, 12, 0),
          decoration: BoxDecoration(
            color: CJ.blanco, borderRadius: BorderRadius.circular(10), border: Border.all(color: CJ.borde2)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _billetito('b$v', ancho: 26),
            const SizedBox(width: 6),
            Text('$n × ${plata(v.toDouble())}', style: ct(13, w: FontWeight.w700)),
          ]),
        ),
      Text('= ${plata(baseCaja)}', style: ct(12.5, w: FontWeight.w800, color: CJ.verde)),
    ]);
  }

  Widget _campoBase() {
    final falta = baseCaja - (_dejada ?? 0);
    final malo = _dejada != null && _dejada! >= baseCaja;
    return LayoutBuilder(builder: (_, c) {
      final texto = Text.rich(
        TextSpan(children: malo
            ? [const TextSpan(text: 'Si dejaste '), TextSpan(text: plata(baseCaja), style: ct(13.5, w: FontWeight.w800, color: CJ.ambar)),
                const TextSpan(text: ' completos, toca «Sí la dejé completa».')]
            : [
                const TextSpan(text: 'Faltan '),
                TextSpan(text: plata(falta), style: ct(13.5, w: FontWeight.w800, color: CJ.ambar)),
                const TextSpan(text: ' para la base. '),
                TextSpan(text: 'No es un faltante tuyo', style: ct(13.5, w: FontWeight.w800, color: CJ.ambar)),
                const TextSpan(text: ': la app lo tiene en cuenta y le avisa al siguiente turno.'),
              ]),
        style: ct(13.5, color: const Color(0xFF78350F), h: 1.55),
      );
      final campo = SizedBox(
        width: 210,
        child: TextField(
          key: const Key('aviso_base'),
          controller: _baseCtrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: const [MontoFormatter()],
          onSubmitted: (_) => _seguir(),
          style: ct(21, w: FontWeight.w800),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: Padding(
              padding: const EdgeInsets.only(left: 14, right: 6),
              child: Text('\$', style: ct(21, w: FontWeight.w800, color: CJ.gris2)),
            ),
            prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
            hintText: '0',
            hintStyle: ct(21, w: FontWeight.w800, color: CJ.borde2),
            filled: true, fillColor: CJ.blanco,
            contentPadding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFF59E0B), width: 2)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: CJ.ambar2, width: 2)),
          ),
        ),
      );
      if (c.maxWidth < 460) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [campo, const SizedBox(height: 10), texto]);
      }
      return Row(children: [Expanded(child: texto), const SizedBox(width: 18), campo]);
    });
  }

  @override
  Widget build(BuildContext context) {
    SesionCaja? s;
    try {
      s = context.read<CajaProvider>().sesionActiva;
    } catch (_) {}
    final info = s == null
        ? 'Lo que sacas es lo que entregas.'
        : [
            if (s.empleadoNombre.isNotEmpty) 'Turno de ${primerNombre(s.empleadoNombre)}',
            'desde las ${horaCorta(s.fecha_apertura)}',
            '${s.numTransacciones} venta${s.numTransacciones == 1 ? '' : 's'}',
          ].join(' · ');
    final tam = MediaQuery.sizeOf(context);
    final ancho = tam.width >= 1000 && tam.height >= 560;
    final angosto = !ancho && tam.width < 700;
    final dejada = _dejada;

    final paso1 = _paso(
      numero: _hecho(), icono: '@caja', titulo: 'El cajón ya se abrió',
      sub: 'Se abre solo al tocar «Cerrar caja». Si no tiene cajón, ábrelo con la llave.',
      estado: _estado('↻ Abrir otra vez', key: const Key('aviso_abrir_cajon'), onTap: () => unawaited(widget.abrirCajon())),
      borde: CJ.borde2, fondo: CJ.blanco, angosto: angosto,
    );
    final paso2 = _noAlcanzo
        ? _paso(
            numero: _numero(2, const Color(0xFFF59E0B)), icono: 'alerta',
            titulo: 'No te alcanzó: escribe cuánto dejaste',
            sub: 'No tenías suficiente sencillo para dejar los ${plata(baseCaja)} completos.',
            estado: _estado(dejada == null ? 'Escríbelo' : 'Dejé ${plata(dejada)}', color: CJ.ambar,
                fondo: CJ.ambarFondo, borde: CJ.ambarBorde),
            borde: const Color(0xFFF59E0B), fondo: CJ.ambarClaro, extra: _campoBase(), angosto: angosto,
          )
        : _paso(
            numero: _numero(2, const Color(0xFF10B981)), icono: 'efectivo',
            titulo: 'Deja ${plata(baseCaja)} de base en el cajón',
            sub: 'En billetes pequeños y monedas, para que el siguiente turno tenga cambio.',
            estado: _estado('Ahora', color: CJ.blanco, fondo: CJ.verde, borde: CJ.verde),
            borde: const Color(0xFF10B981), fondo: const Color(0xFFF0FDF8), extra: _ejemplo(), angosto: angosto,
          );
    final paso3 = _paso(
      numero: _numero(3, CJ.borde), icono: 'contar', titulo: 'Saca todo lo demás y cuéntalo',
      sub: 'Billetes, monedas y abonos en efectivo: es lo que vas a entregar.',
      estado: _estado('Siguiente', color: CJ.tinta2, fondo: const Color(0xFFF0F4F2), borde: const Color(0xFFE5EEEA)),
      borde: CJ.borde, fondo: CJ.blanco, angosto: angosto,
    );

    final confirmar = Material(
      color: Colors.transparent,
      child: InkWell(
        key: const Key('aviso_check'),
        borderRadius: BorderRadius.circular(13),
        onTap: () => setState(() => _listo = !_listo),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: _noAlcanzo ? CJ.ambarClaro : (_listo ? CJ.verdeFondo : CJ.blanco),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: _noAlcanzo ? CJ.ambarBorde : (_listo ? const Color(0xFF10B981) : CJ.borde2), width: 1.5),
          ),
          child: Row(children: [
            Container(
              width: 22, height: 22,
              decoration: BoxDecoration(
                color: _listo ? (_noAlcanzo ? const Color(0xFFF59E0B) : const Color(0xFF10B981)) : CJ.blanco,
                borderRadius: BorderRadius.circular(7),
                border: _listo ? null : Border.all(color: CJ.gris2, width: 1.5),
              ),
              child: _listo ? const Icon(Icons.check_rounded, size: 16, color: CJ.blanco) : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(_noAlcanzo ? 'Dejé ${plata(dejada ?? 0)} y saqué lo demás' : 'Ya dejé la base y saqué lo demás',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: ct(14.5, w: FontWeight.w800, color: _noAlcanzo ? const Color(0xFF78350F) : CJ.oscuro)),
                GestureDetector(
                  key: const Key('aviso_no_alcanzo'),
                  onTap: () => setState(() {
                    _noAlcanzo = !_noAlcanzo;
                    _baseCtrl.clear();
                  }),
                  child: Text(_noAlcanzo ? 'Sí la dejé completa' : '¿No te alcanzó para la base?',
                      style: ct(12.5, w: FontWeight.w700, color: const Color(0xFF0E7490))
                          .copyWith(decoration: TextDecoration.underline)),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
    final botones = Row(mainAxisSize: MainAxisSize.min, children: [
      BotonBorde('Todavía no', alto: 52, borde: CJ.borde, color: CJ.tinta2, onTap: () => Navigator.pop(context)),
      const SizedBox(width: 10),
      SizedBox(
        height: 52,
        child: ElevatedButton(
          key: const Key('aviso_seguir'),
          onPressed: _puede ? _seguir : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: CJ.verde, foregroundColor: CJ.blanco, elevation: 0,
            disabledBackgroundColor: CJ.linea, disabledForegroundColor: CJ.gris2,
            padding: const EdgeInsets.symmetric(horizontal: 22),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('Contar lo que entrego', style: ct(15, w: FontWeight.w800, color: _puede ? CJ.blanco : CJ.gris2)),
            const SizedBox(width: 8),
            const Icon(Icons.arrow_forward_rounded, size: 18),
          ]),
        ),
      ),
    ]);

    final cabeza = Row(children: [
      _fichaIcono('sacar', lado: 52),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('3 cosas antes de contar', style: ct(21, w: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(info, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(13.5, color: CJ.tinta2)),
        ]),
      ),
      if (!angosto)
        Row(children: [
          for (final c in [const Color(0xFF10B981), _listo ? const Color(0xFF10B981) : CJ.menta, CJ.borde])
            Container(width: 26, height: 6, margin: const EdgeInsets.only(left: 4),
                decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(9))),
        ]),
    ]);

    final pasos = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      paso1, const SizedBox(height: 14), paso2, const SizedBox(height: 14), paso3,
    ]);

    if (!ancho) {
      return Dialog(
        backgroundColor: CJ.blanco,
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              cabeza, const SizedBox(height: 16), pasos, const SizedBox(height: 16), confirmar,
              const SizedBox(height: 12),
              Align(alignment: Alignment.centerRight, child: FittedBox(child: botones)),
            ]),
          ),
        ),
      );
    }

    final alto = (tam.height - 40).clamp(480.0, 600.0);
    Widget regla(String icono, String t, String sub) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: .14)),
            ),
            child: Row(children: [
              _fichaIcono(icono, lado: 40, fondo: Colors.white.withValues(alpha: .95)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t, style: ct(14.5, w: FontWeight.w800, color: CJ.blanco)),
                  const SizedBox(height: 2),
                  Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: ct(12.5, color: CJ.mentaClara, h: 1.4)),
                ]),
              ),
            ]),
          ),
        );
    final lineaClara = Container(height: 1, color: Colors.white.withValues(alpha: .14));
    final izquierda = Container(
      width: 330,
      decoration: const BoxDecoration(
        gradient: LinearGradient(colors: [CJ.oscuro, CJ.verde, Color(0xFF0F766E)], stops: [0, .6, 1],
            begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 96,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ANTES DE CERRAR', style: ct(11.5, w: FontWeight.w800, color: CJ.mentaClara, ls: .6)),
              const SizedBox(height: 4),
              Text('Deja la base y cuenta lo demás', style: ct(21, w: FontWeight.w800, color: CJ.blanco, h: 1.2)),
            ]),
          ),
        ),
        lineaClara,
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Column(children: [
              regla('efectivo', 'La base nunca sale', 'Siempre quedan ${plata(baseCaja)} en el cajón.'),
              const SizedBox(height: 10),
              regla('contar', 'Cuentas solo lo que entregas', 'Ya no tienes que restar la base al final.'),
              const SizedBox(height: 10),
              regla('cambio', 'El siguiente turno tiene cambio', 'Billetes pequeños y monedas.'),
              const SizedBox(height: 10),
              regla('alerta', '¿No alcanzas a dejarla?', 'Escribe cuánto dejaste. No es tu faltante.'),
            ]),
          ),
        ),
        lineaClara,
        SizedBox(
          height: 100,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: Colors.white.withValues(alpha: .2)),
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('EN EL CAJÓN QUEDA', style: ct(11, w: FontWeight.w800, color: CJ.mentaClara, ls: .5)),
                FittedBox(
                  fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                  child: Text(plata(_base), key: const Key('aviso_queda'),
                      style: ct(24, w: FontWeight.w800, color: CJ.blanco)),
                ),
                Text(_noAlcanzo ? 'de ${plata(baseCaja)} · faltan ${plata(baseCaja - (dejada ?? 0))}' : 'para el siguiente turno',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(12, color: CJ.mentaTexto)),
              ]),
            ),
          ),
        ),
      ]),
    );
    final derecha = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(height: 96, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 28), child: cabeza)),
      Container(height: 1, color: CJ.borde),
      Expanded(
        child: LayoutBuilder(builder: (_, c) => SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: c.maxHeight - 32),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [pasos]),
              ),
            )),
      ),
      Container(
        height: 100,
        padding: const EdgeInsets.symmetric(horizontal: 28),
        decoration: const BoxDecoration(color: Color(0xFFF7FDFA), border: Border(top: BorderSide(color: CJ.borde))),
        child: Row(children: [Expanded(child: confirmar), const SizedBox(width: 16), botones]),
      ),
    ]);

    return Dialog(
      backgroundColor: CJ.blanco,
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: SizedBox(
        width: 1240, height: alto,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [izquierda, Expanded(child: derecha)]),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════
// Cierre: Contar → Revisar → Listo
// ════════════════════════════════════════════════════════════════

class CorteCajaDialog extends StatefulWidget {
  /// Base que el cajero dejó en el cajón (la de siempre, o menos si no le
  /// alcanzó el sencillo). Lo que cuenta es solo lo que entrega.
  final double baseQueda;
  const CorteCajaDialog({super.key, this.baseQueda = baseCaja});

  @override
  State<CorteCajaDialog> createState() => _CorteCajaDialogState();
}

/// Billetes y monedas de Colombia: (clave, valor, es billete).
const _denominaciones = <(String, int, bool)>[
  ('b100000', 100000, true), ('b50000', 50000, true), ('b20000', 20000, true),
  ('b10000', 10000, true), ('b5000', 5000, true), ('b2000', 2000, true), ('b1000', 1000, true),
  ('m1000', 1000, false), ('m500', 500, false), ('m200', 200, false), ('m100', 100, false), ('m50', 50, false),
];

const _motivosRapidos = ['Di mal un cambio', 'Gasto sin registrar', 'Venta mal registrada', 'No sé qué pasó'];

class _CorteCajaDialogState extends State<CorteCajaDialog> {
  // Overlay de la app (no el del diálogo): el formato se dibuja ahí para
  // tomarle la foto aunque el diálogo ya se haya cerrado.
  OverlayState? _overlayApp;
  int  _paso = 1;                 // 1 contar · 2 revisar · 3 listo
  late final double _baseQueda = widget.baseQueda;
  bool _cargando = true;
  String? _errorCierre;
  ResumenCierre? _r;
  bool _verBilletes = false;
  bool _terminado = false;
  final _montoCtrl = TextEditingController();
  final _notaCtrl  = TextEditingController();
  final _notaFoco  = FocusNode();
  final Map<String, TextEditingController> _billetes = {
    for (final (k, _, _) in _denominaciones) k: TextEditingController(),
  };
  List<Map<String, dynamic>> _resumenCuentas = [];
  List<Map<String, dynamic>> _separadosDia = [];

  // Vista del recibo (paso 2): se vuelve a armar si cambia lo contado o la nota.
  String? _ticketClave;
  Future<List<int>>? _ticketFut;
  final _reciboScroll = ScrollController();

  // ── Datos del cierre ya hecho (para el paso Listo) ──
  int?    _p4SesionId;
  double? _p4MontoFinal;           // todo lo que había: lo entregado + la base
  double  _p4Base = baseCaja;
  String  _p4Obs      = '';
  dynamic _p4TipoPapel;
  ResumenCierre? _p4Resumen;
  String _p4Nit = '', _p4Dir = '', _p4Tel = '';
  int    _p4TiendaId  = 0;
  ScaffoldMessengerState? _p4Msgr;

  @override
  void initState() {
    super.initState();
    // Cierre en curso: la actualización no interrumpe ni deja instalar.
    UpdateService.marcarOcupado('cierre', true);
    _montoCtrl.addListener(_refrescar);
    _notaCtrl.addListener(_refrescar);
    WidgetsBinding.instance.addPostFrameCallback((_) => _cargar());
  }

  void _refrescar() {
    if (mounted) setState(() {});
  }

  /// Para las piezas del computador (corte_caja_pc.dart).
  void _cambiar(VoidCallback f) => setState(f);

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    final cont = context.read<CajaProvider>();
    final ok = await cont.cargarResumenCierre();
    if (!mounted) return;
    setState(() {
      _cargando = false;
      _r = cont.resumenCierre;
    });
    if (!ok) {
      cont.limpiarMensajes();
    } else {
      unawaited(_cargarResumenCuentas());
    }
  }

  Future<void> _cargarResumenCuentas() async {
    final resumen  = _r;
    final tiendaId = context.read<AuthProvider>().tiendaId;
    if (resumen == null || tiendaId <= 0) return;
    final data = await CuentaBancariaService()
        .resumen(tiendaId, sesionId: resumen.sesionId);
    if (mounted) setState(() => _resumenCuentas = data);
    // Separados del turno: salen en el recibo (igual que al imprimir).
    final fa = resumen.fechaApertura;
    final fecha = fa.length >= 10 ? fa.substring(0, 10) : DateTime.now().toString().substring(0, 10);
    try {
      final sep = await ContabilidadService()
          .getSeparadosDia(fecha, tiendaId)
          .timeout(const Duration(seconds: 8));
      if (mounted) setState(() => _separadosDia = sep);
    } catch (_) {}
  }

  @override
  void dispose() {
    UpdateService.marcarOcupado('cierre', false);
    _montoCtrl.dispose();
    _notaCtrl.dispose();
    _notaFoco.dispose();
    _reciboScroll.dispose();
    for (final c in _billetes.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Lo que el cajero contó para entregar (sin la base, que se quedó).
  double? get _contado => leerMonto(_montoCtrl.text);
  /// Todo lo que había en el cajón: lo que entrega + la base que deja.
  double get _totalCajon => (_contado ?? 0) + _baseQueda;
  double _debeEntregar(ResumenCierre r) => r.montoEsperadoCaja - _baseQueda;
  double _diferencia(ResumenCierre r) => _totalCajon - r.montoEsperadoCaja;
  bool _cuadra(ResumenCierre r) => _diferencia(r).abs() < 1;

  void _sumarBilletes() {
    var total = 0;
    for (final (k, v, _) in _denominaciones) {
      total += v * (int.tryParse(_billetes[k]!.text) ?? 0);
    }
    _montoCtrl.text = total > 0 ? MontoFormatter.formatear('$total') : '';
  }

  void _irA(int paso) => setState(() { _paso = paso; _errorCierre = null; });

  // ── Estructura ─────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cont = context.watch<CajaProvider>();
    final r = _paso == 3 ? (_p4Resumen ?? _r) : _r;
    return Dialog.fullscreen(
      backgroundColor: CJ.fondo,
      child: LayoutBuilder(builder: (context, c) {
        // Computador: cada paso en una sola pantalla, sin bajar.
        if (r != null && c.maxWidth >= 1280 && c.maxHeight >= 560) {
          final Widget cuerpo = _paso == 1
              ? _contarPc(r, c.maxWidth)
              : _paso == 2 ? _revisarPc(r, c.maxWidth) : _listoPc(r, c.maxWidth);
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
              child: _cabecera(r, true),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
                child: cuerpo,
              ),
            ),
            _barra(r, cont, true),
          ]);
        }
        final ancho = c.maxWidth >= 900;
        final Widget cuerpo;
        if (r == null) {
          cuerpo = _cargandoOError();
        } else if (_paso == 1) {
          cuerpo = _pasoContar(r, ancho);
        } else if (_paso == 2) {
          cuerpo = _pasoRevisar(r, ancho);
        } else {
          cuerpo = _pasoListo(r, ancho);
        }
        return Column(children: [
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(ancho ? 26 : 14, 20, ancho ? 26 : 14, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _cabecera(r, ancho),
                const SizedBox(height: 16),
                cuerpo,
              ]),
            ),
          ),
          if (r != null) _barra(r, cont, ancho),
        ]);
      }),
    );
  }

  Widget _cabecera(ResumenCierre? r, bool ancho) {
    final ap = r == null ? null : fechaDe(r.fechaApertura);
    final sub = [
      if (r != null && r.empleadoNombre.isNotEmpty) 'Turno de ${primerNombre(r.empleadoNombre)}',
      if (ap != null) _paso == 3 ? '${horaCorta(ap)} a ${horaCorta(DateTime.now())}' : 'abierta desde ${horaCorta(ap)}',
    ].join(' · ');
    final volver = _paso == 1
        ? () => Navigator.pop(context)
        : _paso == 2 ? () => _irA(1) : null;
    final titulo = Row(mainAxisSize: MainAxisSize.min, children: [
      if (volver != null)
        SizedBox(
          width: 40, height: 40,
          child: OutlinedButton(
            key: const Key('cierre_volver'),
            onPressed: volver,
            style: OutlinedButton.styleFrom(
              padding: EdgeInsets.zero, backgroundColor: CJ.blanco,
              side: const BorderSide(color: CJ.borde2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Icon(Icons.chevron_left_rounded, color: CJ.tinta),
          ),
        )
      else
        Container(
          width: 40, height: 40,
          decoration: const BoxDecoration(color: CJ.mentaTexto, shape: BoxShape.circle),
          child: const Icon(Icons.check_rounded, size: 22, color: CJ.verde),
        ),
      const SizedBox(width: 14),
      Flexible(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Cerrar caja', style: ct(19, w: FontWeight.w800, h: 1.1)),
          if (sub.isNotEmpty) Text(sub, style: ct(12.5, color: CJ.gris)),
        ]),
      ),
    ]);
    if (!ancho) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        titulo, const SizedBox(height: 10),
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: PasosCierre(paso: _paso)),
      ]);
    }
    return Row(children: [Expanded(child: titulo), PasosCierre(paso: _paso)]);
  }

  Widget _cargandoOError() {
    return Padding(
      padding: const EdgeInsets.only(top: 60),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 460),
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: CJ.blanco,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: CJ.borde),
          ),
          child: _cargando
              ? Column(mainAxisSize: MainAxisSize.min, children: [
                  const SizedBox(width: 28, height: 28,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: CJ.verde)),
                  const SizedBox(height: 16),
                  Text('Trayendo el resumen del turno…', style: ct(14, color: CJ.gris)),
                  const SizedBox(height: 16),
                  BotonBorde('Volver a la caja', onTap: () => Navigator.pop(context)),
                ])
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  const IconoTile(Icons.wifi_off_rounded, fondo: CJ.ambarFondo, color: CJ.ambar2, lado: 48),
                  const SizedBox(height: 14),
                  Text('No se pudo traer el resumen del turno', textAlign: TextAlign.center,
                      key: const Key('cierre_sin_resumen'),
                      style: ct(17, w: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Text('Revisa el internet y vuelve a intentar. La caja sigue abierta: no se cerró nada.',
                      textAlign: TextAlign.center, style: ct(13.5, color: CJ.gris, h: 1.45)),
                  const SizedBox(height: 18),
                  Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
                    BotonBorde('Volver a la caja', key: const Key('cierre_salir'),
                        onTap: () => Navigator.pop(context)),
                    SizedBox(
                      height: 40,
                      child: ElevatedButton.icon(
                        key: const Key('cierre_reintentar'),
                        onPressed: _cargar,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: Text('Reintentar', style: ct(13.5, w: FontWeight.w700, color: CJ.blanco)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: CJ.verde, foregroundColor: CJ.blanco, elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                  ]),
                ]),
        ),
      ),
    );
  }

  Widget _barra(ResumenCierre r, CajaProvider cont, bool ancho) {
    Widget texto(String t) => Expanded(
          child: Text(t, textAlign: ancho ? TextAlign.right : TextAlign.left,
              style: ct(ancho ? 14 : 12.5, color: CJ.mentaTexto, h: 1.35)),
        );
    final fantasma = OutlinedButton(
      onPressed: _paso == 1 ? () => Navigator.pop(context) : () => _irA(1),
      style: OutlinedButton.styleFrom(
        foregroundColor: CJ.blanco,
        minimumSize: const Size(0, 46),
        side: BorderSide(color: Colors.white.withValues(alpha: .25)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Text(_paso == 1 ? 'Cancelar' : 'Atrás', style: ct(14, w: FontWeight.w700, color: CJ.blanco)),
    );
    switch (_paso) {
      case 1:
        return BarraAbajo(children: [
          fantasma, const SizedBox(width: 14),
          texto(_contado == null
              ? 'Cuenta o escribe lo que vas a entregar para seguir.'
              : 'La caja sigue abierta hasta que confirmes en el paso 2.'),
          const SizedBox(width: 14),
          BotonMenta('Ver si cuadra', key: const Key('cierre_ver_si_cuadra'),
              icono: Icons.arrow_forward_rounded, iconoDespues: true,
              onTap: _contado == null ? null : () => _irA(2)),
        ]);
      case 2:
        final dif = _diferencia(r);
        final faltaNota = !_cuadra(r) && _notaCtrl.text.trim().isEmpty;
        return BarraAbajo(children: [
          fantasma, const SizedBox(width: 14),
          texto(faltaNota
              ? 'Como no cuadró, escribe qué pasó para poder cerrar.'
              : 'Al cerrar ya no se puede vender en este turno. La base se queda en el cajón.'),
          const SizedBox(width: 14),
          BotonMenta(
            _cuadra(r) ? 'Cerrar caja' : 'Cerrar caja con ${dif > 0 ? '+' : ''}${plata(dif)}',
            key: const Key('cierre_cerrar'),
            icono: Icons.arrow_forward_rounded, iconoDespues: true,
            cargando: cont.procesando,
            onTap: faltaNota ? null : () => _cerrar(cont),
          ),
        ]);
      default:
        return BarraAbajo(children: [
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(text: '¿Ya entregaste y copiaste? ', style: ct(14, w: FontWeight.w700, color: CJ.blanco)),
              const TextSpan(text: 'Al tocar «Listo» sale el recibo y le llega el cierre al administrador.'),
            ]), style: ct(ancho ? 14 : 12.5, color: CJ.mentaTexto)),
          ),
          const SizedBox(width: 14),
          BotonMenta('Listo, ya entregué', key: const Key('cierre_listo'),
              icono: Icons.check_rounded, onTap: _terminar),
        ]);
    }
  }

  // ── Paso 1: contar ─────────────────────────────────────────

  Widget _pasoContar(ResumenCierre r, bool ancho) {
    final izquierda = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _tarjetaContado(),
      const SizedBox(height: 14),
      _siNoSeCuenta(ancho),
      const SizedBox(height: 14),
      _ayudaBilletes(ancho),
      const SizedBox(height: 14),
      _tarjetaNota(r, opcional: true),
    ]);
    final resumen = _resumenTurno(r);
    if (!ancho) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [izquierda, const SizedBox(height: 14), resumen]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: izquierda),
      const SizedBox(width: 16),
      SizedBox(width: 400, child: resumen),
    ]);
  }

  Widget _tarjetaContado() {
    return Container(
      padding: const EdgeInsets.fromLTRB(26, 22, 26, 22),
      decoration: BoxDecoration(
        color: CJ.blanco,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: CJ.borde),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('LO QUE VAS A ENTREGAR', style: ct(13, w: FontWeight.w700, color: CJ.verde, ls: .4)),
        const SizedBox(height: 4),
        Text('¿Cuánta plata sacaste?', style: ct(24, w: FontWeight.w800, h: 1.15)),
        const SizedBox(height: 14),
        TextField(
          key: const Key('cierre_contado'),
          controller: _montoCtrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: const [MontoFormatter()],
          onSubmitted: (_) { if (_contado != null) _irA(2); },
          style: ct(40, w: FontWeight.w800, ls: -1),
          decoration: InputDecoration(
            prefixIcon: Padding(
              padding: const EdgeInsets.only(left: 22, right: 8),
              child: Text('\$', style: ct(32, w: FontWeight.w800, color: CJ.gris)),
            ),
            prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
            hintText: '0',
            hintStyle: ct(40, w: FontWeight.w800, color: CJ.borde2),
            contentPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: CJ.borde2, width: 2)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: CJ.verde, width: 2)),
          ),
        ),
        const SizedBox(height: 10),
        Text('Cuenta solo lo que sacaste: los ${plata(_baseQueda)} de base se quedan en el cajón. '
            'En el paso 2 ves si cuadra.',
            style: ct(13, color: CJ.gris)),
      ]),
    );
  }

  Widget _siNoSeCuenta(bool ancho) {
    Widget lista(String titulo, Color color, Color fondo, IconData icono, List<String> items) =>
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: ct(13.5, w: FontWeight.w800, color: color)),
            for (final t in items)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(children: [
                  Container(
                    width: 18, height: 18,
                    decoration: BoxDecoration(color: fondo, shape: BoxShape.circle),
                    child: Icon(icono, size: 12, color: color),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(t, style: ct(13, color: CJ.tinta2))),
                ]),
              ),
          ]),
        );
    final si = lista('Sí se cuenta', CJ.verde, CJ.mentaTexto, Icons.check_rounded,
        ['Los billetes y monedas que sacaste', 'Abonos pagados en efectivo']);
    final no = lista('No se cuenta', CJ.rojo, CJ.rojoFondo, Icons.close_rounded,
        ['La base que dejaste en el cajón', 'Vouchers y comprobantes', 'Tu plata personal']);
    return Container(
      decoration: BoxDecoration(
        color: CJ.blanco,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CJ.borde),
      ),
      child: ancho
          ? IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: si),
                const VerticalDivider(width: 1, color: CJ.linea),
                Expanded(child: no),
              ]),
            )
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [si, const Divider(height: 1, color: CJ.linea), no]),
    );
  }

  Widget _ayudaBilletes(bool ancho) {
    Widget columna(String titulo, bool billetes) {
      final filas = [for (final d in _denominaciones) if (d.$3 == billetes) d];
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(children: [
              Expanded(child: Text(titulo, style: ct(11.5, w: FontWeight.w700, color: CJ.gris, ls: .3))),
              SizedBox(width: 86, child: Text('CUÁNTOS', textAlign: TextAlign.center,
                  style: ct(11.5, w: FontWeight.w700, color: CJ.gris, ls: .3))),
              SizedBox(width: 96, child: Text('SUMA', textAlign: TextAlign.right,
                  style: ct(11.5, w: FontWeight.w700, color: CJ.gris, ls: .3))),
            ]),
          ),
          for (final (k, v, _) in filas)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Expanded(child: Text(plata(v.toDouble()), style: ct(14, w: FontWeight.w700))),
                SizedBox(
                  width: 86, height: 36,
                  child: TextField(
                    key: Key('cierre_den_$k'),
                    controller: _billetes[k],
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
                    onChanged: (_) => _sumarBilletes(),
                    style: ct(15, w: FontWeight.w700),
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(9),
                          borderSide: const BorderSide(color: CJ.borde2, width: 1.5)),
                      focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(9),
                          borderSide: const BorderSide(color: CJ.verde, width: 1.5)),
                    ),
                  ),
                ),
                SizedBox(
                  width: 96,
                  child: Builder(builder: (_) {
                    final c = int.tryParse(_billetes[k]!.text) ?? 0;
                    return Text(c == 0 ? '—' : plata((v * c).toDouble()),
                        textAlign: TextAlign.right, style: ct(14, w: FontWeight.w600));
                  }),
                ),
              ]),
            ),
        ]),
      );
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: CJ.blanco,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CJ.borde),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          key: const Key('cierre_billetes'),
          onTap: () => setState(() => _verBilletes = !_verBilletes),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Row(children: [
              const IconoTile(Icons.calculate_outlined, fondo: CJ.azulFondo, color: CJ.azul, lado: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Ayúdame a sumar por billetes y monedas', style: ct(14, w: FontWeight.w800)),
                  Text('Escribe cuántos hay de cada uno y la app pone el total arriba.',
                      style: ct(12.5, color: CJ.gris)),
                ]),
              ),
              Icon(_verBilletes ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: CJ.gris),
            ]),
          ),
        ),
        if (_verBilletes) ...[
          const Divider(height: 1, color: CJ.linea),
          if (ancho)
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: columna('BILLETES', true)),
                const VerticalDivider(width: 1, color: CJ.linea),
                Expanded(child: columna('MONEDAS', false)),
              ]),
            )
          else ...[
            columna('BILLETES', true),
            columna('MONEDAS', false),
          ],
        ],
      ]),
    );
  }

  void _elegirMotivo(String m) {
    var resto = _notaCtrl.text.trim();
    for (final x in _motivosRapidos) {
      if (resto == x) resto = '';
      if (resto.startsWith('$x:')) resto = resto.substring(x.length + 1).trim();
    }
    _notaCtrl.text = resto.isEmpty ? '$m: ' : '$m: $resto';
    _notaCtrl.selection = TextSelection.collapsed(offset: _notaCtrl.text.length);
    _notaFoco.requestFocus();
  }

  Widget _tarjetaNota(ResumenCierre r, {required bool opcional}) {
    final obligatoria = !opcional && !_cuadra(r);
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: BoxDecoration(
        color: CJ.blanco,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CJ.borde),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (obligatoria) ...[
          Text('¿Qué pasó con la diferencia?', style: ct(14.5, w: FontWeight.w800)),
          Text('Como no cuadró, escribe una nota. Le llega al administrador.', style: ct(12.5, color: CJ.gris)),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final m in _motivosRapidos)
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _elegirMotivo(m),
                child: Builder(builder: (_) {
                  final activo = _notaCtrl.text.startsWith(m);
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: activo ? CJ.verdeFondo : CJ.blanco,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: activo ? CJ.mentaClara : CJ.borde2),
                    ),
                    child: Text(m, style: ct(12.5, w: FontWeight.w600, color: activo ? CJ.verde : CJ.tinta2)),
                  );
                }),
              ),
          ]),
        ] else
          Text.rich(TextSpan(children: [
            const TextSpan(text: 'Nota '),
            TextSpan(text: '(opcional)', style: ct(14, color: CJ.gris)),
          ]), style: ct(14, w: FontWeight.w800)),
        const SizedBox(height: 8),
        TextField(
          key: const Key('cierre_nota'),
          controller: _notaCtrl,
          focusNode: _notaFoco,
          minLines: 2, maxLines: 4,
          style: ct(13.5, h: 1.4),
          decoration: InputDecoration(
            hintText: obligatoria
                ? 'Ej.: a un cliente le devolví \$2.000 de más a las 5 p. m.'
                : 'Ej.: un billete roto quedó aparte, se dio un vale…',
            hintStyle: ct(13.5, color: CJ.gris2),
            contentPadding: const EdgeInsets.all(12),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(
                    color: obligatoria && _notaCtrl.text.trim().isEmpty ? CJ.ambarBorde : CJ.borde2, width: 1.5)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: CJ.verde, width: 1.5)),
          ),
        ),
      ]),
    );
  }

  /// Cuántas ventas hubo por medio (una mixta cuenta en cada medio que usó).
  Map<String, int> _cuentaVentas(ResumenCierre r) {
    final n = <String, int>{'efectivo': 0, 'tarjeta': 0, 'transferencia': 0, 'bono': 0};
    double m(Map<String, dynamic> v, String k) => double.tryParse('${v['monto_$k'] ?? 0}') ?? 0;
    for (final v in r.ventasDetalle) {
      for (final k in n.keys.toList()) {
        if (m(v, k) > 0) n[k] = n[k]! + 1;
      }
    }
    return n;
  }

  /// De dónde sale lo que debe haber en efectivo (las piezas del servidor).
  List<(String, double, bool)> _piezas(ResumenCierre r) {
    final abonos = r.abonos.efectivo + r.abonos.ingresosSepEfectivo;
    final dev = r.devoluciones.netoEfectivo;
    return [
      ('Base al abrir', r.montoInicial, false),
      ('+ Ventas en efectivo', r.ventas.medioEfectivo, false),
      if (abonos > 0) ('+ Abonos de separados', abonos, false),
      if (r.abonos.creditoEfectivo > 0) ('+ Abonos de cartera', r.abonos.creditoEfectivo, false),
      if (r.abonos.ingresosManual > 0) ('+ Otros ingresos', r.abonos.ingresosManual, false),
      if (r.gastos.efectivo > 0) ('− Gastos pagados del cajón', r.gastos.efectivo, true),
      if (dev > 0) ('− Devoluciones en efectivo', dev, true),
      if (dev < 0) ('+ Cambios cobrados en efectivo', -dev, false),
      if (r.abonos.cancelacionesEfectivo > 0) ('− Separados cancelados', r.abonos.cancelacionesEfectivo, true),
    ];
  }

  Widget _resumenTurno(ResumenCierre r) {
    final n = _cuentaVentas(r);
    String cant(int c) => '$c venta${c == 1 ? '' : 's'}';
    Widget medio(String nombre, String donde, int c, double valor, Color color, Color tinte, IconData icono) =>
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
          child: Row(children: [
            IconoTile(icono, fondo: tinte, color: color, lado: 32),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(nombre, style: ct(13.5, w: FontWeight.w700)),
                Text('${cant(c)} · $donde', style: ct(12, color: CJ.gris)),
              ]),
            ),
            Text(plata(valor), style: ct(14.5, w: FontWeight.w800)),
          ]),
        );
    Widget etiqueta(String t, [String? derecha]) => Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
          child: Row(children: [
            Expanded(child: Text(t, style: ct(11.5, w: FontWeight.w700, color: CJ.gris, ls: .3))),
            if (derecha != null) Text(derecha, style: ct(11.5, w: FontWeight.w700, color: CJ.gris)),
          ]),
        );

    return SeccionCaja(
      icono: const IconoTile(Icons.receipt_long_outlined, fondo: CJ.verdeFondo, color: CJ.verde),
      titulo: 'Resumen del turno',
      subtitulo: 'Así vas a llenar el formato del día',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        etiqueta('VENTAS POR FORMA DE PAGO', cant(r.ventas.numTransacciones)),
        medio('Efectivo', 'va en el cajón', n['efectivo']!, r.ventas.medioEfectivo,
            CJ.verde2, CJ.mentaTexto, Icons.payments_outlined),
        medio('Tarjeta', 'en los vouchers', n['tarjeta']!, r.ventas.medioTarjeta,
            CJ.tarjeta, CJ.tarjetaF, Icons.credit_card_rounded),
        medio('Transferencia', 'en la cuenta', n['transferencia']!, r.ventas.medioTransferencia,
            CJ.transf, CJ.transfF, Icons.swap_horiz_rounded),
        if (r.ventas.medioBono > 0)
          medio('Bono', 'no es plata', n['bono']!, r.ventas.medioBono,
              CJ.ambar2, CJ.ambarFondo, Icons.card_giftcard_rounded),
        if (r.ventas.medioOtros > 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
            child: Row(children: [
              Expanded(child: Text('A crédito', style: ct(13.5, color: CJ.tinta2))),
              Text(plata(r.ventas.medioOtros), style: ct(13.5, w: FontWeight.w700)),
            ]),
          ),
        Container(
          margin: const EdgeInsets.fromLTRB(18, 4, 18, 0),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFC9D5D0)))),
          child: Row(children: [
            Expanded(child: Text('Total vendido', style: ct(13.5, w: FontWeight.w700))),
            Text(plata(r.ventas.total), style: ct(13.5, w: FontWeight.w800)),
          ]),
        ),
        etiqueta('EFECTIVO DEL TURNO'),
        for (final (t, v, resta) in [..._piezas(r), ('− Base que queda en el cajón', _baseQueda, true)])
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 3),
            child: Row(children: [
              Expanded(child: Text(t, style: ct(13.5, color: CJ.tinta2))),
              Text(plata(v), style: ct(13.5, w: FontWeight.w700, color: resta ? CJ.ambar : CJ.tinta)),
            ]),
          ),
        Container(
          margin: const EdgeInsets.fromLTRB(14, 10, 14, 14),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: CJ.oscuro, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('DEBES ENTREGAR', style: ct(12, w: FontWeight.w700, color: CJ.mentaClara, ls: .3)),
                Text('Tarjeta y transferencia no van en el sobre', style: ct(11.5, color: CJ.mentaTexto)),
              ]),
            ),
            Text(plata(_debeEntregar(r)), key: const Key('cierre_debe_haber'),
                style: ct(22, w: FontWeight.w800, color: CJ.blanco, ls: -.4)),
          ]),
        ),
      ]),
    );
  }

  // ── Paso 2: revisar ────────────────────────────────────────

  Widget _pasoRevisar(ResumenCierre r, bool ancho) {
    final dif = _diferencia(r);
    final cuadra = _cuadra(r);
    final falta = dif < 0;
    final (fondo, borde, color, oscuro, icono) = cuadra
        ? (CJ.verdeFondo, CJ.mentaClara, CJ.verde, CJ.oscuro, Icons.check_circle_outline_rounded)
        : falta
            ? (CJ.ambarClaro, CJ.ambarBorde, CJ.ambar, const Color(0xFF78350F), Icons.warning_amber_rounded)
            : (const Color(0xFFF0F9FF), const Color(0xFF7DD3FC), CJ.azul, const Color(0xFF0C4A6E),
                Icons.info_outline_rounded);
    final hero = Container(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borde, width: 1.5),
      ),
      child: Row(children: [
        Container(
          width: 58, height: 58,
          decoration: BoxDecoration(color: borde.withValues(alpha: .45), borderRadius: BorderRadius.circular(16)),
          child: Icon(icono, size: 30, color: color),
        ),
        const SizedBox(width: 18),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(cuadra ? 'CUADRÓ' : falta ? 'NO CUADRÓ · FALTA PLATA' : 'NO CUADRÓ · SOBRA PLATA',
                style: ct(13, w: FontWeight.w800, color: color, ls: .3)),
            FittedBox(
              fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
              child: Text(cuadra ? 'Cuadra exacto' : falta ? 'Faltan ${plata(-dif)}' : 'Sobran ${plata(dif)}',
                  key: const Key('cierre_resultado'),
                  style: ct(36, w: FontWeight.w800, color: oscuro, ls: -1, h: 1.1)),
            ),
            Text(cuadra
                ? 'Entregas justo lo que debías entregar.'
                : 'Vuelve a contar si quieres. Si sigue igual, explica qué pasó y cierra.',
                style: ct(13.5, color: color)),
          ]),
        ),
        if (!cuadra && ancho) ...[
          const SizedBox(width: 12),
          BotonBorde('Volver a contar', icono: Icons.refresh_rounded,
              color: color, borde: borde, onTap: () => _irA(1)),
        ],
      ]),
    );

    Widget cuadro(String t, String v, {Color? fondoC, Color? bordeC, Color? colorC}) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              color: fondoC ?? CJ.blanco,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: bordeC ?? CJ.borde),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: ct(13, w: FontWeight.w600, color: colorC ?? CJ.gris)),
              FittedBox(
                fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                child: Text(v, style: ct(24, w: FontWeight.w800, ls: -.4, color: colorC ?? CJ.tinta)),
              ),
            ]),
          ),
        );
    final cuadros = Row(children: [
      cuadro('Entregas', plata(_contado ?? 0)),
      const SizedBox(width: 12),
      cuadro('Debías entregar', plata(_debeEntregar(r))),
      const SizedBox(width: 12),
      cuadro('Diferencia', cuadra ? '\$0' : '${dif > 0 ? '+ ' : '− '}${plata(dif.abs())}',
          fondoC: cuadra ? null : fondo, bordeC: cuadra ? null : borde, colorC: cuadra ? null : color),
    ]);

    final origen = SeccionCaja(
      titulo: 'De dónde sale lo que debías entregar',
      pie: Row(children: [
        Expanded(child: Text('Debías entregar', style: ct(14, w: FontWeight.w700))),
        Text(plata(_debeEntregar(r)), style: ct(14, w: FontWeight.w800)),
      ]),
      child: Column(children: [
        for (final (t, v, resta) in [..._piezas(r), ('− Base que queda en el cajón', _baseQueda, true)])
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: CJ.linea))),
            child: Row(children: [
              Expanded(child: Text(t, style: ct(13.5, color: CJ.tinta2))),
              Text(plata(v), style: ct(13.5, w: FontWeight.w700, color: resta ? CJ.ambar : CJ.tinta)),
            ]),
          ),
      ]),
    );

    final error = _errorCierre == null
        ? null
        : Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF1F2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFECDD3)),
            ),
            child: Row(children: [
              const Icon(Icons.error_outline_rounded, color: Color(0xFFBE123C)),
              const SizedBox(width: 10),
              Expanded(
                child: Text('La caja NO se cerró: $_errorCierre. Revisa el internet y vuelve a tocar «Cerrar caja».',
                    key: const Key('cierre_error'),
                    style: ct(13.5, w: FontWeight.w600, color: const Color(0xFF9F1239))),
              ),
            ]),
          );

    final izquierda = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (error != null) ...[error, const SizedBox(height: 14)],
      hero,
      if (!cuadra && !ancho) ...[
        const SizedBox(height: 10),
        Align(alignment: Alignment.centerLeft,
            child: BotonBorde('Volver a contar', icono: Icons.refresh_rounded, onTap: () => _irA(1))),
      ],
      const SizedBox(height: 14),
      cuadros,
      const SizedBox(height: 14),
      if (ancho)
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: origen),
            const SizedBox(width: 16),
            Expanded(child: _tarjetaNota(r, opcional: false)),
          ]),
        )
      else ...[
        _tarjetaNota(r, opcional: false),
        const SizedBox(height: 14),
        origen,
      ],
    ]);
    if (!ancho) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [izquierda, const SizedBox(height: 14), _comprobante(r)]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: izquierda),
      const SizedBox(width: 16),
      SizedBox(width: 330, child: _comprobante(r)),
    ]);
  }

  Widget _comprobante(ResumenCierre r) {
    final dif = _diferencia(r);
    final ap = fechaDe(r.fechaApertura);
    final ahora = DateTime.now();
    final f = NumberFormat('#,##0', 'es_CO');
    String n(double v) => '${v < 0 ? '-' : ''}${f.format(v.abs().round())}';
    const mono = TextStyle(fontFamily: 'monospace', fontSize: 11.5, height: 1.5, color: CJ.tinta);
    Widget linea(String a, String b, {bool negrita = false}) => Row(children: [
          Expanded(child: Text(a, style: negrita ? mono.copyWith(fontWeight: FontWeight.w700) : mono)),
          Text(b, style: negrita ? mono.copyWith(fontWeight: FontWeight.w700) : mono),
        ]);
    Widget corte() => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Container(height: 1, color: CJ.borde2),
        );
    final nota = _notaCtrl.text.trim();
    return SeccionCaja(
      icono: const IconoTile(Icons.receipt_outlined, fondo: CJ.azulFondo, color: CJ.azul),
      titulo: 'Así sale el comprobante',
      child: Container(
        color: const Color(0xFFE9EEEC),
        padding: const EdgeInsets.all(16),
        alignment: Alignment.topCenter,
        child: Container(
          width: 250,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            color: CJ.blanco,
            boxShadow: [BoxShadow(color: CJ.oscuro.withValues(alpha: .12), blurRadius: 8, offset: const Offset(0, 2))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(r.tiendaNombre.toUpperCase(), textAlign: TextAlign.center,
                style: mono.copyWith(fontWeight: FontWeight.w700)),
            const Text('CIERRE DE CAJA', textAlign: TextAlign.center, style: mono),
            Text('${ahora.day}/${ahora.month}/${ahora.year} · ${horaCorta(ahora)}',
                textAlign: TextAlign.center, style: mono.copyWith(color: CJ.gris)),
            corte(),
            linea('Cajero', primerNombre(r.empleadoNombre)),
            if (ap != null) linea('Abrió', horaCorta(ap)),
            linea('Ventas', '${r.ventas.numTransacciones}'),
            corte(),
            for (final (t, v, resta) in _piezas(r))
              linea(t.replaceFirst(RegExp(r'^[+−] '), ''), resta ? '-${n(v)}' : n(v)),
            corte(),
            linea('Había', n(r.montoEsperadoCaja)),
            linea('Base que queda', '-${n(_baseQueda)}'),
            linea('Debía entregar', n(_debeEntregar(r))),
            linea('Entrega', n(_contado ?? 0), negrita: true),
            linea(_cuadra(r) ? 'CUADRE' : dif < 0 ? 'FALTANTE' : 'SOBRANTE', _cuadra(r) ? '0' : n(dif),
                negrita: true),
            if (nota.isNotEmpty) ...[
              corte(),
              Text('Nota: $nota', maxLines: 3, overflow: TextOverflow.ellipsis,
                  style: mono.copyWith(color: CJ.gris)),
            ],
          ]),
        ),
      ),
    );
  }

  Future<void> _cerrar(CajaProvider cont) async {
    final r = _r;
    final contado = _contado;
    if (r == null || contado == null) return;
    // Capturar datos de respaldo ANTES de cerrar
    final obs        = _notaCtrl.text.trim();
    final cfg        = context.read<ConfigProvider>();
    final tipoPapel  = cfg.tipoPapel;
    final nit        = cfg.nit;
    final dir        = cfg.direccion;
    final tel        = cfg.telefono;
    final tiendaId   = context.read<AuthProvider>().tiendaId;
    final messenger  = ScaffoldMessenger.of(context);
    setState(() => _errorCierre = null);

    // Al servidor va TODO lo que había (lo entregado + la base que queda) y
    // la base aparte: así la diferencia y los reportes de antes siguen igual.
    final total = contado + _baseQueda;
    final ok = await cont.cerrarCaja(montoFinalReal: total, observaciones: obs, baseQueda: _baseQueda);
    if (!mounted) return;
    if (!ok) {
      // Antes el error no se veía y parecía que el botón no hacía nada.
      setState(() => _errorCierre = cont.errorMsg.isNotEmpty ? cont.errorMsg : 'error de conexión');
      cont.limpiarMensajes();
      return;
    }
    // El cajón ya se abrió al empezar (para dejar la base y sacar lo demás).
    setState(() {
      _p4SesionId   = r.sesionId;
      _p4MontoFinal = total;
      _p4Base       = _baseQueda;
      _p4Obs        = obs;
      _p4TipoPapel  = tipoPapel;
      _p4Resumen    = r;
      _p4Nit        = nit;
      _p4Dir        = dir;
      _p4Tel        = tel;
      _p4TiendaId   = tiendaId;
      _p4Msgr       = messenger;
      _paso         = 3;
    });
  }

  // ── Paso 3: listo ──────────────────────────────────────────

  Widget _pasoListo(ResumenCierre r, bool ancho) {
    final contado = _p4MontoFinal ?? 0;
    final dif = contado - r.montoEsperadoCaja;
    final (estado, _, _) = estadoCierre(dif);
    final hero = Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(color: CJ.oscuro, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 52, height: 52,
          decoration: const BoxDecoration(color: CJ.menta, shape: BoxShape.circle),
          child: const Icon(Icons.check_rounded, size: 30, color: CJ.oscuro),
        ),
        const SizedBox(height: 12),
        Text('Caja cerrada', key: const Key('cierre_hecho'),
            style: ct(28, w: FontWeight.w800, color: CJ.blanco, ls: -.5, h: 1.1)),
        const SizedBox(height: 6),
        Text('Entrega lo que contaste y cierra el cajón con los ${plata(_p4Base)} de base adentro.',
            style: ct(14, color: CJ.mentaTexto, h: 1.45)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Container(key: const Key('cierre_entregar_movil'),
              child: _cuadritoOscuro('Entregas', plata(contado - _p4Base)))),
          const SizedBox(width: 8),
          Expanded(child: _cuadritoOscuro('Resultado', estado, alerta: dif.abs() >= 1)),
        ]),
      ]),
    );
    final queSigue = Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: CJ.blanco,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CJ.borde),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Al tocar «Listo, ya entregué»', style: ct(14.5, w: FontWeight.w800)),
        const SizedBox(height: 10),
        for (final (icono, t) in [
          if (_p4TipoPapel != 'pdf') (Icons.print_outlined, 'Sale el recibo del cierre por la impresora'),
          (Icons.picture_as_pdf_outlined, 'Se guarda el PDF del cierre y del formato del día'),
          (Icons.chat_outlined, 'Se envía el cierre por WhatsApp al administrador'),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              IconoTile(icono, fondo: CJ.verdeFondo, color: CJ.verde, lado: 30),
              const SizedBox(width: 10),
              Expanded(child: Text(t, style: ct(13.5, color: CJ.tinta2))),
            ]),
          ),
        const SizedBox(height: 4),
        Row(children: [
          const Icon(Icons.check_rounded, size: 16, color: Color(0xFF059669)),
          const SizedBox(width: 6),
          Expanded(child: Text('El administrador ya lo puede ver en el historial de cierres.',
              style: ct(12.5, color: CJ.gris))),
        ]),
      ]),
    );
    // El mismo constructor de Formatos Diarios y del PDF que se envía.
    final data = construirRegistroDiario(
      sesionDesdeResumen(r, montoFinal: contado, cuentasResumen: _resumenCuentas, baseQueda: _p4Base),
      observaciones: _p4Obs,
    );
    final registro = SeccionCaja(
      icono: const IconoTile(Icons.priority_high_rounded, fondo: CJ.ambarFondo, color: CJ.ambar2),
      titulo: 'Último paso: copia el registro del día',
      subtitulo: 'Pasa estos números al formato de papel, igual que siempre.',
      child: Container(
        color: const Color(0xFFE9EEEC),
        padding: const EdgeInsets.all(16),
        child: LayoutBuilder(builder: (_, c) => SizedBox(
              width: c.maxWidth,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                child: Material(elevation: 4, child: RegistroMovimientoDiario(data: data)),
              ),
            )),
      ),
    );
    if (!ancho) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        hero, const SizedBox(height: 14), queSigue, const SizedBox(height: 14), registro,
      ]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 400, child: Column(children: [hero, const SizedBox(height: 16), queSigue])),
      const SizedBox(width: 16),
      Expanded(child: registro),
    ]);
  }

  Widget _cuadritoOscuro(String t, String v, {bool alerta = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: alerta ? const Color(0x29FEF3C7) : Colors.white.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t, style: ct(11.5, color: alerta ? const Color(0xFFFDE68A) : CJ.mentaClara)),
          Text(v, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: ct(15, w: FontWeight.w700, color: CJ.blanco)),
        ]),
      );

  // Registro copiado → se cierra esta ventana y sale «Todo listo», que
  // muestra en vivo el recibo y el WhatsApp y propone cerrar sesión.
  void _terminar() {
    if (_terminado) return;
    _terminado = true;
    final montoParaFormato  = _p4MontoFinal ?? 0;
    final sesionParaFormato = _p4SesionId;
    _overlayApp = Overlay.of(context, rootOverlay: true);
    final nav  = Navigator.of(context, rootNavigator: true);
    final auth = context.read<AuthProvider>();
    Navigator.pop(context);
    if (sesionParaFormato == null) return;

    final progreso = ProgresoCierre(horaCierre: horaCorta(DateTime.now()));
    unawaited(_imprimirCierreFinalizado(
      sesionId:   sesionParaFormato,
      montoFinal: montoParaFormato,
      obs:        _p4Obs,
      tipoPapel:  _p4TipoPapel,
      fallback:   _p4Resumen,
      nit:        _p4Nit,
      dir:        _p4Dir,
      tel:        _p4Tel,
      tiendaId:   _p4TiendaId,
      messenger:  _p4Msgr,
      progreso:   progreso,
    ));
    unawaited(_mostrarTodoListo(nav, auth, progreso));
  }

  /// La ventana «Todo listo». Si el cajero toca «Cerrar sesión»: con la
  /// huella activa se bloquea (vuelve con la huella); si no, sale del todo.
  static Future<void> _mostrarTodoListo(
      NavigatorState nav, AuthProvider auth, ProgresoCierre progreso) async {
    if (!nav.mounted) return;
    final conHuella = await BiometriaService.instance.activadaPara(auth.email);
    if (!nav.mounted) return;
    final salir = await mostrarTodoListo(nav.context, progreso, conHuella: conHuella);
    if (!salir) return;
    if (conHuella) {
      await auth.bloquear();
    } else {
      await auth.logout();
    }
  }

  // Obtiene los datos finalizados del servidor (post-cierre) antes de imprimir.
  // Si falla la red, construye el historial desde el resumen pre-cierre capturado.
  // Imprime el ticket completo con buildCierreTurno (igual que la reimpresión manual).
  Future<void> _imprimirCierreFinalizado({
    required int                    sesionId,
    required double                 montoFinal,
    required String                 obs,
    required dynamic                tipoPapel,
    required ResumenCierre?         fallback,
    String                          nit       = '',
    String                          dir       = '',
    String                          tel       = '',
    int                             tiendaId  = 0,
    ScaffoldMessengerState?         messenger,
    required ProgresoCierre         progreso,
  }) async {
    // Mientras imprime, el aviso de actualización espera (no reinicia la app
    // a mitad de la impresión).
    UpdateService.marcarOcupado('cierre_impresion', true);
    try {
      SesionHistorial? sesion;

      // Intento 1: datos post-cierre del servidor. Máximo 10 s: con internet
      // lento no se queda esperando y usa lo que ya tenía.
      try {
        final detalle = await CajaService()
            .getDetalleSesion(sesionId)
            .timeout(const Duration(seconds: 10));
        if (detalle['success'] == true && detalle['data'] != null) {
          sesion = SesionHistorial.fromJson(
            detalle['data'] as Map<String, dynamic>,
          );
        }
      } catch (e) {
        debugPrint('[Cierre] Error obteniendo detalle post-cierre: $e');
      }

      // Intento 2: fallback con datos pre-cierre
      if (sesion == null && fallback != null) {
        sesion = sesionDesdeResumen(fallback,
            montoFinal: montoFinal, observaciones: obs,
            cuentasResumen: _resumenCuentas, baseQueda: _p4Base);
      }

      if (sesion == null) {
        const msg = 'No se pudo armar el cierre. Reimprímelo desde Reportes.';
        progreso.impresora.value = const PasoCierre(EstadoPaso.fallo, msg);
        progreso.whatsapp.value  = const PasoCierre(EstadoPaso.fallo, msg);
        if (!progreso.visible) _avisarCierre(messenger, msg);
        return;
      }
      final s = sesion;

      // La impresora y el WhatsApp van a la vez; la ventana «Todo listo»
      // muestra cómo va cada uno.
      // El PDF del cierre se arma una sola vez (si falla, el reintento lo arma de nuevo).
      Future<Uint8List>? pdfFut;
      Future<Uint8List> pdf() => pdfFut ??= generarBytesCierrePDF(s).catchError((Object e) {
            pdfFut = null;
            throw e;
          });

      Future<void> imprimir() async {
        progreso.impresora.value =
            const PasoCierre(EstadoPaso.enCurso, 'Mandando a la impresora…');
        final r = tipoPapel == 'pdf'
            ? const PasoCierre(EstadoPaso.omitido, 'Esta tienda no usa recibo de papel')
            : await _imprimirTicketCierre(s,
                tipoPapel: tipoPapel, nit: nit, dir: dir, tel: tel,
                tiendaId: tiendaId);
        progreso.impresora.value = r;
        if (r.estado == EstadoPaso.fallo && !progreso.visible) {
          _avisarCierre(messenger, r.texto, reintentar: () => unawaited(imprimir()));
        }
      }

      Future<void> enviar() async {
        progreso.whatsapp.value =
            const PasoCierre(EstadoPaso.enCurso, 'Enviando el PDF del cierre…');
        final r = await _enviarCierreWhatsApp(s, pdf);
        progreso.whatsapp.value = r;
        if (r.estado == EstadoPaso.fallo && !progreso.visible) {
          _avisarCierre(messenger, r.texto, reintentar: () => unawaited(enviar()));
        }
      }

      progreso.reintentarImpresora = () => unawaited(imprimir());
      progreso.reintentarWhatsApp  = () => unawaited(enviar());

      unawaited(_guardarFormatoPdf(s, sesionId));
      unawaited(_guardarPdfCierre(s, pdf));
      await Future.wait([imprimir(), enviar()]);
    } finally {
      UpdateService.marcarOcupado('cierre_impresion', false);
    }
  }

  // Imprime el ticket del cierre (computador o navegador) y dice cómo le fue.
  Future<PasoCierre> _imprimirTicketCierre(
    SesionHistorial sesion, {
    required dynamic tipoPapel,
    required String nit,
    required String dir,
    required String tel,
    required int tiendaId,
  }) async {
    String? error;
    try {
      final usaWindows = !kIsWeb && await WindowsPrinterService.hasSavedPrinter();
      final usaUsb = !usaWindows && ThermalPrinterService.isWebUsbSupported;
      if (!usaWindows && !usaUsb) {
        return const PasoCierre(EstadoPaso.omitido,
            'No hay impresora configurada en este equipo');
      }

      // Separados del turno (misma fecha de apertura)
      final fechaSep = sesion.fechaApertura.length >= 10
          ? sesion.fechaApertura.substring(0, 10)
          : DateTime.now().toString().substring(0, 10);
      List<Map<String, dynamic>> separadosDia = [];
      if (tiendaId > 0) {
        try {
          separadosDia = await ContabilidadService()
              .getSeparadosDia(fechaSep, tiendaId)
              .timeout(const Duration(seconds: 8));
        } catch (_) {}
      }

      final bytes = await _bytesCierre(sesion,
          tipoPapel: tipoPapel, nit: nit, dir: dir, tel: tel, separadosDia: separadosDia);

      if (usaWindows) {
        final ok = await WindowsPrinterService.printRaw(bytes);
        if (!ok) {
          error = 'La impresora no respondió. Revisa que esté prendida y con papel.';
        }
      } else {
        final dev = await ThermalPrinterService.getOrRequestDevice();
        if (dev == null) {
          error = 'No se encontró la impresora. Revisa el cable USB.';
        } else {
          await ThermalPrinterService.printBytes(dev, bytes);
        }
      }
    } catch (e) {
      debugPrint('[Cierre] Error en impresión térmica: $e');
      error = 'No se pudo imprimir el cierre: $e';
    }

    if (error != null) return PasoCierre(EstadoPaso.fallo, error);
    return const PasoCierre(EstadoPaso.listo, 'Se mandó a la impresora');
  }

  String _nombrePdfCierre(SesionHistorial s) {
    final fecha = s.fechaCierre.length >= 10
        ? s.fechaCierre.substring(0, 10)
        : s.fechaApertura.length >= 10
            ? s.fechaApertura.substring(0, 10)
            : DateTime.now().toIso8601String().substring(0, 10);
    return 'CIERRE_${s.id}_${fecha}_${s.tiendaNombre.replaceAll(' ', '_')}';
  }

  /// Guarda el PDF del cierre en el equipo (Documentos).
  Future<void> _guardarPdfCierre(
      SesionHistorial s, Future<Uint8List> Function() pdf) async {
    try {
      final bytes = await pdf();
      await DocumentoService.instance.guardarCierre(
          bytes: bytes,
          referencia: _nombrePdfCierre(s).replaceFirst('CIERRE_', 'cierre_'));
    } catch (e) {
      debugPrint('[Cierre] No se guardó el PDF: $e');
    }
  }

  /// Manda el PDF del cierre por WhatsApp y dice a cuántos les llegó.
  Future<PasoCierre> _enviarCierreWhatsApp(
      SesionHistorial s, Future<Uint8List> Function() pdf) async {
    try {
      final bytes = await pdf();
      final res = await CajaService()
          .enviarPdfWhatsApp(s.id, bytes, '${_nombrePdfCierre(s)}.pdf');
      final data = res['data'] is Map ? res['data'] as Map : null;
      final enviados = (data?['enviados'] as num?)?.toInt() ?? 0;
      final errores = (data?['errores'] as List?)?.map((e) => '$e').toList() ?? const [];
      if (res['success'] == true && enviados > 0) {
        return PasoCierre(EstadoPaso.listo,
            'Enviado a $enviados persona${enviados == 1 ? '' : 's'}');
      }
      if (res['success'] == true) {
        return PasoCierre(EstadoPaso.fallo,
            errores.isNotEmpty
                ? 'No se envió: ${errores.first}'
                : 'No hay números para avisar. Revísalos en Configuración.');
      }
      return PasoCierre(EstadoPaso.fallo,
          'No se envió: ${res['error'] ?? 'revisa el internet'}');
    } catch (e) {
      debugPrint('[Cierre] Error en PDF/WhatsApp: $e');
      return const PasoCierre(EstadoPaso.fallo,
          'No se pudo armar el PDF del cierre. Reintenta.');
    }
  }

  /// Los bytes del recibo del cierre. Los usan la impresora y la vista previa
  /// del paso 2, así lo que se ve en pantalla es lo mismo que sale.
  Future<List<int>> _bytesCierre(
    SesionHistorial sesion, {
    required dynamic tipoPapel,
    required String nit,
    required String dir,
    required String tel,
    required List<Map<String, dynamic>> separadosDia,
  }) {
    final ventasNorm = _normalizarVentas(sesion.ventasDetalle);
    return ThermalPrinterService.buildCierreTurno(
      sesion:         _toSesionCaja(sesion),
      empresaNombre:  sesion.tiendaNombre,
      metodosPago:    _metodosPagoDesdeHistorial(sesion),
      totalGastos:    sesion.gastosTotal,
      nit: nit, direccion: dir, telefono: tel,
      paperSize:      tipoPapel == '58mm' ? PaperSize.mm58 : PaperSize.mm80,
      resumenCuentas: _resumenCuentas,
      gastosSesion:   sesion.gastosDetalle,
      ventasDia:      ventasNorm,
      abonosDia:      sesion.abonosDetalle,
      devolucionesDia: sesion.devolucionesDetalle,
      separadosDia:   separadosDia,
      topProductos:   _calcTopProductos(ventasNorm),
    );
  }

  /// El recibo como saldría si se cierra ahora con lo contado y la nota.
  Future<List<int>> _armarTicket(ResumenCierre r) {
    final cfg = context.read<ConfigProvider>();
    final sesion = sesionDesdeResumen(r,
        montoFinal: _totalCajon,
        observaciones: _notaCtrl.text.trim(),
        cuentasResumen: _resumenCuentas,
        baseQueda: _baseQueda);
    return _bytesCierre(sesion,
        tipoPapel: cfg.tipoPapel, nit: cfg.nit, dir: cfg.direccion, tel: cfg.telefono,
        separadosDia: _separadosDia);
  }

  void _avisarCierre(ScaffoldMessengerState? messenger, String msg,
      {VoidCallback? reintentar}) {
    messenger?.showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: const Color(0xFFBE123C),
      behavior: SnackBarBehavior.floating,
      duration: Duration(seconds: reintentar != null ? 20 : 6),
      action: reintentar == null
          ? null
          : SnackBarAction(
              label: 'Reintentar',
              textColor: Colors.white,
              onPressed: reintentar),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ));
  }

  // Construye un SesionCaja provisional a partir de SesionHistorial para buildCierreTurno.
  static SesionCaja _toSesionCaja(SesionHistorial h) {
    DateTime apertura;
    DateTime? cierre;
    try { apertura = DateTime.parse(h.fechaApertura).toLocal(); } catch (_) { apertura = DateTime.now(); }
    try { cierre = h.fechaCierre.isNotEmpty ? DateTime.parse(h.fechaCierre).toLocal() : null; } catch (_) {}
    return SesionCaja(
      id:                  h.id,
      estado:              h.estado,
      saldo_inicial:       h.saldoInicial,
      saldo_final:         h.montoFinalReal,
      fecha_apertura:      apertura,
      fecha_cierre:        cierre,
      ventasTotal:         h.ventasTotal,
      ventasEfectivo:      h.ventasEfectivo,
      ventasTarjeta:       h.ventasTarjeta,
      ventasTransferencia: h.ventasTransferencia,
      ventasMixtoEfectivo: h.ventasMixtoEfectivo,
      ventasBono:          h.ventasBono,
      numTransacciones:    h.numTransacciones,
      gastosTotal:         h.gastosTotal,
      montoEsperado:       h.montoFinalSistema,
      tiendaNombre:        h.tiendaNombre,
      empleadoNombre:      h.empleadoNombre,
      abonosTotal:         h.abonosTotal,
      abonosEfectivo:      h.abonosEfectivo,
      abonosTarjeta:       h.abonosTarjeta,
      abonosTransferencia: h.abonosTransferencia,
      numAbonos:           h.numAbonos,
      cambiosCobrarEf:     h.cambiosCobrarEf,
      cambiosCobrarTar:    h.cambiosCobrarTar,
      cambiosDevTar:       h.cambiosDevTar,
      cambiosCobrarTra:    h.cambiosCobrarTra,
      cambiosDevTra:       h.cambiosDevTra,
      observaciones:       h.observaciones,
      baseQueda:           h.baseQueda,
    );
  }

  // Construye el mapa de métodos de pago para buildCierreTurno.
  static Map<String, double> _metodosPagoDesdeHistorial(SesionHistorial h) {
    final m = <String, double>{};
    // Por medio real (las mixtas repartidas), igual que el resto del cierre.
    if (h.medioEfectivo      > 0) m['efectivo']      = h.medioEfectivo;
    if (h.medioTarjeta       > 0) m['tarjeta']       = h.medioTarjeta;
    if (h.medioTransferencia > 0) m['transferencia'] = h.medioTransferencia;
    if (h.medioBono          > 0) m['bono']          = h.medioBono;
    if (h.medioOtros         > 0) m['credito']       = h.medioOtros;
    return m;
  }

  // Calcula top 5 productos desde la lista de ventas normalizadas.
  static List<TopProducto> _calcTopProductos(
      List<Map<String, dynamic>> ventas) {
    final acum = <String, Map<String, dynamic>>{};
    for (final v in ventas) {
      if ((v['estado']?.toString() ?? '') == 'anulada') continue;
      for (final d in (v['detalles'] as List? ?? [])) {
        if (d is! Map) continue;
        final nombre   = d['producto_nombre']?.toString() ?? '';
        final cantidad = (d['cantidad'] as num?)?.toDouble() ?? 0.0;
        final subtotal = (d['subtotal']  as num?)?.toDouble() ?? 0.0;
        if (nombre.isEmpty) continue;
        acum.update(nombre, (e) => {
          'nombre':   nombre,
          'cantidad': (e['cantidad'] as double) + cantidad,
          'subtotal': (e['subtotal'] as double) + subtotal,
        }, ifAbsent: () => {'nombre': nombre, 'cantidad': cantidad, 'subtotal': subtotal});
      }
    }
    final lista = acum.values.toList()
      ..sort((a, b) =>
          (b['subtotal'] as double).compareTo(a['subtotal'] as double));
    return lista.take(5).map((e) => TopProducto(
      producto:      e['nombre'] as String,
      categoria:     '',
      totalVendido:  e['cantidad'] as double,
      totalIngresos: e['subtotal'] as double,
    )).toList();
  }

  // Normaliza ventas_detalle del historial al formato esperado por buildCierreTurno.
  // El SesionCajaSerializer usa 'productos'/'producto' mientras buildCierreTurno
  // espera 'detalles'/'producto_nombre' (igual que VentaSerializer).
  static List<Map<String, dynamic>> _normalizarVentas(
      List<Map<String, dynamic>> raw) {
    return raw.map((v) {
      final prods = (v['productos'] as List?) ??
          (v['detalles'] as List?) ?? [];
      final detalles = prods.map((p) => <String, dynamic>{
        'producto_nombre': p['producto_nombre'] ?? p['producto'] ?? '',
        'cantidad':        p['cantidad'],
        'subtotal':        p['subtotal'],
      }).toList();
      return <String, dynamic>{
        ...v,
        'estado':   v['estado']  ?? 'completada',
        'detalles': detalles,
      };
    }).toList();
  }

  /// El mismo formato de Formatos Diarios, dibujado fuera de la pantalla y
  /// pasado a PDF como imagen. Al cerrar caja el diálogo ya se cerró, por eso
  /// se usa el overlay de la app guardado antes de cerrarlo; el PDF dibujado
  /// a mano (generarFormatoDiarioPdf) queda solo si no hay dónde dibujarlo.
  Future<List<int>> _capturarRegistroComoPdf(RegistroMovimientoData data) =>
      formatoDiarioComoPdf(data,
          overlay: mounted ? Overlay.of(context, rootOverlay: true) : _overlayApp);

  // Genera, guarda y envia el Registro de Movimiento Diario del turno.
  //
  // Usa el MISMO constructor que la pantalla de Formatos Diarios
  // (construirRegistroDiario), por lo que el PDF que sale al cerrar caja
  // es identico al que se envia manualmente desde alli.
  Future<void> _guardarFormatoPdf(SesionHistorial full, int sesionId) async {
    try {
      final data = construirRegistroDiario(
        full,
        observaciones: _p4Obs.isNotEmpty ? _p4Obs : null,
      );

      final bytes = await _capturarRegistroComoPdf(data);

      final d = data.fecha;
      final ts = '${d.year}${d.month.toString().padLeft(2, '0')}'
          '${d.day.toString().padLeft(2, '0')}';

      await DocumentoService.instance
          .guardarFormato(bytes: bytes, referencia: '${sesionId}_$ts');

      final filename =
          'REGISTRO_${sesionId}_${ts}_${data.almacen.replaceAll(' ', '_')}.pdf';
      CajaService().enviarFormatoDiarioWhatsApp(
        sesionId,
        Uint8List.fromList(bytes),
        filename,
      ).then((res) {
        final ok = res['success'] == true;
        debugPrint('FormatoDiarioWA: ${ok ? "enviado" : res['error']}');
      });
    } catch (e) {
      debugPrint('FormatoPdf: error al guardar: $e');
    }
  }
}

Future<void> _kickCajonCierre() async {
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
