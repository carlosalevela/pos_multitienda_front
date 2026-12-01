// Contabilidad › Clientes en el celular: los que más compran en el período y
// la cartera a crédito (quién debe, cuánto y desde cuándo), con WhatsApp.

import 'package:flutter/material.dart';

import '../../clientes/widgets/cliente_contacto.dart' show abrirWhatsAppNumero, pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show CM, cf;
import 'comun_movil.dart';

class ClientesContaMovil extends StatefulWidget {
  final int? tiendaId;
  final String tiendaNombre;
  final DateTime? hoy;
  const ClientesContaMovil({super.key, required this.tiendaId, this.tiendaNombre = '', this.hoy});

  @override
  State<ClientesContaMovil> createState() => _ClientesContaMovilState();
}

class _ClientesContaMovilState extends State<ClientesContaMovil> {
  late final DateTime _hoy = hoyLocal(widget.hoy);
  late Periodo _p = Periodo.de(TipoPeriodo.mes, _hoy, _hoy);
  int _parte = 0;   // 0 = mejores clientes, 1 = cartera
  final _top = Cargador<List<dynamic>>();
  final _cartera = Cargador<Map<String, dynamic>>();

  @override
  void initState() {
    super.initState();
    alAparecer(this, _cargar);
  }

  @override
  void didUpdateWidget(ClientesContaMovil old) {
    super.didUpdateWidget(old);
    if (old.tiendaId != widget.tiendaId) {
      // Lo de la otra parte (mejores clientes o cartera) es de la tienda
      // anterior: se borra para que al abrirla se pida la nueva.
      _top.datos = null;
      _cartera.datos = null;
      alAparecer(this, _cargar);
    }
  }

  Map<String, String> get _tienda => {if (widget.tiendaId != null) 'tienda_id': '${widget.tiendaId}'};

  Future<void> _cargar() => _parte == 0 ? _cargarTop() : _cargarCartera();
  Future<void> _cargarTop() =>
      _top.cargar(this, () => getLista('/contabilidad/reportes/top-clientes/', {..._p.params, ..._tienda, 'limite': '30'}));
  Future<void> _cargarCartera() => _cartera.cargar(this, () => getMapa('/ventas/cartera/', _tienda));

