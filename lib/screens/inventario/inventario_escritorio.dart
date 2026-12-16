// lib/screens/inventario/inventario_escritorio.dart
//
// Inventario en el computador (≥ 600 px), con la barra de abajo tipo Mac.
// Tres columnas que terminan parejas: categorías · buscador y productos ·
// paneles. El cajero ve los productos en tarjetas y «Se están acabando» /
// «Hoy en la tienda»; el administrador ve la tabla con costo y ganancia,
// las tiendas, los botones de cada función, «Por reponer» y «Lo que más se
// vende». Los diálogos (detalle, kardex, ajuste, transferir, editar…) son
// los mismos de siempre.

part of 'inventario_screen.dart';

const _ieMenta = Color(0xFFECFDF5);
const _ieMentaClara = Color(0xFFD1FAE5);
const _ieBorde = Color(0xFFA7F3D0);
const _ieLinea = Color(0xFFF0FDF8);
const _ieVerde = Color(0xFF059669);
const _ieVerdeMedio = Color(0xFF047857);
const _ieOscuro = Color(0xFF064E3B);
const _ieTinta = Color(0xFF0F1A14);
const _ieSuave = Color(0xFF3F5249);
const _ieTenue = Color(0xFF6B7A73);
const _ieRojo = Color(0xFFB91C1C);
const _ieRojoFondo = Color(0xFFFEF2F2);
const _ieRojoBorde = Color(0xFFFECACA);
const _ieAmbar = Color(0xFFB45309);
const _ieAmbarFondo = Color(0xFFFFFBEB);
const _ieAmbarBorde = Color(0xFFFDE68A);

(Color, Color) _ieTono(String categoria) => tonoCategoria(categoria);

String _ieEmoji(String categoria) => emojiCategoria(categoria);

enum _IeEstado { bien, poco, agotado }

_IeEstado _ieEstadoDe(double stock, double minimo) {
  if (stock <= 0) return _IeEstado.agotado;
  if (minimo > 0 && stock <= minimo) return _IeEstado.poco;
  return _IeEstado.bien;
}

/// (texto, fondo, letra, cuánto llena la barrita)
(String, Color, Color, double) _ieEstadoUi(double stock, double minimo) {
  switch (_ieEstadoDe(stock, minimo)) {
    case _IeEstado.agotado:
      return ('Agotado', const Color(0xFFFEE2E2), _ieRojo, 0);
    case _IeEstado.poco:
      return ('Poco', const Color(0xFFFEF3C7), _ieAmbar, (stock / (minimo * 2)).clamp(0.05, 1.0));
    case _IeEstado.bien:
      final ref = minimo > 0 ? minimo * 3 : 30;
      return ('Bien', _ieMentaClara, _ieVerdeMedio, (stock / ref).clamp(0.08, 1.0));
  }
}

String _iePesos(double v) {
  final s = v.round().abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return '${v < 0 ? '-' : ''}\$$b';
}

String _iePesosCorto(double v) {
  if (v.abs() >= 1000000) {
    final m = v / 1000000;
    return '\$${m.toStringAsFixed(m >= 1000 ? 0 : 1).replaceAll('.', ',')} M';
  }
  return _iePesos(v);
}

