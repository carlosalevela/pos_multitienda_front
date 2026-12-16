// Cierre de caja en el computador: Contar → Revisar → Listo, cada paso en
// una sola pantalla sin bajar (pensado para ~640 px de alto).
part of 'corte_caja_dialog.dart';

/// Colores de cada billete (parecidos a los de verdad, para encontrarlos rápido).
const _colorBillete = <String, Color>{
  'b100000': Color(0xFF7C3AED), 'b50000': Color(0xFFDB2777), 'b20000': Color(0xFFEA580C),
  'b10000': Color(0xFFDC2626), 'b5000': Color(0xFFCA8A04), 'b2000': Color(0xFF2563EB),
  'b1000': Color(0xFF059669),
};

/// Motivos de la diferencia: (texto, explicación, ícono).
const _motivosPc = <(String, String, String)>[
  ('Di mal un cambio', 'Le devolví de más o de menos a un cliente', 'cambio'),
  ('Gasto sin registrar', 'Pagué algo con plata del cajón y no lo anoté', 'recibo'),
  ('Venta mal registrada', 'Una venta quedó con otro valor o forma de pago', 'venta'),
  ('No sé qué pasó', 'No encuentro la diferencia', 'nose'),
];

const _cEfectivo = Color(0xFF059669);
const _cTarjeta = Color(0xFF0EA5E9);
const _cTransf = Color(0xFF0D9488);
const _apagado = Color(0xFFC9D5D0);

/// Ícono propio del cierre (`assets/iconos/cierre_<nombre>.svg`).
class IconoCierre extends StatelessWidget {
  final String nombre;
  final double tam;
  const IconoCierre(this.nombre, {super.key, this.tam = 24});

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
        'assets/iconos/cierre_$nombre.svg', width: tam, height: tam);
}

Widget _fichaIcono(String nombre, {double lado = 38, Color fondo = CJ.verdeFondo, Color? borde}) =>
    Container(
      width: lado, height: lado,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(lado * .29),
        border: borde == null ? null : Border.all(color: borde),
      ),
      child: IconoCierre(nombre, tam: lado * .62),
    );

BoxDecoration _cajaPc() => BoxDecoration(
      color: CJ.blanco,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: CJ.borde),
    );

Widget _circulo(Widget hijo, {double lado = 28, Color fondo = CJ.verde}) => Container(
      width: lado, height: lado,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: fondo, shape: BoxShape.circle),
      child: hijo,
    );

Widget _tituloPaso(Widget marca, String titulo, String sub) => Row(children: [
      marca,
      const SizedBox(width: 10),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo, style: ct(15, w: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(sub, style: ct(12.5, color: CJ.gris2)),
        ]),
      ),
    ]);

Widget _etiquetaPc(String t, {Color color = CJ.gris2}) =>
    Text(t, style: ct(11.5, w: FontWeight.w800, color: color, ls: .4));

/// Barrita de colores con lo vendido por cada medio.
Widget _barraMedios(List<(Color, double)> partes) {
  final con = [for (final p in partes) if (p.$2 > 0) p];
  return ClipRRect(
    borderRadius: BorderRadius.circular(99),
    child: SizedBox(
      height: 8,
      child: con.isEmpty
          ? Container(color: CJ.linea)
          : Row(children: [
              for (var i = 0; i < con.length; i++) ...[
                if (i > 0) const SizedBox(width: 2),
                Expanded(
                  flex: (con[i].$2 * 100 / con.fold<double>(0, (s, p) => s + p.$2)).round().clamp(1, 100),
                  child: Container(color: con[i].$1),
                ),
              ],
            ]),
    ),
  );
}

extension _CierrePc on _CorteCajaDialogState {
  /// Cuánto suman los billetes y las monedas contados.
  (int, int) _sumasConteo() {
    var b = 0, m = 0;
    for (final (k, v, billete) in _denominaciones) {
      final n = int.tryParse(_billetes[k]!.text) ?? 0;
      if (billete) {
        b += v * n;
      } else {
        m += v * n;
      }
    }
    return (b, m);
  }

  void _sumarUno(String k, int d) {
    final c = _billetes[k]!;
    final n = ((int.tryParse(c.text) ?? 0) + d).clamp(0, 99999);
    c.text = n == 0 ? '' : '$n';
    _sumarBilletes();
    _cambiar(() {});
  }

