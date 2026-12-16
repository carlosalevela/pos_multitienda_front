import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/separado.dart';
import '../../models/sesion_caja.dart';
import '../../theme/app_colors.dart';
import '../admin_inicio/dock_escritorio.dart' show IconoModulo;
import '../admin_inicio/inicio_escritorio.dart' show pesos;
import '../login/cielo_del_dia.dart' show saludoDe, horaCorta;

/// Inicio del cajero en el computador, como tablero.
///
/// Caja abierta: franja con el turno y «Nueva venta», las cifras del turno,
/// las ventas por hora, cómo le pagaron, las últimas ventas, los separados que
/// necesitan algo y los atajos. Caja cerrada: la tarjeta para abrirla ahí
/// mismo (la de Caja), cómo va la tienda hoy, revisar los equipos, los
/// separados que necesitan algo y los atajos.
///
/// Si hay alto (computador normal), todo cabe sin desplazar y se reparte el
/// espacio; si no, se desplaza con alturas fijas.
/// Acomoda la tarjeta de abrir la caja y la de revisar los equipos.
typedef ArmarAbrirCaja = Widget Function(BuildContext context, Widget tarjeta, Widget revisa);

class InicioCajeroEscritorio extends StatelessWidget {
  final String nombre;
  final SesionCaja? sesion;
  final List<Separado> separados;

  /// Ventas de hoy de la tienda, como las da `/ventas/lista/`.
  final List<Map<String, dynamic>> ventas;
  final int fiadosHoy;
  final double fiadoTotal;
  final bool cargando;
  final String? error;
  final ValueChanged<String> onNavigate;
  final ValueChanged<int> onAbrirSeparado;
  final VoidCallback onActualizar;
  final DateTime? ahora; // para pruebas

  /// Con la caja cerrada: arma la tarjeta para abrirla (con su estado) y se
  /// la pasa a [ArmarAbrirCaja]. Sin esto, la tarjeta solo lleva a Caja.
  final Widget Function(ArmarAbrirCaja armar)? abrirCaja;

  const InicioCajeroEscritorio({
    super.key,
    required this.nombre,
    required this.sesion,
    required this.separados,
    this.ventas = const [],
    required this.fiadosHoy,
    required this.fiadoTotal,
    required this.cargando,
    required this.onNavigate,
    required this.onAbrirSeparado,
    required this.onActualizar,
    this.error,
    this.ahora,
    this.abrirCaja,
  });

  static const _tinta = AppColors.tinta;
  static const _suave = AppColors.tintaSuave;
  static const _tenue = AppColors.tintaTenue;
  static const _sep = 12.0;

  TextStyle _f(double t, FontWeight w, Color c, {double? alto, double? espacio}) =>
      GoogleFonts.inter(fontSize: t, fontWeight: w, color: c, height: alto, letterSpacing: espacio);

  bool get _abierta => sesion?.abierta ?? false;
  String get _primero => nombre.trim().split(' ').first;

  // ── Datos de las ventas ────────────────────────────────────────────

  static double _num(Object? v) => double.tryParse('${v ?? 0}') ?? 0;

  static DateTime? _fecha(Map<String, dynamic> v) => DateTime.tryParse('${v['created_at'] ?? ''}')?.toLocal();

  /// Ventas completadas: las del turno con la caja abierta, las de hoy si no.
  List<Map<String, dynamic>> get _ventasValidas {
    final out = ventas.where((v) => '${v['estado'] ?? 'completada'}' == 'completada');
    if (!_abierta) return out.toList();
    final id = sesion!.id;
    return out.where((v) => v['sesion_caja'] == null || '${v['sesion_caja']}' == '$id').toList();
  }

  /// Cuánto entró por cada forma de pago (las ventas en dos formas se reparten).
  static Map<String, double> porMetodo(List<Map<String, dynamic>> ventas) {
    final m = <String, double>{};
    void suma(String k, double v) => m[k] = (m[k] ?? 0) + v;
    String clave(String metodo) => switch (metodo) {
          'efectivo' => 'efectivo',
          'transferencia' => 'transferencia',
          'tarjeta' => 'tarjeta',
          'bono' => 'bono',
          'credito' => 'fiado',
          _ => 'otro',
        };
    for (final v in ventas) {
      final total = _num(v['total']);
      if (v['a_credito'] == true) {
        suma('fiado', total);
        continue;
      }
      final pagos = (v['pagos'] as List?) ?? const [];
      if (pagos.isNotEmpty) {
        for (final p in pagos) {
          if (p is Map) suma(clave('${p['metodo']}'), _num(p['monto']));
        }
      } else {
        suma(clave('${v['metodo_pago'] ?? ''}'), total);
      }
    }
    m.removeWhere((_, v) => v <= 0);
    return m;
  }

