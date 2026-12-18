// Cierre de caja en el computador: Contar → Revisar → Listo, cada paso en
// una sola pantalla sin bajar. Cada paso son tres columnas con la misma
// franja de arriba, de en medio y de abajo, para que todo quede alineado.
// La base fija se queda en el cajón: se cuenta y se entrega solo lo demás.
part of 'corte_caja_dialog.dart';

/// Colores de cada billete (parecidos a los de verdad, para encontrarlos rápido).
const _colorBillete = <String, Color>{
  'b100000': Color(0xFF065F46), 'b50000': Color(0xFFDB2777), 'b20000': Color(0xFFEA580C),
  'b10000': Color(0xFFDC2626), 'b5000': Color(0xFFCA8A04), 'b2000': Color(0xFF2563EB),
  'b1000': Color(0xFF059669),
};

/// Motivos de la diferencia: (texto, explicación, ícono).
const _motivosPc = <(String, String, String)>[
  ('Di mal un cambio', 'Le devolví de más o de menos', 'cambio'),
  ('Gasto sin registrar', 'Pagué algo y no lo anoté', 'recibo'),
  ('Venta mal registrada', 'Otro valor o forma de pago', 'venta'),
  ('No sé qué pasó', 'No encuentro la diferencia', 'nose'),
];

const _cEfectivo = Color(0xFF059669);
const _cTarjeta = Color(0xFF0EA5E9);
const _cTransf = Color(0xFF0D9488);
const _cResta = Color(0xFFE11D48);
const _apagado = Color(0xFFC9D5D0);
const _lineaSuave = Color(0xFFE5F5EE);
const _pieFondo = Color(0xFFF7FDFA);

/// Alto de la franja de arriba y de la de abajo de cada columna.
const _hCab = 80.0;
const _hPie = 86.0;

/// Ícono propio: `cierre_<nombre>.svg`, o `<nombre>.svg` si empieza con «@»
/// (los de otras pantallas: @caja, @gastos, @reportes, @sep_abono).
class IconoCierre extends StatelessWidget {
  final String nombre;
  final double tam;
  const IconoCierre(this.nombre, {super.key, this.tam = 24});

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
      nombre.startsWith('@') ? 'assets/iconos/${nombre.substring(1)}.svg' : 'assets/iconos/cierre_$nombre.svg',
      width: tam, height: tam);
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
      child: IconoCierre(nombre, tam: lado * .64),
    );

BoxDecoration _cajaPc() => BoxDecoration(
      color: CJ.blanco,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: CJ.borde),
    );

Widget _circulo(Widget hijo, {double lado = 28, Color fondo = CJ.verde}) => Container(
      width: lado, height: lado,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: fondo, shape: BoxShape.circle),
      child: hijo,
    );

Widget _etiquetaPc(String t, {Color color = CJ.tinta2}) =>
    Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(11.5, w: FontWeight.w800, color: color, ls: .5));

/// El billete dibujado (rectángulo de color con su marca).
Widget _billetito(String k, {double ancho = 34}) => Container(
      width: ancho, height: ancho * .6,
      decoration: BoxDecoration(color: _colorBillete[k], borderRadius: BorderRadius.circular(4)),
      alignment: const Alignment(.6, 0),
      child: Container(
        width: ancho * .22, height: ancho * .22,
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .75), shape: BoxShape.circle),
      ),
    );

Widget _monedita({double lado = 22}) => Container(
      width: lado, height: lado,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(center: Alignment(-.3, -.3),
            colors: [Color(0xFFFDE68A), Color(0xFFF59E0B), Color(0xFFB45309)], stops: [0, .7, 1]),
      ),
    );

/// Una columna con las tres franjas: arriba ([cab]), en medio ([cuerpo]) y
/// abajo ([pie]). Las tres columnas de cada paso las comparten.
Widget _columnaPc({
  required Widget cab,
  required Widget cuerpo,
  required Widget pie,
  Decoration? cabDeco,
  EdgeInsets cuerpoPad = const EdgeInsets.fromLTRB(16, 12, 16, 10),
  Key? key,
}) =>
    Container(
      key: key,
      clipBehavior: Clip.antiAlias,
      decoration: _cajaPc(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          height: _hCab,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.centerLeft,
          decoration: cabDeco ?? const BoxDecoration(border: Border(bottom: BorderSide(color: _lineaSuave))),
          child: cab,
        ),
        Expanded(child: Padding(padding: cuerpoPad, child: cuerpo)),
        Container(
          height: _hPie,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: const BoxDecoration(color: _pieFondo, border: Border(top: BorderSide(color: _lineaSuave))),
          child: pie,
        ),
      ]),
    );

const _cabOscura = BoxDecoration(
  gradient: LinearGradient(colors: [CJ.oscuro, CJ.verde], begin: Alignment.topLeft, end: Alignment.bottomRight),
);

/// Barrita de colores con lo vendido por cada medio.
Widget _barraMedios(List<(Color, double)> partes, {double alto = 6}) {
  final con = [for (final p in partes) if (p.$2 > 0) p];
  return ClipRRect(
    borderRadius: BorderRadius.circular(99),
    child: SizedBox(
      height: alto,
      child: con.isEmpty
          ? Container(color: CJ.linea)
          : Row(children: [
              for (var i = 0; i < con.length; i++) ...[
                if (i > 0) const SizedBox(width: 3),
                Expanded(
                  flex: (con[i].$2 * 100 / con.fold<double>(0, (s, p) => s + p.$2)).round().clamp(1, 100),
                  child: Container(color: con[i].$1),
                ),
              ],
            ]),
    ),
  );
}

