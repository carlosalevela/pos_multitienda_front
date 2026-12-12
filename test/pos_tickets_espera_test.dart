// Tickets en espera del POS: dejar una venta aparte, atender a otro,
// recuperarla y que sobreviva a cerrar y abrir la app.

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_multitienda_app/models/producto.dart';
import 'package:pos_multitienda_app/providers/pos_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Producto _p(int id, String n, double precio, {double? mayor}) => Producto(
    id: id, nombre: n, precio: precio, categoria: 'Accesorios', stockActual: 10,
    precioMayoreo: mayor, manejaMayoreo: mayor != null, umbralMayoreo: mayor != null ? 6 : null);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('dejar en espera, atender a otro y recuperar con su cliente', () async {
    SharedPreferences.setMockInitialValues({});
    final pos = PosProvider();
    pos.agregarAlCarrito(_p(1, 'Billetera', 12000));
    pos.agregarAlCarrito(_p(2, 'Termo', 35000, mayor: 30000));
    pos.incrementar(1);
    pos.alternarMayoreo(1);
    expect(pos.total, 12000 + 2 * 30000);

    final ok = pos.parquearTicket(clienteSnap: {'id': 7, 'nombre': 'Sebastian'}, separadosCliente: 1);
    expect(ok, isTrue);
    expect(pos.carrito, isEmpty, reason: 'el carrito queda libre');
    expect(pos.numTicketsParkados, 1);

    // Otro cliente compra mientras tanto.
    pos.agregarAlCarrito(_p(3, 'Gorra', 18000));
    final snap = pos.restaurarTicket(0, clienteSnapActual: null);
    expect(snap!.clienteSnap!['id'], 7);
    expect(snap.separadosCliente, 1);
    expect(pos.carrito.map((i) => (i.producto.nombre, i.cantidad)), [('Billetera', 1), ('Termo', 2)]);
    expect(pos.total, 12000 + 2 * 30000, reason: 'el por mayor a mano se conserva');
    expect(pos.numTicketsParkados, 1, reason: 'la gorra quedó en espera, no se perdió');
    expect(pos.ticketsParkados.single.carrito.single.producto.nombre, 'Gorra');
  });

  test('la venta en espera sobrevive a cerrar y abrir la app', () async {
    SharedPreferences.setMockInitialValues({});
    final antes = PosProvider();
    antes.agregarAlCarrito(_p(1, 'Billetera', 12000));
    antes.parquearTicket(clienteSnap: {'id': 7, 'nombre': 'Sebastian'});
    await Future<void>.delayed(const Duration(milliseconds: 50)); // se guarda en segundo plano

    final despues = PosProvider();
    await despues.cargarTicketsGuardados();
    expect(despues.numTicketsParkados, 1);
    final t = despues.ticketsParkados.single;
    expect(t.carrito.single.producto.nombre, 'Billetera');
    expect(t.total, 12000);
    expect(t.clienteSnap!['id'], 7);
  });
}
