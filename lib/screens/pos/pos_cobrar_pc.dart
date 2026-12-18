// lib/screens/pos/pos_cobrar_pc.dart
//
// «Cobrar» en el computador, con la barra de abajo tipo Mac:
//  · izquierda: lo que lleva, el cliente y el descuento;
//  · derecha: el total, cómo paga, el panel del método (en efectivo: recibe,
//    devuelve y los billetes sugeridos) y «Confirmar venta».
// El celular sigue con su propio diseño (en pos_screen.dart).

part of 'pos_screen.dart';

/// Billetes que suele entregar el cliente para un total: lo redondea hacia
/// arriba a 5 mil, 10 mil, 20 mil, 50 mil y 100 mil, sin repetir.
List<double> billetesSugeridos(double total, {int cuantos = 3}) {
  final r = <double>[];
  if (total <= 0) return r;
  for (final paso in const [5000, 10000, 20000, 50000, 100000]) {
    final v = (total / paso).ceil() * paso.toDouble();
    if (v > total && !r.contains(v)) r.add(v);
    if (r.length == cuantos) break;
  }
  return r;
}

/// Cobrar se compacta cuando la pantalla es baja (zoom de Windows, barra de
/// abajo…), para que todo se vea sin desplazarse.
bool _cpC = false;