String _ieNum(num v) {
  final s = v.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

extension _InvEscritorio on _InventarioScreenState {
  TextStyle _ie(double size, {FontWeight w = FontWeight.w500, Color c = _ieTinta, double? h, double? ls}) =>
      GoogleFonts.inter(fontSize: size, fontWeight: w, color: c, height: h, letterSpacing: ls);

  bool get _ieSinFiltros =>
      _filtCategoriaId == null &&
      _filtAlerta == null &&
      _filtPrecioMin == null &&
      _filtPrecioMax == null &&
      _searchCtrl.text.trim().isEmpty;

  // ══════════════════════════════════════════════════════
  // PANTALLA
  // ══════════════════════════════════════════════════════
  Widget _escritorio(InventarioProvider inv,
      {required bool esCajero, required bool esAdmin, required bool puedeGestionar}) {
    // Los números de cada categoría salen de la lista completa: se guardan
    // cuando no hay filtros, para no perderlos al escoger una categoría.
    if (!inv.cargando && _ieSinFiltros && _activoFiltro == 'true') {
      final conteo = <int?, int>{};
      for (final p in inv.productos) {
        conteo[p.categoriaId] = (conteo[p.categoriaId] ?? 0) + 1;
      }
      _conteoCat = conteo;
      _conteoTotal = inv.productos.length;
    }

    return Container(
      color: _ieMenta,
      padding: const EdgeInsets.fromLTRB(32, 20, 32, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _ieCabecera(inv, esCajero: esCajero, esAdmin: esAdmin),
        if (!esCajero) ...[
          const SizedBox(height: 14),
          _ieTiendasYBotones(inv, esAdmin: esAdmin),
        ],
        const SizedBox(height: 14),
        if (puedeGestionar) const AvisoCodigosRepetidos(margen: EdgeInsets.only(bottom: 12)),
        if (inv.successMsg != null) _banner(inv.successMsg!, isError: false, onClose: inv.limpiarMensajes),
        if (inv.errorMsg != null) _banner(inv.errorMsg!, isError: true, onClose: inv.limpiarMensajes),
        Expanded(
          child: LayoutBuilder(builder: (_, c) {
            final conCategorias = c.maxWidth >= 900;
            final conLado = c.maxWidth >= 1150;
            return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (conCategorias) ...[
                SizedBox(width: 220, child: _ieCategorias(inv, esCajero: esCajero)),
                const SizedBox(width: 14),
              ],
              Expanded(child: _ieCentro(inv, esCajero: esCajero, esAdmin: esAdmin)),
              if (conLado) ...[
                const SizedBox(width: 14),
                SizedBox(
                  width: esCajero ? 280 : 290,
                  child: esCajero ? _ieLadoCajero() : _ieLadoAdmin(),
                ),
              ],
            ]);
          }),
        ),
      ]),
    );
  }

  // ── Cabecera: título y cifras ─────────────────────────
  Widget _ieCabecera(InventarioProvider inv, {required bool esCajero, required bool esAdmin}) {
    final auth = context.read<AuthProvider>();
    final d = _dashboard;
    final agotados = d != null ? _InventarioScreenState._toInt(d['alertas_criticas']) : _alertasAgotado.length;
    final bajos = d != null ? _InventarioScreenState._toInt(d['alertas_stock_bajo']) : _alertasBajo.length;
    final reponer = agotados + bajos;
    final tienda = esCajero
        ? (auth.tiendaNombre.isNotEmpty ? auth.tiendaNombre : 'Mi tienda')
        : (_tiendas.isEmpty ? '' : _nombreTiendaActual());

    final cifras = <Widget>[
      if (esCajero) ...[
        _ieChipCifra('📦', _ieNum(_conteoTotal), 'productos en la tienda', const Color(0xFFFEF3C7), _ieTinta,
            clave: 'inv_cifra_productos'),
        _ieChipCifra('🛒', '$reponer', 'por reponer · $agotados agotados', const Color(0xFFFEE2E2),
            reponer > 0 ? _ieRojo : _ieTinta, clave: 'inv_cifra_reponer'),
        _ieChipCifra('🧾', '${_separadosActivos.length}',
            _separadosActivos.length == 1 ? 'separado activo' : 'separados activos', _ieMentaClara, _ieTinta,
            clave: 'inv_cifra_separados'),
      ] else ...[
        if (esAdmin)
          _ieChipCifra('💰', _iePesosCorto(d != null ? _InventarioScreenState._toDouble(d['total_valor_inventario']) : 0),
              'vale a precio de venta', _ieMentaClara, _ieTinta, clave: 'inv_cifra_valor'),
        _ieChipCifra('🛒', '$reponer', 'por reponer · $agotados agotados', const Color(0xFFFEE2E2),
            reponer > 0 ? _ieRojo : _ieTinta, clave: 'inv_cifra_reponer'),
        _ieChipCifra('📦', '${_ieNum(d != null ? _InventarioScreenState._toDouble(d['ingresos_mes_unidades']) : 0)} und',
            'entraron este mes', const Color(0xFFFEF3C7), _ieTinta, clave: 'inv_cifra_entradas'),
        if (esAdmin)
          _ieChipCifra('💔', _iePesos(d != null ? _InventarioScreenState._toDouble(d['perdidas_mes_valor']) : 0),
              'en averías del mes', const Color(0xFFFFEDD5), const Color(0xFFC2410C), clave: 'inv_cifra_averias'),
      ],
    ];

    return Row(children: [
      const IconoModulo(icono: 'inventario', fondo: Color(0xFFFEF3C7), tam: 48),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tienda.isEmpty ? 'Inventario' : 'Inventario · $tienda',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _ie(26, w: FontWeight.w800, c: _ieOscuro, ls: -0.4)),
          const SizedBox(height: 2),
          Text(
              esCajero
                  ? 'Busca un producto para ver su precio y cuántas unidades quedan'
                  : 'Precios, costos y unidades de cada tienda',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _ie(13.5, c: _ieSuave)),
        ]),
      ),
      const SizedBox(width: 12),
      Flexible(
        flex: 2,
        child: Align(
          alignment: Alignment.centerRight,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < cifras.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                cifras[i],
              ],
            ]),
          ),
        ),
      ),
    ]);
  }

  Widget _ieChipCifra(String emoji, String valor, String texto, Color fondo, Color color, {required String clave}) {
    return Container(
      key: Key(clave),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _ieMentaClara),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(10)),
          child: Text(emoji, style: const TextStyle(fontSize: 17)),
        ),
        const SizedBox(width: 10),
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(valor, style: _ie(17, w: FontWeight.w800, c: color, h: 1.1)),
          Text(texto, style: _ie(11.5, c: _ieTenue)),
        ]),
      ]),
    );
  }

  // ── Tiendas y botones (administrador y supervisor) ───
  Widget _ieTiendasYBotones(InventarioProvider inv, {required bool esAdmin}) {
    Widget pastilla(int? id, String nombre, String emoji) {
      final sel = _tiendaFiltro == id;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: Key('inv_tienda_${id ?? 'todas'}'),
            borderRadius: BorderRadius.circular(99),
            onTap: () => _seleccionarTienda(id),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: sel ? _ieOscuro : Colors.white,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: sel ? _ieOscuro : _ieMentaClara),
                boxShadow: sel
                    ? const [BoxShadow(color: Color(0x33064E3B), blurRadius: 12, offset: Offset(0, 4))]
                    : null,
              ),
              child: Text('$emoji $nombre',
                  style: _ie(13, w: FontWeight.w700, c: sel ? Colors.white : _ieSuave)),
            ),
          ),
        ),
      );
    }

    final tiendas = !esAdmin || _tiendas.isEmpty
        ? const <Widget>[]
        : <Widget>[
            pastilla(null, 'Todas', '🏬'),
            for (final t in _tiendas)
              if (t['id'] is int)
                pastilla(t['id'] as int, (t['nombre'] ?? 'Tienda').toString(),
                    t['es_bodega'] == true ? '📦' : '🏪'),
          ];

    final botones = <Widget>[
      if (esAdmin) ...[
        _ieBoton('Cuadre', Icons.fact_check_outlined, _abrirCuadre, clave: 'inv_cuadre'),
        _ieBoton('Reorganizar', Icons.call_split_rounded, _abrirReorganizar, clave: 'inv_reorganizar'),
      ],
      PopupMenuButton<String>(
        key: const Key('inv_excel'),
        tooltip: 'Excel',
        position: PopupMenuPosition.under,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onSelected: (v) {
          if (v == 'exportar' && !_exportando) _exportarExcel();
          if (v == 'importar' && _tiendaActiva != null) _abrirImportarExcel(inv);
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            value: 'exportar',
            child: Text(_exportando ? 'Exportando…' : '⬇️  Exportar a Excel', style: _ie(13.5)),
          ),
          PopupMenuItem(
            value: 'importar',
            enabled: _tiendaActiva != null,
            child: Text(_tiendaActiva == null ? '⬆️  Importar (escoge una tienda)' : '⬆️  Importar desde Excel',
                style: _ie(13.5)),
          ),
        ],
        child: _ieBotonCaja(Row(mainAxisSize: MainAxisSize.min, children: [
          const Text('📊', style: TextStyle(fontSize: 14)),
          const SizedBox(width: 7),
          Text(_exportando ? 'Exportando…' : 'Excel', style: _ie(13.5, w: FontWeight.w700, c: _ieVerdeMedio)),
          const SizedBox(width: 4),
          const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: _ieSuave),
        ])),
      ),
      _ieBoton('Averías', null, _abrirAverias, emoji: '💔', clave: 'inv_averias'),
      _ieBotonOscuro('Nuevo producto', Icons.add_rounded, () => _abrirFormulario(context, inv),
          clave: 'inv_nuevo'),
    ];

    final filaBotones = Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < botones.length; i++) ...[
        if (i > 0) const SizedBox(width: 8),
        botones[i],
      ],
    ]);
    final filaTiendas = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: tiendas),
    );
    return LayoutBuilder(builder: (_, c) {
      // Las tiendas necesitan ~130 px cada una; si no caben al lado de los
      // botones, van arriba y los botones abajo a la derecha.
      final anchoTiendas = tiendas.length * 130.0;
      if (tiendas.isEmpty || c.maxWidth >= anchoTiendas + 640) {
        return Row(children: [
          Expanded(child: filaTiendas),
          const SizedBox(width: 12),
          filaBotones,
        ]);
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        filaTiendas,
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: FittedBox(fit: BoxFit.scaleDown, child: filaBotones),
        ),
      ]);
    });
  }

  Widget _ieBotonCaja(Widget hijo) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _ieBorde, width: 1.5),
        ),
        child: hijo,
      );

  Widget _ieBoton(String texto, IconData? icono, VoidCallback onTap, {String? emoji, required String clave}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key(clave),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: _ieBotonCaja(Row(mainAxisSize: MainAxisSize.min, children: [
          if (icono != null) Icon(icono, size: 17, color: _ieVerdeMedio),
          if (emoji != null) Text(emoji, style: const TextStyle(fontSize: 14)),
          const SizedBox(width: 7),
          Text(texto, style: _ie(13.5, w: FontWeight.w700, c: _ieVerdeMedio)),
        ])),
      ),
    );
  }

  Widget _ieBotonOscuro(String texto, IconData icono, VoidCallback onTap, {required String clave}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key(clave),
        borderRadius: BorderRadius.circular(13),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          decoration: BoxDecoration(
            color: _ieOscuro,
            borderRadius: BorderRadius.circular(13),
            boxShadow: const [BoxShadow(color: Color(0x33064E3B), blurRadius: 14, offset: Offset(0, 4))],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icono, size: 18, color: Colors.white),
            const SizedBox(width: 8),
            Text(texto, style: _ie(14, w: FontWeight.w800, c: Colors.white)),
          ]),
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════════════
  // IZQUIERDA: CATEGORÍAS Y «VER SOLO»
  // ══════════════════════════════════════════════════════
  void _ieEscogerCategoria(int? id, String? nombre) {
    _rehacer(() {
      _filtCategoriaId = id;
      _filtCategoriaName = nombre;
    });
    _aplicarFiltros();
  }

  void _ieVerSolo(String alerta) {
    _rehacer(() {
      if (alerta == 'inactivos') {
        _activoFiltro = _activoFiltro == 'false' ? 'true' : 'false';
        _filtAlerta = null;
      } else {
        _filtAlerta = _filtAlerta == alerta ? null : alerta;
        _activoFiltro = 'true';
      }
    });
    _aplicarFiltros();
  }

  Widget _ieCategorias(InventarioProvider inv, {required bool esCajero}) {
    final cats = [...inv.categorias]
      ..sort((a, b) => (_conteoCat[b['id']] ?? 0).compareTo(_conteoCat[a['id']] ?? 0));
    final maximo = cats.fold<int>(1, (m, c) => (_conteoCat[c['id']] ?? 0) > m ? _conteoCat[c['id']]! : m);
    final sinCategoria = _conteoCat[null] ?? 0;

    Widget fila(int? id, String nombre, int n, {bool todas = false}) {
      final sel = todas ? _filtCategoriaId == null : _filtCategoriaId == id;
      final (fondo, color) = _ieTono(nombre);
      final emoji = todas ? '✨' : _ieEmoji(nombre);
      return Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key(todas ? 'inv_cat_todas' : 'inv_cat_$id'),
          borderRadius: BorderRadius.circular(13),
          onTap: () => _ieEscogerCategoria(todas ? null : id, todas ? null : nombre),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: sel ? 7 : 5),
            margin: const EdgeInsets.only(bottom: 2),
            decoration: BoxDecoration(
              gradient: sel ? const LinearGradient(colors: [_ieVerdeMedio, _ieOscuro]) : null,
              borderRadius: BorderRadius.circular(13),
              boxShadow: sel ? const [BoxShadow(color: Color(0x38064E3B), blurRadius: 12, offset: Offset(0, 4))] : null,
            ),
            child: Row(children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: sel ? Colors.white.withValues(alpha: 0.16) : (todas ? _ieMentaClara : fondo),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(emoji, style: const TextStyle(fontSize: 16)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: sel
                    ? Row(children: [
                        Expanded(
                          child: Text(nombre,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _ie(14, w: FontWeight.w800, c: Colors.white)),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(_ieNum(n), style: _ie(12, w: FontWeight.w800, c: Colors.white)),
                        ),
                      ])
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Row(children: [
                          Expanded(
                            child: Text(nombre,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: _ie(13.5, w: FontWeight.w700)),
                          ),
                          Text(_ieNum(n), style: _ie(12, w: FontWeight.w700, c: _ieTenue)),
                        ]),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: todas ? 1 : (n / maximo).clamp(0.0, 1.0),
                            minHeight: 4,
                            backgroundColor: _ieLinea,
                            valueColor: AlwaysStoppedAnimation(
                                (todas ? _ieVerde : color).withValues(alpha: 0.55)),
                          ),
                        ),
                      ]),
              ),
            ]),
          ),
        ),
      );
    }

    final d = _dashboard;
    final agotados = d != null ? _InventarioScreenState._toInt(d['alertas_criticas']) : _alertasAgotado.length;
    final bajos = d != null ? _InventarioScreenState._toInt(d['alertas_stock_bajo']) : _alertasBajo.length;

    Widget tile(String clave, String emoji, String titulo, String? sub, int? n, Color fondo, Color borde, Color color,
        bool sel, {bool ancho = false}) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('inv_ver_$clave'),
          borderRadius: BorderRadius.circular(13),
          onTap: () => _ieVerSolo(clave),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: ancho ? 9 : 8),
            decoration: BoxDecoration(
              color: fondo,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: sel ? color : borde, width: sel ? 2 : 1),
            ),
            child: ancho
                ? Row(children: [
                    Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                      child: Text(emoji, style: const TextStyle(fontSize: 16)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(titulo, style: _ie(13.5, w: FontWeight.w800, c: color)),
                        if (sub != null) Text(sub, style: _ie(11, c: color.withValues(alpha: 0.8))),
                      ]),
                    ),
                    if (n != null) _ieContador(n, color),
                  ])
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text(emoji, style: const TextStyle(fontSize: 15)),
                      const Spacer(),
                      if (n != null) _ieContador(n, color),
                    ]),
                    const SizedBox(height: 2),
                    Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: _ie(12.5, w: FontWeight.w800, c: color)),
                  ]),
          ),
        ),
      );
    }

    final verSolo = esCajero
        ? Column(children: [
            tile('bajo', '📉', 'Poco stock', 'quedan pocas', bajos, _ieAmbarFondo, _ieAmbarBorde, _ieAmbar,
                _filtAlerta == 'bajo', ancho: true),
            const SizedBox(height: 6),
            tile('agotado', '🚫', 'Agotados', 'no hay ninguna', agotados, _ieRojoFondo, _ieRojoBorde, _ieRojo,
                _filtAlerta == 'agotado', ancho: true),
          ])
        : Column(children: [
            Row(children: [
              Expanded(
                child: tile('bajo', '📉', 'Poco stock', null, bajos, _ieAmbarFondo, _ieAmbarBorde, _ieAmbar,
                    _filtAlerta == 'bajo'),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: tile('agotado', '🚫', 'Agotados', null, agotados, _ieRojoFondo, _ieRojoBorde, _ieRojo,
                    _filtAlerta == 'agotado'),
              ),
            ]),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(
                child: tile('con_averias', '💔', 'Con averías', null, null, const Color(0xFFFFF7ED),
                    const Color(0xFFFED7AA), const Color(0xFFC2410C), _filtAlerta == 'con_averias'),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: tile('inactivos', '💤', 'Inactivos', null, null, const Color(0xFFF5F5F4),
                    const Color(0xFFE7E5E4), const Color(0xFF57534E), _activoFiltro == 'false'),
              ),
            ]),
          ]);

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _ieMentaClara),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
          child: Text('CATEGORÍAS', style: _ie(11.5, w: FontWeight.w800, c: _ieTenue, ls: 0.8)),
        ),
        Expanded(
          child: inv.categorias.isEmpty && !inv.cargandoCategorias
              ? Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text('Todavía no hay categorías.', style: _ie(12.5, c: _ieTenue)),
                )
              : ListView(padding: EdgeInsets.zero, children: [
                  fila(null, 'Todas', _conteoTotal, todas: true),
                  for (final c in cats)
                    if (c['id'] is int)
                      fila(c['id'] as int, (c['nombre'] ?? '').toString(), _conteoCat[c['id']] ?? 0),
                  if (sinCategoria > 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                      child: Text('$sinCategoria sin categoría', style: _ie(11.5, c: _ieTenue)),
                    ),
                ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
          child: Text('VER SOLO', style: _ie(11.5, w: FontWeight.w800, c: _ieTenue, ls: 0.8)),
        ),
        verSolo,
        if (esCajero) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [_ieMenta, _ieLinea]),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: _ieBorde),
            ),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: '💡 Truco: ', style: _ie(12, w: FontWeight.w800, c: _ieVerdeMedio)),
                TextSpan(text: 'pasa el lector por la etiqueta y el producto sale de una.', style: _ie(12, c: _ieSuave, h: 1.45)),
              ]),
            ),
          ),
        ],
      ]),
    );
  }

  Widget _ieContador(int n, Color color) => Container(
        constraints: const BoxConstraints(minWidth: 24),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(99)),
        child: Text(_ieNum(n), textAlign: TextAlign.center, style: _ie(11.5, w: FontWeight.w800, c: Colors.white)),
      );

  // ══════════════════════════════════════════════════════
  // CENTRO: BUSCADOR Y PRODUCTOS
  // ══════════════════════════════════════════════════════
  Widget _ieCentro(InventarioProvider inv, {required bool esCajero, required bool esAdmin}) {
    final productos = ordenarProductos(inv.productos, _filtOrden);

    final buscador = Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _ieVerde, width: 2),
        boxShadow: const [BoxShadow(color: Color(0x1A059669), blurRadius: 18, offset: Offset(0, 6))],
      ),
      child: Row(children: [
        const Icon(Icons.search_rounded, color: _ieVerdeMedio, size: 21),
        const SizedBox(width: 12),
        Expanded(
          child: TextField(
            key: const Key('inv_buscar'),
            controller: _searchCtrl,
            style: _ie(15),
            decoration: InputDecoration(
              isCollapsed: true,
              border: InputBorder.none,
              hintText: esCajero
                  ? 'Escribe el nombre o el código… o pasa el lector por la etiqueta'
                  : 'Busca por nombre o código… o pasa el lector por la etiqueta',
              hintStyle: _ie(15, c: _ieTenue),
            ),
            onChanged: (_) {
              _rehacer(() {});
              _aplicarFiltros();
            },
          ),
        ),
        if (_searchCtrl.text.isNotEmpty)
          IconButton(
            tooltip: 'Borrar',
            icon: const Icon(Icons.close_rounded, size: 18, color: _ieTenue),
            onPressed: () {
              _searchCtrl.clear();
              _rehacer(() {});
              _aplicarFiltros();
            },
          ),
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: _scanActivo ? _ieMentaClara : _ieMenta,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.barcode_reader, size: 15, color: _ieVerdeMedio),
            const SizedBox(width: 6),
            Text(_scanActivo ? '¡Leído!' : 'Lector listo', style: _ie(12.5, w: FontWeight.w700, c: _ieVerdeMedio)),
          ]),
        ),
      ]),
    );

    final partes = <String>[
      _filtCategoriaName ?? 'todas las categorías',
      if (_filtAlerta == 'bajo') 'poco stock',
      if (_filtAlerta == 'agotado') 'agotados',
      if (_filtAlerta == 'con_averias') 'con averías',
      if (_activoFiltro == 'false') 'inactivos',
      if (_activoFiltro == 'all') 'activos e inactivos',
    ];
    final n = productos.length;

    Widget selector<T>(String texto, T actual, Map<T, String> opciones, ValueChanged<T> alCambiar, String clave) {
      return PopupMenuButton<T>(
        key: Key(clave),
        tooltip: '',
        position: PopupMenuPosition.under,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        initialValue: actual,
        onSelected: alCambiar,
        itemBuilder: (_) => [
          for (final e in opciones.entries)
            CheckedPopupMenuItem<T>(value: e.key, checked: e.key == actual, child: Text(e.value, style: _ie(13))),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _ieMentaClara),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(texto, style: _ie(13, w: FontWeight.w600)),
            const SizedBox(width: 4),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 17, color: _ieSuave),
          ]),
        ),
      );
    }

    final barra = Row(children: [
      Expanded(
        child: Text.rich(
          TextSpan(children: [
            TextSpan(
                text: inv.cargando ? 'Buscando…' : '${_ieNum(n)} ${n == 1 ? 'producto' : 'productos'}',
                style: _ie(13, w: FontWeight.w800)),
            TextSpan(text: ' · ${partes.join(' · ')}', style: _ie(13, c: _ieSuave)),
            if (!esCajero) TextSpan(text: ' · toca uno para ver su detalle, kardex o ajustar', style: _ie(13, c: _ieTenue)),
          ]),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      if (!_ieSinFiltros || _activoFiltro != 'true')
        TextButton(
          key: const Key('inv_limpiar'),
          onPressed: () {
            _searchCtrl.clear();
            _rehacer(() => _activoFiltro = 'true');
            _limpiarFiltros();
          },
          child: Text('Quitar filtros', style: _ie(12.5, w: FontWeight.w700, c: _ieVerdeMedio)),
        ),
      if (!esCajero) ...[
        const SizedBox(width: 8),
        selector<String>(
          'Mostrar: ${{'true': 'Activos', 'false': 'Inactivos', 'all': 'Todos'}[_activoFiltro]}',
          _activoFiltro,
          const {'true': 'Activos', 'false': 'Inactivos', 'all': 'Todos'},
          (v) {
            _rehacer(() => _activoFiltro = v);
            _aplicarFiltros();
          },
          'inv_mostrar',
        ),
      ],
      const SizedBox(width: 8),
      selector<String>(
        'Ordenar: ${ordenesInventario[_filtOrden] ?? 'A-Z'}',
        _filtOrden,
        ordenesInventario,
        (v) => _rehacer(() => _filtOrden = v),
        'inv_ordenar',
      ),
    ]);

    Widget cuerpo;
    if (inv.cargando && productos.isEmpty) {
      cuerpo = _loadingState();
    } else if (productos.isEmpty) {
      cuerpo = _ieVacio();
    } else {
      cuerpo = esCajero
          ? _ieTarjetas(productos, inv)
          : _ieTabla(productos, inv, esAdmin: esAdmin);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      buscador,
      const SizedBox(height: 12),
      barra,
      const SizedBox(height: 12),
      Expanded(child: cuerpo),
    ]);
  }

  Widget _ieVacio() {
    final buscando = !_ieSinFiltros || _activoFiltro != 'true';
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _ieMentaClara),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(buscando ? '🔎' : '📦', style: const TextStyle(fontSize: 40)),
        const SizedBox(height: 10),
        Text(buscando ? 'No hay productos con esa búsqueda' : 'Todavía no hay productos',
            style: _ie(16, w: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(
            buscando
                ? 'Revisa lo que escribiste o quita los filtros.'
                : 'Agrega el primero con «Nuevo producto».',
            style: _ie(13, c: _ieSuave)),
      ]),
    );
  }

  void _ieAbrirProducto(Producto p, InventarioProvider inv) {
    final auth = context.read<AuthProvider>();
    final esCajero = auth.rol == 'cajero';
    final esAdmin = auth.rol == 'admin' || auth.rol == 'superadmin';
    ProductoDetalleSheet.show(
      context,
      producto: p,
      esAdmin: esAdmin,
      onEditar: esAdmin ? () => _abrirFormulario(context, inv, producto: p) : null,
      onKardex: () => _abrirKardex(p),
      onAjuste: !esCajero ? () => _abrirAjuste(p) : null,
      onTransferir: (esAdmin && _tiendas.length >= 2) ? () => _abrirTransferencia(p) : null,
    );
  }

  /// Desvanece lo de abajo y avisa que hay más, hasta llegar al final.
  Widget _ieConDesvanecido(Widget lista, {required Color fondo, required bool hayMas}) {
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.axis == Axis.vertical) {
          final alFinal = n.metrics.pixels >= n.metrics.maxScrollExtent - 8;
          if (alFinal != _ieAlFinal) _rehacer(() => _ieAlFinal = alFinal);
        }
        return false;
      },
      child: Stack(children: [
        Positioned.fill(child: lista),
        if (hayMas && !_ieAlFinal)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 64,
            child: IgnorePointer(
              child: Container(
                alignment: Alignment.bottomCenter,
                padding: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [fondo.withValues(alpha: 0), fondo],
                    stops: const [0, 0.75],
                  ),
                ),
                child: Text('Baja para ver más ↓', style: _ie(12.5, w: FontWeight.w700, c: _ieVerdeMedio)),
              ),
            ),
          ),
      ]),
    );
  }

  // ── Cajero: tarjetas ──────────────────────────────────
  Widget _ieTarjetas(List<Producto> productos, InventarioProvider inv) {
    final grilla = GridView.builder(
      key: const Key('inv_tarjetas'),
      padding: const EdgeInsets.only(bottom: 40),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 300,
        mainAxisExtent: 136,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: productos.length,
      itemBuilder: (_, i) => _ieTarjeta(productos[i], inv),
    );
    return _ieConDesvanecido(grilla, fondo: _ieMenta, hayMas: productos.length > 6);
  }

  Widget _ieTarjeta(Producto p, InventarioProvider inv) {
    final (fondo, color) = _ieTono(p.categoria);
    final (txt, eFondo, eColor, frac) = _ieEstadoUi(p.stockActual, p.stockMinimo);
    final codigo = p.referencia.isNotEmpty ? p.referencia : '';
    final cat = p.categoria.isNotEmpty ? p.categoria : 'Sin categoría';
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: Key('inv_producto_${p.id}'),
        borderRadius: BorderRadius.circular(16),
        onTap: () => _ieAbrirProducto(p, inv),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _ieMentaClara),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(12)),
                child: Text(p.nombre.isNotEmpty ? p.nombre[0].toUpperCase() : '?',
                    style: _ie(16, w: FontWeight.w800, c: color)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: _ie(14, w: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(codigo.isEmpty ? cat : '$codigo · $cat',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: _ie(11.5, c: _ieTenue)),
                ]),
              ),
            ]),
            const Spacer(),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(_iePesos(p.precio), style: _ie(22, w: FontWeight.w800, ls: -0.4)),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: eFondo, borderRadius: BorderRadius.circular(99)),
                child: Text('${_ieNum(p.stockActual)} · $txt', style: _ie(12, w: FontWeight.w800, c: eColor)),
              ),
            ]),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: frac,
                minHeight: 6,
                backgroundColor: _ieLinea,
                valueColor: AlwaysStoppedAnimation(eColor),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  // ── Administrador y supervisor: tabla ─────────────────
  Widget _ieTabla(List<Producto> productos, InventarioProvider inv, {required bool esAdmin}) {
    final inactivos = _activoFiltro == 'false';
    Widget th(String t, {int flex = 10, bool der = false}) => Expanded(
          flex: flex,
          child: Text(t,
              textAlign: der ? TextAlign.right : TextAlign.left,
              style: _ie(11, w: FontWeight.w800, c: _ieTenue, ls: 0.6)),
        );

    final cabeza = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 9),
      child: Row(children: [
        th('PRODUCTO', flex: 27),
        const SizedBox(width: 12),
        th('CATEGORÍA'),
        if (esAdmin) ...[
          const SizedBox(width: 12),
          th('COSTO', flex: 9, der: true),
        ],
        const SizedBox(width: 12),
        th('PRECIO', der: true),
        if (esAdmin) ...[
          const SizedBox(width: 12),
          th('GANANCIA', flex: 9, der: true),
        ],
        const SizedBox(width: 12),
        th('EN TIENDA', flex: 15, der: true),
        const SizedBox(width: 40),
      ]),
    );

    final lista = ListView.builder(
      key: const Key('inv_tabla'),
      padding: const EdgeInsets.only(bottom: 40),
      itemCount: productos.length,
      itemBuilder: (_, i) => _ieFila(productos[i], i, inv, esAdmin: esAdmin, inactivos: inactivos),
    );

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _ieMentaClara),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        cabeza,
        Expanded(child: _ieConDesvanecido(lista, fondo: Colors.white, hayMas: productos.length > 7)),
      ]),
    );
  }

  Widget _ieFila(Producto p, int i, InventarioProvider inv, {required bool esAdmin, required bool inactivos}) {
    final (fondo, color) = _ieTono(p.categoria);
    final (txt, eFondo, eColor, frac) = inactivos
        ? ('Inactivo', const Color(0xFFF5F5F4), const Color(0xFF57534E), 0.0)
        : _ieEstadoUi(p.stockActual, p.stockMinimo);
    final ganancia = p.precioCompra > 0 ? (p.precio - p.precioCompra) / p.precioCompra * 100 : null;
    final gColor = ganancia == null ? _ieTenue : ganancia < 0 ? _ieRojo : ganancia < 10 ? _ieAmbar : _ieVerdeMedio;
    final gFondo = ganancia == null ? _ieLinea : ganancia < 0 ? const Color(0xFFFEE2E2) : ganancia < 10 ? const Color(0xFFFEF3C7) : _ieMenta;
    final hover = _hoveredRow == i;

    return MouseRegion(
      onEnter: (_) => _rehacer(() => _hoveredRow = i),
      onExit: (_) => _rehacer(() => _hoveredRow = null),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        key: Key('inv_producto_${p.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _ieAbrirProducto(p, inv),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            color: hover ? _ieMenta : (i.isOdd ? const Color(0xFFF7FEFB) : Colors.white),
            border: const Border(top: BorderSide(color: _ieLinea)),
          ),
          child: Row(children: [
            Expanded(
              flex: 27,
              child: Row(children: [
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(11)),
                  child: Text(p.nombre.isNotEmpty ? p.nombre[0].toUpperCase() : '?',
                      style: _ie(15, w: FontWeight.w800, c: color)),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.nombre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _ie(13.5, w: FontWeight.w700, c: inactivos ? _ieTenue : _ieTinta)),
                    if (p.referencia.isNotEmpty)
                      Text(p.referencia, maxLines: 1, overflow: TextOverflow.ellipsis, style: _ie(11.5, c: _ieTenue)),
                  ]),
                ),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 10,
              child: Align(
                alignment: Alignment.centerLeft,
                child: p.categoria.isEmpty || p.categoria == 'Sin categoría'
                    ? Text('—', style: _ie(12, c: _ieTenue))
                    : Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(99)),
                        child: Text(p.categoria,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: _ie(11.5, w: FontWeight.w700, c: color)),
                      ),
              ),
            ),
            if (esAdmin) ...[
              const SizedBox(width: 12),
              Expanded(
                flex: 9,
                child: Text(_iePesos(p.precioCompra), textAlign: TextAlign.right, style: _ie(13, c: _ieSuave)),
              ),
            ],
            const SizedBox(width: 12),
            Expanded(
              flex: 10,
              child: Text(_iePesos(p.precio), textAlign: TextAlign.right, style: _ie(14, w: FontWeight.w800)),
            ),
            if (esAdmin) ...[
              const SizedBox(width: 12),
              Expanded(
                flex: 9,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: gFondo, borderRadius: BorderRadius.circular(99)),
                    child: Text(ganancia == null ? '—' : '${ganancia.round()}%',
                        style: _ie(12, w: FontWeight.w800, c: gColor)),
                  ),
                ),
              ),
            ],
            const SizedBox(width: 12),
            Expanded(
              flex: 15,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                  Text.rich(TextSpan(children: [
                    TextSpan(text: _ieNum(p.stockActual), style: _ie(13.5, w: FontWeight.w800)),
                    TextSpan(text: ' und', style: _ie(11, c: _ieTenue)),
                  ])),
                  const SizedBox(height: 4),
                  SizedBox(
                    width: 58,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: frac,
                        minHeight: 5,
                        backgroundColor: _ieLinea,
                        valueColor: AlwaysStoppedAnimation(eColor),
                      ),
                    ),
                  ),
                ]),
                const SizedBox(width: 9),
                Container(
                  width: 66,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  decoration: BoxDecoration(color: eFondo, borderRadius: BorderRadius.circular(99)),
                  child: Text(txt, style: _ie(11.5, w: FontWeight.w800, c: eColor)),
                ),
              ]),
              ),
            ),
            SizedBox(width: 40, child: _ieMenuFila(p, inv, esAdmin: esAdmin, inactivos: inactivos)),
          ]),
        ),
      ),
    );
  }

  Widget _ieMenuFila(Producto p, InventarioProvider inv, {required bool esAdmin, required bool inactivos}) {
    if (inactivos) {
      if (!esAdmin) return const SizedBox();
      return IconButton(
        tooltip: 'Reactivar',
        icon: const Icon(Icons.refresh_rounded, size: 18, color: _ieVerdeMedio),
        onPressed: () => _confirmarReactivar(context, inv, p),
      );
    }
    PopupMenuItem<String> item(String v, String t, IconData i, {Color c = _ieSuave}) => PopupMenuItem(
          value: v,
          child: Row(children: [
            Icon(i, size: 16, color: c),
            const SizedBox(width: 10),
            Text(t, style: _ie(13, c: c == _ieSuave ? _ieTinta : c)),
          ]),
        );
    return PopupMenuButton<String>(
      key: Key('inv_menu_${p.id}'),
      tooltip: 'Más',
      icon: const Icon(Icons.more_vert_rounded, size: 18, color: _ieSuave),
      padding: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: (v) {
        if (v == 'edit') _abrirFormulario(context, inv, producto: p);
        if (v == 'kardex') _abrirKardex(p);
        if (v == 'transfer') _abrirTransferencia(p);
        if (v == 'adjust') _abrirAjuste(p);
        if (v == 'del') _confirmarEliminar(context, inv, p);
      },
      itemBuilder: (_) => [
        if (esAdmin) item('edit', 'Editar', Icons.edit_rounded),
        item('kardex', 'Kardex', Icons.timeline_rounded),
        if (esAdmin && _tiendas.length >= 2) item('transfer', 'Transferir', Icons.swap_horiz_rounded),
        item('adjust', 'Ajustar stock', Icons.tune_rounded),
        if (esAdmin) item('del', 'Desactivar', Icons.block_rounded, c: _ieRojo),
      ],
    );
  }

  // ══════════════════════════════════════════════════════
  // DERECHA
  // ══════════════════════════════════════════════════════
  Widget _ieTarjetaLado({required String titulo, Widget? derecha, required Widget hijo, bool crece = false, Key? key}) {
    final caja = Container(
      key: key,
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _ieMentaClara),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: crece ? MainAxisSize.max : MainAxisSize.min, children: [
        Row(children: [
          Expanded(child: Text(titulo, style: _ie(15, w: FontWeight.w800))),
          ?derecha,
        ]),
        if (crece) Expanded(child: hijo) else hijo,
      ]),
    );
    return crece ? Expanded(child: caja) : caja;
  }

  /// Productos agotados primero y luego los que tienen poco.
  List<Map<String, dynamic>> get _iePorReponer => [..._alertasAgotado, ..._alertasBajo];

  /// Cuántos hay por reponer: el mismo número de la cifra de arriba.
  int get _ieTotalReponer {
    final d = _dashboard;
    if (d == null) return _iePorReponer.length;
    return _InventarioScreenState._toInt(d['alertas_criticas']) + _InventarioScreenState._toInt(d['alertas_stock_bajo']);
  }

  Widget _ieItemReponer(Map<String, dynamic> a) {
    final nombre = (a['producto_nombre'] ?? '—').toString();
    final cat = (a['categoria_nombre'] ?? '').toString();
    final q = _InventarioScreenState._toInt(a['stock_actual']);
    final mn = _InventarioScreenState._toInt(a['stock_minimo']);
    final agot = q <= 0;
    final color = agot ? _ieRojo : _ieAmbar;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: () => _abrirDetalleDesdeAlerta(a['producto'] as int?, nombre),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: agot ? _ieRojoFondo : _ieAmbarFondo,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: agot ? _ieRojoBorde : _ieAmbarBorde),
          ),
          child: Row(children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
              child: Text(_ieEmoji(cat), style: const TextStyle(fontSize: 16)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(
                    child: Text(nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: _ie(13, w: FontWeight.w700)),
                  ),
                  const SizedBox(width: 6),
                  Text(agot ? 'Agotado' : 'Quedan $q', style: _ie(11.5, w: FontWeight.w800, c: color)),
                ]),
                const SizedBox(height: 4),
                Row(children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: mn > 0 ? (q / mn).clamp(0.03, 1.0) : 0.03,
                        minHeight: 5,
                        backgroundColor: Colors.white,
                        valueColor: AlwaysStoppedAnimation(color),
                      ),
                    ),
                  ),
                  if (mn > 0) ...[
                    const SizedBox(width: 6),
                    Text('mín. $mn', style: _ie(11, c: _ieTenue)),
                  ],
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _ieInsignia(int n) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
        decoration: BoxDecoration(
          color: n > 0 ? const Color(0xFFFEE2E2) : _ieMentaClara,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(_ieNum(n), style: _ie(12, w: FontWeight.w800, c: n > 0 ? _ieRojo : _ieVerdeMedio)),
      );

  Widget _ieBotonAncho(String texto, VoidCallback onTap, {required String clave}) => Material(
        color: _ieOscuro,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          key: Key(clave),
          borderRadius: BorderRadius.circular(11),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(texto, textAlign: TextAlign.center, style: _ie(13, w: FontWeight.w800, c: Colors.white)),
          ),
        ),
      );

  Widget _ieEnlace(String texto, VoidCallback onTap, {required String clave}) => Center(
        child: TextButton(
          key: Key(clave),
          onPressed: onTap,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(texto, style: _ie(12, w: FontWeight.w700, c: _ieVerdeMedio)),
        ),
      );

  void _ieVerReponer() {
    _rehacer(() {
      _filtAlerta = _alertasAgotado.isNotEmpty ? 'agotado' : 'bajo';
      _activoFiltro = 'true';
    });
    _aplicarFiltros();
  }

  Widget _ieReponerContenido({required int mostrar, required Widget boton}) {
    final lista = _iePorReponer;
    if (_cargandoInsights && lista.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Center(
          child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: _ieVerdeMedio)),
        ),
      );
    }
    if (lista.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(children: [
          const Text('🎉', style: TextStyle(fontSize: 26)),
          const SizedBox(height: 4),
          Text('No hay nada por reponer', style: _ie(13, w: FontWeight.w700)),
          Text('Todos los productos tienen unidades.', style: _ie(12, c: _ieTenue)),
        ]),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 10),
      for (final a in lista.take(mostrar)) ...[
        _ieItemReponer(a),
        const SizedBox(height: 7),
      ],
      const SizedBox(height: 3),
      boton,
      const SizedBox(height: 4),
      _ieEnlace(_ieTotalReponer > mostrar ? 'Ver los ${_ieNum(_ieTotalReponer)} →' : 'Verlos en la lista →', _ieVerReponer,
          clave: 'inv_ver_reponer'),
    ]);
  }

  // ── Cajero ────────────────────────────────────────────
  Widget _ieLadoCajero() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _ieTarjetaLado(
        key: const Key('inv_se_acaban'),
        titulo: '🛒 Se están acabando',
        derecha: _ieInsignia(_ieTotalReponer),
        hijo: _ieReponerContenido(
          mostrar: 2,
          boton: _ieBotonAncho('📋 Copiar la lista para el admin', _ieCopiarLista, clave: 'inv_copiar_lista'),
        ),
      ),
      const SizedBox(height: 12),
      _ieTarjetaLado(
        key: const Key('inv_hoy'),
        titulo: '🕑 Hoy en la tienda',
        derecha: Text('unidades', style: _ie(12, c: _ieTenue)),
        crece: true,
        hijo: _ieHoy(),
      ),
    ]);
  }

  Future<void> _ieCopiarLista() async {
    final auth = context.read<AuthProvider>();
    final b = StringBuffer('Por reponer en ${auth.tiendaNombre.isNotEmpty ? auth.tiendaNombre : 'la tienda'}:\n');
    for (final a in _iePorReponer) {
      final q = _InventarioScreenState._toInt(a['stock_actual']);
      b.writeln('• ${a['producto_nombre'] ?? '—'} — ${q <= 0 ? 'agotado' : 'quedan $q'}');
    }
    await Clipboard.setData(ClipboardData(text: b.toString().trimRight()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Lista copiada. Pégala en el chat del administrador.'),
      backgroundColor: _ieVerdeMedio,
    ));
  }

  /// Qué fue cada movimiento: (emoji, fondo, nombre, entra).
  (String, Color, String, bool) _ieTipoMov(Map<String, dynamic> m) {
    final tipo = (m['tipo'] ?? '').toString();
    final ref = (m['referencia_tipo'] ?? '').toString();
    switch (tipo) {
      case 'salida':
        if (ref == 'venta') return ('🛍️', const Color(0xFFFCE7F3), 'Venta', false);
        if (ref.contains('separado')) return ('🧾', _ieMentaClara, 'Separado', false);
        return ('📤', const Color(0xFFFCE7F3), 'Salió', false);
      case 'entrada':
        if (ref == 'devolucion' || ref.startsWith('cambio') || ref == 'anulacion' || ref.contains('cancelacion')) {
          return ('↩️', const Color(0xFFEDE9FE), 'Devolución', true);
        }
        if (ref == 'recuperacion_averia') return ('🔧', const Color(0xFFFEF3C7), 'Avería recuperada', true);
        return ('📦', const Color(0xFFFEF3C7), 'Llegó', true);
      case 'dano':
        return ('💔', const Color(0xFFFFEDD5), 'Avería', false);
      case 'transferencia':
        return ('🚚', const Color(0xFFE0F2FE), 'Traslado', false);
      default:
        return ('✏️', _ieLinea, 'Ajuste', true);
    }
  }

  List<Map<String, dynamic>> get _ieMovHoy {
    final hoy = DateTime.now();
    return _movimientos.where((m) {
      final f = DateTime.tryParse((m['created_at'] ?? '').toString())?.toLocal();
      return f != null && f.year == hoy.year && f.month == hoy.month && f.day == hoy.day;
    }).toList();
  }

  Widget _ieHoy() {
    final movs = _ieMovHoy;
    var vendidas = 0.0, devueltas = 0.0, llegaron = 0.0;
    for (final m in movs) {
      final (_, _, nombre, _) = _ieTipoMov(m);
      final q = _InventarioScreenState._toDouble(m['cantidad']).abs();
      if (nombre == 'Venta') vendidas += q;
      if (nombre == 'Devolución') devueltas += q;
      if (nombre == 'Llegó') llegaron += q;
    }
    Widget mini(String emoji, double n, String uno, String varios, Color fondo, String clave) => Expanded(
          child: Container(
            key: Key(clave),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(12)),
            child: Column(children: [
              Text(emoji, style: const TextStyle(fontSize: 15)),
              Text(_ieNum(n), style: _ie(16, w: FontWeight.w800)),
              Text(n == 1 ? uno : varios, style: _ie(10.5, c: _ieSuave)),
            ]),
          ),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 10),
      Row(children: [
        mini('🛍️', vendidas, 'vendida', 'vendidas', const Color(0xFFFDF2F8), 'inv_hoy_vendidas'),
        const SizedBox(width: 6),
        mini('↩️', devueltas, 'devuelta', 'devueltas', const Color(0xFFF5F3FF), 'inv_hoy_devueltas'),
        const SizedBox(width: 6),
        mini('📦', llegaron, 'llegó', 'llegaron', const Color(0xFFFFFBEB), 'inv_hoy_llegaron'),
      ]),
      const SizedBox(height: 12),
      Expanded(
        child: movs.isEmpty
            ? Center(
                child: Text(_cargandoInsights ? 'Cargando…' : 'Todavía no hay movimientos hoy.',
                    style: _ie(12.5, c: _ieTenue)),
              )
            : ClipRect(child: _ieLineaTiempo(movs, scroll: false)),
      ),
      if (movs.isNotEmpty) _ieEnlace('Ver todo el día →', () => _ieVerDia(movs), clave: 'inv_hoy_todo'),
    ]);
  }

  Widget _ieLineaTiempo(List<Map<String, dynamic>> movs, {required bool scroll}) {
    final filas = <Widget>[];
    for (var i = 0; i < movs.length; i++) {
      final m = movs[i];
      final ultimo = i == movs.length - 1;
      final (emoji, fondo, nombre, entra) = _ieTipoMov(m);
      final q = _InventarioScreenState._toDouble(m['cantidad']).abs();
      final f = DateTime.tryParse((m['created_at'] ?? '').toString())?.toLocal();
      final hora = f == null
          ? ''
          : '${f.hour % 12 == 0 ? 12 : f.hour % 12}:${f.minute.toString().padLeft(2, '0')} ${f.hour < 12 ? 'a. m.' : 'p. m.'}';
      filas.add(IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: 32,
            child: Column(children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(10)),
                child: Text(emoji, style: const TextStyle(fontSize: 15)),
              ),
              if (!ultimo)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 3),
                    decoration: BoxDecoration(color: _ieMentaClara, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: ultimo ? 0 : 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text((m['producto_nombre'] ?? '—').toString(),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: _ie(13, w: FontWeight.w700)),
                    Text(hora.isEmpty ? nombre : '$hora · $nombre', style: _ie(11.5, c: _ieTenue)),
                  ]),
                ),
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(minWidth: 30),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: entra ? _ieMentaClara : const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text('${entra ? '+' : '−'}${_ieNum(q)}',
                      textAlign: TextAlign.center,
                      style: _ie(12.5, w: FontWeight.w800, c: entra ? _ieVerdeMedio : _ieRojo)),
                ),
              ]),
            ),
          ),
        ]),
      ));
    }
    if (scroll) return ListView(shrinkWrap: true, children: filas);
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: filas),
    );
  }

  void _ieVerDia(List<Map<String, dynamic>> movs) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440, maxHeight: 560),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Expanded(child: Text('🕑 Todo lo de hoy', style: _ie(17, w: FontWeight.w800))),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: _ieSuave),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ]),
              const SizedBox(height: 10),
              Flexible(child: _ieLineaTiempo(movs, scroll: true)),
            ]),
          ),
        ),
      ),
    );
  }

  // ── Administrador ─────────────────────────────────────
  Widget _ieLadoAdmin() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _ieTarjetaLado(
        key: const Key('inv_por_reponer'),
        titulo: '🛒 Por reponer',
        derecha: _ieInsignia(_ieTotalReponer),
        hijo: _ieReponerContenido(
          mostrar: 3,
          boton: widget.onNavigate == null
              ? const SizedBox.shrink()
              : _ieBotonAncho('🛒 Hacer pedido de compra', () => widget.onNavigate!('compras'),
                  clave: 'inv_pedido_compra'),
        ),
      ),
      const SizedBox(height: 12),
      _ieTarjetaLado(
        key: const Key('inv_mas_vendido'),
        titulo: '🔥 Lo que más se vende',
        derecha: Text('este mes', style: _ie(12, c: _ieTenue)),
        crece: true,
        hijo: _ieMasVendido(),
      ),
    ]);
  }

  Widget _ieMasVendido() {
    final top = _topMes.take(5).toList();
    if (top.isEmpty) {
      return Center(
        child: Text(_cargandoInsights ? 'Cargando…' : 'Todavía no hay ventas este mes.',
            style: _ie(12.5, c: _ieTenue)),
      );
    }
    final maximo = top
        .map((t) => _InventarioScreenState._toDouble(t['total_vendido']))
        .fold<double>(1, (m, v) => v > m ? v : m);
    return ClipRect(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 12),
          for (var i = 0; i < top.length; i++) ...[
            Builder(builder: (_) {
              final t = top[i];
              final nombre = (t['producto'] ?? t['producto_nombre'] ?? '—').toString();
              final u = _InventarioScreenState._toDouble(t['total_vendido']);
              return Row(children: [
                SizedBox(
                  width: 24,
                  child: i == 0
                      ? const Text('🥇', style: TextStyle(fontSize: 14))
                      : Text('${i + 1}', style: _ie(13, w: FontWeight.w800, c: _ieTenue)),
                ),
                Text(_ieEmoji((t['categoria'] ?? '').toString()), style: const TextStyle(fontSize: 15)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Expanded(
                        child: Text(nombre,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: _ie(13, w: FontWeight.w700)),
                      ),
                      const SizedBox(width: 6),
                      Text('${_ieNum(u)} und', style: _ie(13, w: FontWeight.w800, c: _ieVerdeMedio)),
                    ]),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: Stack(children: [
                        Container(height: 6, color: _ieLinea),
                        FractionallySizedBox(
                          widthFactor: (u / maximo).clamp(0.04, 1.0),
                          child: Container(
                            height: 6,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(colors: [Color(0xFF6EE7B7), _ieVerde]),
                            ),
                          ),
                        ),
                      ]),
                    ),
                  ]),
                ),
              ]);
            }),
            const SizedBox(height: 12),
          ],
        ]),
      ),
    );
  }
}
