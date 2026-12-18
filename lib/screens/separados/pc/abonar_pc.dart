// lib/screens/separados/pc/abonar_pc.dart
//
// Abonar a un separado en el computador: una ventana en el centro.
// Izquierda: el separado, cómo queda con este abono, cómo ha pagado y la
// fecha límite (con «Dar más días»). Derecha: cómo paga, cuánto, el cambio,
// el recibo y el botón «Abonar $X».

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../models/cuenta_bancaria.dart';
import '../../../models/pago_abono.dart';
import '../../../models/separado.dart';
import '../../../providers/cliente_provider.dart';
import '../../../providers/config_provider.dart';
import '../../../widgets/tablero_pc.dart';
import '../../clientes/pc/comun_clientes_pc.dart' show AvatarCliente, colorDeNombre, inicialesDe;
import '../../clientes/widgets/recibo_abono.dart';

enum ReciboAbono { no, cliente, ambos }

typedef GuardarAbono = Future<bool> Function(double monto, String metodo, int? cuentaId, List<PagoAbono>? pagos);

class AbonarPc extends StatefulWidget {
  final Separado separado;
  final VoidCallback? onAbonado;
  final DateTime? hoy;

  // Para pruebas (sin servidor ni impresora).
  final GuardarAbono? guardar;
  final List<CuentaBancaria>? cuentas;
  final Future<Separado?> Function(DateTime fecha)? cambiarFecha;
  final Future<void> Function(double monto, String metodo)? imprimir;
  final Future<void> Function()? abrirCajon;

  const AbonarPc({
    super.key,
    required this.separado,
    this.onAbonado,
    this.hoy,
    this.guardar,
    this.cuentas,
    this.cambiarFecha,
    this.imprimir,
    this.abrirCajon,
  });

  /// El recibo que se eligió la última vez (se recuerda mientras la app está abierta).
  static ReciboAbono ultimoRecibo = ReciboAbono.cliente;

  static Future<void> mostrar(BuildContext context, {required Separado separado, VoidCallback? onAbonado}) =>
      showDialog<void>(
        context: context,
        barrierColor: const Color(0x73062A1E),
        builder: (_) => AbonarPc(separado: separado, onAbonado: onAbonado),
      );

  @override
  State<AbonarPc> createState() => _AbonarPcState();
}

const _metodos = <(String, String, String, String, Color)>[
  ('efectivo', 'Efectivo', 'al cajón', 'cierre_efectivo', TPc.fondo),
  ('transferencia', 'Transferencia', 'a una cuenta', 'cierre_transferencia', TPc.tealFondo),
  ('tarjeta', 'Tarjeta', 'datáfono', 'cierre_tarjeta', TPc.azulFondo),
  ('varios', 'Varios', '2 o más', 'cierre_moneda', TPc.ambarSuave),
];

(String, String, String, String, Color) _metodo(String k) => _metodos.firstWhere((m) => m.$1 == k);

double _numero(String t) => double.tryParse(t.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

/// Escribe los miles con punto mientras se teclea: 50000 → 50.000.
class MilesFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue viejo, TextEditingValue nuevo) {
    var d = nuevo.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.isEmpty) return TextEditingValue.empty;
    if (d.length > 9) d = d.substring(0, 9);
    final t = pesosT(int.parse(d)).substring(1);
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

String _miles(double v) => v <= 0 ? '' : pesosT(v).substring(1);

class _Linea {
  String metodo;
  int? cuentaId;
  final TextEditingController ctrl;
  _Linea(this.metodo, double monto, this.cuentaId) : ctrl = TextEditingController(text: _miles(monto));
  double get monto => _numero(ctrl.text);
}

class _AbonarPcState extends State<AbonarPc> {
  late Separado _sep = widget.separado;
  String _met = 'efectivo';
  int? _cuenta;
  final _monto = TextEditingController();
  final _recibido = TextEditingController();
  final _lineas = <_Linea>[];
  ReciboAbono _recibo = AbonarPc.ultimoRecibo;
  bool _guardando = false;
  List<CuentaBancaria> _todas = const [];
  bool _cambiandoFecha = false;

  // Lo que quedó registrado (vista «Abono registrado»).
  double? _abonado;
  double _cambioFinal = 0;
  String _metodoFinal = '';
  /// Método para el recibo («efectivo», o «Efectivo + Nequi» si fueron varios).
  String _metodoReciboFinal = 'efectivo';

  DateTime get _hoy => widget.hoy ?? DateTime.now();
  double get _saldo => _sep.saldoPendiente;
  bool get _varios => _met == 'varios';

  @override
  void dispose() {
    _monto.dispose();
    _recibido.dispose();
    for (final l in _lineas) {
      l.ctrl.dispose();
    }
    super.dispose();
  }

  // ── Cuentas ────────────────────────────────────────────
  List<CuentaBancaria> _cuentasDe(String metodo) {
    if (metodo == 'efectivo' || metodo == 'varios') return const [];
    return _todas
        .where((c) => c.activo && (metodo == 'tarjeta' ? c.tipo == 'tarjeta' : c.tipo != 'tarjeta'))
        .toList();
  }

  int? _cuentaPorDefecto(List<CuentaBancaria> cs) => cs.length == 1 ? cs.first.id : null;

  // ── Cuentas del abono ──────────────────────────────────
  double get _montoSimple => _numero(_monto.text);
  double get _totalVarios => _lineas.fold(0.0, (t, l) => t + l.monto);
  double get _efectivoVarios => _lineas.where((l) => l.metodo == 'efectivo').fold(0.0, (t, l) => t + l.monto);

  /// Lo que entra al separado con este abono (nunca más de lo que debe).
  double get _abono => math.min(_varios ? _totalVarios : _montoSimple, _saldo);

  double get _cambio {
    if (_varios) return math.max(0, _totalVarios - _saldo);
    if (_met != 'efectivo') return 0;
    final r = _numero(_recibido.text);
    return r > _montoSimple && _montoSimple > 0 ? r - _montoSimple : 0;
  }

