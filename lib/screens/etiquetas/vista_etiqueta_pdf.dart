// lib/screens/etiquetas/vista_etiqueta_pdf.dart
//
// Vista previa del diseño centrado: dibuja el mismo PDF que se manda a la
// impresora, así lo que se ve en pantalla es lo que sale en el sticker.

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../services/etiqueta_service.dart';

/// Convierte la primera página de un PDF en imagen PNG. Se puede cambiar en
/// las pruebas, donde no hay motor de PDF.
typedef RasterizarPdf = Future<Uint8List?> Function(Uint8List pdf, double dpi);

Future<Uint8List?> _rasterizar(Uint8List pdf, double dpi) async {
  await for (final pagina in Printing.raster(pdf, pages: [0], dpi: dpi)) {
    return pagina.toPng();
  }
  return null;
}

class VistaEtiquetaPdf extends StatefulWidget {
  final PlantillaEtiqueta    plantilla;
  final Map<String, dynamic> producto;
  final EtiquetaService      servicio;
  final RasterizarPdf?       rasterizar;

  /// Lo que se usa si no se pasa [rasterizar]. Las pruebas lo cambian.
  static RasterizarPdf rasterizarPorDefecto = _rasterizar;

  const VistaEtiquetaPdf({
    super.key,
    required this.plantilla,
    required this.producto,
    required this.servicio,
    this.rasterizar,
  });

  @override
  State<VistaEtiquetaPdf> createState() => _VistaEtiquetaPdfState();
}

class _VistaEtiquetaPdfState extends State<VistaEtiquetaPdf> {
  Uint8List? _png;
  String?    _firma;
  bool       _fallo = false;
  int        _turno = 0;

  String get _firmaActual =>
      '${widget.plantilla.toJson()}|${widget.producto['nombre']}|'
      '${widget.producto['codigo_barras']}|${widget.producto['precio_venta']}|'
      '${widget.producto['precio_mayoreo']}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _dibujar();
  }

  @override
  void didUpdateWidget(VistaEtiquetaPdf old) {
    super.didUpdateWidget(old);
    _dibujar();
  }

  Future<void> _dibujar() async {
    final firma = _firmaActual;
    if (firma == _firma) return;
    _firma = firma;
    final turno = ++_turno;
    try {
      final pdf = await widget.servicio.generarPdfRolloFilas(
          widget.plantilla, [LoteItem(producto: widget.producto)]);
      // 600 ppp: nítido aunque se haga zoom en el editor.
      final png = await (widget.rasterizar ?? VistaEtiquetaPdf.rasterizarPorDefecto)(pdf, 600);
      if (!mounted || turno != _turno) return;
      setState(() { _png = png; _fallo = png == null; });
    } catch (_) {
      if (!mounted || turno != _turno) return;
      setState(() { _png = null; _fallo = true; });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_png != null) {
      return Image.memory(_png!, fit: BoxFit.fill, gaplessPlayback: true,
          filterQuality: FilterQuality.medium);
    }
    if (_fallo) {
      return const Center(child: Padding(
        padding: EdgeInsets.all(6),
        child: Text('No se pudo dibujar la vista previa',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8))),
      ));
    }
    return const Center(child: SizedBox(width: 16, height: 16,
        child: CircularProgressIndicator(strokeWidth: 2)));
  }
}
