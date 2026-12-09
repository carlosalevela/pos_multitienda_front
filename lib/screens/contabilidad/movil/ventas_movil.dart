// Contabilidad › Ventas en el celular: la lista del día y el detalle de cada
// venta. Solo dibuja; los datos y las acciones llegan de VentasMovilScreen.
//
// Reglas:
//   • Una venta sale en cada medio de pago que usó (una mixta efectivo +
//     transferencia aparece al filtrar por efectivo y por transferencia).
//   • La compra de un bono no es venta de productos: se ve aparte, marcada
//     "BONO VENDIDO", y no suma a "Productos".
//   • Solo se puede anular una venta completada cuya caja sigue abierta.

import 'package:flutter/material.dart';

import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show CM, cf;

enum FiltroVenta { todas, efectivo, tarjeta, transferencia, conBono, anuladas }

String nombreFiltro(FiltroVenta f) => switch (f) {
      FiltroVenta.todas => 'Todas',
      FiltroVenta.efectivo => 'Efectivo',
      FiltroVenta.tarjeta => 'Tarjeta',
      FiltroVenta.transferencia => 'Transf.',
      FiltroVenta.conBono => 'Con bono',
      FiltroVenta.anuladas => 'Anuladas',
    };

double _n(dynamic v) => v is num ? v.toDouble() : double.tryParse('${v ?? 0}') ?? 0.0;

/// Una parte del pago: medio (efectivo, tarjeta, transferencia, bono,
/// credito, cambio), monto y detalle (cuenta o código del bono).
class PartePago {
  final String medio;
  final double monto;
  final String? detalle;
  const PartePago(this.medio, this.monto, [this.detalle]);
}

String _corto(String? nombre) {
  if (nombre == null || nombre.trim().isEmpty) return '';
  final ps = nombre.trim().split(RegExp(r'\s+'));
  return ps.length == 1 ? ps.first : '${ps.first} ${ps[1][0]}.';
}

/// Cómo se pagó la venta, parte por parte.
List<PartePago> partesPago(Map<String, dynamic> v) {
  final cuenta = _corto(v['cuenta_destino_nombre'] as String?);
  final bono = v['bono_info'] as Map?;
  final pagos = (v['pagos'] as List? ?? const []).cast<Map>();
  String norm(String m) => switch (m) {
        'devolucion' || 'nota_credito' => 'cambio',
        _ => m,
      };
  String? det(String m) => switch (m) {
        'transferencia' || 'tarjeta' => cuenta.isEmpty ? null : cuenta,
        'bono' => bono?['codigo'] as String?,
        _ => null,
      };
  if (pagos.isNotEmpty) {
    return [for (final p in pagos) PartePago(norm('${p['metodo']}'), _n(p['monto']), det(norm('${p['metodo']}')))];
  }
  final m = '${v['metodo_pago'] ?? 'efectivo'}';
  final total = _n(v['total']);
  final medio = m == 'mixto' ? 'efectivo' : m.startsWith('bono_') ? m.substring(5) : m;
  return [PartePago(medio, total, det(medio))];
}

bool esBonoVendido(Map<String, dynamic> v) => v['bono_vendido'] != null;
bool esAnulada(Map<String, dynamic> v) => v['estado'] == 'anulada';

bool cumpleFiltro(Map<String, dynamic> v, FiltroVenta f) {
  if (f == FiltroVenta.anuladas) return esAnulada(v);
  if (f == FiltroVenta.todas) return true;
  final medios = partesPago(v).map((p) => p.medio).toSet();
  return switch (f) {
    FiltroVenta.efectivo => medios.contains('efectivo'),
    FiltroVenta.tarjeta => medios.contains('tarjeta'),
    FiltroVenta.transferencia => medios.contains('transferencia'),
    FiltroVenta.conBono => medios.contains('bono'),
    _ => true,
  };
}

bool cumpleBusqueda(Map<String, dynamic> v, String q) {
  final t = q.trim().toLowerCase();
  if (t.isEmpty) return true;
  final campos = [v['numero_factura'], v['cliente_nombre'], v['empleado_nombre'],
    (v['bono_vendido'] as Map?)?['codigo'], (v['bono_info'] as Map?)?['codigo']];
  return campos.any((c) => '${c ?? ''}'.toLowerCase().contains(t));
}

