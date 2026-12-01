// Lo que se escanea (pistola USB o cámara) en toda la app.
//
// Regla: se busca SOLO el código exacto. Antes se buscaba también por nombre
// y por precio, sin orden, y cada pantalla tomaba el primero: escanear podía
// meter otro producto. Ahora:
//   • 1 producto con ese código → se usa directo;
//   • varios con el mismo código → se escoge de una lista (con stock);
//   • ninguno → "Código no encontrado".

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/api_client.dart';
import '../../models/producto.dart';
import '../../screens/clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../screens/clientes/widgets/clientes_movil.dart' show CM, cf;

/// Productos activos con exactamente ese código (de la empresa). Lanza si
/// falla la conexión.
Future<List<Producto>> productosPorCodigo(String codigo, {int? tiendaId}) async {
  final r = await ApiClient.instance.get('/productos/buscar/', queryParameters: {
    'q': codigo.trim(),
    'codigo': '1',
    if (tiendaId != null) 'tienda_id': '$tiendaId',
  });
  final l = r.data is List ? r.data as List : const [];
  return l.map((e) => Producto.fromJson(Map<String, dynamic>.from(e as Map))).toList();
}

/// Resultado de un escaneo para mostrar en pantalla.
sealed class Escaneo {}

class EscaneoUno extends Escaneo {
  final Producto producto;
  EscaneoUno(this.producto);
}

class EscaneoVarios extends Escaneo {
  final List<Producto> productos;
  EscaneoVarios(this.productos);
}

class EscaneoNinguno extends Escaneo {}

class EscaneoError extends Escaneo {}

Future<Escaneo> buscarEscaneo(String codigo, {int? tiendaId}) async {
  try {
    final ps = await productosPorCodigo(codigo, tiendaId: tiendaId);
    if (ps.isEmpty) return EscaneoNinguno();
    if (ps.length == 1) return EscaneoUno(ps.first);
    return EscaneoVarios(ps);
  } catch (_) {
    return EscaneoError();
  }
}

/// Resuelve un código escaneado al producto: directo si es uno, lista para
/// escoger si el código lo tienen varios, aviso si no existe. null si no se
/// escogió nada.
Future<Producto?> resolverEscaneo(BuildContext context, String codigo,
    {int? tiendaId, bool avisar = true}) async {
  final r = await buscarEscaneo(codigo, tiendaId: tiendaId);
  if (!context.mounted) return null;
  switch (r) {
    case EscaneoUno(:final producto):
      return producto;
    case EscaneoVarios(:final productos):
      return elegirProductoRepetido(context, codigo, productos);
    case EscaneoNinguno():
      if (avisar) _aviso(context, 'Código no encontrado: $codigo');
      return null;
    case EscaneoError():
      if (avisar) _aviso(context, 'No se pudo buscar el código. Revisa la conexión.');
      return null;
  }
}

void _aviso(BuildContext context, String t) {
  final m = ScaffoldMessenger.maybeOf(context);
  m?.hideCurrentSnackBar();
  m?.showSnackBar(SnackBar(content: Text(t), backgroundColor: CM.rojo,
      behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 2)));
}

/// Lista para escoger cuando varios productos tienen el mismo código.
Future<Producto?> elegirProductoRepetido(BuildContext context, String codigo, List<Producto> ps) =>
    showModalBottomSheet<Producto>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => HojaCodigoRepetido(codigo: codigo, productos: ps),
    );

class HojaCodigoRepetido extends StatelessWidget {
  final String codigo;
  final List<Producto> productos;
  const HojaCodigoRepetido({super.key, required this.codigo, required this.productos});

