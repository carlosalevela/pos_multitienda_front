import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../theme/app_colors.dart';
import '../login/cielo_del_dia.dart' show saludoDe, fechaLarga;
import 'dock_escritorio.dart' show IconoModulo;

/// Inicio del administrador y del supervisor en el computador, como tablero.
///
/// Franja con el saludo, cuántas tiendas y cajas abiertas, el período y el
/// botón principal; las 5 cifras del negocio; las tiendas ahora y cómo
/// pagaron; lo que hay que revisar, los últimos movimientos y las
/// herramientas del administrador (solo las que su rol puede abrir).
/// Si hay alto, cabe sin desplazar; si no, se desplaza con alturas fijas.
class InicioAdminEscritorio extends StatelessWidget {
  /// Respuesta de /dashboard tal cual llega del servidor.
  final Map<String, dynamic> datos;
  final String nombre;
  final String periodo; // 'semanal' | 'mensual'
  final ValueChanged<String> onPeriodo;
  final VoidCallback onActualizar;
  final ValueChanged<String> onNavigate;

  /// Pantallas que este rol puede abrir; null = todas.
  final Set<String>? permitidas;
  final DateTime? ahora; // para pruebas

  const InicioAdminEscritorio({
    super.key,
    required this.datos,
    required this.nombre,
    required this.periodo,
    required this.onPeriodo,
    required this.onActualizar,
    required this.onNavigate,
    this.permitidas,
    this.ahora,
  });

  static const _tinta = AppColors.tinta;
  static const _suave = AppColors.tintaSuave;
  static const _tenue = AppColors.tintaTenue;
  static const _sep = 11.0;

  TextStyle _f(double t, FontWeight w, Color c, {double? alto, double? espacio}) =>
      GoogleFonts.inter(fontSize: t, fontWeight: w, color: c, height: alto, letterSpacing: espacio);

  bool _puede(String s) => permitidas == null || permitidas!.contains(s);

  /// Lleva a [s] solo si este rol puede abrirla.
  VoidCallback? _ir(String s) => _puede(s) ? () => onNavigate(s) : null;

  // ── Datos ──────────────────────────────────────────────────────────

  Map<String, dynamic> get _kpis => (datos['kpis'] as Map?)?.cast<String, dynamic>() ?? const {};