/// "Anillo rodio ×3, Aretes plata"
String productosDe(Map<String, dynamic> v) {
  final ds = (v['detalles'] as List? ?? const []).cast<Map>();
  String nombre(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1).toLowerCase();
  return ds.map((d) {
    final c = _n(d['cantidad']);
    final n = nombre('${d['producto_nombre'] ?? ''}');
    return c == 1 ? n : '$n ×${c == c.roundToDouble() ? c.toInt() : c}';
  }).join(', ');
}

DateTime? fechaVenta(Map<String, dynamic> v) => DateTime.tryParse('${v['created_at']}')?.toLocal();

String horaCorta(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'a. m.' : 'p. m.'}';
}

/// Por qué no se puede anular, o null si se puede.
String? motivoNoAnular(Map<String, dynamic> v, {required bool puedeAnular}) {
  if (esAnulada(v)) return 'Esta venta ya está anulada.';
  if (!puedeAnular) return 'Solo un administrador puede anular ventas.';
  if (v['sesion_estado'] == 'cerrada') return 'No se puede anular: la caja de ese turno ya se cerró.';
  return null;
}

class ResumenVentasDia {
  final double productos, bonos;
  final int nProductos, nBonos, anuladas;
  const ResumenVentasDia(this.productos, this.nProductos, this.bonos, this.nBonos, this.anuladas);
  factory ResumenVentasDia.de(List<Map<String, dynamic>> vs) {
    var p = 0.0, b = 0.0;
    var np = 0, nb = 0, an = 0;
    for (final v in vs) {
      if (esAnulada(v)) { an++; continue; }
      if (esBonoVendido(v)) { b += _n(v['total']); nb++; } else { p += _n(v['total']); np++; }
    }
    return ResumenVentasDia(p, np, b, nb, an);
  }
}

// ── Vista ─────────────────────────────────────────────────────

class VentasMovil extends StatelessWidget {
  final List<Map<String, dynamic>> ventas;
  final bool cargando, error;
  final FiltroVenta filtro;
  final String busqueda;
  final ValueChanged<FiltroVenta> onFiltro;
  final ValueChanged<String> onBuscar;
  final ValueChanged<Map<String, dynamic>> onAbrir;
  final VoidCallback onReintentar;

  const VentasMovil({super.key, required this.ventas, required this.cargando, required this.error,
      required this.filtro, required this.busqueda, required this.onFiltro, required this.onBuscar,
      required this.onAbrir, required this.onReintentar});