  @override
  Widget build(BuildContext context) {
    // Primero los que tienen stock en esta tienda.
    final ps = [...productos]..sort((a, b) => b.stockActual.compareTo(a.stockActual));
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .85),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: Container(width: 40, height: 4, margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(2)))),
            Text('¿Cuál de estos es?', style: cf(size: 16, w: FontWeight.w800)),
            const SizedBox(height: 2),
            Text.rich(TextSpan(style: cf(size: 12, color: CM.gris2), children: [
              const TextSpan(text: 'El código '),
              TextSpan(text: codigo, style: cf(size: 12, w: FontWeight.w800, color: CM.tinta)),
              TextSpan(text: ' lo tienen ${productos.length} productos'),
            ])),
            const SizedBox(height: 10),
            Flexible(child: ListView.separated(
              shrinkWrap: true,
              itemCount: ps.length,
              separatorBuilder: (_, _) => const SizedBox(height: 7),
              itemBuilder: (_, i) => _opcion(context, ps[i]),
            )),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              decoration: BoxDecoration(color: const Color(0xFFFFF7ED), borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFED7AA), width: 1.5)),
              child: Text.rich(TextSpan(style: cf(size: 11.5, color: const Color(0xFF7C2D12), h: 1.4), children: [
                TextSpan(text: 'Cada producto debería tener su propio código. ',
                    style: cf(size: 11.5, w: FontWeight.w800, color: const Color(0xFF9A3412))),
                const TextSpan(text: 'Se corrige en Inventario › Códigos repetidos.'),
              ])),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _opcion(BuildContext context, Producto p) {
    final sin = p.stockActual <= 0;
    return Semantics(
      button: true,
      label: '${p.nombre}, ${pesosCO(p.precio)}, stock ${p.stockActual.toStringAsFixed(0)}',
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.of(context).pop(p),
          child: Opacity(
            opacity: sin ? .6 : 1,
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5)),
              child: Row(children: [
                Container(
                  width: 34, height: 34, alignment: Alignment.center,
                  decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.sell_outlined, size: 17, color: CM.verdeOs),
                ),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 13, w: FontWeight.w700)),
                  Text([if (p.categoria.isNotEmpty) p.categoria, '#${p.id}'].join(' · '),
                      style: cf(size: 11, color: CM.gris2)),
                ])),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(pesosCO(p.precio), style: cf(size: 13, w: FontWeight.w800)),
                  Text(sin ? 'sin stock' : 'stock ${p.stockActual.toStringAsFixed(p.stockActual % 1 == 0 ? 0 : 1)}',
                      style: cf(size: 10.5, w: FontWeight.w600, color: sin ? CM.rojo : CM.gris2)),
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Cámara que se queda abierta (escanear varios seguidos) ─────

/// Lo que la cámara muestra después de leer un código.
class LecturaCamara {
  final String texto;
  final bool ok;
  const LecturaCamara(this.texto, {this.ok = true});
}

/// Abre la cámara. Por cada código llama [alLeer] (con el contexto de la
/// cámara, para que la lista de "código repetido" salga encima), que agrega el
/// producto y devuelve lo que se muestra ("ANILLO RODIO · $12.500" o "Código
/// no encontrado"). null = no mostrar nada. Sigue abierta hasta "Terminar".
Future<void> escanearVarios(BuildContext context,
        {required Future<LecturaCamara?> Function(BuildContext ctx, String codigo) alLeer}) =>
    Navigator.of(context).push<void>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _EscanerContinuo(alLeer: alLeer),
    ));

class _EscanerContinuo extends StatefulWidget {
  final Future<LecturaCamara?> Function(BuildContext ctx, String codigo) alLeer;
  const _EscanerContinuo({required this.alLeer});
  @override
  State<_EscanerContinuo> createState() => _EscanerContinuoState();
}

