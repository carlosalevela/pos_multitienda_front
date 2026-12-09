// Antes de crear productos nuevos (en una orden de compra o en Inventario)
// se revisan dos cosas, para no volver a tener códigos repetidos ni
// productos duplicados:
//   • si el código que escribieron ya lo tiene otro producto → el nuevo
//     lleva su propio código (o, si lo piden, se deja el repetido);
//   • si ya existe un producto con el mismo nombre → «¿es el mismo diseño?».
//     Si es el mismo, se usa ese en vez de crear otro.
//
// Regla del almacén: un producto = mismo tipo + mismo diseño + mismo precio.

import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../screens/clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../screens/clientes/widgets/clientes_movil.dart' show CM, cf;

/// Un producto nuevo por revisar.
class NuevoARevisar {
  final String nombre;
  final String codigo;
  final double? precioVenta;
  /// Al editar un producto: su id, para no compararlo consigo mismo.
  final int? excluir;
  const NuevoARevisar({required this.nombre, this.codigo = '', this.precioVenta, this.excluir});

  Map<String, dynamic> toJson() => {
        'nombre': nombre,
        'codigo': codigo,
        if ((precioVenta ?? 0) > 0) 'precio_venta': precioVenta,
        if (excluir != null) 'excluir': excluir,
      };
}

/// Lo que se decidió para cada producto nuevo.
class DecisionNuevo {
  /// Código con que se crea: '' = el sistema le pone uno propio.
  final String codigo;
  /// Nombre con que se crea (puede llevar el diseño agregado).
  final String nombre;
  /// Si es el mismo diseño que uno que ya existe: ese producto
  /// (id, nombre, codigo_barras, precio_venta, stock).
  final Map<String, dynamic>? existente;
  const DecisionNuevo({required this.codigo, required this.nombre, this.existente});
}

/// Lo que respondió el servidor para un producto nuevo.
class RevisionNuevo {
  final List<Map<String, dynamic>> codigoEnUso;
  final List<Map<String, dynamic>> parecidos;
  const RevisionNuevo({this.codigoEnUso = const [], this.parecidos = const []});
  bool get hayAlgo => codigoEnUso.isNotEmpty || parecidos.isNotEmpty;

  factory RevisionNuevo.fromJson(Map<String, dynamic> j) {
    List<Map<String, dynamic>> l(dynamic v) =>
        v is List ? [for (final e in v) Map<String, dynamic>.from(e as Map)] : const [];
    return RevisionNuevo(codigoEnUso: l(j['codigo_en_uso']), parecidos: l(j['parecidos']));
  }
}

/// Pregunta al servidor. Lanza si falla la conexión.
Future<List<RevisionNuevo>> consultarNuevos(List<NuevoARevisar> items) async {
  final r = await ApiClient.instance.post('/productos/revisar-nuevos/',
      data: {'items': [for (final i in items) i.toJson()]});
  final l = (r.data is Map ? r.data['items'] : null) as List? ?? const [];
  return [for (final e in l) RevisionNuevo.fromJson(Map<String, dynamic>.from(e as Map))];
}

/// Revisa los productos nuevos y, si hay algo que decidir, muestra la
/// ventana. Devuelve una decisión por producto (en el mismo orden), o null si
/// el usuario prefirió volver a revisar. Si no hay nada que decidir, o no hay
/// conexión, devuelve todo igual sin preguntar (al recibir, el servidor igual
/// le pone código propio al que no tenga).
///
/// [crea]: true en Inventario (el producto se crea ya), false en una orden
/// (se crea al recibir). Cambia los textos de «es el mismo».
Future<List<DecisionNuevo>?> revisarProductosNuevos(
  BuildContext context,
  List<NuevoARevisar> items, {
  bool crea = false,
  Future<List<RevisionNuevo>> Function(List<NuevoARevisar>)? consultar,
}) async {
  final igual = [for (final i in items) DecisionNuevo(codigo: i.codigo.trim(), nombre: i.nombre.trim())];
  if (items.isEmpty) return igual;
  List<RevisionNuevo> rev;
  try {
    rev = await (consultar ?? consultarNuevos)(items);
  } catch (_) {
    return igual;
  }
  if (rev.length != items.length || !rev.any((r) => r.hayAlgo) || !context.mounted) return igual;
  return showDialog<List<DecisionNuevo>>(
    context: context,
    barrierDismissible: false,
    builder: (_) => VentanaRevisarNuevos(items: items, revision: rev, crea: crea),
  );
}

/// Elección de cada producto en la ventana.
class _Eleccion {
  bool codigoPropio = true;
  /// -1 = todavía no contesta; 0..n-1 = es ese que ya existe; n = otro diseño.
  int cual = -1;
  final diseno = TextEditingController();
}

class VentanaRevisarNuevos extends StatefulWidget {
  final List<NuevoARevisar> items;
  final List<RevisionNuevo> revision;
  final bool crea;
  const VentanaRevisarNuevos({super.key, required this.items, required this.revision, this.crea = false});

