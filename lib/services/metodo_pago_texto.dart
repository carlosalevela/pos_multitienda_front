// lib/services/metodo_pago_texto.dart
//
// Cómo se escribe un método de pago en los recibos (impresora y PDF).
// Antes cada recibo tenía su lista y lo que no conocía salía como
// «Efectivo»: una venta a crédito, un saldo a favor o un abono pagado con
// varios métodos se imprimían como si fueran efectivo.

/// [corto]: para columnas angostas del cierre de turno.
String textoMetodoPago(String? metodo, {bool corto = false}) {
  final m = (metodo ?? '').trim();
  if (m.isEmpty) return 'Efectivo';
  final k = m.toLowerCase();
  final t = switch (k) {
    'efectivo' => ('Efectivo', 'Efectivo'),
    'tarjeta' => ('Tarjeta', 'Tarjeta'),
    'transferencia' => ('Transferencia', 'Transf.'),
    'nequi' || 'daviplata' => ('Nequi / Daviplata', 'Nequi'),
    'mixto' => ('Pago mixto', 'Mixto'),
    'credito' => ('Crédito', 'Crédito'),
    'bono' => ('Bono', 'Bono'),
    'bono_efectivo' => ('Bono + Efectivo', 'Bono+Ef.'),
    'bono_tarjeta' => ('Bono + Tarjeta', 'Bono+Tar.'),
    'bono_transferencia' => ('Bono + Transferencia', 'Bono+Tra.'),
    'nota_credito' => ('Nota crédito', 'N.Crédito'),
    'saldo_favor' => ('Saldo a favor (bono)', 'A bono'),
    'devolucion' => ('Cambio (lo devuelto)', 'Cambio'),
    'separado' => ('Saldo a favor (separado)', 'A favor'),
    'otra_tienda' => ('De otra tienda (ya pagado)', 'Otra tienda'),
    _ => null,
  };
  if (t != null) return corto ? t.$2 : t.$1;
  // Ya viene escrito para leer (p. ej. «Efectivo + Transferencia»).
  if (m.contains(' ') || m.contains('+')) return m;
  final limpio = m.replaceAll('_', ' ');
  return limpio[0].toUpperCase() + limpio.substring(1);
}