/// Un recuadro de dato: título pequeño arriba y el valor abajo.
Widget _datoPc(String t, String v,
        {Color color = CJ.tinta, Color fondo = CJ.blanco, Color borde = CJ.borde, Color colorT = CJ.tinta2, Key? clave}) =>
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(12), border: Border.all(color: borde)),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(11.5, color: colorT)),
        FittedBox(
          fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
          child: Text(v, key: clave, style: ct(15, w: FontWeight.w800, color: color)),
        ),
      ]),
    );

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

  /// Cuántos billetes y cuántas monedas se contaron.
  (int, int) _cuantosConteo() {
    var b = 0, m = 0;
    for (final (k, _, billete) in _denominaciones) {
      final n = int.tryParse(_billetes[k]!.text) ?? 0;
      if (billete) {
        b += n;
      } else {
        m += n;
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

  String _cant(int c) => '$c venta${c == 1 ? '' : 's'}';

  /// Lo que entró y salió del cajón en el turno, con su ícono:
  /// (ícono, título, detalle, valor, resta).
  List<(String, String, String, double, bool)> _cuentaCajon(ResumenCierre r, {bool conBase = false}) {
    final n = _cuentaVentas(r);
    final ap = fechaDe(r.fechaApertura);
    final abonos = r.abonos.efectivo + r.abonos.ingresosSepEfectivo;
    final dev = r.devoluciones.netoEfectivo;
    return [
      ('@caja', 'Base al abrir', ap == null ? 'con la que empezó' : 'contada a las ${horaCorta(ap)}', r.montoInicial, false),
      ('venta', '+ Ventas en efectivo', '${n['efectivo']} en efectivo', r.ventas.medioEfectivo, false),
      if (abonos > 0) ('@sep_abono', '+ Abonos de separados', 'pagados en efectivo', abonos, false),
      if (r.abonos.creditoEfectivo > 0)
        ('@sep_abono', '+ Abonos de cartera', 'créditos en efectivo', r.abonos.creditoEfectivo, false),
      if (r.abonos.ingresosManual > 0) ('efectivo', '+ Otros ingresos', 'entradas a mano', r.abonos.ingresosManual, false),
      if (r.gastos.efectivo > 0)
        ('@gastos', '− Gastos del cajón', '${r.gastos.cantidad} anotado${r.gastos.cantidad == 1 ? '' : 's'}',
            r.gastos.efectivo, true),
      if (dev > 0) ('cambio', '− Devoluciones', 'en efectivo', dev, true),
      if (dev < 0) ('cambio', '+ Cambios cobrados', 'en efectivo', -dev, false),
      if (r.abonos.cancelacionesEfectivo > 0)
        ('alerta', '− Separados cancelados', 'devueltos en efectivo', r.abonos.cancelacionesEfectivo, true),
      if (conBase) ('efectivo', '− Base que queda', 'en el cajón', _baseQueda, true),
    ];
  }

  Widget _filaCuenta((String, String, String, double, bool) p, {bool borde = true, double alto = 46}) {
    final (icono, t, sub, v, resta) = p;
    final esBase = t.contains('Base que queda');
    return Container(
      height: alto,
      decoration: BoxDecoration(border: borde ? const Border(bottom: BorderSide(color: CJ.linea)) : null),
      child: Row(children: [
        _fichaIcono(icono, lado: 32, fondo: resta && !esBase ? const Color(0xFFFFF1F2) : CJ.verdeFondo),
        const SizedBox(width: 10),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(13, w: FontWeight.w700)),
            Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(11.5, color: CJ.gris2)),
          ]),
        ),
        const SizedBox(width: 8),
        Text(resta ? '− ${plata(v)}' : plata(v),
            style: ct(13.5, w: FontWeight.w800, color: esBase ? CJ.verde : resta ? _cResta : CJ.tinta)),
      ]),
    );
  }

  Widget _cabVendido(ResumenCierre r) {
    final medios = _mediosPc(r);
    return Row(children: [
      _fichaIcono('@reportes', lado: 40),
      const SizedBox(width: 12),
      Expanded(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          _etiquetaPc('VENDIDO · ${_cant(r.ventas.numTransacciones).toUpperCase()}'),
          FittedBox(
            fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
            child: Text(plata(r.ventas.total), style: ct(21, w: FontWeight.w800, h: 1.2)),
          ),
          const SizedBox(height: 4),
          _barraMedios([for (final m in medios) (m.$1, m.$5)]),
        ]),
      ),
    ]);
  }

  // ════════════════════════════════════════════════════════════
  // Paso 1: contar
  // ════════════════════════════════════════════════════════════

  Widget _contarPc(ResumenCierre r, double ancho) {
    final angosto = ancho < 1450;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(width: angosto ? 280 : 300, child: _entregaPc()),
      const SizedBox(width: 14),
      Expanded(child: _conteoPc()),
      const SizedBox(width: 14),
      SizedBox(width: angosto ? 300 : 330, child: _efectivoTurnoPc(r)),
    ]);
  }

  Widget _entregaPc() {
    final (bil, mon) = _sumasConteo();
    final (nb, nm) = _cuantosConteo();
    Widget paso(String t, String sub, bool hecho) => SizedBox(
          height: 40,
          child: Row(children: [
            hecho
                ? _circulo(const Icon(Icons.check_rounded, size: 15, color: CJ.blanco),
                    lado: 22, fondo: const Color(0xFF10B981))
                : Container(width: 22, height: 22,
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: CJ.borde2, width: 2))),
            const SizedBox(width: 10),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: ct(13.5, w: FontWeight.w700, color: hecho ? CJ.tinta : CJ.tinta2)),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(11.5, color: CJ.gris2)),
              ]),
            ),
          ]),
        );
    Widget lista(String titulo, Color color, Color fondo, List<String> items, bool si) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(11)),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              _etiquetaPc(titulo, color: color),
              for (final t in items)
                Row(children: [
                  Icon(si ? Icons.check_rounded : Icons.close_rounded, size: 14, color: color),
                  const SizedBox(width: 4),
                  Expanded(child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: ct(12, color: color, h: 1.45))),
                ]),
            ]),
          ),
        );

    return _columnaPc(
      cabDeco: _cabOscura,
      cab: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
        _etiquetaPc('LO QUE VAS A ENTREGAR', color: CJ.mentaClara),
        FittedBox(
          fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
          child: Text(plata(_contado ?? 0), key: const Key('cierre_total'),
              style: ct(30, w: FontWeight.w800, color: CJ.blanco, ls: -.6, h: 1.15)),
        ),
      ]),
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('¿Ya lo tienes contado? Escríbelo', style: ct(12.5, w: FontWeight.w700, color: CJ.tinta2)),
        const SizedBox(height: 6),
        TextField(
          key: const Key('cierre_contado'),
          controller: _montoCtrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: const [MontoFormatter()],
          onSubmitted: (_) {
            if (_contado != null) _irA(2);
          },
          style: ct(19, w: FontWeight.w800),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: Padding(
              padding: const EdgeInsets.only(left: 14, right: 6),
              child: Text('\$', style: ct(19, w: FontWeight.w800, color: CJ.gris2)),
            ),
            prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
            hintText: '0',
            hintStyle: ct(19, w: FontWeight.w800, color: CJ.borde2),
            contentPadding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: CJ.borde2, width: 1.5)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: CJ.verde, width: 1.5)),
          ),
        ),
        const SizedBox(height: 12),
        _etiquetaPc('CÓMO VAS'),
        const SizedBox(height: 2),
        Expanded(
          child: SingleChildScrollView(
            child: Column(children: [
              paso(_baseQueda < baseCaja ? 'Base en el cajón (incompleta)' : 'Base en el cajón',
                  '${plata(_baseQueda)} · antes de contar', true),
              paso('Billetes', nb > 0 ? '$nb contado${nb == 1 ? '' : 's'} · ${plata(bil.toDouble())}' : 'cuéntalos al lado',
                  nb > 0),
              paso('Monedas', nm > 0 ? '$nm contada${nm == 1 ? '' : 's'} · ${plata(mon.toDouble())}' : 'si hay, cuéntalas',
                  nm > 0),
              paso('Ver si cuadra', 'botón de abajo', false),
            ]),
          ),
        ),
      ]),
      pie: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        lista('SÍ SE CUENTA', CJ.verde, CJ.verdeFondo, ['Lo que sacaste', 'Abonos'], true),
        const SizedBox(width: 8),
        lista('NO SE CUENTA', CJ.rojo, const Color(0xFFFFF1F2), ['La base', 'Vouchers'], false),
      ]),
    );
  }

  Widget _conteoPc() {
    final (bil, mon) = _sumasConteo();
    Widget cabeza(String titulo, int suma) => Container(
          height: 28,
          margin: const EdgeInsets.only(bottom: 4),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: CJ.verdeFondo))),
          child: Row(children: [
            Expanded(child: _etiquetaPc(titulo)),
            Text(plata(suma.toDouble()), style: ct(13, w: FontWeight.w800, color: CJ.verde)),
          ]),
        );
    Widget suma(String t, int v, {bool fuerte = false}) => Column(mainAxisSize: MainAxisSize.min, children: [
          Text(t, style: ct(11.5, w: fuerte ? FontWeight.w800 : FontWeight.w400, color: fuerte ? CJ.verde : CJ.tinta2)),
          Text(plata(v.toDouble()),
              style: ct(fuerte ? 16 : 14, w: FontWeight.w800, color: fuerte ? CJ.oscuro : CJ.tinta)),
        ]);

    return _columnaPc(
      cab: Row(children: [
        _circulo(Text('1', style: ct(14, w: FontWeight.w800, color: CJ.blanco)), lado: 30, fondo: CJ.oscuro),
        const SizedBox(width: 12),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Cuenta lo que sacaste', maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(17, w: FontWeight.w800)),
            Text('Billete por billete. Toca + o escribe cuántos hay.',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(12.5, color: CJ.tinta2)),
          ]),
        ),
        const SizedBox(width: 10),
        Container(
          key: const Key('cierre_base_chip'),
          padding: const EdgeInsets.fromLTRB(6, 5, 14, 5),
          decoration: BoxDecoration(
            color: const Color(0xFFF0FDFA),
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: const Color(0xFF99F6E4)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _fichaIcono('efectivo', lado: 26, fondo: CJ.blanco),
            const SizedBox(width: 8),
            Text(plata(_baseQueda), style: ct(13, w: FontWeight.w800, color: const Color(0xFF0F766E))),
            Text(' se quedan en el cajón', style: ct(12.5, color: const Color(0xFF0F766E))),
          ]),
        ),
        const SizedBox(width: 4),
        IconButton(
          key: const Key('cierre_reiniciar'),
          tooltip: 'Empezar el conteo de nuevo',
          onPressed: _reiniciarConteo,
          icon: const Icon(Icons.refresh_rounded, color: CJ.gris2),
        ),
      ]),
      cuerpo: LayoutBuilder(builder: (_, c) {
        final alto = ((c.maxHeight - 32) / 7 - 1).clamp(28.0, 46.0);
        final conMarca = (c.maxWidth - 15) / 2 >= 320;
        Widget filas(bool billetes) => Column(children: [
              for (final (k, v, b) in _denominaciones)
                if (b == billetes) ...[_filaConteo(k, v, billetes, alto, conMarca), const SizedBox(height: 1)],
            ]);
        return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: Column(children: [cabeza('BILLETES', bil), filas(true)])),
          Container(width: 1, margin: const EdgeInsets.symmetric(horizontal: 7), color: CJ.verdeFondo),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              cabeza('MONEDAS', mon),
              filas(false),
              const SizedBox(height: 6),
              Expanded(
                child: Container(
                  key: const Key('cierre_suma_conteo'),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF8),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: CJ.borde2),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      suma('Billetes', bil),
                      Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text('+', style: ct(16, w: FontWeight.w800, color: CJ.menta))),
                      suma('Monedas', mon),
                      Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text('=', style: ct(16, w: FontWeight.w800, color: CJ.menta))),
                      suma('Entregas', bil + mon, fuerte: true),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
        ]);
      }),
      pie: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: _consejo('contar', 'Separa por valor', 'Montoncitos de 10 billetes: más rápido.',
            const Color(0xFFF0FDFA), const Color(0xFF99F6E4), const Color(0xFF115E59))),
        const SizedBox(width: 10),
        Expanded(child: _consejo('alerta', '¿Billete roto o raro?', 'Cuéntalo igual y anótalo en el paso 2.',
            CJ.ambarClaro, CJ.ambarBorde, CJ.ambar)),
      ]),
    );
  }

  Widget _consejo(String icono, String t, String sub, Color fondo, Color borde, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(12), border: Border.all(color: borde)),
        child: Row(children: [
          _fichaIcono(icono, lado: 36, fondo: CJ.blanco),
          const SizedBox(width: 12),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(13.5, w: FontWeight.w800, color: color)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(12, color: color)),
            ]),
          ),
        ]),
      );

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
    final marca = billete ? _billetito(k) : Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: _monedita());
    return Container(
      height: alto,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(color: activo ? CJ.linea : null, borderRadius: BorderRadius.circular(10)),
      child: Row(children: [
        if (conMarca) ...[marca, const SizedBox(width: 10)],
        SizedBox(
          width: 74,
          child: FittedBox(
            fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
            child: Text(plata(v.toDouble()), style: ct(14.5, w: FontWeight.w800)),
          ),
        ),
        const SizedBox(width: 6),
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
            onChanged: (_) {
              _sumarBilletes();
              _cambiar(() {});
            },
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
                  borderRadius: BorderRadius.circular(9), borderSide: const BorderSide(color: CJ.verde, width: 1.5)),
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
                  style: ct(13.5, w: activo ? FontWeight.w800 : FontWeight.w500, color: activo ? CJ.verde : _apagado)),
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
      (_cEfectivo, 'Efectivo', 'va en el sobre', n['efectivo']!, r.ventas.medioEfectivo),
      (_cTarjeta, 'Tarjeta', 'en los vouchers', n['tarjeta']!, r.ventas.medioTarjeta),
      (_cTransf, 'Transferencia', 'en la cuenta', n['transferencia']!, r.ventas.medioTransferencia),
      if (r.ventas.medioBono > 0) (CJ.ambar2, 'Bono', 'no es plata', n['bono']!, r.ventas.medioBono),
      if (r.ventas.medioOtros > 0) (CJ.gris2, 'A crédito', 'lo debe el cliente', 0, r.ventas.medioOtros),
    ];
  }

  Widget _efectivoTurnoPc(ResumenCierre r) {
    final filas = _cuentaCajon(r, conBase: true);
    return _columnaPc(
      key: const Key('cierre_efectivo_turno'),
      cab: _cabVendido(r),
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _etiquetaPc('EFECTIVO DEL TURNO'),
        const SizedBox(height: 2),
        Expanded(
          child: LayoutBuilder(builder: (_, c) {
            final alto = (c.maxHeight / filas.length).clamp(40.0, 52.0);
            return SingleChildScrollView(
              child: Column(children: [
                for (var i = 0; i < filas.length; i++) _filaCuenta(filas[i], alto: alto, borde: i < filas.length - 1),
              ]),
            );
          }),
        ),
      ]),
      pie: Container(
        key: const Key('cierre_debe_entregar_oculto'),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: CJ.oscuro, borderRadius: BorderRadius.circular(13)),
        child: Row(children: [
          Container(
            width: 38, height: 38,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(11)),
            child: const Icon(Icons.lock_outline_rounded, size: 19, color: CJ.mentaClara),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              _etiquetaPc('CUÁNTO DEBES ENTREGAR', color: CJ.menta),
              Text('Lo ves en «Ver si cuadra»', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: ct(13, w: FontWeight.w600, color: CJ.mentaTexto)),
            ]),
          ),
        ]),
      ),
    );
  }

  // ════════════════════════════════════════════════════════════
  // Paso 2: revisar
  // ════════════════════════════════════════════════════════════

  Widget _revisarPc(ResumenCierre r, double ancho) {
    final angosto = ancho < 1450;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(width: angosto ? 320 : 350, child: _cuadrePc(r)),
      const SizedBox(width: 14),
      Expanded(child: _quePasoPc(r)),
      const SizedBox(width: 14),
      SizedBox(width: angosto ? 300 : 330, child: _reciboPc(r)),
    ]);
  }

  /// Colores del resultado: (fondo1, fondo2, borde, color, oscuro).
  (Color, Color, Color, Color, Color) _coloresResultado(double dif) => dif.abs() < 1
      ? (const Color(0xFFD1FAE5), CJ.mentaClara, CJ.menta, CJ.verde, CJ.oscuro)
      : dif < 0
          ? (CJ.ambarFondo, const Color(0xFFFDE68A), CJ.ambarBorde, CJ.ambar, const Color(0xFF78350F))
          : (CJ.azulFondo, const Color(0xFFBAE6FD), const Color(0xFF7DD3FC), CJ.azul, const Color(0xFF0C4A6E));

  Widget _cuadrePc(ResumenCierre r) {
    final dif = _diferencia(r);
    final cuadra = _cuadra(r);
    final falta = dif < 0;
    final debe = _debeEntregar(r);
    final (g1, g2, borde, color, oscuro) = _coloresResultado(dif);
    final Widget marca = cuadra
        ? const Icon(Icons.check_rounded, size: 26, color: CJ.verde)
        : falta
            ? const IconoCierre('alerta', tam: 28)
            : Text('+', style: ct(22, w: FontWeight.w800, color: CJ.azul));
    final filas = _cuentaCajon(r);
    final contado = _contado ?? 0;

    Widget linea(String t, String v) => SizedBox(
          height: 26,
          child: Row(children: [
            Expanded(child: Text(t, style: ct(13, color: CJ.tinta2))),
            Text(v, style: ct(13.5, w: FontWeight.w800)),
          ]),
        );
    final hubo = r.montoEsperadoCaja <= 0 ? 1.0 : r.montoEsperadoCaja;
    final reparto = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      _etiquetaPc('ASÍ SE REPARTEN LOS ${plata(r.montoEsperadoCaja)}'),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 24,
          child: Row(children: [
            Expanded(
              flex: (_baseQueda / hubo * 1000).round().clamp(120, 900),
              child: Container(
                color: const Color(0xFF14B8A6), alignment: Alignment.center,
                child: FittedBox(child: Text('Base', style: ct(11.5, w: FontWeight.w800, color: CJ.blanco))),
              ),
            ),
            Expanded(
              flex: ((hubo - _baseQueda) / hubo * 1000).round().clamp(100, 880),
              child: Container(
                color: CJ.verde, alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: FittedBox(
                    child: Text('Para entregar ${plata(debe)}', style: ct(11.5, w: FontWeight.w800, color: CJ.blanco))),
              ),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 4),
      Text('↑ quedan ${plata(_baseQueda)} en el cajón', style: ct(11, color: CJ.gris2)),
      const SizedBox(height: 4),
      linea('Debías entregar', plata(debe)),
      linea('Contaste para entregar', plata(contado)),
    ]);

    return _columnaPc(
      cabDeco: BoxDecoration(
        gradient: LinearGradient(colors: [g1, g2], begin: Alignment.topLeft, end: Alignment.bottomRight),
        border: Border(bottom: BorderSide(color: borde)),
      ),
      cab: Row(children: [
        Container(width: 46, height: 46, alignment: Alignment.center,
            decoration: BoxDecoration(color: CJ.blanco, borderRadius: BorderRadius.circular(14)), child: marca),
        const SizedBox(width: 12),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            _etiquetaPc(cuadra ? 'CUADRÓ' : 'NO CUADRÓ', color: color),
            FittedBox(
              fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
              child: Text(cuadra ? 'Cuadra exacto' : falta ? 'Faltan ${plata(-dif)}' : 'Sobran ${plata(dif)}',
                  key: const Key('cierre_resultado'),
                  style: ct(24, w: FontWeight.w800, color: oscuro, ls: -.4, h: 1.15)),
            ),
            Text(cuadra ? 'entregas justo lo que debías' : 'de ${plata(debe)} que debías entregar',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(12, color: oscuro)),
          ]),
        ),
      ]),
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _etiquetaPc('LA CUENTA DEL CAJÓN'),
        Expanded(
          child: LayoutBuilder(builder: (_, c) {
            final alto = (c.maxHeight / filas.length).clamp(36.0, 44.0);
            return SingleChildScrollView(
              child: Column(children: [for (final f in filas) _filaCuenta(f, alto: alto)]),
            );
          }),
        ),
        const SizedBox(height: 8),
        reparto,
      ]),
      pie: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: cuadra ? CJ.verdeFondo : falta ? CJ.ambarClaro : const Color(0xFFF0F9FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borde, width: 1.5),
            ),
            child: Row(children: [
              Expanded(child: Text('Diferencia', style: ct(13.5, w: FontWeight.w800, color: color))),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(cuadra ? '\$0' : '${dif > 0 ? '+ ' : '− '}${plata(dif.abs())}',
                    style: ct(19, w: FontWeight.w800, color: cuadra ? CJ.verde : falta ? CJ.ambar2 : CJ.azul)),
              ),
            ]),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 96,
          child: OutlinedButton(
            key: const Key('cierre_volver_contar'),
            onPressed: () => _irA(1),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              backgroundColor: CJ.blanco,
              side: BorderSide(color: cuadra ? CJ.borde2 : borde, width: 1.5),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const IconoCierre('contar', tam: 22),
              const SizedBox(height: 2),
              Text('Volver a contar', textAlign: TextAlign.center, maxLines: 2,
                  style: ct(11.5, w: FontWeight.w800, color: cuadra ? CJ.tinta : color, h: 1.15)),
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
      return Expanded(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: () => _elegirMotivo(t),
            child: Container(
              height: 54,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: activo ? CJ.verdeFondo : CJ.blanco,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: activo ? CJ.verde : CJ.borde, width: 1.5),
              ),
              child: Row(children: [
                _fichaIcono(icono, lado: 34, fondo: activo ? CJ.blanco : const Color(0xFFF8FDFB)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: ct(13.5, w: FontWeight.w800, color: activo ? const Color(0xFF065F46) : CJ.tinta)),
                    Text(d, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(11.5, color: CJ.gris2)),
                  ]),
                ),
                Container(
                  width: 20, height: 20,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: CJ.blanco,
                    border: Border.all(color: activo ? CJ.verde : _apagado, width: activo ? 6 : 1.5),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
    }

    final Widget estado;
    if (_errorCierre != null) {
      estado = _avisoPc(
          const Icon(Icons.error_outline_rounded, size: 18, color: Color(0xFFBE123C)),
          'La caja NO se cerró: $_errorCierre. Revisa el internet y vuelve a tocar «Cerrar caja».',
          const Color(0xFFFFF1F2), const Color(0xFF9F1239),
          clave: 'cierre_error');
    } else if (!cuadra && nota.isEmpty) {
      estado = _avisoPc(
          _circulo(Text('!', style: ct(11, w: FontWeight.w800, color: CJ.ambar)), lado: 20, fondo: const Color(0xFFFDE68A)),
          'Elige un motivo o escribe qué pasó para poder cerrar.',
          CJ.ambarClaro, CJ.ambar);
    } else {
      estado = _avisoPc(
          _circulo(const Icon(Icons.check_rounded, size: 13, color: CJ.blanco), lado: 20),
          cuadra ? 'Listo para cerrar: el efectivo cuadra.' : 'Listo para cerrar: ya explicaste la diferencia.',
          CJ.linea, const Color(0xFF065F46));
    }

    final campo = TextField(
      key: const Key('cierre_nota'),
      controller: _notaCtrl,
      focusNode: _notaFoco,
      expands: true, maxLines: null, minLines: null,
      textAlignVertical: TextAlignVertical.top,
      style: ct(13.5, h: 1.45),
      decoration: InputDecoration(
        hintText: cuadra
            ? 'Nota opcional. Ej.: un billete roto quedó aparte…'
            : 'Ej.: a un cliente le devolví \$2.000 de más a las 5 p. m.',
        hintStyle: ct(13.5, color: CJ.gris2),
        contentPadding: const EdgeInsets.all(12),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: !cuadra && nota.isEmpty ? CJ.ambarBorde : CJ.borde2, width: 1.5)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: CJ.verde, width: 1.5)),
      ),
    );

    return _columnaPc(
      cab: Row(children: [
        _fichaIcono(cuadra ? 'escribir' : 'nose', lado: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(cuadra ? '¿Quieres dejar una nota?' : '¿Qué pasó con la diferencia?', style: ct(17, w: FontWeight.w800)),
            Text(
                cuadra
                    ? 'Es opcional. Sale en el recibo y en el WhatsApp.'
                    : 'Elige un motivo y cuéntalo en una frase. Sale en el recibo y en el WhatsApp.',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(12.5, color: CJ.tinta2)),
          ]),
        ),
      ]),
      cuerpo: LayoutBuilder(builder: (_, c) {
        final conPistas = !cuadra && c.maxHeight >= 270;
        final conCierres = c.maxHeight >= (cuadra ? 180 : 390);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (!cuadra) ...[
            Row(children: [motivo(_motivosPc[0]), const SizedBox(width: 10), motivo(_motivosPc[1])]),
            const SizedBox(height: 8),
            Row(children: [motivo(_motivosPc[2]), const SizedBox(width: 10), motivo(_motivosPc[3])]),
            const SizedBox(height: 10),
          ],
          Expanded(child: campo),
          if (conPistas) ...[const SizedBox(height: 10), _pistasPc(r, _diferencia(r))],
          if (conCierres) ...[const SizedBox(height: 10), _ultimosCierresPc()],
        ]);
      }),
      pie: Align(alignment: Alignment.center, child: estado),
    );
  }

  /// Tres pistas para encontrar la diferencia, con lo que ya se sabe del turno.
  Widget _pistasPc(ResumenCierre r, double dif) {
    final (_, mon) = _sumasConteo();
    final nEf = _cuentaVentas(r)['efectivo']!;
    final g = r.gastos;
    Widget pista(String icono, String t, String d, Color fondo, Color borde, Color color) => Expanded(
          child: Container(
            height: 84,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(13), border: Border.all(color: borde)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                IconoCierre(icono, tam: 22),
                const SizedBox(width: 8),
                Expanded(child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: ct(13.5, w: FontWeight.w800, color: color))),
              ]),
              const SizedBox(height: 4),
              Text(d, maxLines: 2, overflow: TextOverflow.ellipsis, style: ct(12, color: CJ.tinta2, h: 1.35)),
            ]),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      _etiquetaPc('PISTAS PARA ENCONTRAR LOS ${plata(dif.abs())}'),
      const SizedBox(height: 6),
      Row(children: [
        pista('cambio', 'Los vueltos',
            '$nEf venta${nEf == 1 ? '' : 's'} en efectivo. ¿Diste bien el vuelto de las más grandes?',
            const Color(0xFFF0FDFA), const Color(0xFF99F6E4), const Color(0xFF115E59)),
        const SizedBox(width: 10),
        pista('@gastos', 'Gastos anotados',
            g.cantidad > 0
                ? '${g.cantidad} gasto${g.cantidad == 1 ? '' : 's'} por ${plata(g.efectivo)}. ¿Falta anotar alguno?'
                : 'No anotaste gastos. ¿Pagaste algo con plata del cajón?',
            const Color(0xFFFFF7ED), const Color(0xFFFED7AA), const Color(0xFF9A3412)),
        const SizedBox(width: 10),
        pista('moneda', 'Monedas',
            mon > 0
                ? 'Contaste ${plata(mon.toDouble())}. Si hay monedas en otra caja o bolsa, súmalas.'
                : 'No contaste monedas. ¿Quedaron en otra caja o bolsa?',
            CJ.ambarClaro, CJ.ambarBorde, CJ.ambar),
      ]),
    ]);
  }

  Widget _ultimosCierresPc() {
    List<SesionHistorial> cierres = const [];
    try {
      cierres = context.read<CajaProvider>().misCierres.take(4).toList();
    } catch (_) {}
    if (cierres.isEmpty) return const SizedBox.shrink();
    return Container(
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
          color: _pieFondo, borderRadius: BorderRadius.circular(13), border: Border.all(color: _lineaSuave)),
      child: Row(children: [
        const Icon(Icons.history_rounded, size: 20, color: CJ.verde),
        const SizedBox(width: 8),
        SizedBox(
            width: 64,
            child: Text('Tus últimos cierres', maxLines: 2, style: ct(12, w: FontWeight.w700, color: CJ.tinta2, h: 1.2))),
        for (final s in cierres) ...[
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration:
                  BoxDecoration(color: CJ.blanco, borderRadius: BorderRadius.circular(10), border: Border.all(color: CJ.borde)),
              child: Builder(builder: (_) {
                final f = fechaDe(s.fechaCierre.isNotEmpty ? s.fechaCierre : s.fechaApertura);
                final (estado, _, color) = estadoCierre(s.diferencia);
                return Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(f == null ? '—' : cuandoCerro(f), maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: ct(12, w: FontWeight.w800)),
                  Text(estado, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: ct(11.5, w: FontWeight.w700, color: color)),
                ]);
              }),
            ),
          ),
        ],
      ]),
    );
  }

  Widget _avisoPc(Widget marca, String texto, Color fondo, Color color, {String? clave}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          marca,
          const SizedBox(width: 10),
          Expanded(
            child: Text(texto, key: clave == null ? null : Key(clave), maxLines: 2, overflow: TextOverflow.ellipsis,
                style: ct(13, w: FontWeight.w700, color: color)),
          ),
        ]),
      );

  /// El recibo tal como lo arma la impresora (mismos bytes).
  Widget _reciboPc(ResumenCierre r) {
    final clave = '$_contado|$_baseQueda|${_notaCtrl.text.trim()}|${_resumenCuentas.length}|${_separadosDia.length}';
    if (clave != _ticketClave) {
      _ticketClave = clave;
      _ticketFut = _armarTicket(r);
    }
    final papel = context.read<ConfigProvider>().tipoPapel == '58mm' ? '58 mm' : '80 mm';
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: _cajaPc(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          height: _hCab,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _lineaSuave))),
          child: Row(children: [
            _fichaIcono('imprimir', lado: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Así sale en la impresora', style: ct(15, w: FontWeight.w800)),
                Text('Recibo de $papel · también le llega por WhatsApp', maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: ct(12, color: CJ.gris2)),
              ]),
            ),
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
                          child: VistaTicket(bytes: s.data!, ancho: ancho, puntos: papel == '58 mm' ? 384 : 576),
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

  Widget _listoPc(ResumenCierre r, double ancho) {
    final angosto = ancho < 1450;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(width: angosto ? 280 : 300, child: _sobrePc()),
      const SizedBox(width: 14),
      Expanded(child: _antesDeIrtePc(r)),
      const SizedBox(width: 14),
      SizedBox(width: angosto ? 300 : 330, child: _dondePc(r)),
    ]);
  }

  double get _entregado => (_p4MontoFinal ?? 0) - _p4Base;

  Widget _sobrePc() {
    final (_, mon) = _sumasConteo();
    final (_, nm) = _cuantosConteo();
    final filas = [
      for (final (k, v, b) in _denominaciones)
        if (b && (int.tryParse(_billetes[k]!.text) ?? 0) > 0) (k, v, int.parse(_billetes[k]!.text)),
    ];
    Widget fila(Widget marca, String t, String n, String v) => Container(
          height: 38,
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: CJ.linea))),
          child: Row(children: [
            SizedBox(width: 40, child: Center(child: marca)),
            const SizedBox(width: 8),
            Expanded(child: Text(t, style: ct(13.5, w: FontWeight.w700))),
            SizedBox(width: 38, child: Text(n, textAlign: TextAlign.right, style: ct(13, color: CJ.tinta2))),
            SizedBox(width: 96, child: Text(v, textAlign: TextAlign.right, style: ct(13.5, w: FontWeight.w800))),
          ]),
        );
    return _columnaPc(
      cabDeco: _cabOscura,
      cab: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
        _etiquetaPc('EFECTIVO A ENTREGAR', color: CJ.mentaClara),
        FittedBox(
          fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
          child: Text(plata(_entregado), key: const Key('cierre_entregar'),
              style: ct(30, w: FontWeight.w800, color: CJ.blanco, ls: -.6, h: 1.15)),
        ),
        Text('Es lo que contaste. No restes nada.', style: ct(11.5, color: CJ.mentaClara)),
      ]),
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _etiquetaPc('ARMA EL SOBRE ASÍ'),
        const SizedBox(height: 2),
        Expanded(
          child: filas.isEmpty && nm == 0
              ? Center(
                  child: Text(
                      'Escribiste el total sin contar billete por billete. Entrega los ${plata(_entregado)} en el sobre.',
                      textAlign: TextAlign.center, style: ct(13, color: CJ.tinta2, h: 1.5)),
                )
              : SingleChildScrollView(
                  child: Column(children: [
                    for (final (k, v, n) in filas)
                      fila(_billetito(k, ancho: 32), plata(v.toDouble()), '× $n', plata((v * n).toDouble())),
                    if (nm > 0) fila(_monedita(lado: 20), 'Monedas', '× $nm', plata(mon.toDouble())),
                  ]),
                ),
        ),
      ]),
      pie: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDFA),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF5EEAD4), width: 1.5),
        ),
        child: Row(children: [
          _fichaIcono('efectivo', lado: 40, fondo: CJ.blanco),
          const SizedBox(width: 12),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              _etiquetaPc('QUEDA EN EL CAJÓN', color: const Color(0xFF0F766E)),
              Text(plata(_p4Base), key: const Key('cierre_queda'),
                  style: ct(20, w: FontWeight.w800, color: const Color(0xFF115E59), h: 1.2)),
              Text('para el siguiente turno', style: ct(11.5, color: const Color(0xFF115E59))),
            ]),
          ),
        ]),
      ),
    );
  }

  void _verFormato(ResumenCierre r) {
    final tam = MediaQuery.sizeOf(context);
    showDialog<void>(
      context: context,
      builder: (dc) => Dialog(
        backgroundColor: CJ.blanco,
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: SizedBox(
          width: (tam.width - 48).clamp(300.0, 1200.0),
          height: (tam.height - 48).clamp(300.0, 820.0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: _registroPc(r)),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Align(
                alignment: Alignment.centerRight,
                child: BotonBorde('Cerrar', key: const Key('cierre_formato_cerrar'), onTap: () => Navigator.pop(dc)),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _antesDeIrtePc(ResumenCierre r) {
    final total = _p4MontoFinal ?? 0;
    final dif = total - r.montoEsperadoCaja;
    final cuadro = dif.abs() < 1;
    final debe = r.montoEsperadoCaja - _p4Base;
    final ap = fechaDe(r.fechaApertura);
    final sub = [
      'Turno #${r.sesionId}',
      if (ap != null) '${horaCorta(ap)} a ${horaCorta(DateTime.now())}',
      '3 cosas y terminaste.',
    ].join(' · ');

    Widget tarea(int n, String icono, String t, String s, Widget accion, {bool primera = false}) => Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: primera ? const Color(0xFFF0FDF8) : CJ.blanco,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: primera ? const Color(0xFF10B981) : CJ.borde2, width: 1.5),
          ),
          child: Row(children: [
            Container(
              width: 30, height: 30, alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: CJ.blanco, shape: BoxShape.circle,
                  border: Border.all(color: primera ? const Color(0xFF10B981) : CJ.borde2, width: 2)),
              child: Text('$n', style: ct(14, w: FontWeight.w800, color: CJ.oscuro)),
            ),
            const SizedBox(width: 12),
            _fichaIcono(icono, lado: 40, fondo: CJ.blanco),
            const SizedBox(width: 12),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(15, w: FontWeight.w800)),
                Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(12.5, color: CJ.tinta2)),
              ]),
            ),
            const SizedBox(width: 10),
            accion,
          ]),
        );
    Widget pastilla(String t, {VoidCallback? onTap, Key? key}) => Material(
          color: Colors.transparent,
          child: InkWell(
            key: key,
            borderRadius: BorderRadius.circular(99),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: onTap == null ? CJ.blanco : CJ.verde,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: onTap == null ? CJ.borde2 : CJ.verde),
              ),
              child: Text(t, style: ct(12, w: FontWeight.w800, color: onTap == null ? CJ.verde : CJ.blanco)),
            ),
          ),
        );

    final (_, _, borde, colorR, oscuroR) = _coloresResultado(dif);
    final estadoT = cuadro ? 'Cuadró' : dif < 0 ? 'Faltó' : 'Sobró';
    final cuadre = SizedBox(
      height: 62,
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: _datoPc('Debías entregar', plata(debe), fondo: _pieFondo, borde: _lineaSuave)),
        const SizedBox(width: 10),
        Expanded(child: _datoPc('Entregas', plata(_entregado), fondo: _pieFondo, borde: _lineaSuave)),
        const SizedBox(width: 10),
        Expanded(
          child: _datoPc(estadoT, cuadro ? '\$0' : '${dif < 0 ? '−' : '+'} ${plata(dif.abs())}',
              color: cuadro ? CJ.verde : oscuroR,
              colorT: colorR,
              fondo: cuadro ? CJ.verdeFondo : dif < 0 ? CJ.ambarClaro : const Color(0xFFF0F9FF),
              borde: borde),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 2,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: _p4Obs.isEmpty ? _pieFondo : CJ.ambarClaro,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _p4Obs.isEmpty ? _lineaSuave : CJ.ambarBorde),
            ),
            child: Row(children: [
              _fichaIcono(_p4Obs.isEmpty ? 'escribir' : 'cambio', lado: 32, fondo: CJ.blanco),
              const SizedBox(width: 10),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_p4Obs.isEmpty ? 'Nota' : 'Motivo que escribiste',
                      style: ct(11.5, color: _p4Obs.isEmpty ? CJ.tinta2 : CJ.ambar)),
                  Text(_p4Obs.isEmpty ? 'Sin nota' : _p4Obs, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: ct(13, w: FontWeight.w700, color: _p4Obs.isEmpty ? CJ.gris2 : const Color(0xFF78350F))),
                ]),
              ),
            ]),
          ),
        ),
      ]),
    );

    Widget estado(String icono, String t, String s) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration:
                BoxDecoration(color: CJ.blanco, borderRadius: BorderRadius.circular(12), border: Border.all(color: CJ.borde)),
            child: Row(children: [
              _fichaIcono(icono, lado: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(13, w: FontWeight.w800)),
                  Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(11.5, color: CJ.gris2)),
                ]),
              ),
              const SizedBox(width: 6),
              const ChipCaja('Al tocar Listo', fondo: CJ.mentaTexto, color: Color(0xFF065F46)),
            ]),
          ),
        );

    return _columnaPc(
      cab: Row(children: [
        _circulo(const Icon(Icons.check_rounded, size: 26, color: CJ.oscuro), lado: 44, fondo: CJ.menta),
        const SizedBox(width: 12),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Caja cerrada · antes de irte', key: const Key('cierre_hecho'), style: ct(18, w: FontWeight.w800)),
            Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(12.5, color: CJ.tinta2)),
          ]),
        ),
      ]),
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(children: [
              tarea(1, 'efectivo', 'Entrega los ${plata(_entregado)} al administrador',
                  'En el sobre, armado como dice a la izquierda.', pastilla('Ahora'), primera: true),
              const SizedBox(height: 9),
              tarea(2, '@caja', 'Cierra el cajón con la base adentro',
                  'Los ${plata(_p4Base)} se quedan: el siguiente turno abre con ellos.', pastilla('Ahora')),
              const SizedBox(height: 9),
              tarea(3, 'escribir', 'Copia el registro del día al papel', 'Las filas en amarillo son las que tienen números.',
                  pastilla('Ver formato', key: const Key('cierre_ver_formato'), onTap: () => _verFormato(r))),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        cuadre,
      ]),
      pie: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_p4TipoPapel != 'pdf') ...[
          estado('imprimir', 'Recibo por la impresora', 'Con la base y lo entregado'),
          const SizedBox(width: 10),
        ],
        estado('mensaje', 'WhatsApp al administrador', 'Le llega el cierre completo'),
      ]),
    );
  }

  Widget _dondePc(ResumenCierre r) {
    final medios = _mediosPc(r);
    final total = r.ventas.total <= 0 ? 1.0 : r.ventas.total;
    final abonos = r.abonos.efectivo + r.abonos.ingresosSepEfectivo;
    final ap = fechaDe(r.fechaApertura);
    final n = r.ventas.numTransacciones;
    Widget medio(String icono, Color color, String t, String s, String v, double pct) => Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: CJ.linea))),
          child: Column(children: [
            Row(children: [
              _fichaIcono(icono, lado: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(13, w: FontWeight.w700)),
                  Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(11.5, color: CJ.gris2)),
                ]),
              ),
              Text(v, style: ct(13.5, w: FontWeight.w800)),
            ]),
            Padding(
              padding: const EdgeInsets.only(left: 40, top: 4),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: LinearProgressIndicator(
                    value: pct.clamp(0.0, 1.0), minHeight: 5, backgroundColor: const Color(0xFFEEF5F1), color: color),
              ),
            ),
          ]),
        );
    const iconos = {'Efectivo': 'efectivo', 'Tarjeta': 'tarjeta', 'Transferencia': 'transferencia', 'Bono': 'recibo', 'A crédito': 'recibo'};
    return _columnaPc(
      cab: _cabVendido(r),
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _etiquetaPc('DÓNDE ESTÁ CADA PESO'),
        Expanded(
          child: SingleChildScrollView(
            child: Column(children: [
              for (final (color, nombre, donde, c, valor) in medios)
                medio(iconos[nombre]!, color, nombre, c > 0 ? '${_cant(c)} · $donde' : donde, plata(valor), valor / total),
              if (abonos > 0)
                medio('@sep_abono', const Color(0xFF14B8A6), 'Abonos de separados', 'en efectivo · en el sobre',
                    plata(abonos), abonos / total),
              if (r.gastos.efectivo > 0)
                medio('@gastos', _cResta, '− Gastos del cajón', 'salieron del cajón', '− ${plata(r.gastos.efectivo)}',
                    r.gastos.efectivo / total),
            ]),
          ),
        ),
      ]),
      pie: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: _datoPc('Duró', ap == null ? '—' : duracion(DateTime.now().difference(ap)))),
        const SizedBox(width: 10),
        Expanded(child: _datoPc('Venta promedio', n == 0 ? '—' : plata(r.ventas.total / n))),
      ]),
    );
  }

  Widget _registroPc(ResumenCierre r) {
    final data = construirRegistroDiario(
      sesionDesdeResumen(r, montoFinal: _p4MontoFinal ?? 0, cuentasResumen: _resumenCuentas, baseQueda: _p4Base),
      observaciones: _p4Obs,
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(color: CJ.blanco),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: CJ.verdeFondo))),
          child: Row(children: [
            _fichaIcono('escribir', lado: 36, fondo: CJ.ambarFondo),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Copia el registro del día al papel', style: ct(15, w: FontWeight.w800)),
                const SizedBox(height: 2),
                Text.rich(TextSpan(children: [
                  const TextSpan(text: 'Las filas en '),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                          color: RegistroMovimientoDiario.amarillo, borderRadius: BorderRadius.circular(3)),
                      child: Text('amarillo', style: ct(12, w: FontWeight.w700)),
                    ),
                  ),
                  const TextSpan(text: ' son las que tienen números. Las demás van vacías.'),
                ]), style: ct(12.5, color: CJ.gris2)),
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
              child: Material(elevation: 4, child: RegistroMovimientoDiario(data: data, resaltar: true, conFirmas: false)),
            ),
          ),
        ),
      ]),
    );
  }
}