  // ── Armado ────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final t = ahora ?? DateTime.now();
    return LayoutBuilder(builder: (context, c) {
      final ancho = c.maxWidth >= 1000;
      final lleno = ancho && c.maxHeight >= 560;
      final lado = c.maxWidth >= 1100 ? 28.0 : 20.0;

      // Una fila de tarjetas: con alto, se reparte; sin alto, mide [fijo].
      Widget fila(List<Widget> hijos, List<int> flex, double fijo) {
        if (!ancho) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < hijos.length; i++) ...[
              if (i > 0) const SizedBox(height: _sep),
              SizedBox(height: fijo, child: hijos[i]),
            ],
          ]);
        }
        final r = Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < hijos.length; i++) ...[
            if (i > 0) const SizedBox(width: _sep),
            Expanded(flex: flex[i], child: hijos[i]),
          ],
        ]);
        return lleno ? r : SizedBox(height: fijo, child: r);
      }

      Widget repartido(int flex, Widget w) => lleno ? Expanded(flex: flex, child: w) : w;

      final hijos = <Widget>[
        if (error != null) ...[_error(), const SizedBox(height: 10)],
        if (_abierta) ...[
          _franjaAbierta(t),
          const SizedBox(height: 10),
          _cifras(ancho),
          const SizedBox(height: 10),
          repartido(42, fila([_ventasPorHora(t), _comoPagaron()], const [2, 1], 210)),
          const SizedBox(height: 10),
          repartido(58, fila([_ultimas(), _separados(t), _atajos(centrado: true)], const [1, 1, 1], 270)),
        ] else
          repartido(1, Builder(builder: (context) {
            // Abajo: separados y atajos con alto fijo; arriba, lo que sobre.
            final bajo = ((c.maxHeight - 26) * .34).clamp(190.0, 236.0);
            Widget armar(BuildContext context, Widget tarjeta, Widget? revisa) {
              final derecha = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: _hoyTienda(t)),
                if (revisa != null) ...[const SizedBox(height: _sep), revisa],
              ]);
              final arriba = fila([KeyedSubtree(key: const Key('cajero_caja_cerrada'), child: tarjeta), derecha],
                  const [3, 2], 440);
              final abajo = fila([_separados(t, letra: true), _atajos(centrado: true)], const [3, 2], 230);
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (lleno) Expanded(child: arriba) else arriba,
                const SizedBox(height: _sep),
                if (lleno) SizedBox(height: bajo, child: abajo) else abajo,
              ]);
            }

            return abrirCaja?.call(armar) ?? armar(context, _irACaja(t), null);
          })),
      ];
      final columna = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: hijos);
      final cuerpo = Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1400),
          child: Padding(padding: EdgeInsets.fromLTRB(lado, 14, lado, 12), child: columna),
        ),
      );
      return lleno ? cuerpo : SingleChildScrollView(child: cuerpo);
    });
  }

  // ── Piezas comunes ─────────────────────────────────────────────────

  Widget _error() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF1F2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFFECDD3)),
        ),
        child: Row(children: [
          const Icon(Icons.error_outline_rounded, color: Color(0xFFBE123C), size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(error!, style: _f(13, FontWeight.w600, const Color(0xFFBE123C)))),
          TextButton(onPressed: onActualizar, child: const Text('Reintentar')),
        ]),
      );

  Widget _botonActualizar(Color color, {bool bajito = false}) => Tooltip(
        message: 'Actualizar',
        child: IconButton(
          key: const Key('cajero_actualizar'),
          visualDensity: bajito ? VisualDensity.compact : null,
          padding: bajito ? EdgeInsets.zero : null,
          constraints: bajito ? const BoxConstraints.tightFor(width: 28, height: 22) : null,
          onPressed: cargando ? null : onActualizar,
          icon: cargando
              ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: color))
              : Icon(Icons.refresh_rounded, size: 20, color: color),
        ),
      );

  Widget _tarjeta({required Widget child, Key? key, EdgeInsets? padding}) => Container(
        key: key,
        padding: padding ?? const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.mentaClara),
        ),
        child: child,
      );

  Widget _titulo(String texto, {String? accion, VoidCallback? onAccion, Widget? derecha}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Expanded(
            child: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: _f(14, FontWeight.w800, _tinta)),
          ),
          ?derecha,
          if (accion != null)
            InkWell(
              onTap: onAccion,
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text('$accion →', style: _f(12, FontWeight.w700, AppColors.verdeMedio)),
              ),
            ),
        ]),
      );

  /// Texto centrado para cuando una tarjeta no tiene nada que mostrar.
  Widget _vacio(String emoji, String texto) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(emoji, style: const TextStyle(fontSize: 26)),
          const SizedBox(height: 6),
          Text(texto, textAlign: TextAlign.center, style: _f(13, FontWeight.w600, _tenue)),
        ]),
      );

  /// Lista que se desplaza dentro de la tarjeta cuando no cabe.
  Widget _lista(List<Widget> filas) => Expanded(
        child: ListView(padding: EdgeInsets.zero, children: filas),
      );

  // ── Caja abierta ──────────────────────────────────────────────────

  Widget _franjaAbierta(DateTime t) {
    final ap = sesion!.fecha_apertura.toLocal();
    final d = t.difference(ap);
    final dur = d.inHours > 0 ? '${d.inHours} h ${d.inMinutes.remainder(60)} min' : '${d.inMinutes} min';
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 12, 12, 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [AppColors.verdeOscuro, AppColors.verdeMedio, AppColors.verde]),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(color: Color(0x2E064E3B), blurRadius: 22, offset: Offset(0, 8))],
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(_primero.isEmpty ? '${saludoDe(t)} 👋' : '${saludoDe(t)}, $_primero 👋',
                key: const Key('cajero_saludo'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _f(21, FontWeight.w800, Colors.white, espacio: -0.3)),
            const SizedBox(height: 5),
            Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .16), borderRadius: BorderRadius.circular(99)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 7, height: 7,
                      decoration: const BoxDecoration(color: Color(0xFF4ADE80), shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Text('Caja abierta', style: _f(12, FontWeight.w700, Colors.white)),
                ]),
              ),
              Text('desde las ${horaCorta(ap)} · llevas $dur de turno',
                  key: const Key('cajero_turno'), style: _f(13, FontWeight.w500, AppColors.borde)),
            ]),
          ]),
        ),
        const SizedBox(width: 8),
        _botonActualizar(AppColors.mentaClara),
        const SizedBox(width: 6),
        OutlinedButton(
          key: const Key('cajero_ir_caja'),
          onPressed: () => onNavigate('cash'),
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            side: BorderSide(color: Colors.white.withValues(alpha: .35), width: 1.5),
            fixedSize: const Size.fromHeight(42),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            textStyle: _f(14, FontWeight.w700, Colors.white),
          ),
          child: const Text('Ir a la caja'),
        ),
        const SizedBox(width: 10),
        FilledButton(
          key: const Key('cajero_nueva_venta'),
          onPressed: () => onNavigate('pos'),
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: AppColors.verdeOscuro,
            fixedSize: const Size.fromHeight(42),
            padding: const EdgeInsets.fromLTRB(6, 0, 18, 0),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            elevation: 2,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const IconoModulo(icono: 'vender', fondo: AppColors.mentaClara, tam: 30),
            const SizedBox(width: 9),
            Text('Nueva venta', style: _f(15, FontWeight.w800, AppColors.verdeOscuro)),
          ]),
        ),
      ]),
    );
  }

  Widget _cifra(Key key, String icono, Color fondo, String nombre, String valor, String detalle,
      {Color colorDetalle = _suave, VoidCallback? onTap}) {
    final contenido = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: Row(children: [
        IconoModulo(icono: icono, fondo: fondo, tam: 38),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: _f(12, FontWeight.w600, _tenue)),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(valor, style: _f(21, FontWeight.w800, _tinta, espacio: -0.4, alto: 1.2)),
            ),
            Text(detalle, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: _f(11.5, FontWeight.w500, colorDetalle)),
          ]),
        ),
        if (onTap != null) const Icon(Icons.arrow_forward_rounded, size: 16, color: AppColors.verdeMedio),
      ]),
    );
    if (onTap == null) return KeyedSubtree(key: key, child: contenido);
    return MouseRegion(
      key: key,
      cursor: SystemMouseCursors.click,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: contenido),
    );
  }

  Widget _cifras(bool ancho) {
    final s = sesion!;
    String n(int v, String uno, String varios) => v == 1 ? '1 $uno' : '$v $varios';
    final ventas = s.numTransacciones;
    final cifras = <Widget>[
      _cifra(const Key('cajero_vendido'), 'vender', const Color(0xFFD1FAE5), 'Vendido en tu turno',
          pesos(s.ventasTotal),
          ventas == 0
              ? 'todavía no hay ventas'
              : '${n(ventas, 'venta', 'ventas')} · promedio ${pesos(s.ventasTotal / ventas)}'),
      _cifra(const Key('cajero_en_caja'), 'caja', const Color(0xFFCCFBF1), 'Debe haber en la caja',
          pesos(s.montoEsperado), 'base ${pesos(s.saldo_inicial)} + lo del turno', onTap: () => onNavigate('cash')),
      _cifra(const Key('cajero_gastos'), 'gastos', const Color(0xFFE0F2FE), 'Gastos del turno',
          pesos(s.gastosTotal), s.numGastos == 0 ? 'sin gastos' : n(s.numGastos, 'gasto', 'gastos')),
      if (fiadosHoy > 0)
        _cifra(const Key('cajero_fiado'), 'clientes', const Color(0xFFEDE9FE), 'Fiado hoy', pesos(fiadoTotal),
            n(fiadosHoy, 'venta a crédito', 'ventas a crédito'), colorDetalle: const Color(0xFF6D28D9))
      else
        _cifra(const Key('cajero_abonos'), 'separados', const Color(0xFFD1FAE5), 'Abonos del turno',
            pesos(s.abonosTotal), s.numAbonos == 0 ? 'sin abonos todavía' : n(s.numAbonos, 'abono', 'abonos'),
            onTap: () => onNavigate('separados')),
    ];
    const raya = VerticalDivider(width: 1, thickness: 1, color: AppColors.mentaClara);
    Widget filaDe(List<Widget> ws) => IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < ws.length; i++) ...[if (i > 0) raya, Expanded(child: ws[i])],
          ]),
        );
    return _tarjeta(
      key: const Key('cajero_cifras'),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: ancho
          ? filaDe(cifras)
          : Column(children: [
              filaDe(cifras.sublist(0, 2)),
              const Divider(height: 16, color: AppColors.mentaClara),
              filaDe(cifras.sublist(2)),
            ]),
    );
  }

  static String _hora12(int h) => '${h % 12 == 0 ? 12 : h % 12}';
  static String _horaLarga(int h) => '${_hora12(h)} ${h < 12 ? 'a. m.' : 'p. m.'}';

  Widget _ventasPorHora(DateTime t) {
    final ap = sesion!.fecha_apertura.toLocal();
    final fin = DateTime(t.year, t.month, t.day, t.hour);
    var inicio = DateTime(ap.year, ap.month, ap.day, ap.hour);
    if (fin.difference(inicio).inHours > 11) inicio = fin.subtract(const Duration(hours: 11));
    if (inicio.isAfter(fin)) inicio = fin;
    final horas = <DateTime>[
      for (var h = inicio; !h.isAfter(fin); h = h.add(const Duration(hours: 1))) h,
    ];
    final valores = List<double>.filled(horas.length, 0);
    final cuantas = List<int>.filled(horas.length, 0);
    for (final v in _ventasValidas) {
      final f = _fecha(v);
      if (f == null) continue;
      final i = DateTime(f.year, f.month, f.day, f.hour).difference(inicio).inHours;
      if (i < 0 || i >= horas.length) continue;
      valores[i] += _num(v['total']);
      cuantas[i]++;
    }
    final tope = valores.fold<double>(0, math.max);
    final mejor = tope > 0 ? valores.indexOf(tope) : -1;
    return _tarjeta(
      key: const Key('cajero_por_hora'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _titulo('📈 Tus ventas por hora',
            derecha: mejor < 0
                ? null
                : Text.rich(
                    TextSpan(children: [
                      const TextSpan(text: 'mejor hora: '),
                      TextSpan(text: _horaLarga(horas[mejor].hour), style: _f(12, FontWeight.w800, _tinta)),
                    ]),
                    style: _f(12, FontWeight.w500, _tenue),
                  )),
        Expanded(
          child: tope <= 0
              ? _vacio('🕐', 'Todavía no hay ventas en este turno.\nAquí verás cómo van por hora.')
              : LayoutBuilder(builder: (_, c) {
                  final altoBarra = math.max(0.0, c.maxHeight - 42);
                  return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    for (var i = 0; i < horas.length; i++)
                      Expanded(
                        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                          if (i == mejor)
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(pesos(valores[i]), style: _f(10.5, FontWeight.w800, _tinta)),
                            )
                          else
                            const SizedBox(height: 13),
                          const SizedBox(height: 3),
                          Tooltip(
                            message: '${_horaLarga(horas[i].hour)} · ${pesos(valores[i])}'
                                ' · ${cuantas[i] == 1 ? '1 venta' : '${cuantas[i]} ventas'}',
                            child: Container(
                              key: Key('barra_$i'),
                              width: math.min(30, c.maxWidth / horas.length * .58),
                              height: math.max(3, altoBarra * valores[i] / tope),
                              decoration: BoxDecoration(
                                color: i == horas.length - 1
                                    ? AppColors.verdeMedio
                                    : valores[i] > 0
                                        ? AppColors.mentaMedia
                                        : AppColors.mentaClara,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(i == horas.length - 1 ? 'ahora' : _hora12(horas[i].hour),
                              style: _f(11, i == horas.length - 1 ? FontWeight.w800 : FontWeight.w500,
                                  i == horas.length - 1 ? _tinta : _tenue)),
                        ]),
                      ),
                  ]);
                }),
        ),
      ]),
    );
  }

  static const _metodos = [
    ('efectivo', '💵', 'Efectivo', Color(0xFF059669)),
    ('transferencia', '📱', 'Transferencia', Color(0xFF0D9488)),
    ('tarjeta', '💳', 'Tarjeta', Color(0xFF0EA5E9)),
    ('bono', '🎁', 'Bono', Color(0xFFDB2777)),
    ('fiado', '🤝', 'Fiado', Color(0xFF7C3AED)),
    ('otro', '🔀', 'Otro', Color(0xFF6B7A73)),
  ];

  Widget _comoPagaron() {
    final m = porMetodo(_ventasValidas);
    final total = m.values.fold<double>(0, (a, b) => a + b);
    return _tarjeta(
      key: const Key('cajero_como_pagaron'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _titulo('💳 Cómo te pagaron'),
        Expanded(
          child: total <= 0
              ? _vacio('💳', 'Cuando cobres, aquí ves\ncuánto entró por cada forma.')
              : SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final (k, emoji, nombre, color) in _metodos)
                      if ((m[k] ?? 0) > 0)
                        Padding(
                          key: Key('pago_$k'),
                          padding: const EdgeInsets.only(bottom: 11),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Row(children: [
                              Text(emoji, style: const TextStyle(fontSize: 14)),
                              const SizedBox(width: 8),
                              Expanded(child: Text(nombre, style: _f(13, FontWeight.w600, _suave))),
                              Text(pesos(m[k]!), style: _f(13.5, FontWeight.w800, _tinta)),
                              SizedBox(
                                width: 40,
                                child: Text('${(m[k]! / total * 100).round()}%',
                                    textAlign: TextAlign.right, style: _f(11.5, FontWeight.w500, _tenue)),
                              ),
                            ]),
                            const SizedBox(height: 5),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: m[k]! / total,
                                minHeight: 7,
                                color: color,
                                backgroundColor: AppColors.mentaSuave,
                              ),
                            ),
                          ]),
                        ),
                  ]),
                ),
        ),
      ]),
    );
  }

  static String _emojiVenta(Map<String, dynamic> v) {
    if (v['a_credito'] == true) return '🤝';
    final m = '${v['metodo_pago'] ?? ''}';
    if (m.startsWith('bono')) return '🎁';
    return switch (m) {
      'efectivo' => '💵',
      'transferencia' => '📱',
      'tarjeta' => '💳',
      'mixto' => '🔀',
      _ => '🧾',
    };
  }

  Widget _ultimas() {
    final lista = [..._ventasValidas]..sort((a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'));
    return _tarjeta(
      key: const Key('cajero_ultimas'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _titulo('🧾 Últimas ventas', accion: 'Ver todas', onAccion: () => onNavigate('reports')),
        if (lista.isEmpty)
          Expanded(child: _vacio('🛒', 'Todavía no hay ventas en este turno.'))
        else
          _lista([
            for (final v in lista.take(20))
              Container(
                key: Key('ultima_${v['id']}'),
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.mentaSuave))),
                child: Row(children: [
                  Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: AppColors.mentaSuave, borderRadius: BorderRadius.circular(9)),
                    child: Text(_emojiVenta(v), style: const TextStyle(fontSize: 14)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(
                        '${v['cliente_nombre'] ?? ''}'.trim().isEmpty ? 'Sin registrar' : '${v['cliente_nombre']}'.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _f(13, FontWeight.w700, _tinta),
                      ),
                      Text(
                        [if (_fecha(v) != null) horaCorta(_fecha(v)!), if (v['numero_factura'] != null) '${v['numero_factura']}']
                            .join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _f(11.5, FontWeight.w400, _tenue),
                      ),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  Text(pesos(_num(v['total'])), style: _f(13.5, FontWeight.w800, _tinta)),
                ]),
              ),
          ]),
      ]),
    );
  }

  // ── Caja cerrada ──────────────────────────────────────────────────

  /// Si no hay cómo abrir la caja aquí (pruebas), lleva a la pantalla Caja.
  Widget _irACaja(DateTime t) => _tarjeta(
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const IconoModulo(icono: 'caja', fondo: Color(0xFFCCFBF1), tam: 56),
            const SizedBox(height: 12),
            Text(_primero.isEmpty ? saludoDe(t) : '${saludoDe(t)}, $_primero',
                key: const Key('cajero_saludo'), style: _f(13, FontWeight.w700, AppColors.verdeMedio)),
            const SizedBox(height: 4),
            Text('Tu caja está cerrada', style: _f(19, FontWeight.w800, _tinta)),
            const SizedBox(height: 14),
            FilledButton(
              key: const Key('cajero_abrir_caja'),
              onPressed: () => onNavigate('cash'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.verdeMedio,
                fixedSize: const Size.fromHeight(46),
                padding: const EdgeInsets.symmetric(horizontal: 26),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
              ),
              child: Text('Abrir caja →', style: _f(15.5, FontWeight.w800, Colors.white)),
            ),
          ]),
        ),
      );

  Widget _hoyTienda(DateTime t) {
    final hoy = _ventasValidas;
    final totalHoy = hoy.fold<double>(0, (s, v) => s + _num(v['total']));
    final pend = pendientesSeparados(separados, t);
    final listos = pend.where((p) => p.tipo == TipoPendiente.listo).length;
    Widget cifra(Key key, String icono, Color fondo, String nombre, String valor, String detalle,
            {bool aviso = false}) =>
        Expanded(
          child: Container(
            key: key,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FDFB),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: AppColors.mentaSuave),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(children: [
                  IconoModulo(icono: icono, fondo: fondo, tam: 28),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(nombre, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: _f(11.5, FontWeight.w600, _tenue, alto: 1.2)),
                  ),
                ]),
                const SizedBox(height: 5),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(valor, style: _f(20, FontWeight.w800, _tinta, alto: 1, espacio: -.3)),
                ),
                const SizedBox(height: 2),
                Text(detalle, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: _f(11.5, aviso ? FontWeight.w700 : FontWeight.w400,
                        aviso ? const Color(0xFFB45309) : _suave)),
              ],
            ),
          ),
        );
    return _tarjeta(
      key: const Key('cajero_hoy_tienda'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _titulo('🏪 Hoy en la tienda',
            derecha: _botonActualizar(AppColors.verdeMedio, bajito: true),
            accion: 'Reporte', onAccion: () => onNavigate('reports')),
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            cifra(const Key('hoy_ventas'), 'vender', const Color(0xFFD1FAE5), 'Ventas de hoy', pesos(totalHoy),
                hoy.isEmpty ? 'todavía nada' : hoy.length == 1 ? '1 venta' : '${hoy.length} ventas'),
            const SizedBox(width: 10),
            cifra(const Key('hoy_separados'), 'separados', const Color(0xFFD1FAE5), 'Separados activos',
                '${separados.length}', pend.isEmpty ? 'todo al día' : '${pend.length} necesitan algo',
                aviso: pend.isNotEmpty),
            const SizedBox(width: 10),
            cifra(const Key('hoy_listos'), 'devoluciones', const Color(0xFFFEE2E2), 'Para entregar', '$listos',
                listos == 0 ? 'ninguno listo' : 'ya pagaron todo'),
          ]),
        ),
      ]),
    );
  }

  // ── Separados y atajos (los dos estados) ──────────────────────────

  Widget _separados(DateTime t, {bool letra = false}) {
    final pend = pendientesSeparados(separados, t);
    return _tarjeta(
      key: const Key('cajero_separados'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _titulo('📌 Separados que necesitan algo',
            accion: separados.isEmpty ? 'Ir a separados' : 'Ver los ${separados.length}',
            onAccion: () => onNavigate('separados')),
        if (cargando && separados.isEmpty)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (pend.isEmpty)
          Expanded(child: _vacio('✅', 'Ningún separado necesita algo hoy.'))
        else
          _lista([for (final p in pend) _filaSeparado(p, letra: letra)]),
      ]),
    );
  }

  Widget _filaSeparado(PendienteSeparado p, {bool letra = false}) {
    final s = p.separado;
    final (fondo, color) = switch (p.tipo) {
      TipoPendiente.vencido => (const Color(0xFFFFE4E6), const Color(0xFF9F1239)),
      TipoPendiente.venceHoy => (const Color(0xFFFEF3C7), const Color(0xFF92400E)),
      TipoPendiente.vencePronto => (const Color(0xFFFEF9C3), const Color(0xFF854D0E)),
      TipoPendiente.listo => (AppColors.mentaClara, AppColors.mintDark),
    };
    final productos = s.detalles.isEmpty
        ? 'Sin productos'
        : s.detalles.length == 1
            ? s.detalles.first.productoNombre
            : '${s.detalles.first.productoNombre} + ${s.detalles.length - 1} más';
    final listo = p.tipo == TipoPendiente.listo;
    return Container(
      key: Key('sep_${s.id}'),
      padding: EdgeInsets.symmetric(vertical: letra ? 7 : 6),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.mentaSuave))),
      child: Row(children: [
        if (letra) ...[
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(10)),
            child: Text(s.clienteNombre.trim().isEmpty ? '?' : s.clienteNombre.trim()[0].toUpperCase(),
                style: _f(13, FontWeight.w800, color)),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                child: Text(s.clienteNombre.isEmpty ? 'Sin nombre' : s.clienteNombre,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: _f(13, FontWeight.w700, _tinta)),
              ),
              const SizedBox(width: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(99)),
                child: Text(p.etiqueta, style: _f(10, FontWeight.w800, color, espacio: 0.3)),
              ),
            ]),
            const SizedBox(height: 2),
            Text.rich(
              TextSpan(children: [
                TextSpan(text: '$productos · ${p.detalle} · '),
                TextSpan(
                  text: listo ? 'pagado' : 'debe ${pesos(s.saldoPendiente)}',
                  style: _f(11.5, FontWeight.w700, _suave),
                ),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _f(11.5, FontWeight.w400, _tenue),
            ),
          ]),
        ),
        const SizedBox(width: 10),
        OutlinedButton(
          key: Key('sep_${s.id}_accion'),
          onPressed: () => onAbrirSeparado(s.id),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.verdeMedio,
            side: const BorderSide(color: AppColors.borde),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            minimumSize: const Size(72, 30),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
            textStyle: _f(11.5, FontWeight.w700, AppColors.verdeMedio),
          ),
          child: Text(listo ? 'Entregar' : 'Abonar'),
        ),
      ]),
    );
  }

  static const _atajosLista = [
    ('pos', 'vender', Color(0xFFD1FAE5), 'Vender', 'Cobrar a un cliente'),
    ('cash', 'caja', Color(0xFFCCFBF1), 'Caja', 'Gastos y cierre'),
    ('separados', 'separados', Color(0xFFD1FAE5), 'Separados', 'Abonos y entregas'),
    ('devoluciones', 'devoluciones', Color(0xFFFEE2E2), 'Devolución', 'Cambios de clientes'),
    ('clientes', 'clientes', Color(0xFFDBEAFE), 'Clientes', 'Buscar o crear'),
    ('reports', 'reportes', Color(0xFFFEF3C7), 'Reporte del turno', 'Lo que llevas hoy'),
  ];

  /// [centrado]: la tarjeta tiene alto dado y los atajos van en el medio,
  /// sin dejar el espacio libre todo abajo.
  Widget _atajos({bool centrado = false}) {
    final rejilla = LayoutBuilder(builder: (_, c) {
      final w = (c.maxWidth - 8) / 2;
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (screen, icono, fondo, nombre, desc) in _atajosLista)
          SizedBox(width: w, child: _atajo(screen, icono, fondo, nombre, desc)),
      ]);
    });
    return _tarjeta(
      key: const Key('cajero_atajos'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _titulo('⚡ Atajos'),
        if (centrado) Expanded(child: Center(child: SingleChildScrollView(child: rejilla))) else rejilla,
      ]),
    );
  }

  Widget _atajo(String screen, String icono, Color fondo, String nombre, String desc) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11), side: const BorderSide(color: AppColors.mentaClara)),
        child: InkWell(
          key: Key('atajo_$screen'),
          onTap: () => onNavigate(screen),
          borderRadius: BorderRadius.circular(11),
          hoverColor: AppColors.mentaSuave,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            child: Row(children: [
              IconoModulo(icono: icono, fondo: fondo, tam: 30),
              const SizedBox(width: 9),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: _f(13, FontWeight.w700, _tinta)),
                  Text(desc, maxLines: 1, overflow: TextOverflow.ellipsis, style: _f(11, FontWeight.w400, _tenue)),
                ]),
              ),
            ]),
          ),
        ),
      );
}