  double _num(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
  double? _numO(dynamic v) => v == null ? null : _num(v);

  List<Map<String, dynamic>> _lista(String k) =>
      ((datos[k] as List?) ?? const []).whereType<Map>().map((m) => m.cast<String, dynamic>()).toList();

  String get _textoPeriodo => periodo == 'semanal' ? 'esta semana' : 'este mes';

  // ── Armado ────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final t = ahora ?? DateTime.now();
    return LayoutBuilder(builder: (context, c) {
      final ancho = c.maxWidth >= 1000;
      final lleno = ancho && c.maxHeight >= 560;
      final lado = c.maxWidth >= 1100 ? 28.0 : 20.0;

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

      final columna = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _franja(t),
        const SizedBox(height: 10),
        _cifras(ancho),
        const SizedBox(height: 10),
        repartido(44, fila([_tiendas(), _comoPagaron()], const [135, 100], 250)),
        const SizedBox(height: 10),
        repartido(56, fila([_paraRevisar(), _movimientos(), _herramientas()], const [1, 1, 1], 290)),
      ]);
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

  Widget _titulo(String texto, {Widget? derecha, String? accion, VoidCallback? onAccion}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Expanded(
            child: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: _f(14, FontWeight.w800, _tinta)),
          ),
          ?derecha,
          if (accion != null && onAccion != null)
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

  Widget _vacio(String emoji, String t) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(emoji, style: const TextStyle(fontSize: 26)),
          const SizedBox(height: 6),
          Text(t, textAlign: TextAlign.center, style: _f(13, FontWeight.w600, _tenue)),
        ]),
      );

  Widget _barra(double fraccion, Color color, {double alto = 6}) => ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: Stack(children: [
          Container(height: alto, color: AppColors.mentaSuave),
          FractionallySizedBox(
            widthFactor: fraccion.clamp(0.0, 1.0),
            child: Container(height: alto, color: color),
          ),
        ]),
      );

  // ── Franja de arriba ───────────────────────────────────────────────

  Widget _franja(DateTime t) {
    final primero = nombre.trim().split(' ').first;
    final tiendas = _lista('desempeno_tiendas');
    final cajas = tiendas.fold<int>(0, (s, d) => s + _num(d['cajas_activas']).toInt());
    final partes = <String>[
      fechaLarga(t),
      if (tiendas.isNotEmpty) tiendas.length == 1 ? 'así va tu tienda' : 'así van tus ${tiendas.length} tiendas',
      if (tiendas.isNotEmpty)
        cajas == 0 ? 'ninguna caja abierta' : (cajas == 1 ? '1 caja abierta ahora' : '$cajas cajas abiertas ahora'),
    ];
    final (destino, texto, icono, fondo) = _puede('contabilidad')
        ? ('contabilidad', 'Contabilidad', 'contabilidad', const Color(0xFFFEF3C7))
        : ('reports', 'Ver reportes', 'reportes', const Color(0xFFFEF3C7));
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
            Text(primero.isEmpty ? '${saludoDe(t)} 👋' : '${saludoDe(t)}, $primero 👋',
                key: const Key('inicio_saludo'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _f(21, FontWeight.w800, Colors.white, espacio: -0.3)),
            const SizedBox(height: 4),
            Text(partes.join(' · '),
                key: const Key('inicio_subtitulo'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _f(13, FontWeight.w500, AppColors.borde)),
          ]),
        ),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .14),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _botonPeriodo('semanal', 'Esta semana'),
            _botonPeriodo('mensual', 'Este mes'),
          ]),
        ),
        const SizedBox(width: 4),
        Tooltip(
          message: 'Actualizar',
          child: IconButton(
            key: const Key('inicio_actualizar'),
            onPressed: onActualizar,
            icon: const Icon(Icons.refresh_rounded, size: 20, color: AppColors.mentaClara),
          ),
        ),
        if (_puede(destino)) ...[
          const SizedBox(width: 4),
          FilledButton(
            key: const Key('inicio_boton_principal'),
            onPressed: () => onNavigate(destino),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppColors.verdeOscuro,
              fixedSize: const Size.fromHeight(42),
              padding: const EdgeInsets.fromLTRB(6, 0, 16, 0),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              elevation: 2,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              IconoModulo(icono: icono, fondo: fondo, tam: 30),
              const SizedBox(width: 9),
              Text(texto, style: _f(14.5, FontWeight.w800, AppColors.verdeOscuro)),
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _botonPeriodo(String valor, String texto) {
    final activo = periodo == valor;
    return GestureDetector(
      key: Key('inicio_periodo_$valor'),
      onTap: activo ? null : () => onPeriodo(valor),
      child: MouseRegion(
        cursor: activo ? SystemMouseCursors.basic : SystemMouseCursors.click,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            color: activo ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(texto,
              style: _f(12.5, FontWeight.w700, activo ? AppColors.verdeOscuro : AppColors.mentaClara)),
        ),
      ),
    );
  }

  // ── Las 5 cifras ───────────────────────────────────────────────────

  Widget _cifra(Key key, String icono, Color fondo, String nombre, String valor, Widget detalle,
      {VoidCallback? onTap, Color colorValor = _tinta}) {
    final contenido = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      child: Row(children: [
        IconoModulo(icono: icono, fondo: fondo, tam: 36),
        const SizedBox(width: 11),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: _f(12, FontWeight.w600, _tenue)),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(valor, style: _f(20, FontWeight.w800, colorValor, espacio: -0.4, alto: 1.2)),
            ),
            detalle,
          ]),
        ),
        if (onTap != null) const Icon(Icons.arrow_forward_rounded, size: 15, color: AppColors.verdeMedio),
      ]),
    );
    if (onTap == null) return KeyedSubtree(key: key, child: contenido);
    return MouseRegion(
      key: key,
      cursor: SystemMouseCursors.click,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: contenido),
    );
  }

  Widget _det(String t, {Color color = _suave}) =>
      Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: _f(11.5, FontWeight.w500, color));

  Widget _detalleHoy() {
    final hoy = _num(_kpis['ventas_hoy']);
    final pct = _num(_kpis['ventas_hoy_variacion_pct']);
    // El servidor nuevo manda lo de ayer; con el viejo se saca del porcentaje.
    double? ayer = _numO(_kpis['ventas_ayer']);
    if (ayer == null && pct != 0 && pct > -100) ayer = hoy / (1 + pct / 100);
    if (ayer == null) return _det('en todas las tiendas');
    if (ayer == 0) return _det(hoy > 0 ? 'ayer no hubo ventas' : 'todavía no hay ventas');
    final (texto, color) = pct > 0
        ? ('▲ ${_pct(pct)} más que ayer', AppColors.verdeMedio)
        : pct < 0
            ? ('▼ ${_pct(-pct)} menos que ayer', const Color(0xFFB45309))
            : ('igual que ayer', _suave);
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: texto, style: _f(11.5, FontWeight.w800, color)),
        TextSpan(text: ' (ayer ${pesos(ayer)})'),
      ]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: _f(11.5, FontWeight.w500, _suave),
    );
  }

  Widget _cifras(bool ancho) {
    final ventasMes = _numO(_kpis['ventas_mes']);
    final gastosMes = _numO(_kpis['gastos_mes']);
    final balance = _num(_kpis['balance_mensual']);
    final pedidos = _num(_kpis['compras_pendientes']).toInt();
    final numVentas = _lista('metodos_pago').fold<int>(0, (s, m) => s + _num(m['count']).toInt());
    final tiendas = _lista('desempeno_tiendas').length;
    final cifras = <Widget>[
      _cifra(const Key('inicio_vendido_hoy'), 'vender', const Color(0xFFD1FAE5), 'Vendido hoy',
          pesos(_num(_kpis['ventas_hoy'])), _detalleHoy()),
      _cifra(const Key('inicio_vendido_mes'), 'reportes', const Color(0xFFFEF3C7), 'Vendido este mes',
          ventasMes == null ? '—' : pesos(ventasMes),
          _det(periodo == 'mensual' && numVentas > 0
              ? '$numVentas ${numVentas == 1 ? 'venta' : 'ventas'}${tiendas > 1 ? ' en $tiendas tiendas' : ''}'
              : 'en todas las tiendas'),
          onTap: _ir('contabilidad')),
      _cifra(const Key('inicio_gastos_mes'), 'gastos', const Color(0xFFE0F2FE), 'Gastos del mes',
          gastosMes == null ? '—' : pesos(gastosMes), _det('lo que se pagó este mes'), onTap: _ir('gastos')),
      _cifra(const Key('inicio_quedo_mes'), 'contabilidad', const Color(0xFFFEF3C7), 'Quedó en el mes',
          pesos(balance), _det('lo vendido menos los gastos'),
          colorValor: balance < 0 ? const Color(0xFFBE123C) : _tinta, onTap: _ir('contabilidad')),
      _cifra(const Key('inicio_pedidos'), 'compras', const Color(0xFFD1FAE5), 'Pedidos por recibir', '$pedidos',
          _det(pedidos == 0 ? 'nada pendiente' : 'compras sin recibir'), onTap: _ir('compras')),
    ];
    const raya = VerticalDivider(width: 1, thickness: 1, color: AppColors.mentaClara);
    Widget filaDe(List<Widget> ws) => IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < ws.length; i++) ...[if (i > 0) raya, Expanded(child: ws[i])],
          ]),
        );
    return _tarjeta(
      key: const Key('inicio_cifras'),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: ancho
          ? filaDe(cifras)
          : Column(children: [
              filaDe(cifras.sublist(0, 3)),
              const Divider(height: 16, color: AppColors.mentaClara),
              filaDe(cifras.sublist(3)),
            ]),
    );
  }

  // ── Tiendas y pagos ────────────────────────────────────────────────

  Widget _tiendas() {
    final ventas = {for (final v in _lista('ventas_por_tienda')) v['tienda_id']: v};
    // nombre, encargado, caja abierta (null = no se sabe), hoy (null = no se sabe), período
    final filas = <(String, String?, bool?, double?, double)>[];
    final vistos = <dynamic>{};
    for (final d in _lista('desempeno_tiendas')) {
      vistos.add(d['tienda_id']);
      final enc = '${d['encargado'] ?? ''}'.trim();
      filas.add(('${d['nombre'] ?? ''}', enc.isEmpty || enc == '—' ? 'Sin encargado' : enc,
          _num(d['cajas_activas']) > 0, _num(d['ventas_hoy']), _num(ventas[d['tienda_id']]?['total'])));
    }
    for (final v in ventas.values) {
      if (!vistos.contains(v['tienda_id'])) filas.add(('${v['nombre'] ?? ''}', null, null, null, _num(v['total'])));
    }
    filas.sort((a, b) => b.$5.compareTo(a.$5));
    final mayor = filas.fold<double>(0, (m, f) => math.max(m, f.$5));

    Widget columna(String arriba, String valor, double ancho) => SizedBox(
          width: ancho,
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(arriba, style: _f(10.5, FontWeight.w500, _tenue)),
            FittedBox(fit: BoxFit.scaleDown, child: Text(valor, style: _f(13.5, FontWeight.w800, _tinta))),
          ]),
        );

    return _tarjeta(
      key: const Key('inicio_tiendas'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _titulo('🏪 Tus tiendas ahora', accion: 'Ver cajas', onAccion: _ir('cash')),
        if (filas.isEmpty)
          Expanded(child: _vacio('🏪', 'Todavía no hay ventas $_textoPeriodo.'))
        else
          Expanded(
            child: ListView(padding: EdgeInsets.zero, children: [
              for (final (n, enc, abierta, hoy, total) in filas)
                Container(
                  key: Key('tienda_$n'),
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.mentaSuave))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      const IconoModulo(icono: 'inicio', fondo: Color(0xFFD1FAE5), tam: 30),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Flexible(
                              child: Text(n, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: _f(13.5, FontWeight.w800, _tinta)),
                            ),
                            if (abierta != null) ...[const SizedBox(width: 8), _chipCaja(abierta)],
                          ]),
                          if (enc != null)
                            Text('👤 $enc', maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: _f(11.5, FontWeight.w400, _tenue)),
                        ]),
                      ),
                      const SizedBox(width: 8),
                      if (hoy != null) columna('hoy', pesos(hoy), 92),
                      const SizedBox(width: 8),
                      columna(_textoPeriodo, pesos(total), 104),
                    ]),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.only(left: 40),
                      child: _barra(mayor == 0 ? 0 : total / mayor, const Color(0xFF34D399)),
                    ),
                  ]),
                ),
            ]),
          ),
      ]),
    );
  }

  Widget _chipCaja(bool abierta) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration: BoxDecoration(
          color: abierta ? AppColors.mentaClara : const Color(0xFFF1F5F4),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (abierta) ...[
            Container(width: 6, height: 6,
                decoration: const BoxDecoration(color: Color(0xFF22C55E), shape: BoxShape.circle)),
            const SizedBox(width: 5),
          ],
          Text(abierta ? 'CAJA ABIERTA' : 'CAJA CERRADA',
              style: _f(10, FontWeight.w800, abierta ? AppColors.mintDark : _tenue, espacio: 0.3)),
        ]),
      );

  static const _metodos = <String, (String, String, Color)>{
    'efectivo': ('💵', 'Efectivo', Color(0xFF059669)),
    'transferencia': ('📱', 'Transferencia', Color(0xFF0D9488)),
    'tarjeta': ('💳', 'Tarjeta', Color(0xFF0EA5E9)),
    'mixto': ('🔀', 'Dos formas', Color(0xFF60A5FA)),
    'bono': ('🎁', 'Bono', Color(0xFFDB2777)),
    'credito': ('🤝', 'Fiado', Color(0xFF7C3AED)),
  };

  (String, String, Color) _infoMetodo(String m) {
    if (_metodos[m] != null) return _metodos[m]!;
    if (m.startsWith('bono')) return ('🎁', 'Bono + otro', const Color(0xFFF472B6));
    return ('🧾', m.isEmpty ? 'Otro' : '${m[0].toUpperCase()}${m.substring(1)}', const Color(0xFF94A3B8));
  }

  Widget _comoPagaron() {
    final metodos = _lista('metodos_pago').where((m) => _num(m['total']) > 0).toList()
      ..sort((a, b) => _num(b['total']).compareTo(_num(a['total'])));
    final total = metodos.fold<double>(0, (s, m) => s + _num(m['total']));
    return _tarjeta(
      key: const Key('inicio_pagos'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _titulo('💳 Cómo pagaron',
            derecha: Text(total == 0 ? _textoPeriodo : '$_textoPeriodo · ${pesos(total)}',
                style: _f(12, FontWeight.w500, _tenue))),
        if (total == 0)
          Expanded(child: _vacio('💳', 'Todavía no hay ventas $_textoPeriodo.'))
        else ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: SizedBox(
              height: 12,
              child: Row(children: [
                for (var i = 0; i < metodos.length; i++) ...[
                  if (i > 0) const SizedBox(width: 2),
                  Expanded(
                    flex: ((_num(metodos[i]['total']) / total) * 1000).round().clamp(1, 1000),
                    child: Container(color: _infoMetodo('${metodos[i]['metodo']}').$3),
                  ),
                ],
              ]),
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ListView(padding: EdgeInsets.zero, children: [
              for (final m in metodos)
                Padding(
                  key: Key('pago_${m['metodo']}'),
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    Container(
                      width: 9, height: 9,
                      decoration: BoxDecoration(
                          color: _infoMetodo('${m['metodo']}').$3, borderRadius: BorderRadius.circular(3)),
                    ),
                    const SizedBox(width: 8),
                    Text(_infoMetodo('${m['metodo']}').$1, style: const TextStyle(fontSize: 13)),
                    const SizedBox(width: 6),
                    Expanded(child: Text(_infoMetodo('${m['metodo']}').$2, style: _f(13, FontWeight.w500, _suave))),
                    Text(pesos(_num(m['total'])), style: _f(13.5, FontWeight.w800, _tinta)),
                    SizedBox(
                      width: 42,
                      child: Text('${(_num(m['total']) / total * 100).round()} %',
                          textAlign: TextAlign.right, style: _f(11.5, FontWeight.w500, _tenue)),
                    ),
                  ]),
                ),
            ]),
          ),
        ],
      ]),
    );
  }

  // ── Fila de abajo ──────────────────────────────────────────────────

  Widget _paraRevisar() {
    final sinStock = _num(_kpis['alertas_criticas']).toInt();
    final poco = _num(_kpis['inventario_bajo_sku']).toInt();
    final pedidos = _num(_kpis['compras_pendientes']).toInt();
    final avisos = <Widget>[
      if (sinStock > 0)
        _aviso(const Key('revisar_sin_stock'), '⛔',
            sinStock == 1 ? '1 producto sin stock' : '$sinStock productos sin stock',
            'ya no se puede vender', sinStock == 1 ? 'Ver cuál' : 'Ver cuáles',
            const Color(0xFFFFF1F2), const Color(0xFFFECDD3), const Color(0xFF9F1239), _ir('inventory')),
      if (poco > 0)
        _aviso(const Key('revisar_poco_stock'), '📉',
            poco == 1 ? '1 producto con poco stock' : '$poco productos con poco stock',
            'pídelos antes de que se acaben', poco == 1 ? 'Ver cuál' : 'Ver cuáles',
            const Color(0xFFFFFBEB), const Color(0xFFFDE68A), const Color(0xFF92400E), _ir('inventory')),
      if (pedidos > 0)
        _aviso(const Key('revisar_pedidos'), '🚚',
            pedidos == 1 ? '1 pedido por recibir' : '$pedidos pedidos por recibir',
            'cuando llegue, recíbelo aquí', 'Recibir',
            AppColors.mentaSuave, AppColors.borde, AppColors.mintDark, _ir('compras')),
    ];
    return _tarjeta(
      key: const Key('inicio_revisar'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _titulo('⚠️ Para revisar hoy',
            derecha: Text(avisos.isEmpty ? 'nada pendiente' : (avisos.length == 1 ? '1 cosa' : '${avisos.length} cosas'),
                style: _f(12, FontWeight.w500, _tenue))),
        if (avisos.isEmpty)
          Expanded(child: _vacio('✅', 'Todo en orden: no hay productos\nagotados ni pedidos por recibir.'))
        else
          Expanded(
            child: ListView(padding: EdgeInsets.zero, children: [
              for (var i = 0; i < avisos.length; i++) ...[
                if (i > 0) const SizedBox(height: 7),
                avisos[i],
              ],
            ]),
          ),
      ]),
    );
  }

  Widget _aviso(Key key, String emoji, String titulo, String texto, String accion, Color fondo, Color borde,
      Color color, VoidCallback? onTap) {
    return Material(
      color: fondo,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: borde)),
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          child: Row(children: [
            Text(emoji, style: const TextStyle(fontSize: 18)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: _f(13, FontWeight.w800, color)),
                Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: _f(11.5, FontWeight.w400, _suave)),
              ]),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: borde),
                ),
                child: Text('$accion →', style: _f(11.5, FontWeight.w800, color)),
              ),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _movimientos() {
    final movs = _lista('transacciones_recientes');
    final t = ahora ?? DateTime.now();
    return _tarjeta(
      key: const Key('inicio_movimientos'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _titulo('🔁 Últimos movimientos', accion: 'Ver todo', onAccion: _ir('contabilidad')),
        if (movs.isEmpty)
          Expanded(child: _vacio('🧾', 'Todavía no hay movimientos hoy.'))
        else
          Expanded(
            child: ListView(padding: EdgeInsets.zero, children: [
              for (final m in movs)
                () {
                  final esVenta = m['tipo'] == 'venta';
                  final monto = _num(m['monto']);
                  final tipo = '${m['tipo'] ?? ''}';
                  final titulo = esVenta ? 'Venta ${m['numero'] ?? ''}' : (tipo == 'cambio' ? 'Cambio' : 'Devolución');
                  return Container(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.mentaSuave))),
                    child: Row(children: [
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: esVenta ? AppColors.mentaSuave : const Color(0xFFFFF1F2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(esVenta ? '🧾' : '↩️', style: const TextStyle(fontSize: 13)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: _f(13, FontWeight.w700, _tinta)),
                          Text('${m['tienda'] ?? ''} · ${haceCuanto('${m['created_at'] ?? ''}', t)}',
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: _f(11.5, FontWeight.w400, _tenue)),
                        ]),
                      ),
                      const SizedBox(width: 8),
                      Text(monto < 0 ? '−${pesos(-monto)}' : pesos(monto),
                          style: _f(13.5, FontWeight.w800, monto < 0 ? const Color(0xFFBE123C) : _tinta)),
                    ]),
                  );
                }(),
            ]),
          ),
      ]),
    );
  }

  static const _herramientasLista = [
    ('inventory', 'inventario', Color(0xFFFEF3C7), 'Inventario', 'Productos y stock'),
    ('compras', 'compras', Color(0xFFD1FAE5), 'Compras', 'Pedidos y recibir'),
    ('empleados', 'empleados', Color(0xFFDBEAFE), 'Empleados', 'Cajeros y permisos'),
    ('contabilidad', 'contabilidad', Color(0xFFFEF3C7), 'Contabilidad', 'Cuentas y balance'),
    ('gastos', 'gastos', Color(0xFFE0F2FE), 'Gastos y nómina', 'Pagos del mes'),
    ('etiquetas', 'etiquetas', Color(0xFFFCE7F3), 'Etiquetas', 'Imprimir códigos'),
    ('bonos', 'bonos', Color(0xFFEDE9FE), 'Bonos', 'Vendidos y saldos'),
    ('configuracion', 'configuracion', Color(0xFFF1F5F4), 'Configuración', 'Tiendas y caja'),
    ('reports', 'reportes', Color(0xFFFEF3C7), 'Reportes', 'Turnos de los cajeros'),
  ];

  Widget _herramientas() {
    final lista = [for (final h in _herramientasLista) if (_puede(h.$1)) h].take(8).toList();
    final rejilla = LayoutBuilder(builder: (_, c) {
      final w = (c.maxWidth - 7) / 2;
      return Wrap(spacing: 7, runSpacing: 7, children: [
        for (final (screen, icono, fondo, n, d) in lista)
          SizedBox(
            width: w,
            child: Material(
              color: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11), side: const BorderSide(color: AppColors.mentaClara)),
              child: InkWell(
                key: Key('herramienta_$screen'),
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
                        Text(n, maxLines: 1, overflow: TextOverflow.ellipsis, style: _f(13, FontWeight.w700, _tinta)),
                        Text(d, maxLines: 1, overflow: TextOverflow.ellipsis, style: _f(11, FontWeight.w400, _tenue)),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
      ]);
    });
    return _tarjeta(
      key: const Key('inicio_herramientas'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _titulo('🛠️ Herramientas del administrador'),
        Expanded(child: Center(child: SingleChildScrollView(child: rejilla))),
      ]),
    );
  }

  static String _pct(double v) {
    final t = v.toStringAsFixed(1).replaceAll('.', ',');
    return '${t.endsWith(',0') ? t.substring(0, t.length - 2) : t} %';
  }
}

/// $1.850.000 (pesos sin decimales, con punto de miles).
String pesos(double v) {
  final n = v.round().abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < n.length; i++) {
    if (i > 0 && (n.length - i) % 3 == 0) b.write('.');
    b.write(n[i]);
  }
  return '${v.round() < 0 ? '−' : ''}\$$b';
}

/// «hace 4 min», «hace 2 h», «ayer», «hace 3 días».
String haceCuanto(String iso, DateTime ahora) {
  final dt = DateTime.tryParse(iso);
  if (dt == null) return '';
  final d = ahora.difference(dt.toLocal());
  if (d.inMinutes < 1) return 'ahora';
  if (d.inMinutes < 60) return 'hace ${d.inMinutes} min';
  if (d.inHours < 24) return 'hace ${d.inHours} h';
  if (d.inDays == 1) return 'ayer';
  return 'hace ${d.inDays} días';
}