  void _reiniciarConteo() {
    for (final c in _billetes.values) {
      c.clear();
    }
    _montoCtrl.clear();
    _cambiar(() {});
  }

  // ════════════════════════════════════════════════════════════
  // Paso 1: contar
  // ════════════════════════════════════════════════════════════

  Widget _contarPc(ResumenCierre r, double ancho) {
    final angosto = ancho < 1450;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(width: angosto ? 270 : 300, child: _totalPc()),
      const SizedBox(width: 14),
      Expanded(child: _conteoPc()),
      const SizedBox(width: 14),
      SizedBox(width: angosto ? 260 : 280, child: _resumenPc(r)),
    ]);
  }

  Widget _totalPc() {
    final (bil, mon) = _sumasConteo();
    Widget pastilla(String icono) => Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(color: CJ.blanco, borderRadius: BorderRadius.circular(5)),
          child: IconoCierre(icono, tam: 14),
        );
    Widget suma(String icono, String t, int v) => Row(mainAxisSize: MainAxisSize.min, children: [
          pastilla(icono),
          const SizedBox(width: 6),
          Text('$t ', style: ct(12, color: CJ.mentaTexto)),
          Text(plata(v.toDouble()), style: ct(12, w: FontWeight.w800, color: CJ.blanco)),
        ]);
    Widget lista(String titulo, Color color, Color fondo, IconData icono, List<String> items) =>
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _etiquetaPc(titulo, color: color),
          const SizedBox(height: 2),
          for (final t in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                _circulo(Icon(icono, size: 11, color: color), lado: 16, fondo: fondo),
                const SizedBox(width: 8),
                Expanded(child: Text(t, style: ct(12.5, color: CJ.tinta2))),
              ]),
            ),
        ]);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: _cajaPc(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [CJ.oscuro, CJ.verde],
                begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _etiquetaPc('TOTAL QUE CONTASTE', color: CJ.mentaClara),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
              child: Text(plata(_contado ?? 0), key: const Key('cierre_total'),
                  style: ct(32, w: FontWeight.w800, color: CJ.blanco, ls: -.8, h: 1.15)),
            ),
            const SizedBox(height: 4),
            if (bil + mon > 0)
              Wrap(spacing: 14, runSpacing: 4, children: [
                suma('efectivo', 'Billetes', bil),
                suma('moneda', 'Monedas', mon),
              ])
            else
              Text('Escríbelo abajo o cuéntalo billete por billete.',
                  style: ct(12, color: CJ.mentaTexto)),
          ]),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('¿Ya lo tienes contado? Escríbelo', style: ct(12.5, w: FontWeight.w700, color: CJ.tinta2)),
              const SizedBox(height: 6),
              TextField(
                key: const Key('cierre_contado'),
                controller: _montoCtrl,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: const [MontoFormatter()],
                onSubmitted: (_) { if (_contado != null) _irA(2); },
                style: ct(18, w: FontWeight.w800),
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: Padding(
                    padding: const EdgeInsets.only(left: 14, right: 6),
                    child: Text('\$', style: ct(18, w: FontWeight.w800, color: CJ.gris2)),
                  ),
                  prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                  hintText: '0',
                  hintStyle: ct(18, w: FontWeight.w800, color: CJ.borde2),
                  contentPadding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                      borderSide: const BorderSide(color: CJ.borde2, width: 1.5)),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                      borderSide: const BorderSide(color: CJ.verde, width: 1.5)),
                ),
              ),
              const SizedBox(height: 10),
              Container(height: 1, color: CJ.linea),
              const SizedBox(height: 8),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    lista('SÍ SE CUENTA', CJ.verde, CJ.mentaTexto, Icons.check_rounded,
                        ['Billetes y monedas del cajón', 'La base con la que abriste', 'Abonos pagados en efectivo']),
                    const SizedBox(height: 8),
                    lista('NO SE CUENTA', CJ.rojo, CJ.rojoFondo, Icons.close_rounded,
                        ['Vouchers de tarjeta y transferencias', 'Tu plata personal']),
                  ]),
                ),
              ),
              const SizedBox(height: 8),
              BotonBorde('Empezar el conteo de nuevo', key: const Key('cierre_reiniciar'),
                  icono: Icons.refresh_rounded, borde: CJ.borde, onTap: _reiniciarConteo),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _conteoPc() {
    Widget columna(String titulo, bool billetes) {
      final filas = [for (final d in _denominaciones) if (d.$3 == billetes) d];
      var cuantos = 0, suma = 0;
      for (final (k, v, _) in filas) {
        final n = int.tryParse(_billetes[k]!.text) ?? 0;
        cuantos += n;
        suma += v * n;
      }
      final sub = billetes
          ? '$cuantos contado${cuantos == 1 ? '' : 's'}'
          : '$cuantos contada${cuantos == 1 ? '' : 's'}';
      return LayoutBuilder(builder: (_, c) {
        const cabeza = 36.0;
        final alto = ((c.maxHeight - cabeza) / 7 - 2).clamp(30.0, 50.0);
        final conMarca = c.maxWidth >= 320;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            height: 30,
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: CJ.verdeFondo))),
            child: Row(children: [
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: titulo, style: ct(12, w: FontWeight.w800, color: CJ.gris2, ls: .5)),
                  TextSpan(text: ' · $sub', style: ct(12, color: CJ.gris2)),
                ])),
              ),
              Text(plata(suma.toDouble()), style: ct(13.5, w: FontWeight.w800, color: CJ.verde)),
            ]),
          ),
          for (final (k, v, _) in filas) ...[
            _filaConteo(k, v, billetes, alto, conMarca),
            const SizedBox(height: 2),
          ],
        ]);
      });
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
      decoration: _cajaPc(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _tituloPaso(_circulo(Text('1', style: ct(13, w: FontWeight.w800, color: CJ.blanco))),
            'Cuenta billete por billete',
            'Toca + por cada billete o escribe cuántos hay. La app suma sola.'),
        const SizedBox(height: 12),
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: columna('BILLETES', true)),
            Container(width: 1, margin: const EdgeInsets.symmetric(horizontal: 7), color: CJ.verdeFondo),
            Expanded(child: columna('MONEDAS', false)),
          ]),
        ),
      ]),
    );
  }

  Widget _filaConteo(String k, int v, bool billete, double alto, bool conMarca) {
    final n = int.tryParse(_billetes[k]!.text) ?? 0;
    final activo = n > 0;
    Widget boton(IconData icono, VoidCallback? onTap, String clave) => SizedBox(
          width: 30, height: 30,
          child: OutlinedButton(
            key: Key(clave),
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              padding: EdgeInsets.zero,
              backgroundColor: CJ.blanco,
              side: BorderSide(color: onTap == null ? CJ.borde : CJ.borde2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
            ),
            child: Icon(icono, size: 17, color: onTap == null ? _apagado : CJ.verde),
          ),
        );
    final marca = billete
        ? Container(
            width: 34, height: 20,
            decoration: BoxDecoration(
              color: _colorBillete[k],
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: Colors.white.withValues(alpha: .35), width: 2),
            ),
            alignment: const Alignment(.65, 0),
            child: Container(
              width: 8, height: 8,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: .55), shape: BoxShape.circle),
            ),
          )
        : Container(
            width: 22, height: 22,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(colors: [Color(0xFFFDE68A), Color(0xFFCA8A04)],
                  begin: Alignment.topLeft, end: Alignment.bottomRight),
              border: Border.all(color: Colors.white.withValues(alpha: .4), width: 2),
            ),
          );
    return Container(
      height: alto,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: activo ? CJ.linea : null,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        if (conMarca) ...[marca, const SizedBox(width: 10)],
        SizedBox(
          width: 74,
          child: FittedBox(
            fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
            child: Text(plata(v.toDouble()), style: ct(14.5, w: FontWeight.w800)),
          ),
        ),
        const SizedBox(width: 8),
        boton(Icons.remove_rounded, activo ? () => _sumarUno(k, -1) : null, 'cierre_menos_$k'),
        const SizedBox(width: 6),
        SizedBox(
          width: 46, height: 30,
          child: TextField(
            key: Key('cierre_den_$k'),
            controller: _billetes[k],
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
            onChanged: (_) { _sumarBilletes(); _cambiar(() {}); },
            style: ct(15, w: FontWeight.w800),
            decoration: InputDecoration(
              isDense: true,
              hintText: '0',
              hintStyle: ct(15, w: FontWeight.w800, color: CJ.borde2),
              contentPadding: const EdgeInsets.symmetric(vertical: 6),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(9),
                  borderSide: BorderSide(color: activo ? CJ.verde : CJ.borde, width: 1.5)),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(9),
                  borderSide: const BorderSide(color: CJ.verde, width: 1.5)),
            ),
          ),
        ),
        const SizedBox(width: 6),
        boton(Icons.add_rounded, () => _sumarUno(k, 1), 'cierre_mas_$k'),
        const SizedBox(width: 8),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(activo ? plata((v * n).toDouble()) : '\$0',
                  style: ct(14, w: activo ? FontWeight.w800 : FontWeight.w500,
                      color: activo ? CJ.tinta : _apagado)),
            ),
          ),
        ),
      ]),
    );
  }

  /// Ventas por medio: (color, nombre, dónde quedó, cuántas, valor).
  List<(Color, String, String, int, double)> _mediosPc(ResumenCierre r) {
    final n = _cuentaVentas(r);
    return [
      (_cEfectivo, 'Efectivo', 'va en el cajón', n['efectivo']!, r.ventas.medioEfectivo),
      (_cTarjeta, 'Tarjeta', 'en los vouchers', n['tarjeta']!, r.ventas.medioTarjeta),
      (_cTransf, 'Transferencia', 'en la cuenta', n['transferencia']!, r.ventas.medioTransferencia),
      if (r.ventas.medioBono > 0) (CJ.ambar2, 'Bono', 'no es plata', n['bono']!, r.ventas.medioBono),
      if (r.ventas.medioOtros > 0) (CJ.gris2, 'A crédito', 'lo debe el cliente', 0, r.ventas.medioOtros),
    ];
  }

  Widget _resumenPc(ResumenCierre r) {
    String cant(int c) => '$c venta${c == 1 ? '' : 's'}';
    final medios = _mediosPc(r);
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: _cajaPc(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Resumen del turno', style: ct(14, w: FontWeight.w800)),
        Text('Así vas a llenar el formato del día', style: ct(12, color: CJ.gris2)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _etiquetaPc('VENDIDO · ${cant(r.ventas.numTransacciones).toUpperCase()}')),
          Text(plata(r.ventas.total), style: ct(16, w: FontWeight.w800)),
        ]),
        const SizedBox(height: 8),
        _barraMedios([for (final m in medios) (m.$1, m.$5)]),
        const SizedBox(height: 4),
        Expanded(
          child: SingleChildScrollView(
            child: Column(children: [
              for (final (color, nombre, donde, c, valor) in medios)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: CJ.linea))),
                  child: Row(children: [
                    Container(width: 9, height: 9,
                        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(nombre, style: ct(13, w: FontWeight.w700)),
                        Text(c > 0 ? '${cant(c)} · $donde' : donde, style: ct(11.5, color: CJ.gris2)),
                      ]),
                    ),
                    Text(plata(valor), style: ct(13.5, w: FontWeight.w800)),
                  ]),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(color: CJ.oscuro, borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (t, v, resta) in _piezas(r))
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(children: [
                  Expanded(child: Text(t, style: ct(12, color: CJ.mentaClara))),
                  const SizedBox(width: 8),
                  Text(resta ? '− ${plata(v)}' : plata(v), style: ct(12, color: CJ.mentaClara)),
                ]),
              ),
            Container(height: 1, color: Colors.white.withValues(alpha: .15)),
            const SizedBox(height: 6),
            Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Expanded(child: _etiquetaPc('DEBE HABER', color: CJ.menta)),
              Text(plata(r.montoEsperadoCaja), key: const Key('cierre_debe_haber'),
                  style: ct(21, w: FontWeight.w800, color: CJ.blanco)),
            ]),
          ]),
        ),
      ]),
    );
  }

  // ════════════════════════════════════════════════════════════
  // Paso 2: revisar
  // ════════════════════════════════════════════════════════════

  Widget _revisarPc(ResumenCierre r, double ancho) {
    final angosto = ancho < 1450;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(width: angosto ? 310 : 340, child: _cuadrePc(r)),
      const SizedBox(width: 14),
      Expanded(child: _quePasoPc(r)),
      const SizedBox(width: 14),
      SizedBox(width: angosto ? 300 : 330, child: _reciboPc(r)),
    ]);
  }

  Widget _cuadrePc(ResumenCierre r) {
    final dif = _diferencia(r);
    final cuadra = _cuadra(r);
    final falta = dif < 0;
    final (g1, g2, borde, color, oscuro) = cuadra
        ? (const Color(0xFFD1FAE5), CJ.mentaClara, CJ.menta, CJ.verde, CJ.oscuro)
        : falta
            ? (CJ.ambarFondo, const Color(0xFFFDE68A), CJ.ambarBorde, CJ.ambar, const Color(0xFF78350F))
            : (CJ.azulFondo, const Color(0xFFBAE6FD), const Color(0xFF7DD3FC), CJ.azul, const Color(0xFF0C4A6E));
    final marca = cuadra
        ? const Icon(Icons.check_rounded, size: 24, color: CJ.verde)
        : Text(falta ? '!' : '+', style: ct(20, w: FontWeight.w800, color: falta ? CJ.ambar2 : CJ.azul));

    Widget linea(String t, String v, {bool fuerte = false, bool borde = true, Color? colorV}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(border: borde ? const Border(top: BorderSide(color: CJ.linea)) : null),
          child: Row(children: [
            Expanded(child: Text(t, style: ct(13, w: fuerte ? FontWeight.w700 : FontWeight.w400,
                color: fuerte ? CJ.tinta : CJ.tinta2))),
            Text(v, style: ct(13.5, w: fuerte ? FontWeight.w800 : FontWeight.w700, color: colorV ?? CJ.tinta)),
          ]),
        );
    final piezas = _piezas(r);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: _cajaPc(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [g1, g2], begin: Alignment.topLeft, end: Alignment.bottomRight),
            border: Border(bottom: BorderSide(color: borde)),
          ),
          child: Row(children: [
            _circulo(marca, lado: 42, fondo: CJ.blanco),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _etiquetaPc(cuadra ? 'CUADRÓ' : 'NO CUADRÓ', color: color),
                FittedBox(
                  fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                  child: Text(cuadra ? 'Cuadra exacto' : falta ? 'Faltan ${plata(-dif)}' : 'Sobran ${plata(dif)}',
                      key: const Key('cierre_resultado'),
                      style: ct(26, w: FontWeight.w800, color: oscuro, ls: -.5, h: 1.1)),
                ),
              ]),
            ),
          ]),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Padding(padding: const EdgeInsets.only(top: 4, bottom: 2), child: _etiquetaPc('LA CUENTA')),
                    for (var i = 0; i < piezas.length; i++)
                      linea(piezas[i].$1, piezas[i].$3 ? '−${plata(piezas[i].$2)}' : plata(piezas[i].$2),
                          borde: i > 0, colorV: piezas[i].$3 ? CJ.ambar : null),
                    linea('= Debía haber', plata(r.montoEsperadoCaja), fuerte: true),
                    linea('Contaste', plata(_contado ?? 0), fuerte: true),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: cuadra ? CJ.verdeFondo : falta ? CJ.ambarClaro : const Color(0xFFF0F9FF),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: borde, width: 1.5),
                      ),
                      child: Row(children: [
                        Expanded(child: Text('Diferencia', style: ct(13, w: FontWeight.w800, color: color))),
                        Text(cuadra ? '\$0' : '${dif > 0 ? '+ ' : '− '}${plata(dif.abs())}',
                            style: ct(19, w: FontWeight.w800, color: cuadra ? CJ.verde : falta ? CJ.ambar2 : CJ.azul)),
                      ]),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 10),
              Text(cuadra
                  ? '¿Quieres revisar algo? Puedes volver a contar antes de cerrar.'
                  : '¿Crees que contaste mal? Vuelve a contar. Si sigue igual, no pasa nada: explica qué pasó y cierra.',
                  style: ct(12, color: CJ.tinta2, h: 1.45)),
              const SizedBox(height: 8),
              BotonBorde('Volver a contar', key: const Key('cierre_volver_contar'),
                  icono: Icons.refresh_rounded,
                  color: cuadra ? CJ.tinta : color, borde: cuadra ? CJ.borde2 : borde,
                  onTap: () => _irA(1)),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _quePasoPc(ResumenCierre r) {
    final cuadra = _cuadra(r);
    final nota = _notaCtrl.text.trim();
    Widget motivo((String, String, String) m) {
      final (t, d, icono) = m;
      final activo = _notaCtrl.text.startsWith(t);
      return Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: () => _elegirMotivo(t),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              color: activo ? CJ.verdeFondo : CJ.blanco,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: activo ? CJ.verde : CJ.borde, width: 1.5),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _fichaIcono(icono, lado: 38, fondo: activo ? CJ.mentaTexto : const Color(0xFFF8FDFB)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t, style: ct(14, w: FontWeight.w800, color: activo ? const Color(0xFF065F46) : CJ.tinta)),
                  const SizedBox(height: 3),
                  Text(d, style: ct(12, color: CJ.gris2, h: 1.4)),
                ]),
              ),
              const SizedBox(width: 8),
              Container(
                width: 20, height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: activo ? CJ.verde : CJ.blanco,
                  border: Border.all(color: activo ? CJ.verde : _apagado, width: 1.5),
                ),
                child: activo ? const Icon(Icons.check_rounded, size: 13, color: CJ.blanco) : null,
              ),
            ]),
          ),
        ),
      );
    }

    Widget fila(int a) => IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: motivo(_motivosPc[a])),
            const SizedBox(width: 10),
            Expanded(child: motivo(_motivosPc[a + 1])),
          ]),
        );

    final Widget estado;
    if (_errorCierre != null) {
      estado = _avisoPc(
        const Icon(Icons.error_outline_rounded, size: 18, color: Color(0xFFBE123C)),
        'La caja NO se cerró: $_errorCierre. Revisa el internet y vuelve a tocar «Cerrar caja».',
        const Color(0xFFFFF1F2), const Color(0xFF9F1239), clave: 'cierre_error');
    } else if (!cuadra && nota.isEmpty) {
      estado = _avisoPc(
        _circulo(Text('!', style: ct(11, w: FontWeight.w800, color: CJ.ambar)), lado: 18, fondo: const Color(0xFFFDE68A)),
        'Elige un motivo o escribe qué pasó para poder cerrar.',
        CJ.ambarClaro, CJ.ambar);
    } else {
      estado = _avisoPc(
        _circulo(const Icon(Icons.check_rounded, size: 12, color: CJ.blanco), lado: 18),
        cuadra ? 'Listo para cerrar: el efectivo cuadra.' : 'Listo para cerrar: ya explicaste la diferencia.',
        CJ.linea, const Color(0xFF065F46));
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: _cajaPc(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _tituloPaso(
          _circulo(Text('?', style: ct(13, w: FontWeight.w800, color: CJ.blanco))),
          cuadra ? '¿Quieres dejar una nota?' : '¿Qué pasó con la diferencia?',
          cuadra
              ? 'Es opcional. Le llega al administrador con el cierre.'
              : 'Elige un motivo y cuéntalo en una frase. Le llega al administrador con el cierre.',
        ),
        const SizedBox(height: 12),
        if (!cuadra) ...[fila(0), const SizedBox(height: 10), fila(2), const SizedBox(height: 12)],
        Row(children: [
          Expanded(child: Text(cuadra ? 'Nota (opcional)' : 'Cuéntalo en una frase',
              style: ct(12.5, w: FontWeight.w700, color: CJ.tinta2))),
          Text('sale también en el recibo', style: ct(11.5, color: CJ.gris2)),
        ]),
        const SizedBox(height: 6),
        SizedBox(
          height: cuadra ? 150 : 104,
          child: TextField(
            key: const Key('cierre_nota'),
            controller: _notaCtrl,
            focusNode: _notaFoco,
            expands: true, maxLines: null, minLines: null,
            textAlignVertical: TextAlignVertical.top,
            style: ct(13.5, h: 1.45),
            decoration: InputDecoration(
              hintText: cuadra
                  ? 'Ej.: un billete roto quedó aparte, se dio un vale…'
                  : 'Ej.: a un cliente le devolví \$2.000 de más a las 5 p. m.',
              hintStyle: ct(13.5, color: CJ.gris2),
              contentPadding: const EdgeInsets.all(12),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(11),
                  borderSide: BorderSide(color: !cuadra && nota.isEmpty ? CJ.ambarBorde : CJ.borde2, width: 1.5)),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(11),
                  borderSide: const BorderSide(color: CJ.verde, width: 1.5)),
            ),
          ),
        ),
        const Spacer(),
        const SizedBox(height: 10),
        estado,
      ]),
    );
  }

  Widget _avisoPc(Widget marca, String texto, Color fondo, Color color, {String? clave}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          marca,
          const SizedBox(width: 8),
          Expanded(child: Text(texto, key: clave == null ? null : Key(clave),
              style: ct(12.5, w: FontWeight.w600, color: color))),
        ]),
      );

  /// El recibo tal como lo arma la impresora (mismos bytes).
  Widget _reciboPc(ResumenCierre r) {
    final clave = '$_contado|${_notaCtrl.text.trim()}|${_resumenCuentas.length}|${_separadosDia.length}';
    if (clave != _ticketClave) {
      _ticketClave = clave;
      _ticketFut = _armarTicket(r);
    }
    final papel = context.read<ConfigProvider>().tipoPapel == '58mm' ? '58 mm' : '80 mm';
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: _cajaPc(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Así sale en la impresora', style: ct(14, w: FontWeight.w800)),
            Text('Recibo de $papel · baja para verlo completo', style: ct(12, color: CJ.gris2)),
          ]),
        ),
        Expanded(
          child: Container(
            key: const Key('cierre_recibo'),
            color: const Color(0xFFE9EEEC),
            child: FutureBuilder<List<int>>(
              future: _ticketFut,
              builder: (_, s) {
                if (s.data == null) {
                  if (s.hasError) debugPrint('[Cierre] Vista del recibo: ${s.error}');
                  return Center(
                    child: s.hasError
                        ? Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text('No se pudo armar la vista del recibo. Igual sale al cerrar.',
                                textAlign: TextAlign.center, style: ct(12.5, color: CJ.gris2)),
                          )
                        : const SizedBox(width: 24, height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2.2, color: CJ.verde)),
                  );
                }
                return LayoutBuilder(builder: (_, c) {
                  final ancho = (c.maxWidth - 28 - 24).clamp(160.0, 270.0);
                  return Scrollbar(
                    controller: _reciboScroll,
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      controller: _reciboScroll,
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(12, 14, 12, 18),
                          decoration: const BoxDecoration(
                            color: CJ.blanco,
                            boxShadow: [BoxShadow(color: Color(0x1F064E3B), blurRadius: 8, offset: Offset(0, 2))],
                          ),
                          child: VistaTicket(bytes: s.data!, ancho: ancho,
                              puntos: papel == '58 mm' ? 384 : 576),
                        ),
                      ),
                    ),
                  );
                });
              },
            ),
          ),
        ),
      ]),
    );
  }

  // ════════════════════════════════════════════════════════════
  // Paso 3: listo
  // ════════════════════════════════════════════════════════════

  Widget _listoPc(ResumenCierre r, double ancho) => Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: ancho < 1450 ? 360 : 390, child: _cerradaPc(r)),
          const SizedBox(width: 14),
          Expanded(child: _registroPc(r)),
        ],
      );

  Widget _cerradaPc(ResumenCierre r) {
    final contado = _p4MontoFinal ?? 0;
    final dif = contado - r.montoEsperadoCaja;
    final (_, _, colorEstado) = estadoCierre(dif);
    final cuadro = dif.abs() < 1;
    final ap = fechaDe(r.fechaApertura);
    final medios = _mediosPc(r);
    final entregar = contado - r.montoInicial;
    final sub = [
      'Turno #${r.sesionId}',
      if (ap != null) duracion(DateTime.now().difference(ap)),
      '${r.ventas.numTransacciones} venta${r.ventas.numTransacciones == 1 ? '' : 's'}',
    ].join(' · ');

    Widget linea(String t, String v, {bool fuerte = false, Color color = CJ.tinta}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: Text(t, style: ct(12.5, w: fuerte ? FontWeight.w700 : FontWeight.w400,
                color: fuerte ? CJ.tinta : CJ.tinta2))),
            Text(v, style: ct(13, w: fuerte ? FontWeight.w800 : FontWeight.w700, color: color)),
          ]),
        );
    Widget paso(String icono, String t, String est, bool hecho) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            _fichaIcono(icono, lado: 28, fondo: hecho ? CJ.mentaTexto : CJ.verdeFondo),
            const SizedBox(width: 10),
            Expanded(child: Text(t, style: ct(12.5, color: CJ.tinta2))),
            ChipCaja(est, fondo: hecho ? CJ.mentaTexto : const Color(0xFFF1F5F4),
                color: hecho ? const Color(0xFF065F46) : CJ.gris),
          ]),
        );

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: _cajaPc(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [CJ.oscuro, CJ.verde],
                begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: Row(children: [
            _circulo(const Icon(Icons.check_rounded, size: 24, color: CJ.oscuro), lado: 40, fondo: CJ.menta),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Caja cerrada', key: const Key('cierre_hecho'),
                    style: ct(20, w: FontWeight.w800, color: CJ.blanco)),
                Text(sub, style: ct(12, color: CJ.mentaClara)),
              ]),
            ),
          ]),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Expanded(child: _etiquetaPc('VENDIDO')),
                      Text(plata(r.ventas.total), style: ct(17, w: FontWeight.w800)),
                    ]),
                    const SizedBox(height: 6),
                    _barraMedios([for (final m in medios) (m.$1, m.$5)]),
                    const SizedBox(height: 6),
                    for (final (color, nombre, _, _, valor) in medios)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(children: [
                          Container(width: 8, height: 8,
                              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
                          const SizedBox(width: 6),
                          Expanded(child: Text(nombre, style: ct(12, color: CJ.tinta2))),
                          Text(plata(valor), style: ct(12, w: FontWeight.w700)),
                        ]),
                      ),
                    const SizedBox(height: 8),
                    Container(height: 1, color: CJ.verdeFondo),
                    const SizedBox(height: 4),
                    linea('Debía haber', plata(r.montoEsperadoCaja)),
                    linea('Contaste', plata(contado), fuerte: true),
                    linea(cuadro ? 'Cuadró' : dif < 0 ? 'Faltó' : 'Sobró',
                        cuadro ? '\$0' : '${dif < 0 ? '−' : '+'} ${plata(dif.abs())}',
                        fuerte: true, color: colorEstado),
                  ]),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: CJ.verdeFondo,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: CJ.borde2, width: 1.5),
                ),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _etiquetaPc('EFECTIVO A ENTREGAR', color: CJ.verde),
                      Text('deja ${plata(r.montoInicial)} de base en el cajón', style: ct(11.5, color: CJ.tinta2)),
                    ]),
                  ),
                  Text(plata(entregar), key: const Key('cierre_entregar'),
                      style: ct(22, w: FontWeight.w800, color: CJ.oscuro)),
                ]),
              ),
              const SizedBox(height: 6),
              Container(height: 1, color: CJ.verdeFondo),
              const SizedBox(height: 2),
              paso('listo', 'Cierre guardado', 'Hecho', true),
              if (_p4TipoPapel != 'pdf') paso('imprimir', 'Recibo por la impresora', 'Al tocar Listo', false),
              paso('mensaje', 'WhatsApp al administrador', 'Al tocar Listo', false),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _registroPc(ResumenCierre r) {
    final data = construirRegistroDiario(
      sesionDesdeResumen(r, montoFinal: _p4MontoFinal ?? 0, cuentasResumen: _resumenCuentas),
      observaciones: _p4Obs,
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: _cajaPc(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: CJ.verdeFondo))),
          child: Row(children: [
            _fichaIcono('escribir', lado: 32, fondo: CJ.ambarFondo),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Último paso: copia el registro del día al papel', style: ct(14.5, w: FontWeight.w800)),
                const SizedBox(height: 2),
                Text.rich(TextSpan(children: [
                  const TextSpan(text: 'Las filas en '),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: RegistroMovimientoDiario.amarillo,
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text('amarillo', style: ct(12, w: FontWeight.w700)),
                    ),
                  ),
                  const TextSpan(text: ' son las que tienen números. Las demás van vacías.'),
                ]), style: ct(12, color: CJ.gris2)),
              ]),
            ),
          ]),
        ),
        Expanded(
          child: Container(
            color: const Color(0xFFE9EEEC),
            padding: const EdgeInsets.all(12),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Material(
                elevation: 4,
                child: RegistroMovimientoDiario(data: data, resaltar: true, conFirmas: false),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