  @override
  State<VentanaRevisarNuevos> createState() => _VentanaRevisarNuevosState();
}

class _VentanaRevisarNuevosState extends State<VentanaRevisarNuevos> {
  static const _maxParecidos = 6;
  late final _el = [for (final _ in widget.items) _Eleccion()];

  @override
  void dispose() {
    for (final e in _el) {
      e.diseno.dispose();
    }
    super.dispose();
  }

  List<int> get _conAlgo => [for (var i = 0; i < widget.items.length; i++) if (widget.revision[i].hayAlgo) i];

  int _opciones(int i) => widget.revision[i].parecidos.take(_maxParecidos).length;

  bool get _falta => _conAlgo.any((i) => widget.revision[i].parecidos.isNotEmpty && _el[i].cual < 0);

  List<DecisionNuevo> _resultado() => [
        for (var i = 0; i < widget.items.length; i++) _decision(i),
      ];

  DecisionNuevo _decision(int i) {
    final it = widget.items[i];
    final r = widget.revision[i];
    final e = _el[i];
    final n = _opciones(i);
    if (r.parecidos.isNotEmpty && e.cual >= 0 && e.cual < n) {
      final p = r.parecidos[e.cual];
      return DecisionNuevo(codigo: '${p['codigo_barras'] ?? ''}', nombre: '${p['nombre'] ?? ''}', existente: p);
    }
    final extra = e.diseno.text.trim();
    final nombre = extra.isEmpty ? it.nombre.trim() : '${it.nombre.trim()} $extra';
    final codigo = r.codigoEnUso.isNotEmpty && e.codigoPropio ? '' : it.codigo.trim();
    return DecisionNuevo(codigo: codigo, nombre: nombre);
  }