  @override
  Widget build(BuildContext context) {
    if (cargando && ventas.isEmpty) return const Center(child: CircularProgressIndicator(color: CM.verde));
    if (error && ventas.isEmpty) {
      return _estado(Icons.cloud_off_rounded, 'No se pudo cargar', 'Revisa la conexión e intenta de nuevo.',
          boton: true);
    }
    final r = ResumenVentasDia.de(ventas);
    final cuenta = {for (final f in FiltroVenta.values) f: ventas.where((v) => cumpleFiltro(v, f)).length};
    final lista = ventas.where((v) => cumpleFiltro(v, filtro) && cumpleBusqueda(v, busqueda)).toList()
      ..sort((a, b) => (fechaVenta(b) ?? DateTime(0)).compareTo(fechaVenta(a) ?? DateTime(0)));

    final hijos = <Widget>[
      Row(children: [
        Expanded(child: _kpi('Productos', pesosCO(r.productos),
            '${r.nProductos} venta${r.nProductos == 1 ? '' : 's'} · ${r.anuladas} anulada${r.anuladas == 1 ? '' : 's'}')),
        const SizedBox(width: 8),
        Expanded(child: _kpi('Bonos vendidos', pesosCO(r.bonos), '${r.nBonos} bono${r.nBonos == 1 ? '' : 's'}',
            bono: true)),
      ]),
      _buscador(),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final f in FiltroVenta.values)
            if (f != FiltroVenta.anuladas || cuenta[f]! > 0)
              Padding(padding: const EdgeInsets.only(right: 6), child: _chip(f, cuenta[f]!)),
        ]),
      ),
    ];
    if (ventas.isEmpty) {
      hijos.add(_estado(Icons.receipt_long_outlined, 'Sin ventas este día', 'Escoge otro día con las flechas.'));
    } else if (lista.isEmpty) {
      hijos.add(_estado(Icons.filter_alt_off_outlined, 'Nada con ese filtro', 'Prueba con otro filtro o búsqueda.'));
    } else {
      int? hora;
      for (final v in lista) {
        final f = fechaVenta(v);
        if (f != null && f.hour != hora) {
          hora = f.hour;
          final h = f.hour % 12 == 0 ? 12 : f.hour % 12;
          hijos.add(Padding(
            padding: const EdgeInsets.only(left: 2, top: 2),
            child: Text('$h ${f.hour < 12 ? 'A. M.' : 'P. M.'}',
                style: cf(size: 10.5, w: FontWeight.w800, color: CM.verdeOs, ls: .6)),
          ));
        }
        hijos.add(TarjetaVenta(venta: v, onTap: () => onAbrir(v)));
      }
    }
    hijos.add(const SizedBox(height: 16));
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      itemCount: hijos.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, i) => hijos[i],
    );
  }

  Widget _kpi(String t, String v, String s, {bool bono = false}) => Container(
        padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
        decoration: BoxDecoration(
          color: bono ? const Color(0xFFFFFBEB) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: bono ? const Color(0xFFFDE68A) : CM.borde, width: 1.5),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t, style: cf(size: 10.5, w: FontWeight.w700, color: CM.gris)),
          const SizedBox(height: 2),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
              child: Text(v, style: cf(size: 16, w: FontWeight.w800))),
          Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 10.5, color: CM.gris2)),
        ]),
      );

  Widget _buscador() => Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12),
            border: Border.all(color: CM.borde, width: 1.5)),
        child: Row(children: [
          const Icon(Icons.search_rounded, size: 18, color: CM.gris2),
          const SizedBox(width: 8),
          Expanded(child: TextFormField(
            initialValue: busqueda,
            onChanged: onBuscar,
            style: cf(size: 13),
            decoration: InputDecoration(
              isDense: true, border: InputBorder.none,
              hintText: 'Buscar factura, cliente o bono',
              hintStyle: cf(size: 13, color: const Color(0xFF94A3B8)),
            ),
          )),
        ]),
      );

  Widget _chip(FiltroVenta f, int n) {
    final on = f == filtro;
    return Semantics(
      button: true, selected: on,
      child: InkWell(
        onTap: () => onFiltro(f),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: on ? CM.verde : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: on ? CM.verde : CM.borde, width: 1.3),
          ),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: nombreFiltro(f), style: cf(size: 11.5, w: FontWeight.w700,
                color: on ? Colors.white : (f == FiltroVenta.anuladas ? CM.rojo : const Color(0xFF334155)))),
            TextSpan(text: '  $n', style: cf(size: 11, w: FontWeight.w600,
                color: on ? const Color(0xD9FFFFFF) : CM.gris2)),
          ])),
        ),
      ),
    );
  }

  Widget _estado(IconData i, String t, String s, {bool boton = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 38, color: CM.borde2),
          const SizedBox(height: 10),
          Text(t, style: cf(size: 15, w: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(s, textAlign: TextAlign.center, style: cf(size: 12.5, color: CM.gris)),
          if (boton) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onReintentar,
              style: FilledButton.styleFrom(backgroundColor: CM.verde),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text('Reintentar', style: cf(size: 13, w: FontWeight.w700, color: Colors.white)),
            ),
          ],
        ]),
      );
}

// ── Tarjeta de una venta ──────────────────────────────────────

const _estiloMedio = {
  'efectivo': (Color(0xFFD1FAE5), Color(0xFF065F46), 'Efectivo'),
  'tarjeta': (Color(0xFFE0E7FF), Color(0xFF3730A3), 'Tarjeta'),
  'transferencia': (Color(0xFFE0F2FE), Color(0xFF075985), 'Transf.'),
  'bono': (Color(0xFFFEF3C7), Color(0xFF92400E), 'Bono'),
  'credito': (Color(0xFFFFE4E6), Color(0xFF9F1239), 'Crédito'),
  'cambio': (Color(0xFFF1F5F9), Color(0xFF334155), 'Cambio'),
};

String nombreMedio(String m) => _estiloMedio[m]?.$3 ?? m;

Widget etiquetaPago(PartePago p, {bool conMonto = true}) {
  final e = _estiloMedio[p.medio] ?? (const Color(0xFFF1F5F9), CM.gris, p.medio);
  final txt = [e.$3, if (p.detalle != null) p.detalle!, if (conMonto) pesosCO(p.monto)].join(' ');
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(color: e.$1, borderRadius: BorderRadius.circular(7)),
    child: Text(txt, style: cf(size: 10.5, w: FontWeight.w700, color: e.$2)),
  );
}