extension _CobrarPc on _PosScreenState {
  // ══════════════════════════════════════════════════════════
  // PANTALLA
  // ══════════════════════════════════════════════════════════
  Widget _cobrarPc(PosProvider pos, AuthProvider auth, double ancho) {
    final (listo, estado) = _estadoPago(pos);
    final config = context.read<ConfigProvider>();
    final sugerir =
        config.sugerirCliente && _clienteSeleccionado == null && pos.totalConDescuento >= config.umbralSugerirCliente;
    return LayoutBuilder(
      builder: (_, medida) {
        _cpC = medida.maxHeight < 780;
        return Container(
          color: _vMenta,
          padding: EdgeInsets.fromLTRB(28, _cpC ? 8 : 14, 28, _cpC ? 10 : 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _cabezaPasosPc(paso: 2),
              SizedBox(height: _cpC ? 10 : 14),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: ancho >= 1300 ? 360 : 320,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: _llevaCobrarPc(pos)),
                          SizedBox(height: _cpC ? 10 : 14),
                          _clienteCobrarPc(sugerir),
                          SizedBox(height: _cpC ? 10 : 14),
                          _descuentoCobrarPc(pos),
                        ],
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _bandaCobrarPc(pos, listo, estado),
                          SizedBox(height: _cpC ? 10 : 14),
                          Text('💳 ¿Cómo paga?', style: posT(15, w: FontWeight.w800)),
                          SizedBox(height: _cpC ? 6 : 10),
                          _metodosCobrarPc(pos),
                          SizedBox(height: _cpC ? 10 : 14),
                          Expanded(child: _tarjetaMetodoPc(pos, auth)),
                          if (pos.errorMsg.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            _msgBanner(pos.errorMsg, isError: true),
                          ],
                          SizedBox(height: _cpC ? 10 : 14),
                          _botonConfirmarPc(pos, auth, listo),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ── Arriba: volver + pasos ───────────────────────────────
  Widget _cabezaPasosPc({required int paso}) {
    Widget circulo(int n) {
      final hecho = n < paso;
      final ahora = n == paso;
      return Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: hecho
              ? _vVerde
              : ahora
              ? _vOscuro
              : _vMentaClara,
        ),
        child: hecho
            ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
            : Text(
                '$n',
                style: posT(13, w: FontWeight.w800, c: ahora ? Colors.white : _vVerdeMedio),
              ),
      );
    }

    Widget etapa(int n, String t) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        circulo(n),
        const SizedBox(width: 8),
        Text(
          t,
          style: posT(
            14,
            w: n == paso ? FontWeight.w800 : FontWeight.w600,
            c: n == paso
                ? _kText
                : n < paso
                ? _vSuave
                : _vTenue,
          ),
        ),
      ],
    );
    Widget raya() => Container(
      width: 44,
      height: 2,
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: _kBorder, borderRadius: BorderRadius.circular(2)),
    );

    return SizedBox(
      height: _cpC ? 38 : 44,
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: paso == 2
                  ? PosToque(
                      key: const Key('pos_atras'),
                      etiqueta: 'Volver a la venta',
                      onTap: _atras,
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: 14, vertical: _cpC ? 6 : 9),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _kBorder, width: 1.5),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '← Volver a la venta',
                              style: posT(13.5, w: FontWeight.w700, c: _vVerdeMedio),
                            ),
                            const SizedBox(width: 8),
                            _teclaPc('Esc'),
                          ],
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
          etapa(1, 'Vender'),
          raya(),
          etapa(2, 'Cobrar'),
          raya(),
          etapa(3, 'Listo'),
          const Expanded(child: SizedBox.shrink()),
        ],
      ),
    );
  }

  Widget _teclaPc(String t, {bool oscura = false}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      color: oscura ? Colors.white.withValues(alpha: .2) : _vMenta,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      t,
      style: posT(11.5, w: FontWeight.w700, c: oscura ? Colors.white : _vVerdeMedio),
    ),
  );

  BoxDecoration get _tarjetaPcDeco => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: _vMentaClara),
    boxShadow: const [BoxShadow(color: Color(0x0D064E3B), blurRadius: 20, offset: Offset(0, 6))],
  );

  Widget _pildora(String t, {Color fondo = _kSurfaceLow, Color tinta = _vSuave, Key? key}) => Container(
    key: key,
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: fondo,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: _vMentaClara),
    ),
    child: Text(
      t,
      style: posT(12, w: FontWeight.w700, c: tinta),
    ),
  );

  // ── Izquierda ────────────────────────────────────────────
  Widget _llevaCobrarPc(PosProvider pos) {
    final orden = ordenVisible(pos.carrito);
    Widget linea(String e, String a, String b, {Color c = _vSuave}) => Row(
      children: [
        Text('$e  ', style: const TextStyle(fontSize: 13)),
        Expanded(
          child: Text(a, style: posT(13.5, c: c)),
        ),
        Text(
          b,
          style: posT(13.5, w: FontWeight.w700, c: c),
        ),
      ],
    );
    return Container(
      padding: EdgeInsets.fromLTRB(20, _cpC ? 14 : 18, 20, _cpC ? 14 : 18),
      decoration: _tarjetaPcDeco,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: '🛍️ Lo que lleva'),
                      if (_cpC)
                        TextSpan(
                          text: '  · ${pos.unidades} ${pos.unidades == 1 ? 'unidad' : 'unidades'}',
                          style: posT(12.5, w: FontWeight.w600, c: _vTenue),
                        ),
                    ],
                  ),
                  style: posT(15.5, w: FontWeight.w800),
                ),
              ),
              PosToque(
                key: const Key('pos_editar_lista'),
                etiqueta: 'Cambiar',
                onTap: _atras,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: _vMenta, borderRadius: BorderRadius.circular(999)),
                  child: Text(
                    '✏️ Cambiar',
                    style: posT(12.5, w: FontWeight.w700, c: _vVerdeMedio),
                  ),
                ),
              ),
            ],
          ),
          if (!_cpC) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: _pildora(
                '📦 ${pos.unidades} ${pos.unidades == 1 ? 'unidad' : 'unidades'} · ${_PosScreenState._nProductos(pos.carrito.length)}',
              ),
            ),
          ],
          SizedBox(height: _cpC ? 4 : 6),
          Expanded(
            child: ListView(padding: EdgeInsets.zero, children: [for (final i in orden) _filaLlevaPc(pos.carrito[i])]),
          ),
          SizedBox(height: _cpC ? 6 : 10),
          Container(
            padding: EdgeInsets.fromLTRB(16, _cpC ? 8 : 12, 16, _cpC ? 8 : 12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFFECFDF5), Color(0xFFF0FDF8)]),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _vMentaClara),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!_cpC || pos.descuento > 0 || pos.ahorroMayoreo > 0) ...[
                  linea(
                    '🧾',
                    'Subtotal · ${pos.unidades} ${pos.unidades == 1 ? 'unidad' : 'unidades'}',
                    pesos(pos.total),
                  ),
                  SizedBox(height: _cpC ? 3 : 6),
                  linea(
                    '🏷️',
                    'Descuento',
                    pos.descuento > 0 ? '− ${pesos(pos.descuento)}' : pesos(0),
                    c: pos.descuento > 0 ? _vVerdeMedio : _vSuave,
                  ),
                  if (pos.ahorroMayoreo > 0) ...[
                    const SizedBox(height: 6),
                    Text(
                      '📦 Ya incluye ${pesos(pos.ahorroMayoreo)} de ahorro por mayor',
                      style: posT(12, w: FontWeight.w600, c: _vVerdeMedio),
                    ),
                  ],
                  SizedBox(height: _cpC ? 5 : 8),
                  Container(height: 1.5, color: _kBorder),
                  SizedBox(height: _cpC ? 5 : 8),
                ],
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text('💰  Total', style: posT(15, w: FontWeight.w800)),
                    const Spacer(),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          pesos(pos.totalConDescuento),
                          style: posT(_cpC ? 21 : 24, w: FontWeight.w800, c: _vOscuro),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _filaLlevaPc(ItemCarrito it) {
    final (fondo, _) = tonoCategoria(it.producto.categoria);
    return Container(
      padding: EdgeInsets.symmetric(vertical: _cpC ? 7 : 10),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: _vMenta)),
      ),
      child: Row(
        children: [
          Container(
            width: _cpC ? 36 : 42,
            height: _cpC ? 36 : 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(12)),
            child: Text(emojiCategoria(it.producto.categoria), style: const TextStyle(fontSize: 20)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  it.producto.nombre,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: posT(14, w: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  it.aplicaMayoreo
                      ? etiquetaMayor(it)
                      : '${_vUnidades(it.cantidad.toDouble())} × ${pesos(it.precioUnitario)}',
                  style: posT(
                    12.5,
                    w: it.aplicaMayoreo ? FontWeight.w700 : FontWeight.w500,
                    c: it.aplicaMayoreo ? (it.mayoreoAutomatico ? _vVerdeMedio : PosC.ambarTinta) : _vTenue,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(pesos(it.subtotal), style: posT(15, w: FontWeight.w800)),
        ],
      ),
    );
  }

  Widget _clienteCobrarPc(bool sugerir) {
    if (_cpC && _clienteSeleccionado == null) {
      return PosToque(
        key: const Key('pos_buscar_cliente'),
        etiqueta: 'Buscar o crear cliente',
        onTap: _mostrarAsociarCliente,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
          decoration: _tarjetaPcDeco.copyWith(
            border: Border.all(color: sugerir ? _vVerde : _vMentaClara, width: sugerir ? 1.5 : 1),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: _vMenta, borderRadius: BorderRadius.circular(12)),
                child: const Text('👤', style: TextStyle(fontSize: 19)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('¿Es cliente registrado?', style: posT(13.5, w: FontWeight.w800)),
                    Text('⭐ acumula puntos', style: posT(12, c: _vTenue)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: _vVerde, width: 1.5),
                ),
                child: Text(
                  '🔎 Buscar',
                  style: posT(13, w: FontWeight.w800, c: _vVerdeMedio),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (_clienteSeleccionado != null) {
      return Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: _tarjetaPcDeco,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('👤 Cliente', style: posT(14.5, w: FontWeight.w800)),
            const SizedBox(height: 8),
            _franjaCliente(margen: EdgeInsets.zero),
            const SizedBox(height: 8),
            Text(
              '⭐ Acumula puntos con esta compra',
              style: posT(12.5, w: FontWeight.w600, c: _vVerdeMedio),
            ),
          ],
        ),
      );
    }
    return Container(
      padding: EdgeInsets.fromLTRB(20, _cpC ? 12 : 16, 20, _cpC ? 12 : 16),
      decoration: _tarjetaPcDeco.copyWith(
        border: Border.all(color: sugerir ? _vVerde : _vMentaClara, width: sugerir ? 1.5 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: _cpC ? 38 : 44,
                height: _cpC ? 38 : 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: _vMenta, borderRadius: BorderRadius.circular(14)),
                child: const Text('👤', style: TextStyle(fontSize: 22)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('¿Es cliente registrado?', style: posT(14.5, w: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text('⭐ Si lo registras acumula puntos', style: posT(12.5, c: _vTenue)),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: _cpC ? 8 : 12),
          PosToque(
            key: const Key('pos_buscar_cliente'),
            etiqueta: 'Buscar o crear cliente',
            onTap: _mostrarAsociarCliente,
            child: Container(
              height: _cpC ? 40 : 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _vVerde, width: 1.5),
              ),
              child: Text(
                '🔎 Buscar o crear cliente',
                style: posT(14, w: FontWeight.w800, c: _vVerdeMedio),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _descuentoCobrarPc(PosProvider pos) {
    final tier = _clienteSeleccionado?.tierInfo;
    final hayTier = tier != null && tier.descuentoPct > 0;
    Widget pct(int p) => PosToque(
      key: Key('pos_pct_$p'),
      etiqueta: '$p%',
      onTap: () {
        pos.setDescuentoPorcentaje(p);
        _descuentoCtrl.text = pos.descuento.toStringAsFixed(0);
      },
      child: Container(
        width: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _vMenta,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _vMentaClara),
        ),
        child: Text(
          '$p%',
          style: posT(13, w: FontWeight.w800, c: _vVerdeMedio),
        ),
      ),
    );
    return Container(
      padding: EdgeInsets.fromLTRB(20, _cpC ? 12 : 16, 20, _cpC ? 12 : 16),
      decoration: _tarjetaPcDeco,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('🏷️ Descuento', style: posT(14.5, w: FontWeight.w800)),
              Text(' · opcional', style: posT(12.5, c: _vTenue)),
              const Spacer(),
              if (pos.descuento > 0)
                PosToque(
                  key: const Key('pos_quitar_descuento'),
                  etiqueta: 'Quitar descuento',
                  onTap: () {
                    _descuentoCtrl.clear();
                    pos.setDescuento(0);
                  },
                  child: Text(
                    '✕ Quitar',
                    style: posT(12.5, w: FontWeight.w700, c: _vRojo),
                  ),
                ),
            ],
          ),
          if (hayTier) ...[
            const SizedBox(height: 6),
            Text(
              '⭐ Nivel ${tier.nombre} · ${tier.descuentoPct.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '')}% aplicado',
              style: posT(12, w: FontWeight.w700, c: _hexFromString(tier.colorHex)),
            ),
          ],
          SizedBox(height: _cpC ? 8 : 12),
          SizedBox(
            height: _cpC ? 40 : 44,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('pos_descuento'),
                    controller: _descuentoCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                    style: posT(14, w: FontWeight.w600),
                    textAlignVertical: TextAlignVertical.center,
                    decoration: InputDecoration(
                      prefixIcon: Padding(
                        padding: const EdgeInsets.only(left: 14, right: 4),
                        child: Text(
                          '\$',
                          style: posT(14, w: FontWeight.w700, c: _vTenue),
                        ),
                      ),
                      prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                      hintText: '0',
                      hintStyle: posT(14, c: _vTenue),
                      filled: true,
                      fillColor: Colors.white,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: _cpC ? 10 : 12),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: _kBorder, width: 1.5),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: _vVerde, width: 2),
                      ),
                    ),
                    onChanged: (v) => pos.setDescuento(double.tryParse(v) ?? 0),
                  ),
                ),
                const SizedBox(width: 8),
                pct(5),
                const SizedBox(width: 8),
                pct(10),
                const SizedBox(width: 8),
                pct(15),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Derecha ──────────────────────────────────────────────
  Widget _bandaCobrarPc(PosProvider pos, bool listo, String estado) {
    Widget chip(String t, {Color fondo = const Color(0x24FFFFFF), Color tinta = Colors.white, Key? key}) => Container(
      key: key,
      constraints: const BoxConstraints(maxWidth: 260),
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: _cpC ? 5 : 7),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(999)),
      child: Text(
        t,
        textAlign: TextAlign.center,
        maxLines: 2,
        style: posT(13.5, w: FontWeight.w800, c: tinta),
      ),
    );
    return Container(
      key: const Key('pos_banda_total'),
      padding: EdgeInsets.symmetric(horizontal: 24, vertical: _cpC ? 10 : 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [_vVerdeMedio, _vOscuro]),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Color(0x38064E3B), blurRadius: 22, offset: Offset(0, 8))],
      ),
      child: Row(
        children: [
          Container(
            width: _cpC ? 48 : 58,
            height: _cpC ? 48 : 58,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .14),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text('💰', style: TextStyle(fontSize: _cpC ? 24 : 30)),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Total a cobrar',
                  style: posT(14, w: FontWeight.w700, c: const Color(0xFFA7F3D0)),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    pesos(pos.totalConDescuento),
                    style: posT(_cpC ? 32 : 40, w: FontWeight.w800, c: Colors.white, alto: 1.05, espaciado: -1),
                  ),
                ),
                if (pos.descuento > 0)
                  Text(
                    'Antes ${pesos(pos.total)} · descuento − ${pesos(pos.descuento)}',
                    style: posT(12.5, c: Colors.white.withValues(alpha: .8)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              chip('🛍️ ${pos.unidades} ${pos.unidades == 1 ? 'unidad' : 'unidades'}'),
              SizedBox(height: _cpC ? 5 : 8),
              chip(
                listo ? '✓ $estado' : estado,
                key: const Key('pos_estado_pago'),
                fondo: listo ? _vMentaClara : _kErrorBg,
                tinta: listo ? _vOscuro : PosC.errorTinta,
              ),
            ],
          ),
        ],
      ),
    );
  }

  static const _metodosPc = [
    ('efectivo', '💵', 'Efectivo'),
    ('transferencia', '📱', 'Transferencia'),
    ('tarjeta', '💳', 'Tarjeta'),
    ('mixto', '🔀', 'Dos formas'),
    ('credito', '🤝', 'Fiado'),
    ('bono', '🎁', 'Bono'),
  ];

  Widget _metodosCobrarPc(PosProvider pos) => LayoutBuilder(
    builder: (_, c) {
      const sep = 10.0;
      final columnas = c.maxWidth >= 640 ? 6 : 3;
      final ancho = (c.maxWidth - sep * (columnas - 1)) / columnas;
      return Wrap(
        spacing: sep,
        runSpacing: sep,
        children: [
          for (final (id, emoji, texto) in _metodosPc)
            SizedBox(
              width: ancho,
              height: _cpC ? 50 : 66,
              child: PosToque(
                key: Key('metodo_$id'),
                etiqueta: texto,
                onTap: () => _elegirMetodo(pos, id),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  decoration: BoxDecoration(
                    color: pos.metodoPago == id ? _vOscuro : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: pos.metodoPago == id ? _vOscuro : _vMentaClara),
                    boxShadow: pos.metodoPago == id
                        ? const [BoxShadow(color: Color(0x38064E3B), blurRadius: 12, offset: Offset(0, 4))]
                        : null,
                  ),
                  child: Flex(
                    direction: _cpC ? Axis.horizontal : Axis.vertical,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(emoji, style: TextStyle(fontSize: _cpC ? 19 : 22, height: 1.1)),
                      SizedBox(height: _cpC ? 0 : 3, width: _cpC ? 8 : 0),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          texto,
                          style: posT(13.5, w: FontWeight.w800, c: pos.metodoPago == id ? Colors.white : _kText),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );

  /// La tarjeta grande de la derecha: lo que pide el método elegido.
  /// Si no cabe, se desplaza; si sobra, el aviso queda abajo.
  Widget _tarjetaMetodoPc(PosProvider pos, AuthProvider auth) {
    final efectivo = pos.metodoPago == 'efectivo';
    // Los pagos en 3 pasos ya explican qué hacer: sin franja de aviso.
    final conAviso = efectivo || pos.metodoPago == 'credito';
    return Container(
      decoration: _tarjetaPcDeco,
      clipBehavior: Clip.antiAlias,
      padding: EdgeInsets.fromLTRB(22, _cpC ? 14 : 18, 22, _cpC ? 14 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: switch (pos.metodoPago) {
              'transferencia' || 'tarjeta' => _pasosCuentasPc(pos, pos.metodoPago, monto: pos.totalConDescuento),
              'mixto' => _mixtoPc(pos),
              'bono' => _bonoPc(pos),
              // Centrado en el alto que sobra; si no cabe, se desplaza.
              _ => LayoutBuilder(
                builder: (_, c) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: c.maxHeight),
                    child: Center(
                      child: efectivo ? _efectivoPc(pos, auth) : _panelMetodo(pos, auth, movil: false),
                    ),
                  ),
                ),
              ),
            },
          ),
          if (!_cpC && conAviso) const SizedBox(height: 14),
          if (!_cpC && conAviso)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: _kSurfaceLow,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _kBorder),
              ),
              child: Row(
                children: [
                  Text(efectivo ? '🗄️' : '💡', style: const TextStyle(fontSize: 18)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      efectivo
                          ? 'El cajón se abre solo al confirmar en efectivo · Esc vuelve a la venta'
                          : 'Revisa el pago antes de confirmar · Esc vuelve a la venta',
                      style: posT(13, c: _vSuave),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _efectivoPc(PosProvider pos, AuthProvider auth) {
    final total = pos.totalConDescuento;
    final rec = pos.montoRecibido;
    final vacio = rec <= 0;
    final falta = !vacio && rec < total;
    final tam = _cpC ? 34.0 : 42.0;

    Widget caja({
      required String titulo,
      required Widget valor,
      required Color fondo,
      required Color borde,
      required Color tinta,
      bool foco = false,
      Key? key,
    }) => Container(
      key: key,
      padding: EdgeInsets.symmetric(horizontal: 22, vertical: _cpC ? 8 : 12),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borde, width: 2),
        boxShadow: foco ? const [BoxShadow(color: _vMentaClara, spreadRadius: 4)] : null,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: posT(14, w: FontWeight.w800, c: tinta),
          ),
          SizedBox(height: _cpC ? 2 : 6),
          valor,
        ],
      ),
    );

    final recibe = caja(
      key: const Key('pos_caja_recibe'),
      titulo: '✍️ Recibe',
      fondo: Colors.white,
      borde: _vVerde,
      tinta: _vVerdeMedio,
      foco: true,
      valor: _campoPesos(
        key: const Key('pos_recibe'),
        ctrl: _montoCtrl,
        foco: _focoRecibe,
        tam: tam,
        onChanged: (v) {
          _teclasRecibe.add(DateTime.now());
          if (_teclasRecibe.length > 6) _teclasRecibe.removeAt(0);
          pos.setMontoRecibido(_PosScreenState._leerPesos(v));
        },
        onSubmitted: (_) {
          if (_escritoPorPistola()) return;
          _confirmar(pos, auth);
        },
      ),
    );
    final devuelve = caja(
      key: const Key('pos_caja_cambio'),
      titulo: falta ? '⚠️ Falta' : '↩️ Devuelve al cliente',
      fondo: vacio
          ? _kSurfaceLow
          : falta
          ? _kErrorBg
          : _vMenta,
      borde: vacio
          ? _vMentaClara
          : falta
          ? const Color(0xFFFCA5A5)
          : _kBorder,
      tinta: vacio
          ? _vTenue
          : falta
          ? PosC.errorTinta
          : _vVerdeMedio,
      valor: SizedBox(
        height: tam * 1.25,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            vacio ? '—' : pesos((rec - total).abs()),
            style: posT(
              tam,
              w: FontWeight.w800,
              espaciado: -1.2,
              c: vacio
                  ? _vTenue
                  : falta
                  ? PosC.errorTinta
                  : _vOscuro,
            ),
          ),
        ),
      ),
    );

    void poner(double v) {
      _montoCtrl.text = _PosScreenState._miles(v);
      pos.setMontoRecibido(v);
    }

    Widget billete({
      required Key key,
      required String emoji,
      required String arriba,
      required String abajo,
      required bool sel,
      required VoidCallback onTap,
    }) => PosToque(
      key: key,
      etiqueta: arriba,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        height: _cpC ? 74 : 96,
        decoration: BoxDecoration(
          color: sel ? _vOscuro : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: sel ? _vOscuro : _kBorder, width: 1.5),
          boxShadow: sel ? const [BoxShadow(color: Color(0x38064E3B), blurRadius: 12, offset: Offset(0, 4))] : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(emoji, style: TextStyle(fontSize: _cpC ? 18 : 24, height: 1.1)),
            SizedBox(height: _cpC ? 1 : 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                arriba,
                style: posT(16, w: FontWeight.w800, c: sel ? Colors.white : _kText),
              ),
            ),
            SizedBox(height: _cpC ? 2 : 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
              decoration: BoxDecoration(
                color: sel ? Colors.white.withValues(alpha: .14) : _vMenta,
                borderRadius: BorderRadius.circular(999),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  abajo,
                  style: posT(12, w: FontWeight.w600, c: sel ? _vMentaClara : _vVerdeMedio),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final sugeridos = billetesSugeridos(total);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: _cpC ? 100 : 124,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: recibe),
              const SizedBox(width: 14),
              Expanded(child: devuelve),
            ],
          ),
        ),
        SizedBox(height: _cpC ? 10 : 16),
        Row(
          children: [
            Text('💵 Le pagó con', style: posT(15, w: FontWeight.w800)),
            const Spacer(),
            Flexible(
              child: Text(
                _cpC
                    ? '⌨️ o escribe el valor y Enter · 🗄️ el cajón abre al confirmar'
                    : '⌨️ o escribe el valor y presiona Enter',
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
                style: posT(12.5, c: _vTenue),
              ),
            ),
          ],
        ),
        SizedBox(height: _cpC ? 6 : 10),
        Row(
          children: [
            Expanded(
              child: billete(
                key: const Key('pos_exacto'),
                emoji: '🎯',
                arriba: 'Pagó exacto',
                abajo: pesos(total),
                sel: total > 0 && rec == total,
                onTap: () => poner(total),
              ),
            ),
            for (final v in sugeridos) ...[
              const SizedBox(width: 12),
              Expanded(
                child: billete(
                  key: Key('pos_billete_${v.round()}'),
                  emoji: '💵',
                  arriba: pesos(v),
                  abajo: '↩️ devuelve ${pesos(v - total)}',
                  sel: rec == v,
                  onTap: () => poner(v),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _botonConfirmarPc(PosProvider pos, AuthProvider auth, bool listo) {
    final activo = listo && !pos.procesando;
    return PosToque(
      key: const Key('pos_confirmar'),
      etiqueta: 'Confirmar venta',
      onTap: activo ? () => _confirmar(pos, auth) : null,
      child: Container(
        height: _cpC ? 52 : 60,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: listo || pos.procesando ? const LinearGradient(colors: [_vVerde, _vVerdeMedio]) : null,
          color: listo || pos.procesando ? null : _vTenue,
          borderRadius: BorderRadius.circular(16),
          boxShadow: listo ? const [BoxShadow(color: Color(0x47059669), blurRadius: 20, offset: Offset(0, 8))] : null,
        ),
        child: pos.procesando
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    listo ? '✅ Confirmar venta de ${pesos(pos.totalConDescuento)}' : 'Confirmar (falta un paso)',
                    style: posT(18, w: FontWeight.w800, c: Colors.white),
                  ),
                  if (listo) ...[const SizedBox(width: 10), _teclaPc('F2', oscura: true)],
                ],
              ),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════
  // PAGOS EN 3 PASOS (transferencia, tarjeta, dos formas y bono)
  // ══════════════════════════════════════════════════════════

  /// Una tarjeta de paso numerada que llena su alto. Si el contenido no
  /// cabe, se desplaza dentro de la tarjeta.
  Widget _pasoPc(int n, String titulo, Widget cuerpo, {bool activo = true, Key? key}) => Container(
    key: key,
    padding: EdgeInsets.all(_cpC ? 12 : 16),
    decoration: BoxDecoration(
      color: const Color(0xFFF8FFFC),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _vMentaClara, width: 1.5),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: activo ? _vOscuro : _vMentaClara),
              child: Text(
                '$n',
                style: posT(13.5, w: FontWeight.w800, c: activo ? Colors.white : _vVerdeMedio),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                titulo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: posT(14.5, w: FontWeight.w800, c: activo ? _kText : _vTenue),
              ),
            ),
          ],
        ),
        SizedBox(height: _cpC ? 8 : 12),
        Expanded(
          child: LayoutBuilder(
            builder: (_, c) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: c.maxHeight),
                child: IntrinsicHeight(child: cuerpo),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _tresPasosPc(Widget a, Widget b, Widget c) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(child: a),
      SizedBox(width: _cpC ? 10 : 14),
      Expanded(child: b),
      SizedBox(width: _cpC ? 10 : 14),
      Expanded(child: c),
    ],
  );

  /// Texto gris centrado para un paso que todavía no toca.
  Widget _pasoEsperaPc(String t) => Center(
    child: Text(
      t,
      textAlign: TextAlign.center,
      style: posT(13.5, w: FontWeight.w700, c: _vTenue),
    ),
  );

  static String _emojiCuenta(String tipo) => switch (tipo) {
    'nequi' => '📱',
    'daviplata' => '📲',
    'tarjeta' => '💳',
    _ => '🏦',
  };

  Widget _cuentaPc(CuentaBancaria c, {required bool sel, required VoidCallback onTap, Key? key}) {
    final (fondo, tinta) = _PosScreenState._coloresTipo(c.tipo);
    return PosToque(
      key: key,
      etiqueta: c.nombre,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: _cpC ? 8 : 11),
        decoration: BoxDecoration(
          color: sel ? _vMenta : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: sel ? _vVerde : _vMentaClara, width: sel ? 2 : 1.5),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(11)),
              child: Text(_emojiCuenta(c.tipo), style: const TextStyle(fontSize: 18)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.nombre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: posT(14, w: FontWeight.w800),
                  ),
                  Text(
                    c.tipo == 'tarjeta' ? 'Datáfono' : c.tipoDisplay,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: posT(12, w: FontWeight.w700, c: tinta),
                  ),
                ],
              ),
            ),
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: sel ? _vVerde : Colors.white,
                border: Border.all(color: sel ? _vVerde : _kBorder, width: 2),
              ),
              child: sel ? const Icon(Icons.check_rounded, size: 14, color: Colors.white) : null,
            ),
          ],
        ),
      ),
    );
  }

  /// El recuadro verde del centro: el valor en grande y qué hacer.
  Widget _recuadroValorPc(List<Widget> hijos) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [_vMenta, _vMentaClara],
      ),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: hijos),
  );

  Widget _botonMarcaPc({required Key key, required String texto, required bool marcado, required VoidCallback onTap}) =>
      PosToque(
        key: key,
        etiqueta: texto,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: _cpC ? 46 : 52,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: marcado ? _vOscuro : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: marcado ? _vOscuro : _vVerde, width: 2),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: marcado ? _vVerde : Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: marcado ? _vVerde : _vVerdeMedio, width: 2),
                ),
                child: marcado ? const Icon(Icons.check_rounded, size: 15, color: Colors.white) : null,
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  texto,
                  overflow: TextOverflow.ellipsis,
                  style: posT(14.5, w: FontWeight.w800, c: marcado ? Colors.white : _vVerdeMedio),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _campoTextoPc({
    required Key key,
    required TextEditingController ctrl,
    required String pista,
    required ValueChanged<String> onChanged,
    ValueChanged<String>? onSubmitted,
    TextStyle? estilo,
    TextCapitalization mayus = TextCapitalization.none,
  }) => TextField(
    key: key,
    controller: ctrl,
    onChanged: onChanged,
    onSubmitted: onSubmitted,
    textCapitalization: mayus,
    style: estilo ?? posT(14),
    decoration: InputDecoration(
      hintText: pista,
      hintStyle: posT(13.5, c: _vTenue),
      isDense: true,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _kBorder, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _vVerde, width: 2),
      ),
    ),
  );

  Widget _avisoAmbarPc(String emoji, String texto) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFFFFBEB),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFFDE68A)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(emoji, style: const TextStyle(fontSize: 17)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(texto, style: posT(12.5, c: PosC.ambarTinta, alto: 1.4)),
        ),
      ],
    ),
  );

  // ── Transferencia / tarjeta (también el resto de «Dos formas») ──
  Widget _pasosCuentasPc(PosProvider pos, String metodo, {required double monto, String? tituloCuenta}) {
    final tarjeta = metodo == 'tarjeta';
    final cuentas = _cuentasDeMetodo(pos.metodoPago);
    final sel = cuentas.where((c) => c.id == pos.cuentaDestinoId).firstOrNull;
    final listo = sel != null || cuentas.isEmpty;

    final p1 = _pasoPc(
      1,
      tituloCuenta ?? (tarjeta ? 'Elige el datáfono' : 'Elige la cuenta'),
      cuentas.isEmpty
          ? Align(
              alignment: Alignment.topCenter,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: _kSurfaceLow, borderRadius: BorderRadius.circular(14)),
                child: Text(
                  'ℹ️ No hay ${tarjeta ? 'datáfonos' : 'cuentas'} en Configuración → Cuentas. Igual puedes cobrar.',
                  style: posT(13, c: _vSuave),
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < cuentas.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _cuentaPc(
                    cuentas[i],
                    key: Key('cuenta_${cuentas[i].id}'),
                    sel: pos.cuentaDestinoId == cuentas[i].id,
                    onTap: () => pos.setCuentaDestino(pos.cuentaDestinoId == cuentas[i].id ? null : cuentas[i].id),
                  ),
                ],
              ],
            ),
    );

    final valor = Text(
      pesos(monto),
      key: const Key('pos_dile_monto'),
      textAlign: TextAlign.center,
      style: posT(_cpC ? 28 : 34, w: FontWeight.w800, c: _vOscuro, espaciado: -1, alto: 1.05),
    );
    final p2 = _pasoPc(
      2,
      tarjeta ? 'Digita en el datáfono' : 'Dile al cliente que envíe',
      activo: listo,
      !listo
          ? _pasoEsperaPc(tarjeta ? '👈 Primero elige el datáfono' : '👈 Primero elige la cuenta')
          : _recuadroValorPc([
              if (tarjeta) ...[const Text('💳', style: TextStyle(fontSize: 28)), const SizedBox(height: 6)],
              FittedBox(fit: BoxFit.scaleDown, child: valor),
              const SizedBox(height: 6),
              if (tarjeta)
                Text(
                  'Pasa la tarjeta y espera\nel papel de aprobado',
                  textAlign: TextAlign.center,
                  style: posT(13, c: _vSuave),
                )
              else if (sel != null) ...[
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'a '),
                      TextSpan(
                        text: sel.nombre,
                        style: posT(14, w: FontWeight.w800, c: _kText),
                      ),
                      TextSpan(text: ' · ${sel.tipoDisplay}'),
                    ],
                  ),
                  textAlign: TextAlign.center,
                  style: posT(14, c: _vSuave),
                ),
                if (sel.numero.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _kBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            sel.numero,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: posT(_cpC ? 15 : 17, w: FontWeight.w800, espaciado: .5),
                          ),
                        ),
                        const SizedBox(width: 8),
                        PosToque(
                          key: const Key('pos_copiar_numero'),
                          etiqueta: 'Copiar número',
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: sel.numero));
                            _showSnack('Número copiado', _kGreenDark);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(color: _vOscuro, borderRadius: BorderRadius.circular(9)),
                            child: Text(
                              '📋 Copiar',
                              style: posT(12, w: FontWeight.w800, c: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ]),
    );

    final p3 = _pasoPc(
      3,
      'Revisa y marca',
      activo: listo,
      !listo
          ? _pasoEsperaPc('Luego revisas el pago aquí')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _avisoAmbarPc(
                  '👀',
                  tarjeta
                      ? 'El papel del datáfono debe decir APROBADA y el mismo valor.'
                      : 'En el celular del cliente debe decir «Enviado» y el mismo valor.',
                ),
                SizedBox(height: _cpC ? 8 : 10),
                _campoTextoPc(
                  key: const Key('pos_referencia'),
                  ctrl: _refCtrl,
                  pista: tarjeta ? '🔢 Número de aprobación (opcional)' : '🔢 Referencia (opcional)',
                  onChanged: pos.setReferenciaPago,
                ),
                const Spacer(),
                SizedBox(height: _cpC ? 8 : 10),
                _botonMarcaPc(
                  key: const Key('pos_verificado'),
                  texto: tarjeta ? 'Salió aprobada' : 'Ya vi el comprobante',
                  marcado: pos.pagoVerificado,
                  onTap: () => pos.setPagoVerificado(!pos.pagoVerificado),
                ),
              ],
            ),
    );
    return _tresPasosPc(p1, p2, p3);
  }

  // ── Dos formas ──────────────────────────────────────────────
  Widget _mixtoPc(PosProvider pos) {
    final total = pos.totalConDescuento;
    final otro = pos.mixtoOtroMetodo == 'tarjeta' ? 'tarjeta' : 'transferencia';
    Widget chip(String m, String t) {
      final sel = pos.mixtoOtroMetodo == m;
      return PosToque(
        key: Key('mixto_$m'),
        etiqueta: t,
        onTap: () {
          pos.setMixtoOtroMetodo(m);
          _autoCuenta(pos, 'mixto');
          _refCtrl.clear();
          _rehacer(() {});
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: sel ? _vOscuro : Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: sel ? _vOscuro : _kBorder),
          ),
          child: Text(
            t,
            style: posT(12.5, w: FontWeight.w800, c: sel ? Colors.white : _vSuave),
          ),
        ),
      );
    }

    final alto = _cpC ? 54.0 : 62.0;
    final franja = Row(
      children: [
        Expanded(
          child: Container(
            height: alto,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _vVerde, width: 2),
              boxShadow: const [BoxShadow(color: _vMentaClara, spreadRadius: 3)],
            ),
            child: Row(
              children: [
                Text(
                  '💵 En efectivo',
                  style: posT(13.5, w: FontWeight.w800, c: _vVerdeMedio),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _campoPesos(
                    key: const Key('pos_mixto_efectivo'),
                    ctrl: _mixtoEfectivoCtrl,
                    tam: _cpC ? 22 : 26,
                    onChanged: (v) {
                      pos.setMixtoEfectivo(_PosScreenState._leerPesos(v));
                      _rehacer(() {});
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(
            '＋',
            style: posT(20, w: FontWeight.w800, c: _vTenue),
          ),
        ),
        Expanded(
          child: Container(
            height: alto,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: _kSurfaceLow,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _vMentaClara, width: 2),
            ),
            child: Row(
              children: [
                Text(
                  'El resto por',
                  style: posT(13, w: FontWeight.w800, c: _vSuave),
                ),
                const SizedBox(width: 8),
                chip('transferencia', '📱 Transferencia'),
                const SizedBox(width: 6),
                chip('tarjeta', '💳 Tarjeta'),
                const SizedBox(width: 8),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      pesos(pos.mixtoOtroMonto),
                      key: const Key('pos_mixto_resto'),
                      style: posT(_cpC ? 22 : 26, w: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        franja,
        if (pos.mixtoEfectivo > 0 && pos.mixtoEfectivo >= total)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '⚠️ El efectivo cubre todo: mejor elige «Efectivo».',
              style: posT(13, w: FontWeight.w600, c: _kError),
            ),
          ),
        SizedBox(height: _cpC ? 10 : 14),
        Expanded(
          child: _pasosCuentasPc(
            pos,
            otro,
            monto: pos.mixtoOtroMonto,
            tituloCuenta: otro == 'tarjeta' ? 'Datáfono del resto' : 'Cuenta del resto',
          ),
        ),
      ],
    );
  }

  // ── Bono ────────────────────────────────────────────────────
  Future<void> _validarBonoPc(PosProvider pos) async {
    final codigo = _bonoCtrl.text.trim().toUpperCase();
    if (codigo.isEmpty || _validandoBono) return;
    _rehacer(() => _validandoBono = true);
    final r = await BonoService().validarBono(codigo);
    if (!mounted) return;
    _rehacer(() => _validandoBono = false);
    _bonoEfectivoCtrl.clear();
    if (r['success'] == true) {
      final b = r['data'];
      pos.setBonoValidado({
        'codigo': b.codigo,
        'saldo': b.saldo,
        'esta_vigente': b.estaVigente,
        'estado': b.estado,
        'valor_original': b.valorOriginal,
        'vence': b.fechaVencimiento,
      });
    } else {
      pos.setBonoValidado(null);
      _showSnack(r['error']?.toString() ?? 'No se pudo validar el bono', _kError);
    }
  }

  static String _fechaCorta(String iso) {
    final d = DateTime.tryParse(iso)?.toLocal();
    if (d == null) return iso;
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  Widget _tarjetaBonoPc(Map<String, dynamic> bono, double usa) {
    final vigente = bono['esta_vigente'] as bool? ?? false;
    final saldo = ((bono['saldo'] as num?) ?? 0).toDouble();
    final tinta = vigente ? const Color(0xFF9D174D) : PosC.errorTinta;
    final vence = '${bono['vence'] ?? ''}';
    return Container(
      key: const Key('pos_bono_tarjeta'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: vigente ? const [Color(0xFFFDF2F8), Color(0xFFFCE7F3)] : const [Color(0xFFFFF1F2), Color(0xFFFFE4E6)],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: vigente ? const Color(0xFFFBCFE8) : const Color(0xFFFECACA)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('🎁', style: TextStyle(fontSize: 24)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: vigente ? _vMentaClara : const Color(0xFFFEE2E2),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  vigente ? '✅ Vigente' : '❌ No vigente',
                  style: posT(12, w: FontWeight.w800, c: vigente ? const Color(0xFF065F46) : PosC.errorTinta),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            vigente ? 'Saldo del bono' : 'Estado: ${bono['estado'] ?? '—'}',
            style: posT(12.5, w: FontWeight.w700, c: tinta),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              pesos(saldo),
              style: posT(
                _cpC ? 26 : 32,
                w: FontWeight.w800,
                c: vigente ? const Color(0xFF831843) : tinta,
                espaciado: -1,
                alto: 1.1,
              ),
            ),
          ),
          if (vigente && saldo > 0) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: (usa / saldo).clamp(0, 1).toDouble(),
                minHeight: 8,
                backgroundColor: Colors.white,
                color: const Color(0xFFDB2777),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Se usan ${pesos(usa)} en esta venta${saldo > usa ? ' · le quedan ${pesos(saldo - usa)}' : ''}',
              style: posT(12.5, c: tinta),
            ),
          ],
          if (vence.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('Vence el ${_fechaCorta(vence)}', style: posT(11.5, c: const Color(0xFFBE185D))),
          ],
        ],
      ),
    );
  }

  Widget _faltaBonoPc(PosProvider pos, double falta) {
    final otro = pos.bonoOtroMetodo;
    Widget opcion(String m, String emoji, String t) {
      final sel = otro == m;
      return Expanded(
        child: PosToque(
          key: Key('bono_otro_$m'),
          etiqueta: t,
          onTap: () {
            pos.setBonoOtroMetodo(sel ? null : m);
            _bonoEfectivoCtrl.clear();
            if (!sel && m != 'efectivo') {
              final cs = _cuentasDeMetodo(m);
              if (cs.length == 1) pos.setBonoOtroCuentaId(cs.first.id);
            }
            _rehacer(() {});
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: sel ? _vOscuro : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: sel ? _vOscuro : _vMentaClara),
            ),
            child: Column(
              children: [
                Text(emoji, style: const TextStyle(fontSize: 17)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    t,
                    style: posT(12, w: FontWeight.w800, c: sel ? Colors.white : _kText),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final cuentas = otro == 'transferencia' || otro == 'tarjeta'
        ? context
              .read<ConfigProvider>()
              .cuentas
              .where((c) => otro == 'tarjeta' ? c.tipo == 'tarjeta' : c.tipo != 'tarjeta')
              .toList()
        : <CuentaBancaria>[];
    final recibido = pos.bonoEfectivoRecibido;
    final corto = recibido > 0 && recibido < falta;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBEB),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFFDE68A)),
          ),
          child: Row(
            children: [
              Text(
                '⚠️ Faltan',
                style: posT(13.5, w: FontWeight.w800, c: PosC.ambarTinta),
              ),
              const Spacer(),
              Text(
                pesos(falta),
                key: const Key('pos_bono_falta'),
                style: posT(20, w: FontWeight.w800, c: PosC.ambarTinta),
              ),
            ],
          ),
        ),
        SizedBox(height: _cpC ? 8 : 10),
        Row(
          children: [
            opcion('efectivo', '💵', 'Efectivo'),
            const SizedBox(width: 6),
            opcion('transferencia', '📱', 'Transferencia'),
            const SizedBox(width: 6),
            opcion('tarjeta', '💳', 'Tarjeta'),
          ],
        ),
        if (otro == 'efectivo') ...[
          SizedBox(height: _cpC ? 8 : 10),
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: _vVerde, width: 2),
            ),
            child: Row(
              children: [
                Text(
                  '✍️ Recibe',
                  style: posT(13, w: FontWeight.w800, c: _vVerdeMedio),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _campoPesos(
                    key: const Key('pos_bono_efectivo'),
                    ctrl: _bonoEfectivoCtrl,
                    tam: 19,
                    onChanged: (v) {
                      pos.setBonoEfectivoRecibido(_PosScreenState._leerPesos(v));
                      _rehacer(() {});
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(color: corto ? _kErrorBg : _vMenta, borderRadius: BorderRadius.circular(13)),
            child: Row(
              children: [
                Text(
                  corto ? '⚠️ Falta' : '↩️ Devuelve',
                  style: posT(13, w: FontWeight.w800, c: corto ? PosC.errorTinta : _vVerdeMedio),
                ),
                const Spacer(),
                Text(
                  recibido <= 0 ? '—' : pesos((recibido - falta).abs()),
                  style: posT(17, w: FontWeight.w800, c: corto ? PosC.errorTinta : _vOscuro),
                ),
              ],
            ),
          ),
        ],
        if (cuentas.isNotEmpty) ...[
          SizedBox(height: _cpC ? 8 : 10),
          for (var i = 0; i < cuentas.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            _cuentaPc(
              cuentas[i],
              key: Key('bono_cuenta_${cuentas[i].id}'),
              sel: pos.bonoOtroCuentaId == cuentas[i].id,
              onTap: () => pos.setBonoOtroCuentaId(pos.bonoOtroCuentaId == cuentas[i].id ? null : cuentas[i].id),
            ),
          ],
        ],
      ],
    );
  }

  Widget _bonoPc(PosProvider pos) {
    final bono = pos.bonoValidado;
    final codigo = _bonoCtrl.text.trim().toUpperCase();
    final validado = bono != null && bono['codigo'] == codigo;
    final vigente = bono?['esta_vigente'] as bool? ?? false;
    final saldo = ((bono?['saldo'] as num?) ?? 0).toDouble();
    final usa = pos.bonoMontoUsado;
    final falta = pos.bonoFaltante;

    final p1 = _pasoPc(
      1,
      'Escribe el código',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _campoTextoPc(
            key: const Key('pos_bono_codigo'),
            ctrl: _bonoCtrl,
            pista: '🎁 BON-XXXXXX',
            mayus: TextCapitalization.characters,
            estilo: posT(17, w: FontWeight.w800, espaciado: 1.5),
            onChanged: (v) {
              pos.setCodigoBono(v.trim().toUpperCase());
              _rehacer(() {});
            },
            onSubmitted: (_) => _validarBonoPc(pos),
          ),
          SizedBox(height: _cpC ? 8 : 10),
          PosToque(
            key: const Key('pos_bono_validar'),
            etiqueta: 'Validar',
            onTap: codigo.isEmpty || _validandoBono || validado ? null : () => _validarBonoPc(pos),
            child: Container(
              height: _cpC ? 42 : 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: validado
                    ? _vOscuro
                    : codigo.isEmpty
                    ? _kSurfaceLow
                    : _vVerde,
                borderRadius: BorderRadius.circular(13),
              ),
              child: _validandoBono
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : Text(
                      validado ? '✓ Validado' : 'Validar',
                      style: posT(14.5, w: FontWeight.w800, c: codigo.isEmpty ? _vTenue : Colors.white),
                    ),
            ),
          ),
          const Spacer(),
          SizedBox(height: _cpC ? 8 : 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _kSurfaceLow,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _kBorder),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('💡', style: TextStyle(fontSize: 16)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'El código está impreso en el bono o en el mensaje de WhatsApp.',
                    style: posT(12.5, c: _vSuave, alto: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final p2 = _pasoPc(
      2,
      'El bono',
      activo: bono != null,
      bono == null ? _pasoEsperaPc('👈 Escribe el código\ny toca «Validar»') : _tarjetaBonoPc(bono, usa),
    );

    final Widget p3;
    if (bono == null || !vigente) {
      p3 = _pasoPc(3, '¿Falta algo?', activo: false, _pasoEsperaPc('Aquí ves si hay que\ncobrar algo más'));
    } else if (falta <= 0) {
      p3 = _pasoPc(
        3,
        '¿Falta algo?',
        _recuadroValorPc([
          const Text('🎉', style: TextStyle(fontSize: 36)),
          const SizedBox(height: 6),
          Text(
            'El bono cubre todo',
            style: posT(16, w: FontWeight.w800, c: _vOscuro),
          ),
          const SizedBox(height: 4),
          Text(
            saldo > usa
                ? 'No hay que cobrar nada más.\nAl bono le quedan ${pesos(saldo - usa)}'
                : 'No hay que cobrar nada más.',
            textAlign: TextAlign.center,
            style: posT(13, c: _vSuave, alto: 1.5),
          ),
        ]),
      );
    } else {
      p3 = _pasoPc(3, 'Paga lo que falta', _faltaBonoPc(pos, falta));
    }
    return _tresPasosPc(p1, p2, p3);
  }
}
