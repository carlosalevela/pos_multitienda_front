// lib/screens/separados/pc/cambiar_separado_pc.dart
//
// «Cambiar» un separado en el computador, por pasos:
//   1 ¿Qué pasó?  →  2 Elegir  →  3 Revisar y guardar
// con un consejo en cada paso. Se puede corregir cómo se pagó un abono
// (solo admin), cambiar el producto (admin y supervisor) o darle más días.

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../models/cuenta_bancaria.dart';
import '../../../models/producto.dart';
import '../../../models/separado.dart';
import '../../../widgets/tablero_pc.dart';
import '../calendario_sep.dart' show elegirFechaSep;

/// Lo que la ventana necesita del servidor (en pruebas se pasan falsos).
class ServiciosCambioSep {
  /// Corrige (o con soloVer, calcula) el pago. {'success', 'data'|'error'}.
  final Future<Map<String, dynamic>> Function(
      {required int abonoId, required String metodo, int? cuentaId, String motivo, bool soloVer}) pago;
  /// null si quedó; si no, el error.
  final Future<String?> Function({required DetalleSeparado detalle, required Producto nuevo, required String motivo}) producto;
  final Future<String?> Function(DateTime fecha, String motivo) fecha;
  final Future<List<Producto>> Function(String q) buscarProductos;

  const ServiciosCambioSep({required this.pago, required this.producto, required this.fecha, required this.buscarProductos});
}

/// Abre la ventana. Devuelve el aviso para mostrar si se guardó algo.
Future<String?> mostrarCambiarSeparado(
  BuildContext context, {
  required Separado separado,
  required bool puedePago,
  required bool puedeProducto,
  required List<CuentaBancaria> cuentas,
  required ServiciosCambioSep servicios,
  DateTime? hoy,
}) =>
    showDialog<String>(
      context: context,
      barrierColor: const Color(0x8C061E16),
      builder: (_) => CambiarSeparadoPc(
        separado: separado,
        puedePago: puedePago,
        puedeProducto: puedeProducto,
        cuentas: cuentas,
        servicios: servicios,
        hoy: hoy,
      ),
    );

// ── Colores de cada forma de pago (gama del verde) ─────────
class _Medio {
  final String clave, nombre, icono;
  final Color c1, c2, claro, borde, tinta;
  const _Medio(this.clave, this.nombre, this.icono, this.c1, this.c2, this.claro, this.borde, this.tinta);
}

const _medios = [
  _Medio('efectivo', 'Efectivo', 'cierre_efectivo', Color(0xFF047857), Color(0xFF10B981), Color(0xFFECFDF5),
      Color(0xFFA7F3D0), Color(0xFF065F46)),
  _Medio('transferencia', 'Transferencia', 'cierre_transferencia', Color(0xFF0F766E), Color(0xFF14B8A6),
      Color(0xFFF0FDFA), Color(0xFF99F6E4), Color(0xFF115E59)),
  _Medio('tarjeta', 'Tarjeta', 'cierre_tarjeta', Color(0xFF0E7490), Color(0xFF06B6D4), Color(0xFFECFEFF),
      Color(0xFFA5F3FC), Color(0xFF155E75)),
];

_Medio _medio(String m) => _medios.firstWhere((x) => x.clave == m, orElse: () => _medios.first);

const _turquesa = Color(0xFF14B8A6);
const _turquesaOsc = Color(0xFF0F766E);
const _turquesaFondo = Color(0xFFF0FDFA);
const _turquesaTinta = Color(0xFF115E59);

const _mesesCortos = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const _mesesLargos = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre',
    'octubre', 'noviembre', 'diciembre'];
const _diasLargos = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];

DateTime _dia(DateTime f) => DateTime(f.year, f.month, f.day);
String _corta(DateTime f) => '${f.day} ${_mesesCortos[f.month - 1]}';
String _larga(DateTime f) => '${_diasLargos[f.weekday - 1]} ${f.day} de ${_mesesLargos[f.month - 1]}';
String _cant(double c) => c == c.roundToDouble() ? '${c.toInt()}' : c.toStringAsFixed(1);

/// «Faltó $20.000», «Sobró $4.978» o «Cuadró».
String _cuadre(num d) => d.abs() < 1 ? 'Cuadró' : (d < 0 ? 'Faltó ${pesosT(-d)}' : 'Sobró ${pesosT(d)}');

class CambiarSeparadoPc extends StatefulWidget {
  final Separado separado;
  final bool puedePago;
  final bool puedeProducto;
  final List<CuentaBancaria> cuentas;
  final ServiciosCambioSep servicios;
  final DateTime? hoy;

  const CambiarSeparadoPc({
    super.key,
    required this.separado,
    required this.puedePago,
    required this.puedeProducto,
    required this.cuentas,
    required this.servicios,
    this.hoy,
  });

  @override
  State<CambiarSeparadoPc> createState() => _CambiarSeparadoPcState();
}

class _CambiarSeparadoPcState extends State<CambiarSeparadoPc> {
  int _paso = 1;
  String? _tipo;
  String? _error;
  bool _guardando = false;
  final _motivo = TextEditingController();

  // Pago
  AbonoSeparado? _abono;
  String? _metodo;
  int? _cuenta;
  Map<String, dynamic>? _previa;
  bool _cargandoPrevia = false;

  // Producto
  DetalleSeparado? _detalle;
  final _buscar = TextEditingController();
  Timer? _espera;
  List<Producto> _resultados = const [];
  bool _buscando = false;
  Producto? _nuevo;

  // Fecha
  int? _dias;
  DateTime? _otraFecha;

  Separado get _s => widget.separado;
  DateTime get _hoy => _dia(widget.hoy ?? DateTime.now());

  @override
  void initState() {
    super.initState();
    final pagos = _pagos;
    if (pagos.isNotEmpty) _abono = pagos.last;
    if (_s.detalles.isNotEmpty) _detalle = _s.detalles.first;
  }