  String? get _problema {
    if (_varios) {
      if (_totalVarios <= 0) return null;
      if (_totalVarios - _saldo > _efectivoVarios + .001) {
        return 'Solo el efectivo puede pasarse de lo que debe (eso es el cambio).';
      }
      for (final l in _lineas) {
        if (l.metodo != 'efectivo' && l.cuentaId == null && _cuentasDe(l.metodo).isNotEmpty) {
          return 'Elige a qué cuenta entró la ${_metodo(l.metodo).$2.toLowerCase()}.';
        }
      }
      return null;
    }
    if (_montoSimple > _saldo + .001) return 'Solo debe ${pesosT(_saldo)}: no puede abonar más.';
    if (_met != 'efectivo' && _cuenta == null && _cuentasDe(_met).isNotEmpty && _montoSimple > 0) {
      return 'Elige a qué cuenta entró.';
    }
    final r = _numero(_recibido.text);
    if (_met == 'efectivo' && r > 0 && r < _montoSimple) return 'Te pasó menos de lo que abona.';
    return null;
  }

  bool get _puede => !_guardando && _abono > 0 && _problema == null;

  // ── Acciones ───────────────────────────────────────────
  void _elegirMetodo(String m) {
    if (m == _met) return;
    setState(() {
      if (m == 'varios') {
        for (final l in _lineas) {
          l.ctrl.dispose();
        }
        _lineas.clear();
        final primero = _met == 'varios' ? 'efectivo' : _met;
        final ya = _montoSimple > 0 ? math.min(_montoSimple, _saldo) : 0.0;
        final segundo = primero == 'efectivo' ? 'transferencia' : 'efectivo';
        _lineas.add(_Linea(primero, ya, primero == 'efectivo' ? null : (_cuenta ?? _cuentaPorDefecto(_cuentasDe(primero)))));
        _lineas.add(_Linea(segundo, math.max(0, _saldo - ya), _cuentaPorDefecto(_cuentasDe(segundo))));
      } else {
        if (_varios && _monto.text.isEmpty && _totalVarios > 0) _monto.text = _miles(math.min(_totalVarios, _saldo));
        _cuenta = _cuentaPorDefecto(_cuentasDe(m));
      }
      _met = m;
    });
  }

  void _ponerMonto(double v) => setState(() => _monto.text = _miles(v));

  void _agregarLinea() {
    final usados = _lineas.map((l) => l.metodo).toSet();
    final libre = ['efectivo', 'transferencia', 'tarjeta'].firstWhere((m) => !usados.contains(m), orElse: () => 'efectivo');
    setState(() => _lineas.add(_Linea(libre, math.max(0, _saldo - _totalVarios), _cuentaPorDefecto(_cuentasDe(libre)))));
  }

  void _quitarLinea(int i) => setState(() => _lineas.removeAt(i).ctrl.dispose());

  /// Le quita el cambio a las líneas de efectivo para que lo enviado sume
  /// exactamente lo abonado.
  List<PagoAbono> _pagosVarios() {
    var resta = _cambio;
    final out = <PagoAbono>[];
    for (final l in _lineas) {
      var m = l.monto;
      if (m <= 0) continue;
      if (l.metodo == 'efectivo' && resta > 0) {
        final quita = math.min(m, resta);
        resta -= quita;
        m -= quita;
      }
      if (m > 0) out.add(PagoAbono(metodoPago: l.metodo, monto: m, cuentaId: l.metodo == 'efectivo' ? null : l.cuentaId));
    }
    return out;
  }

