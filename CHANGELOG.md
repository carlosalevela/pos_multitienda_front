# Cambios

## 1.6.2

### Contabilidad en el celular (nuevo)
- Dashboard nuevo para Día, Mes y Año; Semana y Rango siguen con la vista de siempre.
- Lo vendido comparado con el período anterior (el mismo día de la semana pasada, el mes pasado hasta el mismo día, el año pasado).
- **Ganancia real**: lo vendido menos cambios y devoluciones, costo de la mercancía, gastos y averías, con la cascada de en qué se va la plata.
- Por dónde entró la plata (ventas + abonos + diferencias cobradas en cambios), con los bonos y el crédito aparte porque no son plata nueva.
- Cierres de caja del período: exactos, sobrantes y faltantes.
- Por hora (día), calendario (mes: tocar un día lo abre) y mes a mes con tabla (año: tocar un mes lo abre).
- Productos que más ganancia dejan, quién vendió, y movimientos (abonos, cambios, devoluciones, gastos, separados) con su detalle.
- Avisos solo cuando algo se sale de lo normal: faltantes, meses en rojo, cajas abiertas, devoluciones con plata altas.
- Una sola consulta al servidor por pantalla. El cajero sigue con su vista (el panel muestra costos y ganancias).

### Contabilidad: datos correctos
- Al cambiar de tienda o de fecha rápido, una respuesta lenta de la tienda anterior ya no reemplaza a la nueva; mientras carga no se ven los datos de otra tienda.
- Histórico del día y el período de Finanzas se mantienen al cambiar de tienda (antes volvían a hoy / este mes).
- Los mejores clientes del día y los del mes ya no se pisan entre sí. Se quitaron pedidos repetidos al servidor.
- Ventas "bono + efectivo/tarjeta/transferencia": si había dos o más el mismo día, el resumen del día, mes y rango contaba solo la última.
- Los cambios ya no se restan de lo vendido como si fueran ventas perdidas: se resta solo la diferencia (y suman si el cliente pagó más). Afecta día, mes, año, estado de resultados, comparativo, punto de equilibrio, vendedores y Excel. Se muestran como "Cambios y devoluciones".
- Cuadre de efectivo del día y del rango con la regla del cierre: los cambios no restan plata, suma lo cobrado en cambios en efectivo, y solo restan los gastos pagados en efectivo.
- Flujo de caja: la plata devuelta es solo la que de verdad se le entregó al cliente.
- Balance del mes: los gastos se restaban dos veces en la utilidad operativa.

### Cierre de caja más claro
- Ticket y PDF del cierre con el cuadre completo: base + lo que entró = debía haber, lo contado, el sobrante o faltante, y el efectivo a entregar (contado − base) diciendo si incluye un sobrante.

### Aviso de versión nueva
- Barra discreta arriba cuando hay una versión nueva, en todas las pantallas y roles; se revisa cada 15 minutos con la app abierta.
- La ventana de actualizar dice qué trae. Con una venta o un cierre en curso no deja instalar; si la versión es obligatoria, la pide al terminar.

### Para actualizar el servidor
Archivos: `contabilidad/panel.py` (nuevo), `contabilidad/views.py`, `contabilidad/urls.py`, `ventas/metodos.py`, `devoluciones/models.py`, `configuracion/views.py`. Sin migraciones nuevas.

## 1.6.1

### Cierre de caja: ventas mixtas bien contadas en todos los reportes
- Una sola regla para repartir las ventas por medio de pago: la parte de cada medio de una venta mixta va a su medio, y en "bono + medio" la parte del bono va a "Pagado con bonos". Efectivo + tarjeta + transferencia + bonos (+ crédito) = total de ventas en todos los reportes.
- Registro de movimiento diario: la fila TRANSFERENCIAS suma la parte por Nequi/transferencia de las ventas mixtas y la pone en su columna (antes caía en Bancolombia).
- El registro diario es el mismo en el paso 4 del cierre, la tarjeta de caja cerrada, el historial de cierres y Formatos Diarios (antes eran copias distintas).
- PDF del cierre: "Ingresos por cuenta" ya no le carga a Nequi la parte en efectivo de una venta mixta; las horas de las ventas salen en hora de Colombia.
- "Valor a entregar" = efectivo contado menos la base (incluye el sobrante o descuenta el faltante), en el PDF, el ticket y los reportes.
- Revisión antes de cerrar, detalle del cierre y ticket: ya no muestran "Mixto" como un medio aparte.
- Reportes de contabilidad (día, mes, rango, por vendedor y flujo de caja) con el mismo reparto por medio.

