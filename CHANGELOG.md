# Cambios

## 1.6.3

### Lector de código de barras
- **Escanear ya no mete el producto equivocado.** Antes la búsqueda del código traía también productos por nombre y por precio, sin orden, y el POS, Separados, Compras y Etiquetas agregaban el primero. Ahora se busca solo el código exacto: si es uno se agrega, si varios productos tienen el mismo código sale una lista para escoger (con stock de la tienda), y si no existe dice "Código no encontrado".
- **Códigos repetidos:** aviso en Inventario ("11 códigos repetidos en 42 productos") y pantalla para corregirlos (escribir o generar un código nuevo).
- **Se permiten códigos repetidos.** Hay almacenes que usan un mismo código para todos los productos de un precio (todos los de $44.900 llevan el mismo). Se pueden guardar así, también al importar desde Excel, y al escanear sale la lista de los productos con ese código para escoger uno.
- **Cámara en el POS del celular** (se queda abierta para escanear varios seguidos, con linterna) y en Etiquetas.
- Con una ventana abierta el escaneo lo atiende solo esa ventana (en Etiquetas, lote de etiquetas y orden de compra se podía agregar dos veces).

### Recibos en PDF (nuevo diseño)
- Venta, separado, abono, cambio/devolución y bono de saldo a favor con un solo estilo, limpio y del largo justo (antes eran una tira de 1,5 m casi toda en blanco).
- **El recibo de venta dice cómo se pagó, parte por parte** ("Bono BON-7QZS5G $25.000 + Efectivo $12.500") y lo que le quedó al bono; antes faltaba el efectivo.
- **El botón "Cobrar" (sin imprimir) también guarda el recibo.** Antes solo se guardaba al cobrar e imprimir: en noviembre había 2 recibos de 32 ventas.
- El PDF del cierre de caja y el registro diario se quedan igual.

### Orden de compra, recepción, cotización y reporte del día (nuevo diseño)
- Los cuatro documentos tamaño carta tienen el mismo estilo que los recibos: nombre de la tienda, tipo de documento, número, recuadros con lo importante, tablas limpias y la plata como $100.000 (antes salía $100,000).
- **Orden de compra:** muestra el estado (pendiente, recibida o cancelada), si es a crédito y cuándo vence, los productos nuevos y en qué tienda va cada parte. Tiene firmas de quien la hizo, quien la aprueba y el proveedor.
- **Recepción:** muestra el margen de cada producto, el valor a precio de venta, el código y el stock después de recibir. Tiene firmas de quien entrega y quien recibe.
- **Las órdenes largas pasan de hoja.** Antes todo iba en una sola hoja y lo que no cabía se perdía. Ahora el encabezado de la tabla se repite y cada hoja lleva su número.
- **Cotización:** muestra el precio por mayor o especial ("antes $55.000"), cuánto se ahorra el cliente y hasta qué fecha vale. **En el celular ahora abre** (antes no pasaba nada al tocar el botón).
- **Reporte del día:** cómo entró la plata y a qué cuenta, lo más vendido, cada venta con su hora y su vendedor, los cambios con lo que cobraron o devolvieron en caja, los abonos, los gastos y el neto del día.