  @override
  Widget build(BuildContext context) {
    final seg = segmentoMovil(['Mejores clientes', 'Cartera'], _parte, (i) {
      setState(() => _parte = i);
      if ((i == 0 ? _top.datos : _cartera.datos) == null) _cargar();
    });
    final c = _parte == 0 ? _top : _cartera;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_parte == 0)
        SelectorPeriodo(periodo: _p, hoy: _hoy, arriba: seg,
            onCambio: (p) { setState(() => _p = p); _cargarTop(); })
      else
        Container(color: Colors.white, padding: const EdgeInsets.fromLTRB(12, 8, 12, 10), child: seg),
      Container(height: 1, color: CM.borde),
      Expanded(child: ColoredBox(
        color: CM.fondo,
        child: RefreshIndicator(
          color: CM.verde,
          onRefresh: _cargar,
          child: c.datos == null
              ? estadoMovil(cargando: c.cargando || !c.error, error: c.error, onReintentar: _cargar)
              : listaMovil(_parte == 0 ? _mejores(context, _top.datos!) : _deudas(context, _cartera.datos!)),
        ),
      )),
    ]);
  }

  // ── Mejores clientes ──

  List<Widget> _mejores(BuildContext context, List<dynamic> lista) {
    final cs = lista.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final compras = cs.fold<int>(0, (a, c) => a + numI(c['num_compras']));
    return [
      if (compras <= 3)
        avisoMovil('Si en el POS se escoge el cliente, aquí verás quién compra más y podrás premiarlo.',
            negrita: cs.isEmpty
                ? 'Ninguna venta del período tiene cliente.'
                : 'Casi todas las ventas son a "Consumidor final".'),
      cajaMovil(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        tituloCaja('Los que más compran', sub: _p.titulo(_hoy)),
        if (cs.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text('Sin compras con cliente en este período.', textAlign: TextAlign.center,
                  style: cf(size: 12, color: CM.gris2)))
        else
          for (final (i, c) in cs.indexed)
            filaMovil(
              rank: _iniciales('${c['nombre']}'),
              titulo: '${c['nombre']}',
              detalle: [
                '${numI(c['num_compras'])} compra${numI(c['num_compras']) == 1 ? '' : 's'}',
                if (numD(c['total_acumulado']) > numD(c['total_periodo']))
                  'en total ${pesosCO(numD(c['total_acumulado']))}',
                if ((c['tier'] as Map?)?['nombre'] != null) '${(c['tier'] as Map)['nombre']}',
              ].join(' · '),
              valor: pesosCO(numD(c['total_periodo'])),
              ultimo: i == cs.length - 1,
            ),
      ])),
    ];
  }

  // ── Cartera ──

  List<Widget> _deudas(BuildContext context, Map<String, dynamic> d) {
    final cs = (d['cartera'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final total = numD(d['total_cartera']);
    return [
      if (cs.isNotEmpty)
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(color: const Color(0xFFFFF1F2), borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFFECDD3), width: 1.5)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('TE DEBEN A CRÉDITO', style: cf(size: 10.5, w: FontWeight.w800, color: CM.rojo, ls: .8)),
            Text(pesosCO(total), style: cf(size: 26, w: FontWeight.w800, color: CM.rojo)),
            Text('${cs.length} cliente${cs.length == 1 ? '' : 's'}', style: cf(size: 12, color: const Color(0xFF9F1239))),
          ]),
        ),
      cajaMovil(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        tituloCaja('Cartera a crédito', sub: 'quién debe'),
        if (cs.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            child: Column(children: [
              Text('Nadie debe a crédito ✓', style: cf(size: 13.5, w: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('Cuando haya ventas a crédito, aquí sale cada cliente con lo que debe, desde cuándo y un botón '
                  'para cobrarle por WhatsApp.', textAlign: TextAlign.center, style: cf(size: 12, color: CM.gris2, h: 1.45)),
            ]),
          )
        else
          for (final (i, c) in cs.indexed) _deudor(context, c, i == cs.length - 1),
      ])),
    ];
  }

  Widget _deudor(BuildContext context, Map<String, dynamic> c, bool ultimo) {
    final desde = DateTime.tryParse('${c['desde']}')?.toLocal();
    final dias = desde == null ? null : _hoy.difference(DateTime(desde.year, desde.month, desde.day)).inDays;
    final nombre = '${c['cliente_nombre']}'.trim();
    final deuda = numD(c['deuda_total']);
    final tel = '${c['telefono'] ?? ''}';
    final tienda = widget.tiendaNombre.isEmpty ? 'la tienda' : widget.tiendaNombre;
    return filaMovil(
      rank: _iniciales(nombre),
      fondoIcono: const Color(0xFFFFE4E6), colorIcono: CM.rojo,
      titulo: nombre,
      detalle: [
        '${numI(c['num_facturas'])} factura${numI(c['num_facturas']) == 1 ? '' : 's'}',
        if (dias != null) dias == 0 ? 'desde hoy' : 'debe hace $dias día${dias == 1 ? '' : 's'}',
      ].join(' · '),
      valor: pesosCO(deuda),
      colorValor: CM.rojo,
      cola: Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Semantics(
          button: true, label: 'Cobrar a $nombre por WhatsApp',
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => abrirWhatsAppNumero(context, tel, nombre,
                mensaje: 'Hola $nombre, te saludamos de $tienda. Te recordamos que tienes un saldo pendiente de '
                    '${pesosCO(deuda)}. Puedes acercarte a abonar cuando gustes. ¡Gracias!'),
            child: Container(
              width: 36, height: 36,
              decoration: BoxDecoration(color: const Color(0xFFF0FDF4), borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFBBF7D0))),
              child: const Icon(Icons.chat_rounded, size: 18, color: Color(0xFF16A34A)),
            ),
          ),
        ),
      ),
      ultimo: ultimo,
    );
  }

  static String _iniciales(String n) {
    final ps = n.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    if (ps.isEmpty) return '—';
    return (ps.first[0] + (ps.length > 1 ? ps[1][0] : '')).toUpperCase();
  }
}