  @override
  void dispose() {
    _motivo.dispose();
    _buscar.dispose();
    _espera?.cancel();
    super.dispose();
  }

  // ── Qué se puede ─────────────────────────────────────────

  List<AbonoSeparado> get _pagos =>
      ([..._s.abonos]..sort((a, b) => a.createdAt.compareTo(b.createdAt))).where((a) => !a.esBono).toList();

  /// null si se puede; si no, por qué no.
  String? _bloqueo(String tipo) => switch (tipo) {
        'pago' => !widget.puedePago
            ? 'Solo el administrador'
            : _pagos.isEmpty ? 'Todavía no tiene pagos' : null,
        'producto' => !widget.puedeProducto
            ? 'No tienes permiso'
            : !_s.esActivo ? 'Ya está ${_s.estado}' : _s.detalles.isEmpty ? 'No tiene productos' : null,
        _ => !_s.esActivo ? 'Ya está ${_s.estado}' : null,
      };

  List<CuentaBancaria> _cuentasDe(String metodo) => metodo == 'efectivo'
      ? const []
      : widget.cuentas
          .where((c) => c.activo && (metodo == 'tarjeta' ? c.tipo == 'tarjeta' : c.tipo != 'tarjeta'))
          .toList();

  DateTime? get _fechaNueva => _otraFecha ?? (_dias == null ? null : _hoy.add(Duration(days: _dias!)));

  double _totalCon(Producto p) => _s.total - _detalle!.subtotal + p.precio * _detalle!.cantidad;

  /// null si el producto sirve; si no, por qué no.
  String? _problemaProducto(Producto p) {
    final d = _detalle!;
    final hay = p.stockActual + (p.id == d.producto ? d.cantidad : 0);
    if (hay < d.cantidad) return hay <= 0 ? 'sin unidades' : 'solo quedan ${_cant(hay)}';
    if (_totalCon(p) < _s.abonoAcumulado) return 'vale menos de lo que ya pagó';
    if (p.id == d.producto) return 'es el mismo';
    return null;
  }

  bool get _puedeSeguir {
    if (_guardando || _cargandoPrevia) return false;
    if (_paso == 1) return _tipo != null;
    if (_paso == 2) {
      switch (_tipo) {
        case 'pago':
          if (_abono == null || _metodo == null) return false;
          if (_metodo != 'efectivo' && _cuentasDe(_metodo!).isNotEmpty && _cuenta == null) return false;
          return !(_metodo == _abono!.metodoPago && (_metodo == 'efectivo' || _cuenta == null));
        case 'producto':
          return _nuevo != null && _problemaProducto(_nuevo!) == null;
        default:
          return _fechaNueva != null;
      }
    }
    return _tipo != 'pago' || _motivo.text.trim().isNotEmpty;
  }

  // ── Acciones ─────────────────────────────────────────────

  void _elegir(String tipo) {
    if (_bloqueo(tipo) != null) return;
    setState(() {
      if (_tipo != tipo) _motivo.clear();
      _tipo = tipo;
      _paso = 2;
      _error = null;
    });
    if (tipo == 'producto' && _resultados.isEmpty && _buscar.text.isEmpty) {
      _buscar.text = _detalle!.productoNombre.split(' ').first;
      _buscarAhora(_buscar.text);
    }
  }

  void _irA(int paso) {
    if (paso == _paso) return;
    if (paso > _paso && !_puedeSeguir) return;
    if (paso == 3 && _paso == 1) return;
    _cambiarPaso(paso);
  }

  void _cambiarPaso(int paso) {
    setState(() {
      _paso = paso;
      _error = null;
    });
    if (paso == 3 && _tipo == 'pago') _cargarPrevia();
  }

  Future<void> _cargarPrevia() async {
    setState(() {
      _cargandoPrevia = true;
      _previa = null;
    });
    final r = await widget.servicios.pago(
        abonoId: _abono!.id, metodo: _metodo!, cuentaId: _metodo == 'efectivo' ? null : _cuenta, soloVer: true);
    if (!mounted) return;
    setState(() {
      _cargandoPrevia = false;
      if (r['success'] == true) {
        _previa = Map<String, dynamic>.from(r['data'] as Map);
      } else {
        _error = '${r['error']}';
      }
    });
  }