### Documentos
- En el celular: nombres claros ("Cierre de caja · turno #78"), por día, filtros por tipo, "Todos los equipos" / "Este teléfono", y el PDF se ve en la app con botones para imprimir o compartir por WhatsApp. Antes en el celular abrir un documento no hacía nada.
- Servidor: los administradores no veían ni podían abrir los documentos guardados; ya pueden. La lista ya no trae los PDF completos (más rápida) y no muestra repetidos; un documento que se vuelve a subir se reemplaza.
- En Android los PDF se guardaban en una sola carpeta con barras en el nombre; ahora por tienda, tipo, año y mes.
- **Buscador:** por número (FAC-38 encuentra FAC-000038), separado, turno ("turno 7") o persona, y resalta lo encontrado.
- **Compartir con un toque** desde cada fila, sin abrir el documento. Cada día dice cuántos documentos tiene.
- **Filtros:** los dos tipos con más documentos a la vista y el resto en "Más" (antes se cortaban en la orilla). Los tipos sin documentos salen apagados.
- **Vista previa nueva:** todas las páginas (antes solo la primera), con zoom (pellizcar o los botones − y +) y "página 1 de 2". Dice si es un recibo de 80 mm o una hoja carta. Tiene Compartir, Imprimir y "Guardar aquí", que deja una copia en el teléfono para verla sin internet.
- **Las cotizaciones quedan guardadas** en Documentos (antes se perdían al cerrarlas).
- **Documentos sin subir:** si no hay internet al guardar, el PDF queda pendiente y se sube solo al volver a entrar o con "Subir ahora". Antes ese documento nunca llegaba al servidor y el administrador no lo veía.
- **Errores dichos claro:** "Sin conexión con el servidor", "La sesión venció", "El servidor tuvo un error", "El archivo está dañado", cada uno con Reintentar. Antes todo decía "no se pudo conectar", y si fallaba la lectura en el teléfono la pantalla se quedaba cargando para siempre.
- **"Ver más antiguos":** la lista ya no se queda solo en los 200 documentos más nuevos.
- **Servidor:** solo acepta PDF de verdad (antes guardaba páginas de error o archivos cortados que después no abrían) y solo tipos conocidos. Un documento que se vuelve a subir queda con la fecha nueva (antes aparecía en el día de la primera vez). Un filtro mal escrito responde con el motivo en vez de un error 500. Los nombres con tilde o eñe se descargan bien.