  @override
  Widget build(BuildContext context) {
    final ancho = MediaQuery.sizeOf(context).width;
    final lista = _conAlgo;
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: EdgeInsets.symmetric(horizontal: ancho < 500 ? 12 : 40, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Antes de crear ${lista.length == 1 ? 'este producto' : 'estos productos'}',
                style: cf(size: 17, w: FontWeight.w800)),
            const SizedBox(height: 3),
            Text('Cada producto debe tener su propio código. Un producto = mismo tipo + mismo diseño + mismo precio.',
                style: cf(size: 12, color: CM.gris2, h: 1.35)),
            const SizedBox(height: 12),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: lista.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, k) => _tarjeta(lista[k]),
              ),
            ),
            const SizedBox(height: 12),
            if (_falta)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('Contesta «¿es el mismo diseño?» en cada producto.',
                    style: cf(size: 12, w: FontWeight.w700, color: CM.ambar)),
              ),
            Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text('Volver', style: cf(size: 13.5, w: FontWeight.w700, color: CM.gris)),
              ),
              FilledButton(
                key: const Key('revisar_continuar'),
                onPressed: _falta ? null : () => Navigator.pop(context, _resultado()),
                style: FilledButton.styleFrom(backgroundColor: CM.verdeOs,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                child: Text('Continuar', style: cf(size: 14, w: FontWeight.w800, color: Colors.white)),
              ),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _tarjeta(int i) {
    final it = widget.items[i];
    final r = widget.revision[i];
    final e = _el[i];
    final n = _opciones(i);
    final esExistente = r.parecidos.isNotEmpty && e.cual >= 0 && e.cual < n;
    return Container(
      key: Key('revisar_$i'),
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: it.nombre.trim().isEmpty ? 'Producto sin nombre' : it.nombre.trim(),
              style: cf(size: 14.5, w: FontWeight.w800)),
          if ((it.precioVenta ?? 0) > 0)
            TextSpan(text: '  ·  ${pesosCO(it.precioVenta!)}', style: cf(size: 13, w: FontWeight.w600, color: CM.gris2)),
        ])),
        if (r.parecidos.isNotEmpty) ...[
          const SizedBox(height: 8),
          _parecidos(i),
        ],
        if (r.codigoEnUso.isNotEmpty && !esExistente) ...[
          const SizedBox(height: 10),
          _codigo(i),
        ],
      ]),
    );
  }

  String _resumenProducto(Map<String, dynamic> p) {
    final stock = (p['stock'] as num?)?.toDouble() ?? 0;
    final cod = '${p['codigo_barras'] ?? ''}';
    return [
      pesosCO((p['precio_venta'] as num?)?.toDouble() ?? 0),
      if (cod.isNotEmpty) 'código $cod',
      stock <= 0 ? 'agotado' : '${stock.toStringAsFixed(stock % 1 == 0 ? 0 : 1)} und',
    ].join(' · ');
  }

  Widget _parecidos(int i) {
    final r = widget.revision[i];
    final e = _el[i];
    final n = _opciones(i);
    final mas = r.parecidos.length - n;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(n == 1 ? 'Ya existe un producto con ese nombre. ¿Es el mismo diseño?'
          : 'Ya existen $n${mas > 0 ? '+' : ''} productos con ese nombre. ¿Es alguno de estos?',
          style: cf(size: 12.5, w: FontWeight.w700, color: CM.tinta)),
      const SizedBox(height: 6),
      for (var k = 0; k < n; k++)
        _opcion(
          key: Key('revisar_${i}_es_$k'),
          marcado: e.cual == k,
          titulo: n == 1
              ? (widget.crea ? 'Sí, es el mismo (no crear otro)' : 'Sí, es el mismo (se suma a ese)')
              : '${r.parecidos[k]['nombre']}',
          detalle: n == 1 ? '${r.parecidos[k]['nombre']} · ${_resumenProducto(r.parecidos[k])}'
              : _resumenProducto(r.parecidos[k]),
          onTap: () => setState(() => e.cual = k),
        ),
      if (mas > 0)
        Padding(
          padding: const EdgeInsets.only(bottom: 6, left: 4),
          child: Text('y $mas más con ese nombre', style: cf(size: 11.5, color: CM.gris2)),
        ),
      _opcion(
        key: Key('revisar_${i}_otro'),
        marcado: e.cual == n,
        titulo: 'No, es otro diseño',
        detalle: 'Se crea como producto nuevo, con su propio código',
        onTap: () => setState(() => e.cual = n),
      ),
      if (e.cual == n) ...[
        const SizedBox(height: 4),
        TextField(
          key: Key('revisar_${i}_diseno'),
          controller: e.diseno,
          textCapitalization: TextCapitalization.characters,
          style: cf(size: 13.5, w: FontWeight.w600),
          decoration: InputDecoration(
            isDense: true,
            labelText: '¿Qué lo hace distinto? (opcional)',
            hintText: 'Ej. CORAZÓN DORADO',
            helperText: 'Se agrega al nombre para no confundirlos',
            labelStyle: cf(size: 12, color: CM.gris),
            helperStyle: cf(size: 11, color: CM.gris2),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: CM.borde2, width: 1.5)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: CM.verde, width: 1.6)),
          ),
        ),
      ],
    ]);
  }

  Widget _codigo(int i) {
    final it = widget.items[i];
    final r = widget.revision[i];
    final e = _el[i];
    final usan = r.codigoEnUso;
    final nombres = usan.take(3).map((p) => '${p['nombre']} ${pesosCO((p['precio_venta'] as num?)?.toDouble() ?? 0)}');
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
      decoration: BoxDecoration(color: const Color(0xFFFFF7ED), borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFFED7AA), width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text.rich(TextSpan(style: cf(size: 12, color: const Color(0xFF7C2D12), h: 1.4), children: [
          const TextSpan(text: 'El código '),
          TextSpan(text: it.codigo.trim(), style: cf(size: 12, w: FontWeight.w800, color: const Color(0xFF9A3412))),
          TextSpan(text: usan.length == 1 ? ' ya lo tiene ' : ' ya lo usan ${usan.length} productos: '),
          TextSpan(text: nombres.join(', '),
              style: cf(size: 12, w: FontWeight.w700, color: const Color(0xFF7C2D12))),
          TextSpan(text: usan.length > 3 ? ' y ${usan.length - 3} más.' : '.'),
        ])),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          _chip(key: Key('revisar_${i}_propio'), texto: 'Darle su propio código', marcado: e.codigoPropio,
              onTap: () => setState(() => e.codigoPropio = true)),
          _chip(key: Key('revisar_${i}_igual'), texto: 'Usar el código igual', marcado: !e.codigoPropio,
              onTap: () => setState(() => e.codigoPropio = false)),
        ]),
        const SizedBox(height: 6),
        Text(
          e.codigoPropio
              ? (widget.crea ? 'El sistema le pone un código que no tiene nadie más.'
                  : 'Al recibirlo, el sistema le pone un código que no tiene nadie más.')
              : 'Al escanearlo habrá que escoger de una lista cuál es.',
          style: cf(size: 11.5, color: const Color(0xFF9A3412)),
        ),
      ]),
    );
  }

  Widget _opcion({required Key key, required bool marcado, required String titulo, required String detalle,
          required VoidCallback onTap}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Material(
          color: marcado ? const Color(0xFFECFDF5) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            key: key,
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: marcado ? CM.verde : const Color(0xFFE2E8F0), width: 1.5)),
              child: Row(children: [
                Icon(marcado ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                    size: 20, color: marcado ? CM.verdeOs : const Color(0xFF94A3B8)),
                const SizedBox(width: 8),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titulo, style: cf(size: 13, w: FontWeight.w700)),
                  Text(detalle, style: cf(size: 11.5, color: CM.gris2)),
                ])),
              ]),
            ),
          ),
        ),
      );

  Widget _chip({required Key key, required String texto, required bool marcado, required VoidCallback onTap}) =>
      Material(
        color: marcado ? CM.verdeOs : Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(20),
                border: Border.all(color: marcado ? CM.verdeOs : const Color(0xFFFDBA74), width: 1.5)),
            child: Text(texto, style: cf(size: 12.5, w: FontWeight.w700, color: marcado ? Colors.white : const Color(0xFF9A3412))),
          ),
        ),
      );
}
