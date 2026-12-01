// Inventario › Códigos repetidos: productos distintos con el mismo código de
// barras. Al escanearlos hay que escoger a mano cuál es (y antes se metía el
// equivocado). Aquí se ven y se corrigen: a cada producto se le escribe un
// código o se le genera uno nuevo.

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../core/api_client.dart';
import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show CM, cf;

class GrupoCodigo {
  final String codigo;
  final List<Map<String, dynamic>> productos;
  const GrupoCodigo(this.codigo, this.productos);
}

Future<List<GrupoCodigo>> cargarCodigosRepetidos() async {
  final r = await ApiClient.instance.get('/productos/codigos-repetidos/');
  final d = Map<String, dynamic>.from(r.data as Map);
  return [
    for (final g in (d['grupos'] as List? ?? const []))
      GrupoCodigo('${(g as Map)['codigo']}',
          [for (final p in (g['productos'] as List? ?? const [])) Map<String, dynamic>.from(p as Map)]),
  ];
}

/// Aviso para arriba de Inventario. No muestra nada si no hay repetidos.
class AvisoCodigosRepetidos extends StatefulWidget {
  final EdgeInsets margen;
  const AvisoCodigosRepetidos({super.key, this.margen = EdgeInsets.zero});
  @override
  State<AvisoCodigosRepetidos> createState() => _AvisoCodigosRepetidosState();
}

class _AvisoCodigosRepetidosState extends State<AvisoCodigosRepetidos> {
  List<GrupoCodigo>? _grupos;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final g = await cargarCodigosRepetidos();
      if (mounted) setState(() => _grupos = g);
    } catch (_) {
      // Sin aviso si no se pudo cargar: no estorba el inventario.
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = _grupos;
    if (g == null || g.isEmpty) return const SizedBox.shrink();
    final n = g.fold<int>(0, (a, x) => a + x.productos.length);
    return Padding(
      padding: widget.margen,
      child: Material(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PantallaCodigosRepetidos()));
            _cargar();
          },
          child: Container(
            padding: const EdgeInsets.fromLTRB(11, 9, 8, 9),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFED7AA), width: 1.5)),
            child: Row(children: [
              const Icon(Icons.qr_code_2_rounded, size: 18, color: CM.ambar),
              const SizedBox(width: 8),
              Expanded(child: Text.rich(TextSpan(style: cf(size: 12.5, color: const Color(0xFF7C2D12), h: 1.35), children: [
                TextSpan(text: '${g.length} código${g.length == 1 ? '' : 's'} repetido${g.length == 1 ? '' : 's'} en $n productos. ',
                    style: cf(size: 12.5, w: FontWeight.w800, color: const Color(0xFF9A3412))),
                const TextSpan(text: 'Al escanearlos hay que escoger a mano. Toca para corregirlos.'),
              ]))),
              const Icon(Icons.chevron_right_rounded, color: CM.ambar),
            ]),
          ),
        ),
      ),
    );
  }
}

class PantallaCodigosRepetidos extends StatefulWidget {
  const PantallaCodigosRepetidos({super.key});
  @override
  State<PantallaCodigosRepetidos> createState() => _PantallaCodigosRepetidosState();
}