### Flujo de caja (nuevo diseño en el computador y números corregidos)
- **Faltantes y sobrantes por separado.** Antes se sumaban y un sobrante tapaba un faltante: en noviembre salía "−$16.200" cuando en realidad faltaron $50.000 (turnos #73 y #78) y sobraron $33.800 (#76). También en el celular.
- **Cuadra con la caja, turno por turno.** Los cambios y devoluciones se cuentan en el turno en que se hicieron (antes, en el turno de la venta original). Ahora suma también los abonos a créditos, los ingresos manuales y los separados cancelados. Los turnos abiertos después de las 7 p. m. ya no salen con la fecha del día siguiente.
- **Cómo entró la plata:** una barra con efectivo, tarjeta y transferencia, y cuánto fue ventas, compra de bonos, abonos y cobros de cambios. Lo pagado con bonos se muestra aparte porque no es plata nueva.
- **Turnos con los descuadres primero** (o por fecha). Cada uno muestra efectivo, otros medios, lo que salió, el flujo y cómo cerró ("Faltó $30.000", "Sobró $33.800", "Exacto", "Abierta"). También marca "sin base" y los turnos de varios días ("9 → 14 nov"). Al tocar un turno se ve su detalle y el cuadre del cajón.
- Con todas las tiendas, la tabla dice de qué tienda es cada turno. Si hay cajas abiertas sale un aviso. Si el servidor falla lo dice (antes salía "Sin sesiones en el período").
- **El Excel** sale con las mismas columnas y totales que la pantalla. Antes usaba una copia aparte de la cuenta, con los mismos errores.

### Contabilidad en el celular (nuevo)
- Semana y Rango también con el Dashboard nuevo: una barra por día; tocarla abre el día.
- La semana se compara con la semana pasada y el rango con los mismos días antes del rango.
- Un solo encabezado: la tienda que se está viendo va en la barra de la app, debajo de "Contabilidad" ("Todas las tiendas ▾"); al tocarla sale la lista de tiendas desde abajo. Se quitó el segundo encabezado con el título repetido. El cajero ve su tienda sin poder cambiarla.
- En el computador, junto al total de ventas del día, mes y rango, se ven los bonos vendidos aparte.

### Finanzas, Productos, Clientes y Tiendas en el celular (nuevo)
- Todas con período (semana, mes, año, rango) con flechas, y la tienda de la barra de arriba. Al cambiar de tienda no se mezclan los datos.
- **Finanzas:** estado de resultados paso a paso (ventas, cambios, costo, margen bruto, gastos por categoría, averías, ganancia; bonos vendidos aparte). Punto de equilibrio explicado: si no hay gastos fijos registrados lo dice, y se puede probar con un valor ("necesitas vender $X, vas en $Y"). **Flujo de caja por turno** (estaba hecho pero no se podía abrir): entradas, salidas y diferencias, con los turnos con sobrante o faltante primero. Cuentas de cada tienda.
- **Productos:** ahora con período (antes mostraba todo desde siempre). Los que más se venden, los que más ganancia dejan y los que hay que revisar (margen bajo o sin costo). Avisa cuántos productos no tienen precio de compra y cuáles son.
- **Clientes:** los que más compran en el período (avisa si casi todo se vende a "Consumidor final") y la cartera a crédito con lo que debe cada uno, desde cuándo y un botón para cobrar por WhatsApp.
- **Tiendas:** una tarjeta por tienda ordenadas por ganancia, con su parte del total, vendido, ventas, ticket, cambios y los bonos vendidos aparte. Salen también las tiendas sin ventas.
- Servidor: el comparativo de tiendas no mostraba una tienda con gastos y sin ventas (su pérdida no se veía en los totales); ahora salen todas.

### Ventas en el celular (nuevo)
- Lista del día con resumen (productos y bonos vendidos aparte), búsqueda por factura, cliente o bono, y filtros por medio de pago: cada venta sale en cada medio que usó (las mixtas y las de bono + efectivo ya no se pierden en el filtro).
- Cada venta muestra cómo se pagó ("Bono $25.000 + Efectivo $12.500", cuenta de la transferencia, lo que le quedó al bono). La compra de un bono sale marcada "BONO VENDIDO".
- Detalle de la venta con productos, pagos, quién vendió y el turno. Anular solo para el administrador y con la caja de ese turno abierta; si no se puede, dice por qué.
- Vendedores por semana, mes o rango: lo vendido en productos, ticket, bonos que vendió, medios de pago, cambios y el día a día. El cajero no ve esta parte (antes le salía con error).
- Si falla la conexión dice "no se pudo cargar" (antes parecía un día sin ventas). Al cambiar de tienda no se mezclan los datos.
- La lista de ventas carga mucho más rápido: 6 consultas al servidor sin importar cuántas ventas haya (antes unas 3 por venta).

### Bonos: compra de bonos y bonos redimidos por separado
- "Vendido" cuenta solo productos, también los pagados con bono (bonos redimidos). La compra de bonos va aparte: es plata que entró, pero no es venta hasta que se gaste. Antes se contaba dos veces (al vender el bono y al comprar con él) e inflaba la ganancia.
- Aplica en el Dashboard, día, semana, mes, año, rango, estado de resultados, comparativo, punto de equilibrio, vendedores y Excel. La plata nueva y el cuadre de efectivo sí incluyen la compra de bonos.

### Celular: un solo encabezado en todas las pantallas
- Separados, Devoluciones, Caja, Formatos Diarios y Configuración ya no repiten el título debajo de la barra de la app; el contenido empieza más arriba.
- Separados y Configuración muestran la tienda en la barra de la app. Devoluciones deja solo el chip del período. Formatos Diarios se actualiza deslizando hacia abajo (también cuando está vacío).

### Cierre de caja más claro
- **La tarjeta de caja dice de dónde sale cada número.** "Ventas del turno" muestra cuánto fue en efectivo, tarjeta, transferencia y bono. "Gastos" separa los pagados en efectivo. "Efectivo esperado" muestra base + ventas en efectivo + abonos + cambios cobrados − gastos − lo devuelto, y las líneas suman el total. Antes se veía "Ventas $120.000" y "Esperado $144.000" con base de $100.000 y no se entendía por qué no daba $220.000: lo pagado con tarjeta, transferencia o bono no entra al cajón.
- En el panel de cierre, "Abonos" incluye el abono inicial de cada separado (antes faltaba) y "Efectivo Sistema" se llama "Efectivo esperado", como en la tarjeta. La plata sale como $100.000.
- **El efectivo esperado de un turno ya cerrado es el mismo en todas las pantallas:** el que se guardó al cerrar. Antes el historial lo recalculaba con las reglas de hoy y no cuadraba con lo contado ni con la diferencia (turno #70: esperado $789.700, contado $779.700, diferencia $0).

### Para actualizar el servidor
Archivos: `caja/serializers.py`, `configuracion/views.py`, `contabilidad/panel.py`, `contabilidad/views.py`, `documentos/views.py`, `productos/serializers.py`, `productos/urls.py`, `productos/views.py`, `ventas/metodos.py`, `ventas/serializers.py`, `ventas/views.py`. Sin migraciones nuevas: solo reiniciar el servidor. Primero el servidor y después la app.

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