enum TipoPendiente { vencido, venceHoy, vencePronto, listo }

class PendienteSeparado {
  final Separado separado;
  final TipoPendiente tipo;
  final String etiqueta, detalle;
  final int orden;
  const PendienteSeparado(this.separado, this.tipo, this.etiqueta, this.detalle, this.orden);
}

/// Separados activos que necesitan algo hoy: vencidos, que vencen hoy o en
/// los próximos 7 días, y los ya pagados que faltan por entregar.
List<PendienteSeparado> pendientesSeparados(List<Separado> separados, DateTime ahora) {
  final hoy = DateTime(ahora.year, ahora.month, ahora.day);
  final out = <PendienteSeparado>[];
  for (final s in separados) {
    if (s.saldoPendiente <= 0) {
      out.add(PendienteSeparado(s, TipoPendiente.listo, 'LISTO', 'ya pagó todo', 1000));
      continue;
    }
    final f = s.fechaLimite == null ? null : DateTime.tryParse(s.fechaLimite!);
    if (f == null) continue;
    final dias = DateTime(f.year, f.month, f.day).difference(hoy).inDays;
    if (dias < 0) {
      final n = -dias;
      out.add(PendienteSeparado(s, TipoPendiente.vencido, 'VENCIDO',
          n == 1 ? 'venció ayer' : 'venció hace $n días', dias));
    } else if (dias == 0) {
      out.add(PendienteSeparado(s, TipoPendiente.venceHoy, 'VENCE HOY', 'el plazo termina hoy', 0));
    } else if (dias <= 7) {
      out.add(PendienteSeparado(s, TipoPendiente.vencePronto, dias == 1 ? 'VENCE MAÑANA' : 'VENCE EN $dias DÍAS',
          dias == 1 ? 'el plazo termina mañana' : 'quedan $dias días', dias));
    }
  }
  out.sort((a, b) => a.orden.compareTo(b.orden));
  return out;
}