  void _escribiendo(String q) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 250), () => _buscarAhora(q));
  }

  Future<void> _buscarAhora(String q) async {
    if (q.trim().isEmpty) {
      setState(() => _resultados = const []);
      return;
    }
    setState(() => _buscando = true);
    final l = await widget.servicios.buscarProductos(q.trim());
    if (!mounted || _buscar.text.trim() != q.trim()) return;
    setState(() {
      _buscando = false;
      _resultados = l.take(6).toList();
    });
  }

  Future<void> _otraFechaCal() async {
    final f = await elegirFechaSep(context, hoy: _hoy, inicial: _fechaNueva ?? _hoy.add(const Duration(days: 15)), maxDias: 120);
    if (f == null || !mounted) return;
    setState(() {
      _otraFecha = _dia(f);
      _dias = null;
    });
  }

  Future<void> _guardar() async {
    if (!_puedeSeguir) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    final motivo = _motivo.text.trim();
    String? aviso;
    String? error;
    switch (_tipo) {
      case 'pago':
        final r = await widget.servicios.pago(
            abonoId: _abono!.id, metodo: _metodo!, cuentaId: _metodo == 'efectivo' ? null : _cuenta, motivo: motivo);
        if (r['success'] == true) {
          final d = Map<String, dynamic>.from(r['data'] as Map);
          final t = d['turno'] is Map ? Map<String, dynamic>.from(d['turno'] as Map) : null;
          aviso = 'Listo: el pago de ${pesosT(_abono!.monto)} ahora dice ${d['despues'] ?? _medio(_metodo!).nombre.toLowerCase()}.';
          if (t != null && t['diferencia_despues'] != null) {
            aviso += ' El turno #${t['id']} quedó: ${_cuadre(t['diferencia_despues'] as num)}.';
          }
        } else {
          error = '${r['error']}';
        }
      case 'producto':
        error = await widget.servicios.producto(detalle: _detalle!, nuevo: _nuevo!, motivo: motivo);
        if (error == null) {
          aviso = 'Listo: cambió a ${_nuevo!.nombre}. Ahora le falta ${pesosT(_totalCon(_nuevo!) - _s.abonoAcumulado)}.';
        }
      default:
        error = await widget.servicios.fecha(_fechaNueva!, motivo);
        if (error == null) aviso = 'Listo: nueva fecha límite ${_larga(_fechaNueva!)}.';
    }
    if (!mounted) return;
    if (aviso != null) {
      Navigator.of(context).pop(aviso);
    } else {
      setState(() {
        _guardando = false;
        _error = error;
      });
    }
  }

  // ── Pantalla ─────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final alto = MediaQuery.sizeOf(context).height;
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 980, maxHeight: alto - 48),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _cabeza(),
          _pestanas(),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
              child: switch (_paso) {
                1 => _paso1(),
                2 => switch (_tipo) { 'pago' => _paso2Pago(), 'producto' => _paso2Producto(), _ => _paso2Fecha() },
                _ => _paso3(),
              },
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
              child: Text(_error!, key: const Key('cs_error'), style: fT(13, FontWeight.w700, TPc.rojo)),
            ),
          _pie(),
        ]),
      ),
    );
  }

  Widget _cabeza() {
    final prod = _s.detalles.isEmpty
        ? ''
        : ' · ${_s.detalles.first.productoNombre}${_s.detalles.length > 1 ? ' + ${_s.detalles.length - 1} más' : ''}';
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
      decoration: const BoxDecoration(
        gradient: LinearGradient(colors: [Color(0xFF064E3B), Color(0xFF047857), _turquesaOsc], stops: [0, .55, 1]),
      ),
      child: Row(children: [
        const IconoPropio('sep_cambio', tam: 42, radio: 12, sombra: false),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Cambiar el separado #${_s.id}', style: fT(18, FontWeight.w800, Colors.white)),
            Text('${_s.clienteNombre}$prod · pagó ${pesosT(_s.abonoAcumulado)} de ${pesosT(_s.total)}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(12.5, FontWeight.w500, const Color(0xFFA7F3D0))),
          ]),
        ),
        IconButton(
          key: const Key('cs_cerrar'),
          tooltip: 'Cerrar',
          onPressed: _guardando ? null : () => Navigator.of(context).pop(),
          style: IconButton.styleFrom(backgroundColor: const Color(0x29FFFFFF)),
          icon: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
        ),
      ]),
    );
  }

  Widget _pestanas() {
    final nombres = [
      '¿Qué pasó?',
      switch (_tipo) { 'pago' => 'Elegir el pago', 'producto' => 'Elegir el producto', 'fecha' => 'Elegir los días', _ => 'Elegir' },
      'Revisar y guardar',
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
      decoration: const BoxDecoration(color: Color(0xFFF0FDF8), border: Border(bottom: BorderSide(color: TPc.borde))),
      child: Row(children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: _pestana(i + 1, nombres[i])),
        ],
      ]),
    );
  }

  Widget _pestana(int n, String t) {
    final ahora = n == _paso;
    final hecho = n < _paso;
    final puede = n <= _paso || (n == 2 && _tipo != null) || (n == 3 && _paso == 2 && _puedeSeguir);
    return Opacity(
      opacity: puede ? 1 : .7,
      child: Material(
        color: ahora ? Colors.white : (hecho ? const Color(0xFFECFDF5) : Colors.transparent),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: ahora ? _turquesa : (hecho ? TPc.bordeFuerte : TPc.borde), width: 2),
        ),
        child: InkWell(
          key: Key('cs_paso_$n'),
          borderRadius: BorderRadius.circular(14),
          onTap: puede ? () => _irA(n) : null,
          child: SizedBox(
            height: 50,
            child: Row(children: [
              const SizedBox(width: 12),
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: hecho ? TPc.verdeVivo : (ahora ? null : const Color(0xFFE5EEEA)),
                  gradient: ahora ? const LinearGradient(colors: [_turquesaOsc, _turquesa]) : null,
                ),
                child: hecho
                    ? const Icon(Icons.check_rounded, size: 17, color: Colors.white)
                    : Text('$n', style: fT(14, FontWeight.w800, ahora ? Colors.white : TPc.tintaTenue)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('PASO $n', style: fEtiqueta(ahora ? _turquesaOsc : (hecho ? TPc.verde : const Color(0xFF9AA8A1)))),
                  Text(t, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: fT(14, FontWeight.w800, ahora || hecho ? TPc.tinta : TPc.tintaTenue)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _etiqueta(String t, [String? extra]) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Text.rich(
          TextSpan(text: t, children: [
            if (extra != null) TextSpan(text: ' · $extra', style: fT(11, FontWeight.w600, TPc.tintaTenue)),
          ]),
          style: fEtiqueta(TPc.tintaSuave),
        ),
      );

  // ── Paso 1 ───────────────────────────────────────────────

  Widget _paso1() {
    const ops = [
      ('pago', 'Se marcó mal cómo pagó', 'cierre_transferencia', 'SOLO ADMIN',
          'Pagó por Nequi o con tarjeta y quedó como efectivo (o al revés).',
          [Color(0xFFF0FDFA), Color(0xFF99F6E4), Color(0xFFCCFBF1), Color(0xFF115E59)]),
      ('producto', 'Cambiar el producto', 'sep_producto_turquesa', 'TODOS',
          'Quiere otra talla, otro color u otro producto de la tienda.',
          [Color(0xFFECFDF5), Color(0xFFA7F3D0), Color(0xFFD1FAE5), Color(0xFF065F46)]),
      ('fecha', 'Darle más días', 'sep_calendario', 'TODOS',
          'Pidió más tiempo para terminar de pagar.',
          [Color(0xFFECFEFF), Color(0xFFA5F3FC), Color(0xFFCFFAFE), Color(0xFF155E75)]),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _etiqueta('¿QUÉ QUIERES CAMBIAR?'),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < ops.length; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(child: _opcion(ops[i].$1, ops[i].$2, ops[i].$3, ops[i].$4, ops[i].$5, ops[i].$6)),
        ],
      ]),
    ]);
  }

  Widget _opcion(String k, String t, String icono, String quien, String ejemplo, List<Color> c) {
    final no = _bloqueo(k);
    final on = _tipo == k;
    return Opacity(
      opacity: no == null ? 1 : .55,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('cs_opcion_$k'),
          borderRadius: BorderRadius.circular(18),
          onTap: no == null ? () => _elegir(k) : null,
          child: Container(
            height: 196,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: on ? c[3] : c[1], width: 2),
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Colors.white, c[0]], stops: const [.3, 1]),
              boxShadow: on ? [BoxShadow(color: c[2], spreadRadius: 4)] : null,
            ),
            child: Stack(children: [
              Positioned(right: -30, top: -30, child: Container(width: 110, height: 110, decoration: BoxDecoration(shape: BoxShape.circle, color: c[2]))),
              Padding(
                padding: const EdgeInsets.all(15),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    IconoPropio(icono, tam: 50, radio: 15),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99)),
                      child: Text(quien, style: fT(10.5, FontWeight.w800, c[3])),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  Text(t, style: fT(17, FontWeight.w800, TPc.tinta)),
                  const SizedBox(height: 6),
                  Text(ejemplo, style: fT(13, FontWeight.w500, TPc.tintaSuave, alto: 1.45)),
                  const Spacer(),
                  Text(no ?? (on ? '✓ Elegido' : 'Elegir →'), style: fT(12.5, FontWeight.w800, no == null ? c[3] : TPc.tintaTenue)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  // ── Paso 2 · pago ────────────────────────────────────────

  Widget _paso2Pago() {
    final pagos = _pagos;
    final abono = _abono;
    final cuentas = _metodo == null ? const <CuentaBancaria>[] : _cuentasDe(_metodo!);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _etiqueta('¿CUÁL PAGO QUEDÓ MAL?'),
      LayoutBuilder(builder: (_, c) {
        final ancho = pagos.length == 1 ? c.maxWidth : (c.maxWidth - 10) / 2;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final a in pagos) SizedBox(width: ancho, child: _pagoElegible(a, pagos.first == a)),
        ]);
      }),
      const SizedBox(height: 14),
      _etiqueta('¿CÓMO PAGÓ DE VERDAD?', abono == null ? null : 'quedó como ${abono.metodoPago}'),
      Row(children: [
        for (var i = 0; i < _medios.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: _botonMedio(_medios[i])),
        ],
      ]),
      if (cuentas.isNotEmpty) ...[
        const SizedBox(height: 14),
        _etiqueta(_metodo == 'tarjeta' ? '¿EN QUÉ DATÁFONO?' : '¿A QUÉ CUENTA ENTRÓ?'),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final c in cuentas) _botonCuenta(c)]),
      ],
      const SizedBox(height: 6),
    ]);
  }

  Widget _pagoElegible(AbonoSeparado a, bool primero) {
    final on = _abono?.id == a.id;
    final quien = (a.empleadoNombre ?? '').split(' ').first;
    final medio = [a.metodoPago, if ((a.cuentaNombre ?? '').isNotEmpty) a.cuentaNombre!].join(' · ');
    final separo = primero && _dia(a.createdAt) == _dia(_s.createdAt);
    return Material(
      color: on ? _turquesaFondo : Colors.white,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14), side: BorderSide(color: on ? _turquesa : const Color(0xFFE5EEEA), width: 2)),
      child: InkWell(
        key: Key('cs_abono_${a.id}'),
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() {
          _abono = a;
          _previa = null;
        }),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(children: [
            _radio(on),
            const SizedBox(width: 11),
            IconoPropio(separo ? 'sep_apartado_turquesa' : 'sep_abono', tam: 30, radio: 9, sombra: false, fondo: const Color(0xFFF0FDF8)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${separo ? 'Separó' : 'Abono'} · ${_corta(a.createdAt)}', style: fT(14, FontWeight.w800, TPc.tinta)),
                Text([medio, if (quien.isNotEmpty) quien].join(' · '),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(12, FontWeight.w500, TPc.tintaTenue)),
              ]),
            ),
            Text(pesosT(a.monto), style: fT(15, FontWeight.w800, TPc.verde)),
          ]),
        ),
      ),
    );
  }

  Widget _radio(bool on) => Container(
        width: 20,
        height: 20,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: on ? _turquesa : const Color(0xFFB8C7C0), width: 2)),
        child: on ? Container(width: 10, height: 10, decoration: const BoxDecoration(shape: BoxShape.circle, color: _turquesa)) : null,
      );

  Widget _botonMedio(_Medio m) {
    final on = _metodo == m.clave;
    return InkWell(
      key: Key('cs_metodo_${m.clave}'),
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() {
        _metodo = m.clave;
        final cs = _cuentasDe(m.clave);
        _cuenta = cs.length == 1 ? cs.first.id : null;
        _previa = null;
      }),
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: on ? m.c1 : m.borde, width: 2),
          color: on ? null : m.claro,
          gradient: on ? LinearGradient(colors: [m.c1, m.c2]) : null,
        ),
        child: Row(children: [
          IconoPropio(m.icono, tam: 34, radio: 10, sombra: false),
          const SizedBox(width: 10),
          Expanded(child: Text(m.nombre, style: fT(14, FontWeight.w800, on ? Colors.white : m.tinta))),
          if (on)
            Container(
              width: 22,
              height: 22,
              decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
              child: Icon(Icons.check_rounded, size: 15, color: m.c1),
            ),
        ]),
      ),
    );
  }

  Widget _botonCuenta(CuentaBancaria c) {
    final on = _cuenta == c.id;
    final colores = [_turquesa, const Color(0xFF0E7490), const Color(0xFF06B6D4), const Color(0xFF10B981)];
    final color = colores[c.id % colores.length];
    return InkWell(
      key: Key('cs_cuenta_${c.id}'),
      borderRadius: BorderRadius.circular(99),
      onTap: () => setState(() {
        _cuenta = c.id;
        _previa = null;
      }),
      child: Container(
        height: 40,
        padding: const EdgeInsets.fromLTRB(5, 0, 14, 0),
        decoration: BoxDecoration(
          color: on ? TPc.tealFondo : Colors.white,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: on ? _turquesa : TPc.borde, width: 1.5),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            child: Text(c.nombre.isEmpty ? '?' : c.nombre[0].toUpperCase(), style: fT(12, FontWeight.w800, Colors.white)),
          ),
          const SizedBox(width: 8),
          Text(c.nombre, style: fT(13.5, FontWeight.w700, on ? _turquesaTinta : TPc.tintaSuave)),
        ]),
      ),
    );
  }

  // ── Paso 2 · producto ────────────────────────────────────

  Widget _paso2Producto() {
    final d = _detalle!;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_s.detalles.length > 1) ...[
        _etiqueta('¿CUÁL PRODUCTO CAMBIA?'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final x in _s.detalles)
            ChoiceChip(
              key: Key('cs_detalle_${x.id}'),
              selected: x.id == d.id,
              label: Text('${_cant(x.cantidad)} × ${x.productoNombre}'),
              labelStyle: fT(13, FontWeight.w700, x.id == d.id ? _turquesaTinta : TPc.tintaSuave),
              selectedColor: TPc.tealFondo,
              backgroundColor: Colors.white,
              side: BorderSide(color: x.id == d.id ? _turquesa : TPc.borde),
              onSelected: (_) => setState(() {
                _detalle = x;
                _nuevo = null;
              }),
            ),
        ]),
        const SizedBox(height: 12),
      ],
      _etiqueta('¿POR CUÁL CAMBIA ${d.productoNombre.toUpperCase()}?',
          d.cantidad == 1 ? null : 'se cambian las ${_cant(d.cantidad)} unidades'),
      TextField(
        key: const Key('cs_buscar'),
        controller: _buscar,
        autofocus: true,
        onChanged: _escribiendo,
        onSubmitted: _buscarAhora,
        style: fT(14, FontWeight.w500, TPc.tinta),
        decoration: InputDecoration(
          isDense: true,
          hintText: 'Busca el producto o escanea el código',
          hintStyle: fT(14, FontWeight.w400, TPc.tintaTenue),
          prefixIcon: const Icon(Icons.search_rounded, color: _turquesaOsc, size: 20),
          suffixIcon: _buscando
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: _turquesa)),
                )
              : null,
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _turquesa, width: 1.5)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _turquesaOsc, width: 2)),
        ),
      ),
      const SizedBox(height: 9),
      if (!_buscando && _resultados.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Text(_buscar.text.trim().isEmpty ? 'Escribe el nombre o el código del producto nuevo.' : 'No salió ningún producto con «${_buscar.text.trim()}».',
              textAlign: TextAlign.center, style: fT(13, FontWeight.w500, TPc.tintaTenue)),
        ),
      for (final p in _resultados) ...[_productoElegible(p), const SizedBox(height: 7)],
    ]);
  }

  Widget _productoElegible(Producto p) {
    final no = _problemaProducto(p);
    final on = _nuevo?.id == p.id && no == null;
    return Opacity(
      opacity: no == null ? 1 : .55,
      child: Material(
        color: on ? _turquesaFondo : Colors.white,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12), side: BorderSide(color: on ? _turquesa : const Color(0xFFE5EEEA), width: 2)),
        child: InkWell(
          key: Key('cs_prod_${p.id}'),
          borderRadius: BorderRadius.circular(12),
          onTap: no == null ? () => setState(() => _nuevo = p) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(children: [
              _radio(on),
              const SizedBox(width: 10),
              const IconoPropio('sep_producto_turquesa', tam: 26, radio: 8, sombra: false, fondo: Color(0xFFF0FDF8)),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  TextSpan(text: p.nombre, children: [
                    TextSpan(
                      text: ' · ${p.stockActual <= 0 ? 'sin unidades' : 'quedan ${_cant(p.stockActual)}'}',
                      style: fT(13.5, FontWeight.w500, TPc.tintaTenue),
                    ),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: fT(14, FontWeight.w800, TPc.tinta),
                ),
              ),
              if (no != null)
                Container(
                  margin: const EdgeInsets.only(right: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: TPc.rojoSuave, borderRadius: BorderRadius.circular(99)),
                  child: Text(no, style: fT(11, FontWeight.w800, const Color(0xFF9F1239))),
                ),
              Text(pesosT(p.precio), style: fT(14.5, FontWeight.w800, TPc.tinta)),
            ]),
          ),
        ),
      ),
    );
  }

  // ── Paso 2 · fecha ───────────────────────────────────────

  Widget _paso2Fecha() {
    final l = _s.fechaLimite == null ? null : DateTime.tryParse(_s.fechaLimite!);
    final dl = l == null ? null : _dia(l).difference(_hoy).inDays;
    final extra = l == null ? 'no tenía fecha' : (dl! < 0 ? 'venció el ${_corta(l)}' : 'vence el ${_corta(l)}');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _etiqueta('¿CUÁNTOS DÍAS MÁS LE DAS?', extra),
      Row(children: [
        for (final n in const [8, 15, 30, 60]) ...[
          if (n != 8) const SizedBox(width: 10),
          Expanded(child: _botonDias(n)),
        ],
      ]),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        decoration: BoxDecoration(
          color: _otraFecha != null ? const Color(0xFFECFEFF) : const Color(0xFFF7FDFA),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _otraFecha != null ? const Color(0xFF06B6D4) : TPc.borde, width: _otraFecha != null ? 2 : 1),
        ),
        child: Row(children: [
          const IconoPropio('sep_calendario', tam: 30, radio: 9, sombra: false),
          const SizedBox(width: 10),
          Expanded(
            child: Text(_otraFecha == null ? '¿Otra fecha? Elígela en el calendario' : 'Elegiste ${_larga(_otraFecha!)}',
                style: fT(13.5, _otraFecha == null ? FontWeight.w500 : FontWeight.w800, TPc.tintaSuave)),
          ),
          OutlinedButton(
            key: const Key('cs_otra_fecha'),
            onPressed: _otraFechaCal,
            style: OutlinedButton.styleFrom(
              foregroundColor: TPc.verde,
              side: const BorderSide(color: TPc.bordeFuerte),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              textStyle: fT(13, FontWeight.w700, TPc.verde),
            ),
            child: const Text('Abrir calendario'),
          ),
        ]),
      ),
      const SizedBox(height: 6),
    ]);
  }

  Widget _botonDias(int n) {
    final on = _dias == n && _otraFecha == null;
    return InkWell(
      key: Key('cs_dias_$n'),
      borderRadius: BorderRadius.circular(16),
      onTap: () => setState(() {
        _dias = n;
        _otraFecha = null;
      }),
      child: Container(
        height: 92,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: on ? const Color(0xFF0E7490) : const Color(0xFFA5F3FC), width: 2),
          color: on ? null : const Color(0xFFECFEFF),
          gradient: on ? const LinearGradient(colors: [Color(0xFF0E7490), Color(0xFF06B6D4)]) : null,
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('+$n', style: fT(26, FontWeight.w800, on ? Colors.white : const Color(0xFF155E75))),
          Text('días · ${_corta(_hoy.add(Duration(days: n)))}',
              style: fT(12, FontWeight.w700, on ? const Color(0xFFCFFAFE) : const Color(0xFF0E7490))),
        ]),
      ),
    );
  }

  // ── Paso 3 ───────────────────────────────────────────────

  Widget _paso3() {
    if (_tipo == 'pago' && _cargandoPrevia) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 60),
        child: Center(child: CircularProgressIndicator(color: _turquesa)),
      );
    }
    final (antesIco, antes, antesSub, ahoraIco, ahora, ahoraSub) = switch (_tipo) {
      'pago' => (
          _medio(_abono!.metodoPago).icono,
          [_abono!.metodoPago, if ((_abono!.cuentaNombre ?? '').isNotEmpty) _abono!.cuentaNombre!].join(' · '),
          'Pago de ${pesosT(_abono!.monto)} · ${_corta(_abono!.createdAt)}',
          _medio(_metodo!).icono,
          '${_previa?['despues'] ?? _medio(_metodo!).nombre}',
          'Pago de ${pesosT(_abono!.monto)} · ${_corta(_abono!.createdAt)}',
        ),
      'producto' => (
          'sep_producto_turquesa',
          '${_detalle!.productoNombre}${_detalle!.cantidad == 1 ? '' : ' ×${_cant(_detalle!.cantidad)}'}',
          '${pesosT(_detalle!.subtotal)} · vuelve al inventario',
          'sep_producto_turquesa',
          '${_nuevo!.nombre}${_detalle!.cantidad == 1 ? '' : ' ×${_cant(_detalle!.cantidad)}'}',
          '${pesosT(_nuevo!.precio * _detalle!.cantidad)} · queda apartado',
        ),
      _ => (
          'sep_calendario',
          _s.fechaLimite == null ? 'Sin fecha' : 'Límite ${_corta(DateTime.parse(_s.fechaLimite!))}',
          _s.fechaLimite == null ? 'no tenía fecha límite' : _vencioTexto(),
          'sep_calendario',
          _larga(_fechaNueva!),
          '${_fechaNueva!.difference(_hoy).inDays} días desde hoy',
        ),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF7FAF9),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFB8C7C0), width: 1.5),
            ),
            child: Row(children: [
              Opacity(opacity: .75, child: IconoPropio(antesIco, tam: 46, radio: 12, sombra: false)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('ANTES', style: fEtiqueta()),
                  Text(antes, key: const Key('cs_antes'), maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: fT(16, FontWeight.w800, TPc.tintaTenue, deco: TextDecoration.lineThrough)),
                  Text(antesSub, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(12, FontWeight.w500, TPc.tintaTenue)),
                ]),
              ),
            ]),
          ),
        ),
        Container(
          width: 42,
          height: 42,
          margin: const EdgeInsets.symmetric(horizontal: 10),
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(colors: [TPc.verdeVivo, _turquesa]),
            boxShadow: [BoxShadow(color: Color(0x5910B981), blurRadius: 16, offset: Offset(0, 6))],
          ),
          child: const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 22),
        ),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(colors: [_turquesaOsc, _turquesa]),
              boxShadow: const [BoxShadow(color: Color(0x470F766E), blurRadius: 20, offset: Offset(0, 8))],
            ),
            child: Row(children: [
              IconoPropio(ahoraIco, tam: 46, radio: 12, sombra: false),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('AHORA', style: fEtiqueta(const Color(0xFFCCFBF1))),
                  Text(ahora, key: const Key('cs_ahora'), maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: fT(16, FontWeight.w800, Colors.white)),
                  Text(ahoraSub, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(12, FontWeight.w500, const Color(0xFFCCFBF1))),
                ]),
              ),
            ]),
          ),
        ),
      ]),
      const SizedBox(height: 12),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: _resultado()),
      const SizedBox(height: 12),
      _etiqueta('¿POR QUÉ?', _tipo == 'pago' ? 'obligatorio' : 'opcional'),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final t in switch (_tipo) {
          'pago' => const ['Pagó por Nequi', 'Pagó con tarjeta', 'Pagó en efectivo', 'Se equivocó de botón'],
          'producto' => const ['Otra talla', 'Otro color', 'Cambió de idea'],
          _ => const ['Pidió más tiempo', 'Le pagan a fin de mes'],
        })
          InkWell(
            borderRadius: BorderRadius.circular(99),
            onTap: () => setState(() => _motivo.text = t),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: TPc.tealFondo, borderRadius: BorderRadius.circular(99)),
              child: Text(t, style: fT(12, FontWeight.w700, _turquesaTinta)),
            ),
          ),
      ]),
      const SizedBox(height: 7),
      TextField(
        key: const Key('cs_motivo'),
        controller: _motivo,
        maxLength: 200,
        onChanged: (_) => setState(() {}),
        style: fT(13.5, FontWeight.w500, TPc.tinta),
        decoration: InputDecoration(
          isDense: true,
          counterText: '',
          hintText: _tipo == 'pago' ? 'Ej.: pagó por Nequi y la cajera marcó efectivo' : 'Escribe el motivo (si quieres)',
          hintStyle: fT(13.5, FontWeight.w400, TPc.tintaTenue),
          filled: true,
          fillColor: const Color(0xFFF7FDFA),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: TPc.bordeFuerte, width: 1.5)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: TPc.verdeVivo, width: 2)),
        ),
      ),
      const SizedBox(height: 6),
    ]);
  }

  String _vencioTexto() {
    final l = _dia(DateTime.parse(_s.fechaLimite!));
    final d = l.difference(_hoy).inDays;
    if (d < -1) return 'venció hace ${-d} días';
    if (d == -1) return 'venció ayer';
    if (d == 0) return 'vence hoy';
    return 'faltaban $d días';
  }

  Widget _tarjeta(String k, String etiqueta, String valor, String sub, List<Color> fondo, Color suave) => Expanded(
        child: Container(
          key: Key(k),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), gradient: LinearGradient(colors: fondo)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(etiqueta, style: fEtiqueta(suave)),
            Text(valor, style: fT(20, FontWeight.w800, Colors.white)),
            Text(sub, style: fT(12, FontWeight.w500, suave)),
          ]),
        ),
      );

  static const _gRojo = [Color(0xFF9F1239), Color(0xFFBE123C)];
  static const _gVerde = [Color(0xFF064E3B), Color(0xFF047857)];
  static const _gTurq = [Color(0xFF134E4A), Color(0xFF0F766E)];
  static const _gCian = [Color(0xFF0E7490), Color(0xFF06B6D4)];

  List<Color> _gDe(num d) => d.abs() < 1 ? _gVerde : (d < 0 ? _gRojo : _gTurq);
  Color _sDe(num d) => d.abs() < 1 ? const Color(0xFFA7F3D0) : (d < 0 ? const Color(0xFFFECDD3) : const Color(0xFFCCFBF1));

  List<Widget> _resultado() {
    switch (_tipo) {
      case 'pago':
        final t = _previa?['turno'] is Map ? Map<String, dynamic>.from(_previa!['turno'] as Map) : null;
        if (t == null) {
          return [
            _tarjeta('cs_turno_antes', 'CAJA', 'No entró a ninguna caja', 'se registró sin turno abierto', _gCian, const Color(0xFFCFFAFE)),
            const SizedBox(width: 12),
            _tarjeta('cs_turno_despues', 'CON EL CAMBIO', 'Solo cambia el pago', 'en el separado y en las cuentas', _gVerde, const Color(0xFFA7F3D0)),
          ];
        }
        if (t['diferencia_antes'] == null) {
          return [
            _tarjeta('cs_turno_antes', 'TURNO #${t['id']}', t['estado'] == 'abierta' ? 'Sigue abierto' : 'Sin cuadre guardado',
                'de ${t['empleado'] ?? ''}'.trim(), _gCian, const Color(0xFFCFFAFE)),
            const SizedBox(width: 12),
            _tarjeta('cs_turno_despues', 'CON EL CAMBIO', 'El cierre lo cuenta bien',
                'el efectivo esperado se ajusta solo', _gVerde, const Color(0xFFA7F3D0)),
          ];
        }
        final da = t['diferencia_antes'] as num;
        final dd = t['diferencia_despues'] as num;
        final dia = DateTime.tryParse('${t['fecha']}');
        return [
          _tarjeta('cs_turno_antes', 'TURNO #${t['id']}${dia == null ? '' : ' · ${_corta(dia)}'} HOY DICE'.toUpperCase(), _cuadre(da),
              'debía haber ${pesosT(t['debia_antes'] as num)} · contaron ${pesosT(t['contado'] as num)}', _gDe(da), _sDe(da)),
          const SizedBox(width: 12),
          _tarjeta('cs_turno_despues', 'CON EL CAMBIO QUEDA', _cuadre(dd),
              'debía haber ${pesosT(t['debia_despues'] as num)} · contaron ${pesosT(t['contado'] as num)}', _gDe(dd), _sDe(dd)),
        ];
      case 'producto':
        final total = _totalCon(_nuevo!);
        final dif = total - _s.total;
        return [
          _tarjeta('cs_vale', 'VALE EL SEPARADO', '${pesosT(_s.total)} → ${pesosT(total)}', 'ya pagó ${pesosT(_s.abonoAcumulado)}',
              _gTurq, const Color(0xFFCCFBF1)),
          const SizedBox(width: 12),
          _tarjeta('cs_falta', 'LE FALTARÁ', pesosT(total - _s.abonoAcumulado),
              dif.abs() < 1 ? 'lo mismo que antes' : (dif > 0 ? '${pesosT(dif)} más que antes' : '${pesosT(-dif)} menos que antes'),
              _gVerde, const Color(0xFFA7F3D0)),
        ];
      default:
        return [
          _tarjeta('cs_falta', 'LE FALTA', pesosT(_s.saldoPendiente), 'pagó ${pesosT(_s.abonoAcumulado)} de ${pesosT(_s.total)}',
              _gCian, const Color(0xFFCFFAFE)),
          const SizedBox(width: 12),
          _tarjeta('cs_plazo', 'TIENE PARA PAGAR', '${_fechaNueva!.difference(_hoy).inDays} días', 'hasta el ${_corta(_fechaNueva!)}',
              _gVerde, const Color(0xFFA7F3D0)),
        ];
    }
  }

  // ── Pie: consejo y botones ───────────────────────────────

  (String, Color, Color, Color) get _consejo {
    if (_paso == 1) {
      return (
        'si la clienta ya no lo quiere, eso no es un cambio: ábrelo en «Ver la ficha completa» y usa «Cancelar separado»; lo que abonó queda como bono.',
        TPc.rojoFondo, TPc.rojoSuave, const Color(0xFF9F1239),
      );
    }
    final (fondo, borde, tinta) = switch (_tipo) {
      'pago' => (_turquesaFondo, const Color(0xFF99F6E4), _turquesaTinta),
      'producto' => (const Color(0xFFECFDF5), TPc.bordeFuerte, const Color(0xFF065F46)),
      _ => (const Color(0xFFECFEFF), const Color(0xFFA5F3FC), const Color(0xFF155E75)),
    };
    final t = _paso == 2
        ? switch (_tipo) {
            'pago' => 'antes de cambiarlo, mira el comprobante de Nequi o el recibo del datáfono para estar seguro.',
            'producto' => 'puedes escanear la etiqueta del producto nuevo. Los que valen menos de lo que ya pagó salen apagados.',
            _ => 'puedes darle hasta 120 días desde hoy. Si se le pasa otra vez, sale en «Vencidos».',
          }
        : switch (_tipo) {
            'pago' => 'el formato diario y los reportes de ese día se arreglan solos. Queda anotado que tú lo cambiaste.',
            'producto' => 'lo que tenía separado vuelve al inventario apenas guardes, y lo nuevo queda apartado.',
            _ => 'puedes recordarle por WhatsApp con el botón del chat del separado.',
          };
    return (t, fondo, borde, tinta);
  }

  Widget _pie() {
    final (t, fondo, borde, tinta) = _consejo;
    final guardar = _paso == 3;
    final texto = guardar
        ? switch (_tipo) { 'pago' => 'Guardar el cambio de pago', 'producto' => 'Cambiar el producto', _ => 'Guardar la nueva fecha' }
        : (_paso == 1 && _tipo == null ? 'Elige una opción' : 'Siguiente');
    final activo = _puedeSeguir;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
      child: Row(children: [
        Expanded(
          child: Container(
            key: const Key('cs_consejo'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(14), border: Border.all(color: borde)),
            child: Row(children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.lightbulb_outline_rounded, size: 19, color: tinta),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  TextSpan(text: 'Consejo: ', style: fT(12.5, FontWeight.w800, tinta), children: [
                    TextSpan(text: t, style: fT(12.5, FontWeight.w500, tinta, alto: 1.4)),
                  ]),
                ),
              ),
            ]),
          ),
        ),
        if (_paso > 1) ...[
          const SizedBox(width: 12),
          SizedBox(
            width: 120,
            height: 48,
            child: OutlinedButton(
              key: const Key('cs_atras'),
              onPressed: _guardando ? null : () => _cambiarPaso(_paso - 1),
              style: OutlinedButton.styleFrom(
                foregroundColor: TPc.tintaSuave,
                side: const BorderSide(color: TPc.borde),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                textStyle: fT(14, FontWeight.w700, TPc.tintaSuave),
              ),
              child: const Text('← Atrás'),
            ),
          ),
        ],
        const SizedBox(width: 12),
        SizedBox(
          width: 270,
          height: 48,
          child: Material(
            borderRadius: BorderRadius.circular(14),
            color: activo ? null : const Color(0xFFE5EEEA),
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: activo ? const LinearGradient(colors: [TPc.verde, TPc.verdeVivo]) : null,
                boxShadow: activo ? const [BoxShadow(color: Color(0x59047857), blurRadius: 20, offset: Offset(0, 8))] : null,
              ),
              child: InkWell(
                key: const Key('cs_siguiente'),
                borderRadius: BorderRadius.circular(14),
                onTap: !activo ? null : (guardar ? _guardar : () => _cambiarPaso(_paso + 1)),
                child: Center(
                  child: _guardando
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                      : Row(mainAxisSize: MainAxisSize.min, children: [
                          if (guardar) ...[
                            Icon(Icons.check_rounded, size: 19, color: activo ? Colors.white : const Color(0xFF9AA8A1)),
                            const SizedBox(width: 6),
                          ],
                          Text(texto, style: fT(15, FontWeight.w800, activo ? Colors.white : const Color(0xFF9AA8A1))),
                          if (!guardar && texto == 'Siguiente') ...[
                            const SizedBox(width: 6),
                            const Icon(Icons.arrow_forward_rounded, size: 19, color: Colors.white),
                          ],
                        ]),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