class TarjetaVenta extends StatelessWidget {
  final Map<String, dynamic> venta;
  final VoidCallback onTap;
  const TarjetaVenta({super.key, required this.venta, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final v = venta;
    final bono = esBonoVendido(v);
    final anulada = esAnulada(v);
    final partes = partesPago(v);
    final f = fechaVenta(v);
    final codigoBono = (v['bono_vendido'] as Map?)?['codigo'];
    final bonoUsado = v['bono_info'] as Map?;
    final prods = productosDe(v);
    return Semantics(
      button: true,
      label: '${v['numero_factura']}, ${pesosCO(_n(v['total']))}${bono ? ', bono vendido' : ''}${anulada ? ', anulada' : ''}',
      child: Material(
        color: anulada ? const Color(0xFFF8FAFC) : bono ? const Color(0xFFFFFDF5) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: bono ? const Color(0xFFFDE68A) : CM.borde, width: 1.5),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // En teléfonos angostos la factura y la etiqueta se encogen; el
              // total siempre se ve completo.
              Row(children: [
                Flexible(child: Text('${v['numero_factura'] ?? '#${v['id']}'}', maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: cf(size: 12.5, w: FontWeight.w800, color: anulada ? CM.gris2 : CM.tinta))),
                const SizedBox(width: 8),
                if (bono) Flexible(child: _tag('BONO VENDIDO', const Color(0xFFFEF3C7), const Color(0xFF92400E)))
                else if (anulada) Flexible(child: _tag('ANULADA', const Color(0xFFFFE4E6), CM.rojo))
                else if (f != null) Flexible(child: Text(horaCorta(f), maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: cf(size: 11, color: CM.gris2))),
                const Spacer(),
                const SizedBox(width: 6),
                Text(pesosCO(_n(v['total'])), style: cf(size: 14, w: FontWeight.w800,
                    color: anulada ? CM.gris2 : CM.tinta).copyWith(
                    decoration: anulada ? TextDecoration.lineThrough : null)),
              ]),
              const SizedBox(height: 4),
              Text(
                bono
                    ? 'Bono $codigoBono${f != null ? ' · ${horaCorta(f)}' : ''}'
                    : prods.isEmpty ? 'Sin productos' : prods,
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: cf(size: 12, color: const Color(0xFF334155)),
              ),
              const SizedBox(height: 6),
              Wrap(spacing: 5, runSpacing: 4, children: [
                for (final p in partes)
                  p.medio == 'bono' && bonoUsado != null && partes.length == 1
                      ? etiquetaPago(PartePago('bono', p.monto,
                          '${bonoUsado['codigo']} · le quedan ${pesosCO(_n(bonoUsado['saldo_despues']))}'),
                          conMonto: false)
                      : etiquetaPago(p, conMonto: partes.length > 1),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  static Widget _tag(String t, Color fondo, Color tinta) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(6)),
        child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: cf(size: 9.5, w: FontWeight.w800, color: tinta, ls: .3)),
      );
}

// ── Detalle (hoja) ────────────────────────────────────────────

class DetalleVentaMovil extends StatelessWidget {
  final Map<String, dynamic> venta;
  final bool puedeAnular, anulando;
  final VoidCallback? onAnular;
  const DetalleVentaMovil({super.key, required this.venta, required this.puedeAnular,
      this.anulando = false, this.onAnular});

  static const _dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
  static const _meses = ['', 'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

  @override
  Widget build(BuildContext context) {
    final v = venta;
    final f = fechaVenta(v);
    final bono = esBonoVendido(v);
    final bonoUsado = v['bono_info'] as Map?;
    final partes = partesPago(v);
    final ds = (v['detalles'] as List? ?? const []).cast<Map>();
    final motivo = motivoNoAnular(v, puedeAnular: puedeAnular);
    final estado = esAnulada(v) ? 'Anulada' : 'Completada';
    Widget lbl(String t) => Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Text(t.toUpperCase(), style: cf(size: 10.5, w: FontWeight.w800, color: CM.verdeOs, ls: .8)),
        );
    Widget kv(String k, String val, {Color? c}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(k, style: cf(size: 12.5, color: CM.gris))),
            Flexible(child: Text(val, textAlign: TextAlign.right,
                style: cf(size: 12.5, w: FontWeight.w700, color: c ?? CM.tinta))),
          ]),
        );
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: Text('${v['numero_factura'] ?? '#${v['id']}'}', style: cf(size: 17, w: FontWeight.w800))),
        Text(pesosCO(_n(v['total'])), style: cf(size: 20, w: FontWeight.w800)),
      ]),
      Text(
        [
          if (f != null) '${_dias[f.weekday - 1][0].toUpperCase()}${_dias[f.weekday - 1].substring(1)} ${f.day} ${_meses[f.month]} · ${horaCorta(f)}',
          estado,
        ].join(' · '),
        style: cf(size: 12, color: esAnulada(v) ? CM.rojo : CM.gris2),
      ),
      if (bono) ...[
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFFDE68A))),
          child: Text('Compra del bono ${(v['bono_vendido'] as Map)['codigo']}: entró la plata, '
              'pero no es venta de productos hasta que se gaste.',
              style: cf(size: 12, color: const Color(0xFF78350F), h: 1.35)),
        ),
      ],
      if (ds.isNotEmpty) ...[
        lbl('Productos'),
        for (final d in ds)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Container(
                width: 26, height: 26, alignment: Alignment.center,
                decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(8)),
                child: Text('${_n(d['cantidad']) == _n(d['cantidad']).roundToDouble() ? _n(d['cantidad']).toInt() : _n(d['cantidad'])}',
                    style: cf(size: 11, w: FontWeight.w800, color: CM.verdeOs)),
              ),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${d['producto_nombre'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: cf(size: 12.5, w: FontWeight.w700)),
                Text('${_n(d['cantidad']) == _n(d['cantidad']).roundToDouble() ? _n(d['cantidad']).toInt() : _n(d['cantidad'])} × ${pesosCO(_n(d['precio_unitario']))}',
                    style: cf(size: 11, color: CM.gris2)),
                if (d['mayoreo_manual'] == true)
                  Text('Por mayor a mano (no llegó al mínimo)',
                      style: cf(size: 11, w: FontWeight.w700, color: const Color(0xFF92400E))),
              ])),
              Text(pesosCO(_n(d['subtotal'])), style: cf(size: 12.5, w: FontWeight.w800)),
            ]),
          ),
        if (_n(v['descuento_total']) > 0) kv('Descuento', '−${pesosCO(_n(v['descuento_total']))}', c: CM.rojo),
      ],
      lbl('Cómo pagó'),
      for (final p in partes) ...[
        kv([nombreMedio(p.medio) == 'Transf.' ? 'Transferencia' : nombreMedio(p.medio),
              if (p.detalle != null) p.detalle!].join(' '),
            pesosCO(p.monto)),
        if (p.medio == 'bono' && bonoUsado != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text('Al bono le quedaron ${pesosCO(_n(bonoUsado['saldo_despues']))}',
                style: cf(size: 11, color: const Color(0xFF92400E))),
          ),
      ],
      if (_n(v['vuelto']) > 0) kv('Vueltas', pesosCO(_n(v['vuelto']))),
      lbl('Datos'),
      kv('Cliente', '${v['cliente_nombre'] ?? 'Consumidor final'}'),
      kv('Vendió', '${v['empleado_nombre'] ?? '—'}'),
      if (v['sesion_caja'] != null)
        kv('Turno', '#${v['sesion_caja']}${v['sesion_estado'] != null ? ' · ${v['sesion_estado']}' : ''}'),
      if ((v['observaciones'] ?? '').toString().trim().isNotEmpty) kv('Nota', '${v['observaciones']}'),
      if (!esAnulada(v)) ...[
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: motivo != null || anulando ? null : onAnular,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(46),
            foregroundColor: CM.rojo,
            side: BorderSide(color: motivo != null ? const Color(0xFFFECDD3) : CM.rojo, width: 1.5),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: anulando
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: CM.rojo))
              : const Icon(Icons.block_rounded, size: 18),
          label: Text(anulando ? 'Anulando…' : 'Anular venta',
              style: cf(size: 13.5, w: FontWeight.w800, color: motivo != null ? const Color(0xFFFDA4AF) : CM.rojo)),
        ),
        if (motivo != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(motivo, textAlign: TextAlign.center, style: cf(size: 11.5, color: CM.gris2)),
          ),
      ],
    ]);
  }
}