class _PantallaCodigosRepetidosState extends State<PantallaCodigosRepetidos> {
  List<GrupoCodigo>? _grupos;
  bool _error = false;
  final _guardando = <int>{};

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _error = false);
    try {
      final g = await cargarCodigosRepetidos();
      if (mounted) setState(() => _grupos = g);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  void _aviso(String t, {bool error = false}) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(t), backgroundColor: error ? CM.rojo : CM.verde, behavior: SnackBarBehavior.floating));

  Future<void> _ponerCodigo(Map<String, dynamic> p, String codigo) async {
    final id = p['id'] as int;
    setState(() => _guardando.add(id));
    try {
      await ApiClient.instance.patch('/productos/$id/', data: {'codigo_barras': codigo});
      if (!mounted) return;
      _aviso('${p['nombre']} ahora tiene el código $codigo');
      await _cargar();
    } on DioException catch (e) {
      // El servidor dice quién tiene ya ese código.
      final d = e.response?.data;
      final msg = d is Map && d['codigo_barras'] is List ? '${(d['codigo_barras'] as List).first}' : null;
      if (mounted) _aviso(msg ?? 'No se pudo guardar el código.', error: true);
    } catch (_) {
      if (mounted) _aviso('No se pudo guardar el código.', error: true);
    } finally {
      if (mounted) setState(() => _guardando.remove(id));
    }
  }

  Future<void> _generar(Map<String, dynamic> p) async {
    try {
      final r = await ApiClient.instance.get('/productos/codigo-nuevo/');
      await _ponerCodigo(p, '${(r.data as Map)['codigo']}');
    } catch (_) {
      if (mounted) _aviso('No se pudo generar el código.', error: true);
    }
  }

  Future<void> _escribir(Map<String, dynamic> p) async {
    final ctrl = TextEditingController();
    final c = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Código para ${p['nombre']}', style: cf(size: 16, w: FontWeight.w800)),
        content: TextField(
          controller: ctrl, autofocus: true,
          decoration: const InputDecoration(hintText: 'Escanéalo o escríbelo'),
          onSubmitted: (v) => Navigator.pop(d, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, ctrl.text.trim()), child: const Text('Guardar')),
        ],
      ),
    );
    ctrl.dispose();
    if (c != null && c.isNotEmpty && mounted) await _ponerCodigo(p, c);
  }

  @override
  Widget build(BuildContext context) {
    final g = _grupos;
    return Scaffold(
      backgroundColor: CM.fondo,
      appBar: AppBar(
        backgroundColor: Colors.white, foregroundColor: CM.oscuro, elevation: 0,
        title: Text('Códigos repetidos', style: cf(size: 17, w: FontWeight.w800, color: CM.oscuro)),
      ),
      body: g == null
          ? Center(child: _error
              ? TextButton(onPressed: _cargar, child: const Text('No se pudo cargar. Reintentar'))
              : const CircularProgressIndicator(color: CM.verde))
          : g.isEmpty
              ? Center(child: Padding(
                  padding: const EdgeInsets.all(30),
                  child: Text('Cada producto tiene su propio código ✓', textAlign: TextAlign.center,
                      style: cf(size: 15, w: FontWeight.w800)),
                ))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                  children: [
                    Text('Al primero de cada grupo se le deja el código; a los demás ponles uno propio '
                        '(escríbelo o escanéalo, o genera uno nuevo e imprime su etiqueta).',
                        style: cf(size: 12.5, color: CM.gris, h: 1.4)),
                    const SizedBox(height: 10),
                    for (final x in g) _grupo(x),
                  ],
                ),
    );
  }

  Widget _grupo(GrupoCodigo x) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
            border: Border.all(color: CM.borde, width: 1.5)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Text(x.codigo, style: cf(size: 14, w: FontWeight.w800, ls: .6)),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(color: const Color(0xFFFFE4E6), borderRadius: BorderRadius.circular(6)),
              child: Text('${x.productos.length} productos', style: cf(size: 10.5, w: FontWeight.w800, color: CM.rojo)),
            ),
          ]),
          const SizedBox(height: 6),
          for (final (i, p) in x.productos.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: i == 0 ? null : const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFF1F5F9)))),
              child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${p['nombre']} · #${p['id']}', style: cf(size: 12.5, w: FontWeight.w700)),
                  Text([if ('${p['categoria'] ?? ''}'.isNotEmpty) '${p['categoria']}', pesosCO((p['precio_venta'] as num?) ?? 0)]
                      .join(' · '), style: cf(size: 11, color: CM.gris2)),
                ])),
                if (i == 0)
                  Text('se queda con el código', style: cf(size: 10.5, w: FontWeight.w700, color: CM.verdeOs))
                else if (_guardando.contains(p['id']))
                  const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: CM.verde))
                else ...[
                  TextButton(onPressed: () => _escribir(p),
                      child: Text('Escribir', style: cf(size: 12, w: FontWeight.w700, color: CM.verdeOs))),
                  FilledButton(
                    onPressed: () => _generar(p),
                    style: FilledButton.styleFrom(backgroundColor: CM.verde,
                        padding: const EdgeInsets.symmetric(horizontal: 10), minimumSize: const Size(0, 34)),
                    child: Text('Generar', style: cf(size: 12, w: FontWeight.w700, color: Colors.white)),
                  ),
                ],
              ]),
            ),
        ]),
      );
}