  Future<void> _abonar() async {
    if (!_puede) return;
    final monto = _abono;
    final cambio = _cambio;
    final pagos = _varios ? _pagosVarios() : null;
    final metodo = _varios ? (pagos!.isEmpty ? 'efectivo' : pagos.first.metodoPago) : _met;
    final metodoRecibo = _varios ? pagos!.map((p) => _metodo(p.metodoPago).$2).toSet().join(' + ') : _met;
    final hayEfectivo = _varios ? _efectivoVarios > 0 : _met == 'efectivo';
    final cuenta = _varios ? null : _cuenta;
    setState(() => _guardando = true);
    final prov = widget.guardar == null ? context.read<ClienteProvider>() : null;
    final ok = widget.guardar != null
        ? await widget.guardar!(monto, metodo, cuenta, pagos)
        : await prov!.abonarSeparado(_sep.id, monto, metodo, cuentaDestinoId: cuenta, pagos: pagos);
    if (!mounted) return;
    if (!ok) {
      setState(() => _guardando = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(prov?.error ?? 'No se pudo registrar el abono'),
        backgroundColor: TPc.rojo,
      ));
      return;
    }
    AbonarPc.ultimoRecibo = _recibo;
    if (hayEfectivo) unawaited((widget.abrirCajon ?? abrirCajonAbono)());
    setState(() {
      _guardando = false;
      _abonado = monto;
      _cambioFinal = cambio;
      _metodoFinal = _varios ? 'con $metodoRecibo'.toLowerCase() : 'en ${_metodo(_met).$2.toLowerCase()}';
      _metodoReciboFinal = metodoRecibo;
    });
    final copias = switch (_recibo) {
      ReciboAbono.no => const <String>[],
      ReciboAbono.cliente => const ['cliente'],
      ReciboAbono.ambos => const ['cliente', 'comercio'],
    };
    if (copias.isNotEmpty) await _imprimir(monto, metodoRecibo, copias);
  }

  /// [copias]: 'cliente' y/o 'comercio' (la del comercio lleva la firma).
  Future<void> _imprimir(double monto, String metodo, List<String> copias) async {
    try {
      final f = widget.imprimir;
      if (f != null) {
        for (final _ in copias) {
          await f(monto, metodo);
        }
        return;
      }
      await imprimirReciboAbono(context, _sep, monto, metodo, copias: copias);
    } catch (_) {}
  }

  Future<void> _darMasDias() async {
    final lim = _fechaLimite;
    final base = lim == null || lim.isBefore(soloDia(_hoy)) ? soloDia(_hoy) : lim;
    final elegida = await showDatePicker(
      context: context,
      initialDate: base.add(const Duration(days: 15)),
      firstDate: soloDia(_hoy),
      lastDate: soloDia(_hoy).add(const Duration(days: 120)),
      helpText: 'NUEVA FECHA LÍMITE',
      confirmText: 'Guardar',
      cancelText: 'Cancelar',
    );
    if (elegida == null || !mounted) return;
    setState(() => _cambiandoFecha = true);
    final prov = widget.cambiarFecha == null ? context.read<ClienteProvider>() : null;
    final nuevo = widget.cambiarFecha != null ? await widget.cambiarFecha!(elegida) : await prov!.cambiarFechaLimite(_sep.id, elegida);
    if (!mounted) return;
    setState(() {
      _cambiandoFecha = false;
      if (nuevo != null) _sep = nuevo;
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(nuevo != null
          ? 'Listo: ahora tiene hasta el ${elegida.day} de ${mesesPcT[elegida.month - 1]}'
          : (prov?.error ?? 'No se pudo cambiar la fecha')),
      backgroundColor: nuevo != null ? TPc.verde : TPc.rojo,
    ));
  }

  DateTime? get _fechaLimite {
    final f = _sep.fechaLimite;
    if (f == null || f.isEmpty) return null;
    final d = DateTime.tryParse(f);
    return d == null ? null : soloDia(d);
  }

  // ── Construcción ───────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    _todas = widget.cuentas ?? context.watch<ConfigProvider>().cuentas;
    final alto = math.min(636.0, MediaQuery.of(context).size.height - 48);
    if (_abonado != null) return _vistaListo();
    return Dialog(
      key: const Key('abonar_pc'),
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 980,
        height: alto,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _lado(),
          Expanded(
            child: Column(children: [
              _cabeza(),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _seccion('sep_billetera', TPc.fondo, '¿Cómo paga?', 'toca una'),
                    const SizedBox(height: 10),
                    _tarjetasMetodo(),
                    const SizedBox(height: 18),
                    if (_varios) ..._cuerpoVarios() else ..._cuerpoSimple(),
                    if (_problema != null) ...[
                      const SizedBox(height: 12),
                      Row(key: const Key('ab_problema'), children: [
                        const Icon(Icons.error_outline_rounded, size: 16, color: TPc.rojo),
                        const SizedBox(width: 6),
                        Expanded(child: Text(_problema!, style: fT(12.5, FontWeight.w700, TPc.rojo))),
                      ]),
                    ],
                  ]),
                ),
              ),
              _pie(),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _cabeza() => Container(
        padding: const EdgeInsets.fromLTRB(22, 16, 16, 14),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: TPc.filaSuave))),
        child: Row(children: [
          const IconoPropio('sep_abono', tam: 38, fondo: TPc.fondo, radio: 11),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Abonar al separado', style: fT(18, FontWeight.w800, TPc.tinta)),
              Text('¿Cuánto deja y cómo paga?', style: fT(11.5, FontWeight.w500, TPc.tintaTenue)),
            ]),
          ),
          IconButton(
            key: const Key('ab_cerrar'),
            tooltip: 'Cerrar',
            onPressed: () => Navigator.of(context).pop(),
            style: IconButton.styleFrom(backgroundColor: TPc.suave),
            icon: const Icon(Icons.close_rounded, color: TPc.tintaTenue, size: 20),
          ),
        ]),
      );

  Widget _seccion(String icono, Color fondo, String titulo, String nota) => Row(children: [
        IconoPropio(icono, tam: 28, fondo: fondo, radio: 8),
        const SizedBox(width: 10),
        Text(titulo, style: fT(14, FontWeight.w800, TPc.tinta)),
        const SizedBox(width: 8),
        Flexible(child: Text(nota, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(12, FontWeight.w500, TPc.tintaTenue))),
      ]);

  Widget _tarjetasMetodo() => Row(children: [
        for (final (i, m) in _metodos.indexed) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(child: _tarjetaMetodo(m)),
        ],
      ]);

  Widget _tarjetaMetodo((String, String, String, String, Color) m) {
    final on = _met == m.$1;
    return Material(
      key: Key('ab_metodo_${m.$1}'),
      color: on ? TPc.fondo : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(color: on ? TPc.verde : TPc.borde, width: on ? 2 : 1.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () => _elegirMetodo(m.$1),
        child: Stack(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              IconoPropio(m.$4, tam: 34, fondo: m.$5, radio: 10),
              const SizedBox(height: 8),
              Text(m.$2, maxLines: 1, style: fT(14, FontWeight.w800, TPc.tinta)),
              const SizedBox(height: 2),
              Text(m.$3, maxLines: 1, style: fT(11.5, FontWeight.w500, TPc.tintaTenue)),
            ]),
          ),
          if (on)
            Positioned(
              right: 10,
              top: 10,
              child: Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(color: TPc.verde, shape: BoxShape.circle),
                child: const Icon(Icons.check_rounded, size: 14, color: Colors.white),
              ),
            ),
        ]),
      ),
    );
  }

  List<Widget> _cuerpoSimple() {
    final mitad = (_saldo / 2 / 1000).round() * 1000.0;
    final rapidos = <(String, String, double)>[
      ('todo', 'Todo · ${pesosT(_saldo)}', _saldo),
      if (_saldo >= 4000 && mitad < _saldo) ('mitad', 'La mitad · ${pesosT(mitad)}', mitad),
      for (final v in const [20000.0, 50000.0])
        if (v < _saldo && v != mitad) ('${v.round()}', pesosT(v), v),
    ];
    return [
      _seccion('sep_monedas', TPc.ambarFondo, '¿Cuánto abona?', 'le faltan ${pesosT(_saldo)}'),
      const SizedBox(height: 10),
      _campoGrande(),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          const IconoPropio('sep_rayo', tam: 22, fondo: TPc.ambarFondo, radio: 7, sombra: false),
          const SizedBox(width: 6),
          Text('Rápido', style: fT(12, FontWeight.w700, TPc.tintaSuave)),
          const SizedBox(width: 2),
        ]),
        for (final r in rapidos) _rapido(r.$1, r.$2, r.$3),
      ]),
      const SizedBox(height: 18),
      if (_met == 'efectivo') _recibeYCambio() else _cuentaSimple(),
    ];
  }

  Widget _campoGrande() => Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: TPc.verdeVivo, width: 2),
          boxShadow: const [BoxShadow(color: TPc.borde, spreadRadius: 4)],
        ),
        child: Row(children: [
          Text(r'$', style: fT(26, FontWeight.w800, TPc.tintaTenue)),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              key: const Key('ab_monto'),
              controller: _monto,
              autofocus: true,
              inputFormatters: [MilesFormatter()],
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _abonar(),
              style: fT(32, FontWeight.w800, TPc.tinta, espacio: -.6),
              decoration: InputDecoration(
                border: InputBorder.none,
                isDense: true,
                hintText: '0',
                hintStyle: fT(32, FontWeight.w800, TPc.borde),
              ),
            ),
          ),
        ]),
      );

  Widget _rapido(String k, String t, double v) {
    final on = _montoSimple > 0 && (_montoSimple - v).abs() < .5;
    return Material(
      key: Key('ab_rapido_$k'),
      color: on ? TPc.verde : Colors.white,
      shape: StadiumBorder(side: BorderSide(color: on ? TPc.verde : TPc.bordeFuerte)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => _ponerMonto(v),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Text(t, style: fT(12.5, FontWeight.w800, on ? Colors.white : TPc.verde)),
        ),
      ),
    );
  }

  Widget _recibeYCambio() {
    final cambio = _cambio;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            decoration: BoxDecoration(color: TPc.suave, borderRadius: BorderRadius.circular(14), border: Border.all(color: TPc.borde)),
            child: Row(children: [
              const IconoPropio('cierre_efectivo', tam: 36, radio: 10),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('TE PASÓ', style: fEtiqueta()),
                  TextField(
                    key: const Key('ab_recibido'),
                    controller: _recibido,
                    inputFormatters: [MilesFormatter()],
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    style: fT(21, FontWeight.w800, TPc.tinta),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 2),
                      prefixText: r'$',
                      prefixStyle: fT(21, FontWeight.w800, TPc.tinta),
                      hintText: r'$ con cuánto pagó',
                      hintStyle: fT(15, FontWeight.w600, TPc.tintaTenue.withValues(alpha: .6)),
                    ),
                  ),
                  Text('el billete que te dio', style: fT(11, FontWeight.w500, TPc.tintaTenue)),
                ]),
              ),
            ]),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            key: const Key('ab_cambio'),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: TPc.ambarFondo,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: TPc.ambarBorde, width: 1.5),
            ),
            child: Stack(children: [
              Positioned(
                right: -20,
                top: -20,
                width: 90,
                height: 90,
                child: ClipOval(child: Rayas(TPc.ambarVivo.withValues(alpha: .14))),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Row(children: [
                  const IconoPropio('cierre_moneda', tam: 36, radio: 10),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text('DALE DE CAMBIO', style: fEtiqueta(TPc.ambarOscuro)),
                      const SizedBox(height: 2),
                      Text(cambio > 0 ? pesosT(cambio) : r'$0', style: fT(22, FontWeight.w800, TPc.ambar)),
                      Text(cambio > 0 ? 'sale del cajón' : 'escribe con cuánto pagó', style: fT(11, FontWeight.w500, TPc.ambarOscuro)),
                    ]),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _cuentaSimple() {
    final cs = _cuentasDe(_met);
    if (cs.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: TPc.suave, borderRadius: BorderRadius.circular(14), border: Border.all(color: TPc.borde)),
        child: Row(children: [
          IconoPropio(_metodo(_met).$4, tam: 32, fondo: _metodo(_met).$5, radio: 9),
          const SizedBox(width: 12),
          Expanded(child: Text('No entra al cajón: queda registrado como ${_metodo(_met).$2.toLowerCase()}.', style: fT(12.5, FontWeight.w600, TPc.tintaSuave))),
        ]),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _seccion('cierre_transferencia', TPc.tealFondo, '¿A qué cuenta entró?', cs.length == 1 ? 'solo hay una' : 'toca una'),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [for (final c in cs) _chipCuenta(c, _cuenta == c.id, () => setState(() => _cuenta = c.id))]),
    ]);
  }

  Widget _chipCuenta(CuentaBancaria c, bool on, VoidCallback onTap) => Material(
        key: Key('ab_cuenta_${c.id}'),
        color: on ? TPc.fondo : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: on ? TPc.verde : TPc.borde, width: on ? 1.8 : 1.2),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(on ? Icons.check_circle_rounded : Icons.account_balance_wallet_outlined, size: 16, color: on ? TPc.verde : TPc.tintaTenue),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(c.nombre, style: fT(12.5, FontWeight.w800, on ? TPc.verde : TPc.tinta)),
                if (c.numero.isNotEmpty) Text(c.numero, style: fT(10.5, FontWeight.w500, TPc.tintaTenue)),
              ]),
            ]),
          ),
        ),
      );

  List<Widget> _cuerpoVarios() {
    final total = _totalVarios;
    final queda = math.max(0.0, _saldo - total);
    return [
      _seccion('sep_monedas', TPc.ambarFondo, '¿Cuánto con cada uno?', 'le faltan ${pesosT(_saldo)}'),
      const SizedBox(height: 10),
      for (final (i, l) in _lineas.indexed) ...[_linea(i, l), const SizedBox(height: 8)],
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          key: const Key('ab_agregar'),
          onPressed: _lineas.length >= 3 ? null : _agregarLinea,
          icon: const Icon(Icons.add_rounded, size: 17),
          label: Text('Agregar otro', style: fT(12.5, FontWeight.w800, TPc.verde)),
          style: OutlinedButton.styleFrom(
            foregroundColor: TPc.verde,
            side: const BorderSide(color: TPc.bordeFuerte, width: 1.5),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
          ),
        ),
      ),
      const SizedBox(height: 14),
      Container(
        key: const Key('ab_total'),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: TPc.fondo, borderRadius: BorderRadius.circular(14), border: Border.all(color: TPc.bordeFuerte, width: 1.5)),
        child: Row(children: [
          IconoPropio(queda == 0 && total > 0 ? 'cierre_listo' : 'sep_monedas', tam: 34, radio: 10),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ABONA EN TOTAL', style: fEtiqueta()),
            Text(pesosT(math.min(total, _saldo)), style: fT(22, FontWeight.w800, TPc.tinta)),
          ]),
          const Spacer(),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            if (total <= 0)
              Text('Escribe cuánto con cada uno', style: fT(12.5, FontWeight.w700, TPc.tintaTenue))
            else if (queda == 0) ...[
              Text('¡Queda saldado!', style: fT(14, FontWeight.w800, TPc.verde)),
              Text(_cambio > 0 ? 'dale ${pesosT(_cambio)} de cambio' : 'listo para entregar', style: fT(11.5, FontWeight.w600, _cambio > 0 ? TPc.ambar : TPc.tintaSuave)),
            ] else ...[
              Text('Queda debiendo ${pesosT(queda)}', style: fT(13, FontWeight.w800, TPc.rojo)),
              Text('sigue activo', style: fT(11.5, FontWeight.w500, TPc.tintaSuave)),
            ],
          ]),
        ]),
      ),
    ];
  }

  Widget _linea(int i, _Linea l) {
    final m = _metodo(l.metodo);
    final cs = _cuentasDe(l.metodo);
    return Container(
      key: Key('ab_linea_$i'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(color: TPc.suave, borderRadius: BorderRadius.circular(14), border: Border.all(color: TPc.borde)),
      child: Row(children: [
        PopupMenuButton<String>(
          key: Key('ab_linea_metodo_$i'),
          tooltip: 'Cambiar forma de pago',
          onSelected: (v) => setState(() {
            l.metodo = v;
            l.cuentaId = _cuentaPorDefecto(_cuentasDe(v));
          }),
          itemBuilder: (_) => [
            for (final x in _metodos.where((x) => x.$1 != 'varios'))
              PopupMenuItem(value: x.$1, child: Text(x.$2, style: fT(13, FontWeight.w600, TPc.tinta))),
          ],
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            IconoPropio(m.$4, tam: 32, fondo: m.$5, radio: 9),
            const SizedBox(width: 10),
            SizedBox(width: 104, child: Text(m.$2, style: fT(13.5, FontWeight.w800, TPc.tinta))),
            const Icon(Icons.expand_more_rounded, size: 16, color: TPc.tintaTenue),
          ]),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: l.metodo == 'efectivo'
              ? Text('va al cajón', style: fT(11.5, FontWeight.w500, TPc.tintaTenue))
              : cs.isEmpty
                  ? Text('no entra al cajón', style: fT(11.5, FontWeight.w500, TPc.tintaTenue))
                  : Align(
                      alignment: Alignment.centerLeft,
                      child: PopupMenuButton<int>(
                        key: Key('ab_linea_cuenta_$i'),
                        tooltip: '¿A qué cuenta entró?',
                        onSelected: (v) => setState(() => l.cuentaId = v),
                        itemBuilder: (_) => [
                          for (final c in cs) PopupMenuItem(value: c.id, child: Text(c.nombre, style: fT(13, FontWeight.w600, TPc.tinta))),
                        ],
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: l.cuentaId == null ? TPc.rojoBorde : TPc.borde),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Flexible(
                              child: Text(
                                l.cuentaId == null ? 'Elige la cuenta' : cs.firstWhere((c) => c.id == l.cuentaId, orElse: () => cs.first).nombre,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: fT(12, FontWeight.w700, l.cuentaId == null ? TPc.rojo : TPc.tintaSuave),
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(Icons.arrow_drop_down_rounded, size: 18, color: TPc.tintaTenue),
                          ]),
                        ),
                      ),
                    ),
        ),
        const SizedBox(width: 8),
        Container(
          width: 150,
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(11), border: Border.all(color: TPc.bordeFuerte, width: 1.5)),
          child: Row(children: [
            Text(r'$', style: fT(14, FontWeight.w700, TPc.tintaTenue)),
            Expanded(
              child: TextField(
                key: Key('ab_linea_monto_$i'),
                controller: l.ctrl,
                textAlign: TextAlign.right,
                inputFormatters: [MilesFormatter()],
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                style: fT(17, FontWeight.w800, TPc.tinta),
                decoration: const InputDecoration(border: InputBorder.none, isDense: true, hintText: '0'),
              ),
            ),
          ]),
        ),
        const SizedBox(width: 4),
        IconButton(
          key: Key('ab_linea_quitar_$i'),
          tooltip: 'Quitar',
          onPressed: _lineas.length <= 1 ? null : () => _quitarLinea(i),
          icon: const Icon(Icons.close_rounded, size: 18, color: TPc.tintaTenue),
        ),
      ]),
    );
  }

  /// Pie: recibo, cancelar y abonar. El botón y «Cancelar» nunca se encogen;
  /// el grupo del recibo usa lo que sobra y, si no le alcanza (panel angosto o
  /// letra más ancha), esconde la palabra «Recibo» y se achica un poco en vez
  /// de empujar el botón fuera del borde.
  Widget _pie() => Container(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 12),
        decoration: const BoxDecoration(color: TPc.suave, border: Border(top: BorderSide(color: TPc.fondo))),
        child: LayoutBuilder(builder: (context, c) {
          final angosto = c.maxWidth < 820;
          return Row(children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Tooltip(message: 'Recibo', child: Icon(Icons.print_outlined, size: 18, color: TPc.tintaSuave)),
                    if (!angosto) ...[
                      const SizedBox(width: 8),
                      Text('Recibo', style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
                    ],
                    SizedBox(width: angosto ? 8 : 10),
                    _selectorRecibo(),
                  ]),
                ),
              ),
            ),
            const SizedBox(width: 12),
            TextButton(
              key: const Key('ab_cancelar'),
              onPressed: () => Navigator.of(context).pop(),
              child: Text('Cancelar', style: fT(13, FontWeight.w700, TPc.tintaSuave)),
            ),
            SizedBox(width: angosto ? 4 : 8),
            BotonVerdeAccion(
              key: const Key('ab_abonar'),
              texto: _guardando ? 'Guardando…' : (_abono > 0 ? 'Abonar ${pesosT(_abono)}' : 'Abonar'),
              onTap: _puede ? _abonar : null,
            ),
          ]);
        }),
      );

  Widget _selectorRecibo() => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: TPc.fondo, borderRadius: BorderRadius.circular(11)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (r, t) in const [(ReciboAbono.no, 'No'), (ReciboAbono.cliente, 'Al cliente'), (ReciboAbono.ambos, 'Cliente + tienda')])
            GestureDetector(
              key: Key('ab_recibo_${r.name}'),
              onTap: () => setState(() => _recibo = r),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                decoration: BoxDecoration(
                  color: _recibo == r ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: _recibo == r ? const [BoxShadow(color: Color(0x26064E3B), blurRadius: 3, offset: Offset(0, 1))] : null,
                ),
                child: Text(t, style: fT(12, FontWeight.w800, _recibo == r ? TPc.verde : TPc.tintaTenue)),
              ),
            ),
        ]),
      );

  // ── Columna izquierda ──────────────────────────────────
  Widget _lado() {
    final abono = _abono;
    final total = _sep.total;
    final pagado = _sep.abonoAcumulado;
    final queda = math.max(0.0, _saldo - abono);
    final saldado = abono > 0 && queda == 0;
    final productos = _sep.detalles;
    final prod = productos.isEmpty
        ? 'Separado #${_sep.id}'
        : 'Separado #${_sep.id} · ${productos.first.productoNombre}${productos.length > 1 ? ' + ${productos.length - 1} más' : ''}';
    return Container(
      width: 340,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment(.4, -.2),
          colors: [TPc.rojoFondo, Colors.white],
        ),
        border: Border(right: BorderSide(color: TPc.fondo)),
      ),
      child: Stack(children: [
        const Positioned(right: 0, top: 0, width: 150, height: 110, child: Rayas(Color(0x12E11D48))),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              AvatarCliente(iniciales: inicialesDe(_sep.clienteNombre), color: colorDeNombre(_sep.clienteNombre), tam: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_sep.clienteNombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(17, FontWeight.w800, TPc.tinta)),
                  const SizedBox(height: 3),
                  Text(prod, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(12, FontWeight.w500, TPc.tintaSuave)),
                  const SizedBox(height: 5),
                  _pastillaVence(),
                ]),
              ),
            ]),
            const SizedBox(height: 14),
            _recuadroQueda(total, pagado, abono, queda, saldado),
            const SizedBox(height: 14),
            Expanded(child: SingleChildScrollView(child: _comoHaPagado(abono, saldado))),
            const SizedBox(height: 10),
            if (saldado) _listoParaEntregar() else _limite(),
          ]),
        ),
      ]),
    );
  }

  Widget _pastillaVence() {
    final lim = _fechaLimite;
    if (lim == null) return const SizedBox.shrink();
    final dias = lim.difference(soloDia(_hoy)).inDays;
    final (texto, fondo, color) = dias < 0
        ? ('VENCIÓ HACE ${-dias} ${-dias == 1 ? 'DÍA' : 'DÍAS'}', TPc.rojoSuave, TPc.rojo)
        : dias == 0
            ? ('VENCE HOY', TPc.ambarSuave, TPc.ambarOscuro)
            : ('VENCE EN $dias ${dias == 1 ? 'DÍA' : 'DÍAS'}', dias <= 7 ? TPc.ambarSuave : TPc.fondo, dias <= 7 ? TPc.ambarOscuro : TPc.verde);
    return Container(
      key: const Key('ab_vence'),
      padding: const EdgeInsets.fromLTRB(3, 2, 9, 2),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        IconoPropio(dias < 0 ? 'sep_vencido' : 'sep_vence', tam: 16, radio: 99, sombra: false),
        const SizedBox(width: 5),
        Text(texto, style: fT(10.5, FontWeight.w800, color)),
      ]),
    );
  }

  Widget _recuadroQueda(double total, double pagado, double abono, double queda, bool saldado) {
    final f1 = total <= 0 ? 0.0 : (pagado / total).clamp(0.0, 1.0);
    final f2 = total <= 0 ? 0.0 : ((pagado + abono) / total).clamp(0.0, 1.0);
    final pct = ((abono > 0 ? f2 : f1) * 100).round();
    return Container(
      key: const Key('ab_queda'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: TPc.rojoSuave),
        boxShadow: const [BoxShadow(color: Color(0x0FBE123C), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          SizedBox(
            width: 88,
            height: 88,
            child: CustomPaint(
              painter: _AnilloPainter(f1, f2),
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('$pct%', style: fT(19, FontWeight.w800, TPc.tinta)),
                  Text('pagado', style: fT(10, FontWeight.w500, TPc.tintaTenue)),
                ]),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(abono > 0 ? 'CON ESTE ABONO QUEDA' : 'LE FALTA', style: fEtiqueta()),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  abono > 0 ? (saldado ? '¡Nada!' : pesosT(queda)) : pesosT(_saldo),
                  style: fT(27, FontWeight.w800, saldado ? TPc.verde : TPc.rojo, espacio: -.5),
                ),
              ),
              // En dos líneas: en una sola se cortaba («debía $117.5…»).
              Text('vale ${pesosT(total)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11.5, FontWeight.w500, TPc.tintaSuave)),
              Text('debía ${pesosT(_saldo)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11.5, FontWeight.w500, TPc.tintaSuave)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            height: 12,
            child: Row(children: [
              if (f1 > 0) Expanded(flex: (f1 * 1000).round(), child: const ColoredBox(color: TPc.verde)),
              if (f2 - f1 > 0) ...[
                const SizedBox(width: 2),
                Expanded(flex: ((f2 - f1) * 1000).round(), child: const ColoredBox(color: TPc.verdeClaro)),
              ],
              if (1 - f2 > 0) ...[
                const SizedBox(width: 2),
                Expanded(
                  flex: ((1 - f2) * 1000).round(),
                  child: const ColoredBox(color: TPc.rojoSuave, child: Rayas(Color(0x33E11D48), paso: 7)),
                ),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 10),
        Row(children: [
          _leyenda(TPc.verde, 'YA PAGÓ', pesosT(pagado), TPc.tinta),
          _leyenda(TPc.verdeClaro, 'ESTE ABONO', abono > 0 ? '+ ${pesosT(abono)}' : '—', TPc.verde),
          _leyenda(const Color(0xFFFDA4AF), 'FALTA', pesosT(queda), queda > 0 ? TPc.rojo : TPc.verde),
        ]),
      ]),
    );
  }

  Widget _leyenda(Color c, String t, String v, Color vc) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 5),
            Flexible(child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(10, FontWeight.w800, TPc.tintaTenue, espacio: .3))),
          ]),
          const SizedBox(height: 1),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(v, style: fT(13, FontWeight.w800, vc))),
        ]),
      );

  Widget _comoHaPagado(double abono, bool saldado) {
    final abonos = [..._sep.abonos]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final filas = <Widget>[];
    var escondidos = 0;
    var mostrar = abonos;
    if (abonos.length > 3) {
      escondidos = abonos.length - 3;
      mostrar = [abonos.first, ...abonos.sublist(abonos.length - 2)];
    }
    final pasos = <(String, Color, String, String, String, double, bool)>[];
    for (final (i, a) in mostrar.indexed) {
      final primero = i == 0 && soloDia(a.createdAt.toLocal()) == soloDia(_sep.createdAt.toLocal());
      final quien = (a.empleadoNombre ?? '').trim();
      pasos.add((
        primero ? 'sep_apartado' : 'sep_abono',
        primero ? TPc.moradoFondo : TPc.fondo,
        primero ? 'Separó' : 'Abono',
        _fechaCorta(a.createdAt.toLocal()),
        [_nombreMetodo(a.metodoPago), if (quien.isNotEmpty) quien.split(' ').first].join(' · '),
        a.monto,
        false,
      ));
    }
    if (abono > 0) {
      pasos.add((saldado ? 'cierre_listo' : 'sep_abono', TPc.borde, 'Este abono', 'hoy', 'lo estás registrando', abono, true));
    }
    for (final (i, p) in pasos.indexed) {
      if (escondidos > 0 && i == 1) {
        filas.add(Padding(
          padding: const EdgeInsets.only(left: 40, bottom: 2),
          child: Text('+ $escondidos ${escondidos == 1 ? 'abono' : 'abonos'} en medio', style: fT(11, FontWeight.w600, TPc.tintaTenue)),
        ));
      }
      filas.add(_paso(p, i == 0, i == pasos.length - 1));
    }
    final n = abonos.length + (abono > 0 ? 1 : 0);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const IconoPropio('sep_historial', tam: 24, fondo: TPc.fondo, radio: 7, sombra: false),
        const SizedBox(width: 8),
        Text('Cómo ha pagado', style: fT(13, FontWeight.w800, TPc.tinta)),
        const SizedBox(width: 8),
        Text('$n ${n == 1 ? 'pago' : 'pagos'}', style: fT(11.5, FontWeight.w500, TPc.tintaTenue)),
      ]),
      const SizedBox(height: 8),
      if (pasos.isEmpty) Text('Todavía no ha pagado nada.', style: fT(12, FontWeight.w500, TPc.tintaTenue)) else ...filas,
    ]);
  }

  Widget _paso((String, Color, String, String, String, double, bool) p, bool primero, bool ultimo) {
    final (icono, fondo, titulo, fecha, detalle, monto, hoy) = p;
    return SizedBox(
      height: 48,
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 30,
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
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            margin: const EdgeInsets.symmetric(vertical: 2),
            decoration: hoy
                ? BoxDecoration(
                    color: TPc.filaSuave,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: TPc.verdeClaro, width: 1.5),
                  )
                : null,
            child: Row(children: [
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: titulo, style: fT(12.5, FontWeight.w800, TPc.tinta)),
                      TextSpan(text: ' · $fecha', style: fT(12.5, hoy ? FontWeight.w800 : FontWeight.w500, hoy ? TPc.verde : TPc.tintaTenue)),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(detalle, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11, FontWeight.w500, TPc.tintaTenue)),
                ]),
              ),
              Text('+ ${pesosT(monto)}', style: fT(13, FontWeight.w800, TPc.verde)),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _limite() {
    final lim = _fechaLimite;
    final dias = lim?.difference(soloDia(_hoy)).inDays;
    return Container(
      key: const Key('ab_limite'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dias != null && dias < 0 ? TPc.rojoBorde : TPc.borde, width: 1.5),
      ),
      child: Row(children: [
        Container(
          width: 44,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: dias != null && dias < 0 ? TPc.rojoBorde : TPc.borde),
          ),
          child: Column(children: [
            Container(
              width: double.infinity,
              color: dias != null && dias < 0 ? TPc.rojoVivo : TPc.verde,
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(lim == null ? '—' : mesesCortosT[lim.month - 1].toUpperCase(),
                  textAlign: TextAlign.center, style: fT(9.5, FontWeight.w800, Colors.white)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(lim == null ? '?' : '${lim.day}', style: fT(17, FontWeight.w800, TPc.tinta)),
            ),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(lim == null ? 'Sin fecha límite' : 'Límite: ${lim.day} ${mesesCortosT[lim.month - 1]}',
                maxLines: 1, style: fT(13, FontWeight.w800, TPc.tinta)),
            Text(
              dias == null
                  ? 'ponle una fecha'
                  : dias < 0
                      ? 'venció hace ${-dias} ${-dias == 1 ? 'día' : 'días'}'
                      : dias == 0
                          ? 'vence hoy'
                          : 'faltan $dias ${dias == 1 ? 'día' : 'días'}',
              style: fT(11.5, FontWeight.w700, dias != null && dias < 0 ? TPc.rojo : TPc.tintaSuave),
            ),
          ]),
        ),
        OutlinedButton(
          key: const Key('ab_mas_dias'),
          onPressed: _cambiandoFecha || _sep.estado != 'activo' ? null : _darMasDias,
          style: OutlinedButton.styleFrom(
            foregroundColor: TPc.verde,
            side: const BorderSide(color: TPc.bordeFuerte, width: 1.5),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: Text(_cambiandoFecha ? 'Guardando…' : 'Dar más días', style: fT(12, FontWeight.w800, TPc.verde)),
        ),
      ]),
    );
  }

  Widget _listoParaEntregar() => Container(
        key: const Key('ab_listo_entregar'),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: TPc.fondo, borderRadius: BorderRadius.circular(16), border: Border.all(color: TPc.bordeFuerte, width: 1.5)),
        child: Stack(children: [
          Positioned(right: -20, top: -20, width: 90, height: 90, child: ClipOval(child: Rayas(TPc.verdeVivo.withValues(alpha: .14)))),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(children: [
              const IconoPropio('sep_entregar', tam: 42, radio: 12),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Queda listo para entregar', style: fT(14, FontWeight.w800, TPc.verde)),
                  Text('ya puede llevarse lo que separó', style: fT(11.5, FontWeight.w500, TPc.tintaSuave)),
                ]),
              ),
            ]),
          ),
        ]),
      );

  // ── Abono registrado ───────────────────────────────────
  Widget _vistaListo() {
    final abonado = _abonado!;
    final queda = math.max(0.0, _saldo - abonado);
    final pct = _sep.total <= 0 ? 100 : ((_sep.abonoAcumulado + abonado) / _sep.total * 100).round().clamp(0, 100);
    Widget caja(String t, String v, String d, Color fondo, Color borde, Color vc) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(14), border: Border.all(color: borde)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: fEtiqueta()),
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(v, style: fT(20, FontWeight.w800, vc))),
              Text(d, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11, FontWeight.w500, TPc.tintaTenue)),
            ]),
          ),
        );
    return Dialog(
      key: const Key('ab_listo'),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 520,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(24, 26, 24, 18),
            decoration: const BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [TPc.fondo, Colors.white]),
            ),
            child: Column(children: [
              const IconoPropio('cierre_listo', tam: 64, radio: 20),
              const SizedBox(height: 10),
              Text('Abono registrado', style: fT(21, FontWeight.w800, TPc.tinta)),
              const SizedBox(height: 4),
              Text('${_sep.clienteNombre} · Separado #${_sep.id}', style: fT(13, FontWeight.w500, TPc.tintaSuave)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
            child: Row(children: [
              caja('ABONÓ', '+ ${pesosT(abonado)}', _metodoFinal, TPc.suave, TPc.borde, TPc.verde),
              const SizedBox(width: 10),
              queda > 0
                  ? caja('LE QUEDA', pesosT(queda), 'pagó el $pct %', const Color(0xFFFFF7F8), TPc.rojoBorde, TPc.rojo)
                  : caja('LE QUEDA', r'$0', '¡listo para entregar!', TPc.fondo, TPc.bordeFuerte, TPc.verde),
              if (_cambioFinal > 0) ...[
                const SizedBox(width: 10),
                caja('CAMBIO', pesosT(_cambioFinal), 'dale al cliente', TPc.ambarFondo, TPc.ambarBorde, TPc.ambar),
              ],
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 20),
            child: Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('ab_otra_copia'),
                  onPressed: () => _imprimir(abonado, _metodoReciboFinal, const ['cliente']),
                  icon: const Icon(Icons.print_outlined, size: 18),
                  label: Text(_recibo == ReciboAbono.no ? 'Imprimir recibo' : 'Imprimir otra copia', style: fT(13.5, FontWeight.w800, TPc.verde)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: TPc.verde,
                    minimumSize: const Size(0, 46),
                    side: const BorderSide(color: TPc.bordeFuerte, width: 1.5),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: BotonVerdeAccion(
                  key: const Key('ab_terminar'),
                  texto: 'Listo',
                  onTap: () {
                    Navigator.of(context).pop();
                    widget.onAbonado?.call();
                  },
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Anillo: pagado (verde oscuro), este abono (verde claro), lo que falta (rosado).
class _AnilloPainter extends CustomPainter {
  final double pagado;
  final double conAbono;
  _AnilloPainter(this.pagado, this.conAbono);

  @override
  void paint(Canvas c, Size s) {
    const grosor = 10.0;
    final r = Rect.fromLTWH(grosor / 2, grosor / 2, s.width - grosor, s.height - grosor);
    Paint p(Color col) => Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = grosor;
    const inicio = -math.pi / 2;
    c.drawArc(r, 0, math.pi * 2, false, p(TPc.rojoSuave));
    if (conAbono > pagado) c.drawArc(r, inicio, math.pi * 2 * conAbono, false, p(TPc.verdeClaro));
    if (pagado > 0) c.drawArc(r, inicio, math.pi * 2 * pagado, false, p(TPc.verde));
  }

  @override
  bool shouldRepaint(covariant _AnilloPainter o) => o.pagado != pagado || o.conAbono != conAbono;
}

/// Botón verde con degradado («Abonar $50.000», «Listo»).
class BotonVerdeAccion extends StatelessWidget {
  final String texto;
  final VoidCallback? onTap;
  const BotonVerdeAccion({super.key, required this.texto, this.onTap});

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onTap == null ? .5 : 1,
        child: Material(
          color: Colors.transparent,
          child: Ink(
            height: 48,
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
                child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.check_rounded, color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  Text(texto, style: fT(14.5, FontWeight.w800, Colors.white)),
                ]),
              ),
            ),
          ),
        ),
      );
}

const mesesPcT = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
const mesesCortosT = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

DateTime soloDia(DateTime f) => DateTime(f.year, f.month, f.day);

String _fechaCorta(DateTime f) => '${f.day} ${mesesCortosT[f.month - 1]}';

String _nombreMetodo(String m) => switch (m) {
      'efectivo' => 'efectivo',
      'tarjeta' => 'tarjeta',
      'transferencia' => 'transferencia',
      'mixto' => 'varias formas',
      _ => m.replaceAll('_', ' '),
    };
