// lib/services/pdf/cuadre_pdf.dart
//
// Resumen del cuadre de inventario en una hoja carta, con el estilo común
// (carta_pdf.dart): números clave, los productos que no cuadran, las
// facturas que no descontaron y los movimientos para revisar. Para enviar;
// el detalle completo va en el Excel.

import 'dart:typed_data';


import '../../models/cuadre.dart';
import 'carta_pdf.dart';

/// Filas máximas por tabla para que quepa en una hoja.
const _maxProductos = 14;
const _maxVentas    = 6;
const _maxRevisar   = 6;

Future<Uint8List> cuadrePdfBytes(
  CuadreDatos d, {
  required String quien,
  required String periodo,
  DateTime? ahora,
}) async {
  final c = await Carta.cargar();
  final r = d.resumen;
  final hoy = ahora ?? DateTime.now();
  String mas(int total, int max, String que) =>
      total > max ? 'y ${total - max} $que más en el Excel' : '';

  final noCuadran = d.noCuadran;
  final ventas = d.ventas;
  final revisar = d.revisar;

  return c.documento(
    tienda: d.tienda,
    meta: 'Cuadre de inventario contra ventas · $periodo (${rangoCuadre(d.desde, d.hasta)})',
    meta2: 'Generado el ${fechaCorta(hoy)}, ${horaCorta(hoy)}'
        '${quien.trim().isEmpty ? '' : ' por ${quien.trim()}'}',
    tipo: 'CUADRE',
    numero: rangoCuadre(d.desde, d.hasta),
    estado: r.faltan == 0 && r.ventasSinCuadrar == 0 ? 'CUADRA' : 'CON DIFERENCIAS',
    tonoEstado: r.faltan == 0 && r.ventasSinCuadrar == 0 ? 'v' : 'r',
    contenido: [
      c.kpis([
        Kpi('Faltante a costo', pesos(r.faltanteCosto),
            sub: r.unidadesFaltantes > 0
                ? '${undCuadre(r.unidadesFaltantes)} und que no están'
                : 'No falta nada',
            tono: r.faltanteCosto > 0 ? 'r' : 'v'),
        Kpi('Cuadran', '${r.cuadran} de ${r.productos}',
            sub: r.sinStockInicial > 0
                ? '${r.sinStockInicial} sin stock inicial'
                : ''),
        Kpi('Vendidas sin descontar', '${undCuadre(r.unidadesSinDescontar)} und',
            sub: '${r.ventasSinCuadrar} línea${r.ventasSinCuadrar == 1 ? '' : 's'} de factura',
            tono: r.ventasSinCuadrar > 0 ? 'a' : ''),
        Kpi('Para revisar', '${r.movimientosRevisar}',
            sub: 'movimientos', tono: r.movimientosRevisar > 0 ? 'a' : ''),
      ]),
      c.seccion('Productos que no cuadran',
          sub: noCuadran.isEmpty ? '' : mas(noCuadran.length, _maxProductos, 'productos')),
      if (noCuadran.isEmpty)
        c.nota('Todos los productos cuadran: lo que hay coincide con lo que entró y salió.',
            tono: 'v')
      else
        c.tabla([
          const Col('Producto', ancho: 2.6),
          const Col('Había', derecha: true),
          const Col('Entró', derecha: true),
          const Col('Vendido', ancho: 1.3, derecha: true),
          const Col('Otras', derecha: true),
          const Col('Av./aj.', derecha: true),
          const Col('Debería', derecha: true),
          const Col('Hay', derecha: true),
          const Col('Dif. a costo', ancho: 1.6, derecha: true),
        ], [
          for (final p in noCuadran.take(_maxProductos))
            [
              p.sinStockInicial
                  ? '${p.nombre}\nSin stock inicial registrado'
                  : p.codigo.isEmpty ? p.nombre : '${p.nombre}\n${p.codigo}',
              p.habia == null ? '—' : undCuadre(p.habia!),
              conSignoCuadre(p.entro),
              conSignoCuadre(-p.vendido),
              conSignoCuadre(-p.otrasSalidas),
              conSignoCuadre(p.ajustes),
              p.deberia == null ? '—' : undCuadre(p.deberia!),
              undCuadre(p.hay),
              p.sinStockInicial
                  ? 'No se cuenta'
                  : '${conSignoCuadre(p.diferencia!)} · ${pesos(p.valor ?? 0)}',
            ],
        ]),
      c.seccion('Ventas que no descontaron del inventario',
          sub: ventas.isEmpty ? '' : mas(ventas.length, _maxVentas, 'líneas')),
      if (ventas.isEmpty)
        c.nota('Todas las facturas del período descontaron bien.', tono: 'v')
      else
        c.tabla([
          const Col('Factura', ancho: 1.3),
          const Col('Producto', ancho: 2.6),
          const Col('Facturado', derecha: true),
          const Col('Salió', derecha: true),
          const Col('Nota', ancho: 2.4),
        ], [
          for (final v in ventas.take(_maxVentas))
            [
              v.fecha == null ? v.factura : '${v.factura}\n${diaCuadre(v.fecha!)}',
              v.producto,
              undCuadre(v.facturado),
              undCuadre(v.salio),
              v.nota,
            ],
        ]),
      c.seccion('Movimientos para revisar',
          sub: revisar.isEmpty ? '' : mas(revisar.length, _maxRevisar, 'movimientos')),
      if (revisar.isEmpty)
        c.nota('Nada raro en el período.', tono: 'v')
      else
        c.tabla([
          const Col('Qué pasó', ancho: 1.7),
          const Col('Producto', ancho: 2.2),
          const Col('Detalle', ancho: 2),
          const Col('Quién', ancho: 1.4),
        ], [
          for (final m in revisar.take(_maxRevisar))
            [
              m.fecha == null ? m.tipo : '${m.tipo}\n${diaCuadre(m.fecha!)}',
              m.observacion.isEmpty ? m.producto : '${m.producto}\n“${m.observacion}”',
              m.detalle,
              m.empleado,
            ],
        ]),
      c.nota(
          'Debería haber = había al empezar + entró − vendido − otras salidas '
          '± averías y ajustes. Si el stock del sistema es distinto, algo cambió '
          'el stock sin dejar movimiento. Los productos sin stock inicial '
          'registrado no se cuentan como faltante.',
          titulo: 'Cómo se calcula'),
    ],
    pie: 'Cuadre de inventario · ${d.tienda}',
  );
}