### Memorandos con el formato de la empresa
- El PDF sale con el formato de la administración: encabezado centrado, Asunto/Fecha/Para/De/Lugar, párrafos, "Por lo anterior, se solicita", cierre, Atentamente y constancia de recibido (con dos testigos por si no firma), en una sola hoja.
- Al elegir el motivo, el texto se llena con el modelo de la empresa; solo se escribe lo propio del caso. Todo se puede editar antes de guardar.
- Los párrafos del centro comercial (y la multa de Unicentro) salen solo si el Lugar lo menciona.
- Los memorandos viejos también salen con el formato nuevo.

### Para actualizar el servidor
Migración nueva: `nomina/0002_memorando_formato_empresa`.

## 1.6.0

### Diseño para celular (nuevo)

**Clientes**
- Lista nueva con tarjetas de resumen, filtros, orden y búsqueda.
- Cada cliente muestra lo que debe (separados y crédito).
- Botones para llamar y escribir por WhatsApp, con mensajes listos.
- Formulario de cliente rediseñado.
- Detalle por pestañas: Separados, Crédito, Compras y Datos.
- Las tiendas cargan más rápido; al cambiar de empresa o tienda ya no hay que recargar.

**Compras**
- Órdenes, proveedores y cuentas por pagar en el celular.
- Nueva orden por pasos, con escáner de código de barras por cámara.
- Compra de contado o a crédito; el gasto se crea solo cuando se paga.
- Recibir mercancía, registrar pagos y ver o imprimir los PDF desde el celular.

**Devoluciones**
- Lista con resumen: devuelto, cobrado y unidades a averías.
- Nueva devolución o cambio en 4 pasos:
  1. Venta: escanear el ticket o buscarla.
  2. Qué trae: indicar si viene bien o dañado.
  3. Devolución o cambio.
  4. La plata.
- Venta a crédito: lo devuelto abona primero a la deuda.

**Separados**
- Lista con vencidos, por vencer y por entregar; cada separado con su barra de lo pagado.
- Abonar con botones rápidos y pago en dos métodos.
- Cambiar producto solo por uno de igual o mayor valor.
- Cancelar ya no devuelve plata: lo abonado queda en un **bono a nombre del cliente**, que se le puede enviar por WhatsApp o imprimir.
- Botón **"Marcar entregado"** cuando el cliente recoge.
- Nuevo separado desde la misma pestaña, en 3 pasos.
- Recordatorios por WhatsApp eligiendo a quién se le manda, incluidos los vencidos.

### Cierre de caja
- Al cerrar caja se envía el formato correcto de Formatos Diarios.
- Mensaje de WhatsApp nuevo (plantillas `cierre_turno_v4` / `cierre_turno_v5`):
  - Las ventas por método suman exacto el total, incluidas las mixtas y las pagadas con bono.
  - Ingreso de separados y abonos van en líneas aparte; venta de bonos y cobrado en cambios también.
  - Cuadre paso a paso: base + entró − salió = debía haber.
  - Resultado: cuadre, faltante o sobrante.
  - "Efectivo a entregar" = lo contado menos la base.
  - Mientras Meta no aprueba la plantilla nueva, se sigue enviando la v3.
- Se corrigió en el mensaje anterior:
  - Las ventas mixtas no salían.
  - Lo pagado con bono se sumaba a tarjeta o transferencia.
  - El total a entregar no tenía en cuenta el faltante.

### Arreglos de dinero y stock
- **Devoluciones:**
  - En ventas a crédito, lo devuelto abona primero a la deuda (antes se devolvía la plata y además se descontaba de lo que debía).
  - Lo que vuelve en buen estado va al stock; lo dañado va a averías.
  - Efectivo solo con caja abierta; la cuenta destino se valida.
- **Separados:**
  - Cambiar producto ya no infla el stock.
  - No se puede abonar en efectivo sin caja abierta.
  - Las cuentas de transferencia y tarjeta se validan.
- **Anular ventas:**
  - Ya no se puede anular una venta de un turno cerrado.
  - Al anular una venta pagada con bono, el bono recupera su saldo.
  - Si se anula la venta de un bono, ese bono queda cancelado.
  - No se puede anular una venta que tenga devoluciones (antes duplicaba el stock).
- **Bonos:**
  - Solo se venden con la caja abierta.
  - Un bono ya no sirve en otra empresa.
  - El admin ya puede cancelar bonos.
- **Compras:** el pago a proveedores se valida (fecha, método y caja).

### Nómina (nuevo)
- Quincenas de nómina o temporal, con salud, pensión, auxilio de transporte, robos y adelantos.
- Pagos en partes.
- PDF de la planilla, del desprendible y del mes.
- Liquidación de salida.
- Documentos y memorandos por persona.

### Otros
- Imprimir desde el celular funciona (antes los recibos no salían).
- Escáner por cámara.

### Para actualizar el servidor
Migraciones nuevas: `devoluciones/0009`, `devoluciones/0010`, `clientes/0010`, `clientes/0011` (y `nomina/0001` si no se había aplicado).
