import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/screens/compras/pc/recibir_pasos_reglas.dart';

Map<String, dynamic> orden() => {
      'id': 41, 'numero_orden': 'OC-00041', 'tienda': null, 'a_credito': false,
      'detalles': [
        {'id': 1, 'producto': null, 'nombre_libre': 'Balaca terciopelo negra', 'cantidad': 10,
         'cantidad_recibida': 0, 'precio_unitario': 700, 'distribuciones': []},
        {'id': 2, 'producto': null, 'nombre_libre': 'Diadema perlas doble', 'cantidad': 48,
         'cantidad_recibida': 0, 'precio_unitario': 1500, 'distribuciones': []},
        {'id': 3, 'producto': 9, 'producto_nombre': 'Termo acero', 'cantidad': 6,
         'cantidad_recibida': 0, 'precio_unitario': 22000, 'distribuciones': []},
      ],
    };

Map<String, dynamic> revision({bool mayoreo = true}) => {
      'a_credito': false,
      'mayoreo': {'activo': mayoreo, 'desde': 6},
      'destinos': [
        {'id': '1', 'nombre': 'Tienda Centro', 'es_bodega': false},
        {'id': '2', 'nombre': 'Tienda Norte', 'es_bodega': false},
        {'id': 'bodega', 'nombre': 'Bodega central', 'es_bodega': true},
      ],
      'categorias': [{'id': 5, 'nombre': 'Accesorios cabello'}],
      'lineas': [
        {'detalle_id': 1, 'nombre': 'Balaca terciopelo negra', 'codigo_proveedor': 'PRV-0102',
         'estado': 'parecido', 'producto': null,
         'parecidos': [{'id': 7, 'nombre': 'Balaca terciopelo', 'precio_venta': 2500, 'precio_compra': 600,
                        'existencias': {'1': 12}}]},
        {'detalle_id': 2, 'nombre': 'Diadema perlas doble', 'codigo_proveedor': 'PRV-0117',
         'estado': 'nuevo', 'producto': null, 'parecidos': [],
         'categoria_sugerida': {'id': 5, 'nombre': 'Accesorios cabello', 'razon': 'Como 3 productos'}},
        {'detalle_id': 3, 'nombre': 'Termo acero', 'codigo_proveedor': '', 'estado': 'tienes', 'por': 'orden',
         'producto': {'id': 9, 'nombre': 'Termo acero', 'precio_venta': 39900, 'precio_compra': 21000,
                      'existencias': {'1': 1}}},
      ],
    };

void main() {
  test('el barrido: lo que tienes queda unido; lo parecido espera; lo nuevo con su categoría', () {
    final rc = Recepcion(orden(), revision());
    final [balaca, diadema, termo] = rc.lineas;
    expect(termo.eleccion, Eleccion.unir);
    expect(termo.r.venta, 39900, reason: 'trae el precio de hoy');
    expect(balaca.eleccion, Eleccion.pendiente);
    expect(diadema.esNuevo, isTrue);
    expect(rc.nombreCategoria(diadema), 'Accesorios cabello');
    expect(porDecidir(rc), 1);
    expect(errorPaso2(rc), contains('Falta decidir'));

    unir(balaca, balaca.parecidos.first);
    expect(balaca.r.venta, 2500);
    expect(balaca.existencias, {'1': 12});
    expect(errorPaso2(rc), isNull);
    expect(codigosNuevos(rc), 1);
  });

  test('precios: los % solo llenan los vacíos, avisa pérdidas y la sugerencia si subió el costo', () {
    final rc = Recepcion(orden(), revision());
    final [balaca, diadema, termo] = rc.lineas;
    unir(balaca, balaca.parecidos.first);
    expect(errorPaso3(rc), 'Falta 1 precio.');
    expect(gananciaASinPrecio(rc, 100), 1);
    expect(diadema.r.venta, 3000);
    expect(termo.r.venta, 39900, reason: 'no toca el que ya tenía precio');
    expect(subioCosto(termo), isTrue);
    final (pct, precio) = sugerenciaPrecio(termo)!;
    expect(pct.round(), 90);
    expect(precio, 41800);

    diadema.r.venta = 1000;
    expect(pierdes(diadema), isTrue);
    diadema.r.venta = 3900;
    diadema.r.mayoreo = 4000;
    expect(errorPaso3(rc), contains('por mayor'));
    diadema.r.mayoreo = null;
    expect(mayoreoMenos(rc, 15), 3);
    expect(diadema.r.mayoreo, 3300);
    expect(errorPaso3(rc), isNull);
  });

  test('a dónde va: todo a bodega si no se toca, sin pasar de lo que llegó', () {
    final rc = Recepcion(orden(), revision());
    final diadema = rc.lineas[1];
    expect(diadema.r.reparto, {'bodega': 48});
    expect(errorPaso4(rc), isNull);
    ponerEn(diadema, 'bodega', 0);
    ponerEn(diadema, '1', 12);
    ponerEn(diadema, '2', 100);
    expect(diadema.r.reparto, {'1': 12, '2': 36}, reason: 'no deja pasar de 48');
    ponerEn(diadema, '2', 12);
    expect(sinRepartir(rc), 24);
    expect(errorPaso4(rc), contains('faltan 24'));
    restoABodega(diadema);
    expect(diadema.r.reparto, {'1': 12, '2': 12, 'bodega': 24});
    mitadEntreTiendas(rc);
    expect(rc.lineas[2].r.reparto, {'1': 3, '2': 3});
    expect(rc.lineas[0].r.reparto, {'1': 5, '2': 5});
  });

  test('confirmar: el cuerpo lleva unir, nombre, categoría, libreta, faltante y el pago de contado', () {
    final rc = Recepcion(orden(), revision());
    final [balaca, diadema, termo] = rc.lineas;
    unir(balaca, balaca.parecidos.first);
    diadema.nombre = 'DIADEMA PERLAS DOBLE';
    diadema.r.venta = 3900;
    termo.r.cantidad = 4;
    termo.r.reparto = {'1': 4};
    termo.r.noLlega = true;
    expect(primerPasoConError(rc), isNull);
    final c = cuerpoPasos(rc, pago: {'metodo_pago': 'efectivo', 'de_caja': true});
    final l = c['lineas'] as Map;
    expect(l['1'], containsPair('unir_a', 7));
    expect(l['1'], containsPair('codigo_proveedor', 'PRV-0102'));
    expect(l['2'], allOf(containsPair('nombre', 'DIADEMA PERLAS DOBLE'), containsPair('categoria', 5)));
    expect(l['3'], allOf(containsPair('faltante', 'no_llega'), containsPair('cantidad', 4.0)));
    expect(c['metodo_pago'], 'efectivo');

    final credito = Recepcion({...orden(), 'a_credito': true}, revision());
    expect(cuerpoPasos(credito, pago: {'metodo_pago': 'efectivo'}).containsKey('metodo_pago'), isFalse);
  });

  test('sin mayoreo no se manda precio por mayor', () {
    final rc = Recepcion(orden(), revision(mayoreo: false));
    for (final p in rc.lineas) {
      p.r.venta = 5000;
      p.r.mayoreo = 4000;
      crearNuevo(p);
      p.r.venta = 5000;
    }
    expect(rc.mayoreo, isFalse);
    final l = cuerpoPasos(rc)['lineas'] as Map;
    expect((l['1'] as Map).containsKey('precio_mayoreo'), isFalse);
  });
}
