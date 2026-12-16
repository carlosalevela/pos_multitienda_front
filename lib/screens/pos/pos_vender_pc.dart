// lib/screens/pos/pos_vender_pc.dart
//
// «Vender» en el computador, con la barra de abajo tipo Mac:
//  · izquierda: cuentas abiertas, buscador, categorías y los productos en
//    tarjetas (las que ya están en la cuenta quedan marcadas);
//  · derecha: «Lo que lleva el cliente», acciones, total y «Cobrar».
// El celular sigue con su propio diseño (en pos_screen.dart).

part of 'pos_screen.dart';

const _vMenta = Color(0xFFECFDF5);
const _vMentaClara = Color(0xFFD1FAE5);
const _vVerde = Color(0xFF059669);
const _vVerdeMedio = Color(0xFF047857);
const _vOscuro = Color(0xFF064E3B);
const _vSuave = Color(0xFF3F5249);
const _vTenue = Color(0xFF6B7A73);
const _vRojo = Color(0xFFB91C1C);

String _vUnidades(double n) =>
    n == n.roundToDouble() ? '${n.round()}' : n.toStringAsFixed(1).replaceAll('.', ',');

extension _VenderPc on _PosScreenState {
  // ══════════════════════════════════════════════════════════
  // PANTALLA
  // ══════════════════════════════════════════════════════════
  Widget _venderPc(PosProvider pos, AuthProvider auth, NotificacionesProvider notif, double ancho) {
    final panel = ancho >= 1300 ? 440.0 : (ancho * 0.38).clamp(380.0, 440.0);
    return Container(
      color: _vMenta,
      padding: const EdgeInsets.fromLTRB(28, 16, 28, 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _cuentasPc(pos),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _buscadorPc(pos, auth)),
              const SizedBox(width: 10),
              _campanaPc(notif),
            ]),
            const SizedBox(height: 12),
            _categoriasPc(),
            const SizedBox(height: 4),
            Expanded(child: _productosPc(pos, auth)),
          ]),
        ),
        const SizedBox(width: 18),
        SizedBox(width: panel, child: _panelLlevaPc(pos, auth)),
      ]),
    );
  }

  // ── Cuentas abiertas ─────────────────────────────────────
  /// Guarda la cuenta actual en espera y deja una nueva vacía.
  void _nuevaCuentaPc(PosProvider pos) {
    final ok = pos.parquearTicket(
      clienteSnap: _clienteSnap(_clienteSeleccionado),
      separadosCliente: _separadosCliente,
    );
    if (ok) {
      _rehacer(() {
        _clienteSeleccionado = null;
        _separadosCliente = 0;
      });
      _descuentoCtrl.clear();
    } else {
      _showSnack('La cuenta está vacía: agrega un producto primero', _kAmber);
    }
  }

  void _restaurarCuentaPc(PosProvider pos, int i) {
    final snap = pos.restaurarTicket(
      i,
      clienteSnapActual: _clienteSnap(_clienteSeleccionado),
      separadosActual: _separadosCliente,
    );
    _rehacer(() {
      _clienteSeleccionado = snap?.clienteSnap != null ? Cliente.fromJson(snap!.clienteSnap!) : null;
      _separadosCliente = snap?.separadosCliente ?? 0;
    });
    _descuentoCtrl.clear();
    _montoCtrl.clear();
    _mixtoEfectivoCtrl.clear();
    _refCtrl.clear();
  }

  Widget _cuentasPc(PosProvider pos) {
    final actual = Container(
      key: const Key('pos_cuenta_actual'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: _vOscuro,
        borderRadius: BorderRadius.circular(13),
        boxShadow: const [BoxShadow(color: Color(0x38064E3B), blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Text('🧾', style: TextStyle(fontSize: 14)),
        const SizedBox(width: 7),
        Text(pos.numeroActual != null ? 'Cuenta ${pos.numeroActual}' : 'Cuenta actual',
            style: posT(13, w: FontWeight.w800, c: Colors.white)),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .18),
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(pesos(pos.totalConDescuento), style: posT(12, w: FontWeight.w800, c: Colors.white)),
        ),
      ]),
    );

    final enEspera = [
      for (final e in pos.ticketsParkados.asMap().entries)
        Padding(
          padding: const EdgeInsets.only(left: 8),
          child: PosToque(
            key: Key('pos_cuenta_espera_${e.key}'),
            etiqueta: 'Volver a la cuenta ${e.value.numero}',
            onTap: () => _restaurarCuentaPc(pos, e.key),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Text('⏸️', style: TextStyle(fontSize: 13)),
                const SizedBox(width: 6),
                Text('En espera · ${pesos(e.value.total)}',
                    style: posT(13, w: FontWeight.w700, c: const Color(0xFF92400E))),
                const SizedBox(width: 2),
                Tooltip(
                  message: 'Descartar esta cuenta',
                  child: PosToque(
                    etiqueta: 'Descartar',
                    onTap: () => _confirmarDescartarTicket(pos, e.key),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(Icons.close_rounded, size: 15, color: Color(0xFFB45309)),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
    ];

    final nueva = PosToque(
      key: const Key('pos_nueva_cuenta'),
      etiqueta: 'Nueva cuenta',
      onTap: () => _nuevaCuentaPc(pos),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: const Color(0xFF6EE7B7), width: 1.5),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.add_rounded, size: 17, color: _vVerdeMedio),
          const SizedBox(width: 5),
          Text('Nueva cuenta', style: posT(13, w: FontWeight.w800, c: _vVerdeMedio)),
        ]),
      ),
    );

    return Row(children: [
      Expanded(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            actual,
            ...enEspera,
            const SizedBox(width: 8),
            Tooltip(message: 'Deja esta cuenta en espera y empieza otra (F4)', child: nueva),
          ]),
        ),
      ),
      const SizedBox(width: 10),
      Text.rich(
        TextSpan(children: [
          TextSpan(text: 'Atajos: ', style: posT(12.5, c: _vTenue)),
          TextSpan(text: 'F2', style: posT(12.5, w: FontWeight.w800, c: _vSuave)),
          TextSpan(text: ' cobrar · ', style: posT(12.5, c: _vTenue)),
          TextSpan(text: 'F4', style: posT(12.5, w: FontWeight.w800, c: _vSuave)),
          TextSpan(text: ' nueva cuenta', style: posT(12.5, c: _vTenue)),
        ]),
      ),
    ]);
  }

  // ── Buscador y campana ───────────────────────────────────
  Widget _buscadorPc(PosProvider pos, AuthProvider auth) {
    return Container(
      height: 54,
      padding: const EdgeInsets.only(left: 16, right: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _vVerde, width: 2),
        boxShadow: const [BoxShadow(color: Color(0x1A059669), blurRadius: 18, offset: Offset(0, 6))],
      ),
      child: Row(children: [
        const Icon(Icons.search_rounded, color: _vVerdeMedio, size: 21),
        const SizedBox(width: 12),
        Expanded(
          child: TextField(
            key: const Key('pos_buscar'),
            controller: _searchCtrl,
            focusNode: _focoBuscar,
            autofocus: true,
            style: posT(15),
            decoration: InputDecoration(
              isCollapsed: true,
              border: InputBorder.none,
              hintText: 'Escribe el nombre o el código… o pasa el lector',
              hintStyle: posT(15, c: _vTenue),
            ),
            onChanged: (v) {
              _rehacer(() {});
              _debounceSearch?.cancel();
              _debounceSearch = Timer(const Duration(milliseconds: 300), () {
                final tid = auth.tiendaId;
                if (v.isEmpty) {
                  _cargarTodos();
                } else {
                  pos.cargarProductos(q: v, tiendaId: tid > 0 ? tid : null);
                }
              });
            },
          ),
        ),
        if (_searchCtrl.text.isNotEmpty)
          IconButton(
            tooltip: 'Borrar',
            icon: const Icon(Icons.close_rounded, size: 18, color: _vTenue),
            onPressed: () {
              _searchCtrl.clear();
              _rehacer(() {});
              _cargarTodos();
            },
          ),
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: _scanActivo ? _vMentaClara : _vMenta,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.barcode_reader, size: 15, color: _vVerdeMedio),
            const SizedBox(width: 6),
            Text(_scanActivo ? '¡Leído!' : 'Lector listo', style: posT(12.5, w: FontWeight.w700, c: _vVerdeMedio)),
          ]),
        ),
      ]),
    );
  }

  Widget _campanaPc(NotificacionesProvider notif) {
    final n = _countStockBajo + notif.totalAlertas;
    final abierto = _notifOverlay != null;
    return CompositedTransformTarget(
      link: _notifLink,
      child: PosToque(
        key: const Key('pos_campana'),
        etiqueta: 'Avisos',
        onTap: () => _toggleNotifMenu(context),
        child: Stack(clipBehavior: Clip.none, children: [
          Container(
            width: 54,
            height: 54,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: abierto ? _vMentaClara : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: abierto ? _vVerde : _vMentaClara),
            ),
            child: const Text('🔔', style: TextStyle(fontSize: 20)),
          ),
          if (n > 0)
            Positioned(
              top: 7,
              right: 7,
              child: Container(
                constraints: const BoxConstraints(minWidth: 18),
                height: 18,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: const Color(0xFFDC2626), borderRadius: BorderRadius.circular(99)),
                child: Text(n > 9 ? '9+' : '$n', style: posT(10.5, w: FontWeight.w800, c: Colors.white)),
              ),
            ),
        ]),
      ),
    );
  }

  // ── Categorías ───────────────────────────────────────────
  Widget _categoriasPc() {
    Widget chip(int? id, String nombre) {
      final sel = _catId == id;
      final todo = id == null;
      final (fondo, _) = tonoCategoria(nombre);
      return Padding(
        padding: const EdgeInsets.only(right: 8, bottom: 8),
        child: PosToque(
          key: Key(todo ? 'pos_cat_todo' : 'pos_cat_$id'),
          etiqueta: nombre,
          onTap: () => _seleccionarCategoria(id),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.fromLTRB(6, 5, 13, 5),
            decoration: BoxDecoration(
              color: sel ? _vOscuro : Colors.white,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: sel ? _vOscuro : _vMentaClara),
              boxShadow: sel ? const [BoxShadow(color: Color(0x33064E3B), blurRadius: 12, offset: Offset(0, 4))] : null,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: sel ? Colors.white.withValues(alpha: .16) : (todo ? _vMentaClara : fondo),
                  shape: BoxShape.circle,
                ),
                child: Text(todo ? '✨' : emojiCategoria(nombre), style: const TextStyle(fontSize: 13)),
              ),
              const SizedBox(width: 7),
              Text(nombre, style: posT(13, w: FontWeight.w700, c: sel ? Colors.white : _vSuave)),
            ]),
          ),
        ),
      );
    }

    return SizedBox(
      height: 46,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          chip(null, 'Todo'),
          if (_cargandoCats)
            const Padding(
              padding: EdgeInsets.only(left: 8, top: 8),
              child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: _vVerde)),
            )
          else
            for (final c in _categorias)
              if (c['id'] is int) chip(c['id'] as int, (c['nombre'] ?? '').toString()),
        ]),
      ),
    );
  }

  // ── Productos en tarjetas ────────────────────────────────
  Widget _productosPc(PosProvider pos, AuthProvider auth) {
    if (pos.buscando || pos.resultados.isEmpty) return _buildProductGrid(pos, auth);
    final enCuenta = <int, int>{};
    for (final it in pos.carrito) {
      enCuenta[it.producto.id] = (enCuenta[it.producto.id] ?? 0) + it.cantidad;
    }
    final grilla = GridView.builder(
      key: const Key('pos_tarjetas'),
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 44),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 260,
        mainAxisExtent: 150,
        crossAxisSpacing: 12,
        mainAxisSpacing: 14,
      ),
      itemCount: pos.resultados.length,
      itemBuilder: (_, i) {
        final p = pos.resultados[i];
        return _tarjetaPc(p, pos, enCuenta[p.id] ?? 0);
      },
    );
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.axis == Axis.vertical) {
          final alFinal = n.metrics.pixels >= n.metrics.maxScrollExtent - 8;
          if (alFinal != _gridAlFinal) _rehacer(() => _gridAlFinal = alFinal);
        }
        return false;
      },
      child: LayoutBuilder(builder: (_, c) {
        final columnas = max(1, ((c.maxWidth + 12) / (260 + 12)).ceil());
        final filas = (pos.resultados.length / columnas).ceil();
        final hayMas = filas * (150 + 14) + 10 > c.maxHeight;
        return Stack(children: [
          Positioned.fill(child: grilla),
          if (hayMas && !_gridAlFinal)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 60,
              child: IgnorePointer(
                child: Container(
                  alignment: Alignment.bottomCenter,
                  padding: const EdgeInsets.only(bottom: 8),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00ECFDF5), _vMenta],
                      stops: [0, .75],
                    ),
                  ),
                  child: Text('Baja para ver más ↓', style: posT(12.5, w: FontWeight.w700, c: _vVerdeMedio)),
                ),
              ),
            ),
        ]);
      }),
    );
  }

  Widget _tarjetaPc(Producto p, PosProvider pos, int enCuenta) {
    final agotado = p.stockActual <= 0;
    final poco = !agotado && p.stockMinimo > 0 && p.stockActual <= p.stockMinimo;
    final (fondo, _) = tonoCategoria(p.categoria);
    final (txt, pFondo, pColor) = agotado
        ? ('Agotado', const Color(0xFFFEE2E2), _vRojo)
        : poco
            ? ('Quedan ${_vUnidades(p.stockActual)}', const Color(0xFFFEF3C7), const Color(0xFFB45309))
            : ('${_vUnidades(p.stockActual)} und', _vMenta, _vVerdeMedio);
    final tieneFoto = p.imagen != null && p.imagen!.isNotEmpty;

    final tarjeta = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: enCuenta > 0 ? _vVerde : _vMentaClara, width: enCuenta > 0 ? 2 : 1),
        boxShadow: [
          BoxShadow(
            color: enCuenta > 0 ? const Color(0x29059669) : const Color(0x0A064E3B),
            blurRadius: enCuenta > 0 ? 16 : 8,
            offset: Offset(0, enCuenta > 0 ? 6 : 2),
          ),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(12)),
            child: tieneFoto
                ? Image.network(p.imagen!,
                    fit: BoxFit.cover,
                    width: 40,
                    height: 40,
                    errorBuilder: (_, _, _) => Text(emojiCategoria(p.categoria), style: const TextStyle(fontSize: 20)))
                : Text(emojiCategoria(p.categoria), style: const TextStyle(fontSize: 20)),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(color: pFondo, borderRadius: BorderRadius.circular(99)),
            child: Text(txt, style: posT(11.5, w: FontWeight.w800, c: pColor)),
          ),
        ]),
        const SizedBox(height: 8),
        Text(p.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: posT(13.5, w: FontWeight.w700)),
        Text(p.categoria.isEmpty ? 'Sin categoría' : p.categoria,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: posT(11.5, c: _vTenue)),
        const Spacer(),
        Row(children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(pesos(p.precio), style: posT(19, w: FontWeight.w800, espaciado: -.3)),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: agotado ? const Color(0xFFF3F4F3) : _vOscuro,
              borderRadius: BorderRadius.circular(11),
              boxShadow: agotado ? null : const [BoxShadow(color: Color(0x40064E3B), blurRadius: 8, offset: Offset(0, 3))],
            ),
            child: Icon(Icons.add_rounded, size: 21, color: agotado ? const Color(0xFFA3ADA8) : Colors.white),
          ),
        ]),
      ]),
    );

    return Opacity(
      opacity: agotado ? .55 : 1,
      child: PosToque(
        key: Key('pos_producto_${p.id}'),
        etiqueta: agotado ? '${p.nombre}, agotado' : 'Agregar ${p.nombre}',
        onTap: agotado
            ? null
            : () {
                pos.agregarAlCarrito(p);
                _aplicarDescuentoTierSiNecesario();
                _trasAgregar();
                HapticFeedback.lightImpact();
              },
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(child: tarjeta),
          if (enCuenta > 0)
            Positioned(
              top: -9,
              right: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: _vVerde,
                  borderRadius: BorderRadius.circular(99),
                  boxShadow: const [BoxShadow(color: Color(0x4D059669), blurRadius: 8, offset: Offset(0, 3))],
                ),
                child: Text('✓ $enCuenta en la cuenta', style: posT(11.5, w: FontWeight.w800, c: Colors.white)),
              ),
            ),
        ]),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════
  // DERECHA: LO QUE LLEVA EL CLIENTE
  // ══════════════════════════════════════════════════════════
  Widget _panelLlevaPc(PosProvider pos, AuthProvider auth) {
    final carrito = pos.carrito;
    final columnaMayor = carrito.any((i) => i.puedeMayoreo);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _vMentaClara),
        boxShadow: const [BoxShadow(color: Color(0x0F064E3B), blurRadius: 20, offset: Offset(0, 6))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const IconoModulo(icono: 'vender', fondo: Color(0xFFD1FAE5), tam: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Lo que lleva el cliente', style: posT(18, w: FontWeight.w800, c: _vOscuro)),
              Text(
                carrito.isEmpty
                    ? 'Toca un producto o pasa el lector'
                    : '${pos.unidades} ${pos.unidades == 1 ? 'unidad' : 'unidades'} · ${_PosScreenState._nProductos(carrito.length)}',
                style: posT(12.5, c: _vTenue),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        _franjaCliente(margen: EdgeInsets.zero),
        const SizedBox(height: 10),
        Expanded(
          child: carrito.isEmpty
              ? _carritoVacioPc()
              : LayoutBuilder(builder: (_, c) {
                  const alto = FilaCarritoPc.alto + 6;
                  final orden = ordenVisible(carrito);
                  final caben = max(1, (c.maxHeight / alto).floor());
                  final hayMas = orden.length > caben;
                  final mostrar = hayMas ? max(1, ((c.maxHeight - 56) / alto).floor()) : orden.length;
                  final sobra = c.maxHeight - mostrar * alto - (hayMas ? 56 : 0);
                  return Column(children: [
                    for (final i in orden.take(mostrar))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: FilaCarritoPc(
                          key: ValueKey('fila_${carrito[i].producto.id}'),
                          item: carrito[i],
                          nuevo: _esNuevo(pos, i),
                          columnaMayor: columnaMayor,
                          compacta: true,
                          onMenos: () => pos.decrementar(i),
                          onMas: () => pos.incrementar(i),
                          onMayor: () => pos.alternarMayoreo(i),
                        ),
                      ),
                    if (hayMas) _botonVerTodos(pos, orden.length - mostrar),
                    if (!hayMas && sobra > 40) ...[
                      const Spacer(),
                      Text('💡 Toca una tarjeta o pasa el lector para agregar más',
                          textAlign: TextAlign.center, style: posT(12, c: _vTenue)),
                    ],
                  ]);
                }),
        ),
        if (pos.errorMsg.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: _msgBanner(pos.errorMsg, isError: true),
          ),
        if (carrito.isNotEmpty) ...[
          const SizedBox(height: 10),
          _pieVenderPc(pos, auth),
        ],
      ]),
    );
  }

  Widget _carritoVacioPc() => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 76,
            height: 76,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              gradient: LinearGradient(colors: [_vMenta, _vMentaClara]),
              shape: BoxShape.circle,
            ),
            child: const Text('🛍️', style: TextStyle(fontSize: 34)),
          ),
          const SizedBox(height: 14),
          Text('Todavía no hay productos', style: posT(16, w: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('Toca una tarjeta de la izquierda\no pasa el lector por la etiqueta',
              textAlign: TextAlign.center, style: posT(13, c: _vTenue, alto: 1.4)),
        ]),
      );

  Widget _accionPc(String emoji, String texto, VoidCallback onTap, {bool peligro = false, Key? key}) => Expanded(
        child: PosToque(
          key: key,
          etiqueta: texto,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: peligro ? const Color(0xFFFEF2F2) : Colors.white,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: peligro ? const Color(0xFFFECACA) : _vMentaClara),
            ),
            child: Column(children: [
              Text(emoji, style: const TextStyle(fontSize: 16)),
              const SizedBox(height: 2),
              Text(texto, style: posT(12, w: FontWeight.w700, c: peligro ? _vRojo : _vSuave)),
            ]),
          ),
        ),
      );

  Widget _pieVenderPc(PosProvider pos, AuthProvider auth) {
    Widget linea(String a, String b, {Color? color}) => Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Row(children: [
            Expanded(child: Text(a, style: posT(13, c: color ?? _vSuave, w: color != null ? FontWeight.w700 : FontWeight.w500))),
            Text(b, style: posT(13, w: FontWeight.w700, c: color ?? _vSuave)),
          ]),
        );
    final hayRebaja = pos.descuento > 0 || pos.ahorroMayoreo > 0;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        _accionPc('📌', 'Apartar', () => _abrirSeparado(pos, auth), key: const Key('pos_apartar')),
        const SizedBox(width: 6),
        _accionPc('📄', 'Cotización', () => _generarCotizacion(pos, auth), key: const Key('pos_cotizacion')),
        const SizedBox(width: 6),
        _accionPc('↩️', 'Devolución', () => abrirDevolucionPc(context), key: const Key('pos_devolucion')),
        const SizedBox(width: 6),
        _accionPc('🗑️', 'Vaciar', () => _confirmarLimpiar(pos), peligro: true, key: const Key('pos_vaciar')),
      ]),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [_vMenta, Color(0xFFF0FDF8)]),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _vMentaClara),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (hayRebaja) linea('Subtotal · ${pos.unidades} ${pos.unidades == 1 ? 'unidad' : 'unidades'}', pesos(pos.total + pos.ahorroMayoreo)),
          if (pos.ahorroMayoreo > 0)
            linea('Ahorro por mayor (${_PosScreenState._nProductos(pos.lineasMayoreo)})', '− ${pesos(pos.ahorroMayoreo)}', color: _vVerdeMedio),
          if (pos.descuento > 0) linea('Descuento', '− ${pesos(pos.descuento)}', color: _vVerdeMedio),
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text('Total', style: posT(15, w: FontWeight.w800)),
            const Spacer(),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(pesos(pos.totalConDescuento), style: posT(30, w: FontWeight.w800, c: _vOscuro, espaciado: -.8)),
              ),
            ),
          ]),
        ]),
      ),
      const SizedBox(height: 10),
      SizedBox(
        height: 58,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [_vVerdeMedio, _vOscuro]),
            borderRadius: BorderRadius.circular(15),
            boxShadow: const [BoxShadow(color: Color(0x29064E3B), blurRadius: 14, offset: Offset(0, 5))],
          ),
          child: FilledButton(
            key: const Key('pos_cobrar'),
            onPressed: () => _irACobrar(pos),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Text('💵', style: TextStyle(fontSize: 18)),
              const SizedBox(width: 10),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('Cobrar ${pesos(pos.totalConDescuento)}',
                      style: posT(18, w: FontWeight.w800, c: Colors.white)),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .18),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text('F2', style: posT(12, w: FontWeight.w800, c: Colors.white)),
              ),
            ]),
          ),
        ),
      ),
    ]);
  }
}