class _EscanerContinuoState extends State<_EscanerContinuo> {
  final _ctrl = MobileScannerController(detectionSpeed: DetectionSpeed.normal);
  bool _ocupado = false;
  String? _ultimoCodigo;
  DateTime _ultimaVez = DateTime(0);
  LecturaCamara? _ultimo;
  int _agregados = 0;
  bool _linterna = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _detectar(BarcodeCapture c) async {
    final v = c.barcodes.map((b) => b.rawValue).whereType<String>().where((x) => x.trim().isNotEmpty).firstOrNull;
    if (v == null || _ocupado) return;
    // El mismo código varias veces seguidas (la cámara lo ve en cada cuadro):
    // solo cuenta si pasó un rato.
    final ahora = DateTime.now();
    if (v == _ultimoCodigo && ahora.difference(_ultimaVez) < const Duration(milliseconds: 1800)) return;
    _ultimoCodigo = v;
    _ultimaVez = ahora;
    setState(() => _ocupado = true);
    HapticFeedback.mediumImpact();
    final r = await widget.alLeer(context, v);
    if (!mounted) return;
    setState(() {
      _ocupado = false;
      if (r != null) {
        _ultimo = r;
        if (r.ok) _agregados++;
      }
      _ultimaVez = DateTime.now();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black, foregroundColor: Colors.white,
          title: Text('Escanear productos', style: cf(size: 16, w: FontWeight.w700, color: Colors.white)),
        ),
        body: Stack(children: [
          MobileScanner(
            controller: _ctrl,
            onDetect: _detectar,
            errorBuilder: (_, e) => Center(child: Padding(
              padding: const EdgeInsets.all(30),
              child: Text('No se pudo abrir la cámara. Revisa el permiso de cámara de la app.',
                  textAlign: TextAlign.center, style: cf(size: 14, color: Colors.white)),
            )),
          ),
          Center(child: Container(
            width: 260, height: 150,
            decoration: BoxDecoration(border: Border.all(color: const Color(0xFF6EE7B7), width: 3),
                borderRadius: BorderRadius.circular(16)),
          )),
          if (_ocupado) const Center(child: CircularProgressIndicator(color: Colors.white)),
          Positioned(left: 14, right: 14, bottom: 24, child: SafeArea(child: Column(children: [
            if (_ultimo != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(color: const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  Expanded(child: Text(_ultimo!.ok ? 'Último: ${_ultimo!.texto}' : _ultimo!.texto,
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: cf(size: 12.5, color: _ultimo!.ok ? Colors.white : const Color(0xFFFECDD3)))),
                  if (_ultimo!.ok)
                    Text('+1', style: cf(size: 12.5, w: FontWeight.w800, color: const Color(0xFF6EE7B7))),
                ]),
              ),
            Text('Apunta al código de barras', style: cf(size: 14, w: FontWeight.w600, color: Colors.white)),
            if (_agregados > 0)
              Text('$_agregados producto${_agregados == 1 ? '' : 's'} agregado${_agregados == 1 ? '' : 's'}',
                  style: cf(size: 12, color: const Color(0xB3FFFFFF))),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              _boton(_linterna ? Icons.flashlight_off_rounded : Icons.flashlight_on_rounded, 'Linterna', () {
                _ctrl.toggleTorch();
                setState(() => _linterna = !_linterna);
              }),
              const SizedBox(width: 12),
              _boton(Icons.check_rounded, 'Terminar', () => Navigator.of(context).pop()),
            ]),
          ]))),
        ]),
      );

  Widget _boton(IconData i, String t, VoidCallback f) => Material(
        color: const Color(0x1FFFFFFF),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: f,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(i, size: 16, color: Colors.white),
              const SizedBox(width: 6),
              Text(t, style: cf(size: 12.5, w: FontWeight.w700, color: Colors.white)),
            ]),
          ),
        ),
      );
}


/// Para [escanearVarios]: resuelve el código y, si hay producto, lo pasa a
/// [agregar] (que devuelve el texto a mostrar o un error, p. ej. sin stock).
Future<LecturaCamara?> leerConCamara(BuildContext ctx, String codigo,
    {int? tiendaId, required LecturaCamara Function(Producto p) agregar}) async {
  final r = await buscarEscaneo(codigo, tiendaId: tiendaId);
  if (!ctx.mounted) return null;
  switch (r) {
    case EscaneoUno(:final producto):
      return agregar(producto);
    case EscaneoVarios(:final productos):
      final p = await elegirProductoRepetido(ctx, codigo, productos);
      return p == null ? null : agregar(p);
    case EscaneoNinguno():
      return LecturaCamara('Código no encontrado: $codigo', ok: false);
    case EscaneoError():
      return const LecturaCamara('No se pudo buscar el código. Revisa la conexión.', ok: false);
  }
}
