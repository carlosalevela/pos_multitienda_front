# Cambios

## 1.6.7

### Entrada con el cielo de la hora
- **El login cambia con la hora:** verde clarito al amanecer, cálido al mediodía, naranja al atardecer y verde oscuro con luna y estrellas de noche. Los colores pasan poco a poco y se revisan cada minuto y al volver a la app. El saludo, el título y el mensaje del día también cambian («¿Cerramos bien el día?» de noche).
- **Computador:** el cielo ocupa toda la pantalla con la tiendita en las colinas; el saludo y la fecha con la hora a la izquierda y la tarjeta para entrar a la derecha. En pantallas más angostas todo queda en el centro.
- **Celular:** la bienvenida, el formulario y la pantalla de la huella usan el mismo cielo arriba y la tarjeta clara abajo.

### Cliente nuevo en el POS (computador)
- **Más fácil de llenar:** nombre, apellido y celular (lo que se buscó ya llega puesto); la cédula es opcional. A la derecha, consejos para el cajero (pedir el celular para el recibo por WhatsApp, cuándo vale la pena la cédula) y abajo «Así queda» con el cliente como se va a guardar. El límite de crédito va en «Más datos». Si el celular ya es de otro cliente, avisa y deja elegirlo en vez de crear uno repetido. Los errores del servidor salen en palabras del cajero.
- **Corregido:** crear un cliente sin cédula salía «This field is required». Ahora la cédula es opcional de verdad (también en el servidor); si se escribe, sigue sin poder repetirse.

## 1.6.6

### Entrar con huella (celular Android)
- **Después de entrar con contraseña** la app pregunta una vez: «¿Entrar con tu huella la próxima vez?». Para activarla se pide el dedo una vez.
- **Con la huella activa**, al abrir la app sale «Hola, Ana» y la ventana de huella del celular se abre sola. También la pide si la app estuvo más de 5 minutos fuera. Siempre queda «Entrar con contraseña» y «¿No eres Ana? Cambiar de usuario».
- **La huella no sale del celular** y la contraseña no se guarda: la huella solo abre la sesión que ya estaba guardada. Si pasan más de 7 días sin abrir la app, pide la contraseña una vez y la huella sigue activa.
- **Mi cuenta:** interruptor «Entrar con huella». «Cerrar sesión» ofrece «Bloquear» (vuelves con la huella) o «Cerrar sesión del todo» (quita la huella).
- **La sesión queda cifrada en el celular** (antes quedaba sin cifrar); la que ya estaba guardada se pasa sola, sin pedir entrar de nuevo.

### Cliente y separado en el POS (computador)
- **«¿A nombre de quién?»** reemplaza «Asociar cliente»: al abrir ya muestra los últimos clientes atendidos. Busca por nombre, apellido, cédula o celular, sin importar las tildes («maria» encuentra a «María»). Cada cliente dice si tiene separados abiertos, cuánto debe a crédito o su nivel. Se maneja con flechas y Enter.
- **Cliente nuevo en la misma ventana:** solo nombre y celular (lo que se buscó ya llega puesto). Cédula y límite de crédito en «Más datos». Si el celular ya es de otro cliente, avisa y deja elegirlo en vez de crear uno repetido.
- **Nuevo separado en una ventana ancha:** a la izquierda los productos (llegan del carrito; se busca o escanea más, sin pasar del stock); a la derecha el cliente (se puede cambiar), plazo de 15, 30 o 45 días u otra fecha, el abono con botones rápidos, el método de pago con la cuenta, y lo que le queda por pagar. El botón dice qué falta («Falta el abono inicial», «No hay caja abierta…»). El precio es el del carrito y ya no se edita a mano.
- **Calendario verde** para «Otra fecha» (también en el celular): pinta de hoy a la fecha límite, dice «en 7 días», no deja días pasados y se elige con un clic.
- **El cliente en el carrito:** una sola franja debajo de «Lo que lleva el cliente». Sin cliente, «＋ Agregar cliente · opcional»; con cliente, franja verde con el nombre bien escrito, el celular, los separados abiertos, lo que debe y el descuento por nivel, más «Cambiar» y ✕. Ya no sale el aviso naranja aparte.
- **Recibo del separado: No imprimir · Solo cliente · Cliente + comercio.** Se recuerda la última opción. Cada copia dice de quién es: la del cliente recuerda hasta cuándo recoger y pagar; la del comercio trae el celular en grande y la firma del cliente («Acepto la fecha límite de este separado»). Sin impresora térmica sale un PDF con una hoja por copia.
- **Las tarjetas de producto del POS muestran siempre cuántas unidades hay** («12 und»); en ámbar «Quedan 3» cuando está en el mínimo.

### Devolución o cambio en el computador
- **Una ventana nueva y ancha** (en el POS y en Devoluciones). Primero la venta: se escanea el ticket, se escribe la factura o se elige de la lista del día (flechas y Enter). Chips «Hoy», «Ayer» y «Otro día»; si lo escrito no está en ese día, «Buscar en todas las fechas». Si la venta ya se devolvió completa, lo dice y la marca.
- **Después, en dos columnas:** a la izquierda qué trae el cliente (cuántas, sin pasar de lo vendido, y si viene Bien o Dañado con una nota); a la derecha Devolución o Cambio, qué hacer con lo que se le debe (devolver la plata o bono, según lo que permita la tienda), el método con la cuenta, «Entregó» y las vueltas, y la autorización (motivo, quién autoriza y contraseña) cuando la tienda la pide.
- **En un cambio** se busca o escanea lo que se lleva (sin pasar del stock) y se ve «Trae − Se lleva = Paga / Le sobra». Si a la tienda solo le sirven cambios por igual o más, lo avisa.
- **El botón de abajo dice qué falta** o lo que va a pasar («Registrar devolución · entrega $24.000», «Hacer el cambio · cobra $40.000»). Comprobante: No imprimir · Imprimir.
- **Calendario verde para fechas pasadas** al buscar ventas (devoluciones, contabilidad y resumen del día): atajos Hoy, Ayer y Hace una semana; no deja días futuros.

### Vaciar el carrito
- **«¿Vaciar el carrito?»** muestra qué se va a borrar (hasta 3 productos y «y N más»), las unidades, el cliente y el total.
- **«Dejar en espera»** guarda la venta en una pestaña para atender a otro cliente; «Vaciar» borra todo, también el cliente. Esc cancela.
- Al traer una venta en espera, el cliente vuelve con lo que debe.

### Inventario: productos nuevos que ya existen y llegadas en el Excel
- **Plantilla de inventario:** cada fila de «Productos nuevos» que se parezca a un producto que ya tienes pregunta «Es este» (las unidades se suman a ese, con su código y su precio) o «Es otro: crear nuevo». No deja guardar hasta decidir. Solo avisa cuando tiene las mismas palabras que el otro o es casi igual letra por letra: «BAMBAS SATIN» y «BAMBAS PANA» son diseños distintos.
- **Excel de inventario: hoja nueva «Llegadas de mercancía»** con lo que entró: productos creados uno por uno, importados de Excel, compras recibidas (con el proveedor), productos nuevos de la plantilla y entradas «Llegó mercancía». Trae cantidad, costo y valor. Esas entradas ya no salen en «Ajustes y Transferencias».
- Los productos nuevos de la plantilla quedan en el historial como **entrada** (llegada), no como ajuste.

### Órdenes y Cuentas por pagar (computador)
- **Órdenes:** arriba, lo que falta por recibir, lo que llegó a medias, lo recibido este mes y lo que se debe a crédito. Buscador por proveedor, número o producto, y filtros Por recibir · Llegó una parte · Recibidas · Canceladas · Todas.
- Cada orden dice **a dónde va** (o «Se decide al recibir»), **cómo se paga** y si tiene la factura. Las que llegaron a medias muestran cuánto llegó; las que llevan más de 15 días sin recibir se marcan en rojo.
- Al elegir una orden: lo que se pidió y lo que llegó por producto, la factura (verla o subirla), «Recibir mercancía», PDF de la orden y Cancelar (solo si no ha llegado nada).
- **Cuentas por pagar** agrupada por proveedor y plegable: lo vencido primero y en rojo («hace 12 días»), lo que vence en 7 días en amarillo, a dónde fue la mercancía y «Pagar». Aparte, lo pedido a crédito que todavía no llega. La pestaña avisa cuántas hay vencidas.
- **Corregido:** quien tiene una tienda asignada no veía las órdenes nuevas (sin tienda); ahora ve también esas y las que se repartieron a su tienda.

### Nueva orden de compra (computador)
- **Solo el pedido:** pantalla completa con la factura PDF a la izquierda y, a la derecha, proveedor, contado o crédito (con fecha para pagar), notas y los productos leídos. Solo se cambia la cantidad; precios de venta, categorías y reparto se deciden al recibir.
- Cada producto dice **«Ya lo tienes»** (lo reconoce el código del proveedor) o **«Por revisar»**. Al cambiar de proveedor se vuelve a revisar sin perder las cantidades.
- **Agregar producto** a mano si no venía en la factura. El PDF queda guardado con la orden para compararlo al recibir.

### Recibir mercancía en 5 pasos (computador)
- **① Lo que llegó · ② Productos · ③ Precios · ④ A dónde va · ⑤ Confirmar.** El botón verde solo avanza cuando el paso está completo y dice qué falta.
- **Lo que no llegó:** en cada producto se elige «Llega después» o «Ya no llega». Si ya no llega, la orden se cierra y solo se debe lo que llegó.
- **Productos parecidos:** la app busca en el inventario los que se parecen y pregunta «Es el mismo: unir» o «Es otro: nuevo». Los nuevos traen la categoría sugerida.
- **Libreta de códigos del proveedor:** al recibir se guarda el código del proveedor de cada producto; en la próxima orden se reconoce solo.
- **Con qué se paga:** si la orden es de contado se elige al confirmar (efectivo de caja o cuenta). Si es a crédito va a Cuentas por pagar.
- **Por mayor** solo aparece si la empresa o alguna tienda maneja mayoreo. Al terminar se pueden imprimir las etiquetas de los nuevos y de los que cambiaron de precio, repartidas por tienda.
- **Leer la factura PDF:** ya no se pierden las líneas con código numérico o de barras, el código ya no se pega al nombre ("500ML" sí queda) y las líneas repetidas se suman.
- **Servidor:** falta aplicar la migración `proveedores 0011` en Railway.

### Caja del cajero (computador)
- **Caja cerrada:** saludo con los 3 pasos para empezar, el efectivo con que se abre y la base del turno anterior con «Usar ese valor». Al lado revisa la impresora de recibos, el cajón y el lector de códigos, y muestra «Mis últimos cierres» (si cuadró, faltó o sobró). Ya no deja abrir sin escribir la base (si no hay nada, se escribe 0).
- **Caja abierta:** arriba «Debe haber en el cajón» con de dónde sale (base, ventas en efectivo, abonos, cambios cobrados, gastos). Al lado lo vendido, lo que entró en efectivo, tarjeta y transferencia, y si algo se pagó con bono. Debajo, la tabla de gastos del turno con «Registrar gasto», y «Abrir cajón» arriba.
- **Antes de cerrar, «Primero cuenta el efectivo»:** no deja seguir hasta marcar «Ya saqué y conté todo el efectivo del cajón». Recuerda que si sobra o falta no pasa nada malo; lo que sí es un problema es esconderlo.
- **Cerrar caja en 3 pasos: Contar · Revisar · Listo.** Al contar se ve el resumen del turno (cuántas ventas y cuánto por efectivo, tarjeta y transferencia) y una ayuda opcional para contar billete por billete. Al revisar dice «Cuadra exacto», «Faltan» o «Sobran»; si no cuadra, la nota es obligatoria (con opciones rápidas). Al final, imprimir, guardar el PDF y avisar por WhatsApp.
- **Corregido:** los valores con puntos («200.000») se leían mal en la base, los gastos y el conteo; ahora los puntos salen solos al escribir.
- **Corregido:** el cierre se quedaba cargando si no llegaba el resumen del turno; ahora lo dice y deja reintentar.
- **Corregido:** si el cierre fallaba no salía ningún mensaje; ahora sale. Si la caja ya había quedado cerrada, sigue al paso final en vez de dar error.
- **Corregido:** «Debe haber» no se actualizaba después de registrar un gasto y justo al abrir mostraba $0.
- **Corregido:** «Mis últimos cierres» del cajero nunca cargaba.

### Ventana de actualización
- En el computador, el logo, el título y las versiones quedaban corridos a la izquierda; ahora van centrados.

## 1.6.5

### Pantalla de vender, nueva (computador y celular)
- **Tres pasos claros:** ① Vender → ② Cobrar → ③ Venta lista. F2 avanza, Esc vuelve y en «Venta lista» Enter empieza la siguiente. Los atajos funcionan en toda la pantalla, aunque se haya hecho clic en un producto (no con una ventana abierta encima, y Enter no cuenta mientras se escribe el teléfono del WhatsApp).
- **Lo que lleva el cliente** (computador): panel ancho a la derecha con cantidades grandes. El último producto que entra queda arriba con la etiqueta «Nuevo». Si son más de los que caben, «Ver los N productos» abre la lista completa con buscador.
- **Celular:** abajo se ve el último producto agregado y «Ver lista» con cuántos lleva; desde ahí se cambia cantidad, se quita o se pone por mayor.
- **Por mayor a mano:** botón «MAYOR» en cada producto que tenga precio por mayor. Verde = llegó al mínimo solo; ámbar = puesto a mano por el cajero. Solo sale en tiendas que manejan mayoreo. La venta guarda qué productos fueron a mano y en el detalle de la venta dice «mayor a mano».
- **Cobrar en efectivo:** se escribe cuánto entregó el cliente y sale en grande cuánto se devuelve, o en rojo cuánto falta. Botón «Pagó exacto».
- **Transferencia y tarjeta:** se ven las cuentas o datáfonos con su número y el monto a enviar o digitar, una referencia opcional (queda en la venta) y la casilla «Ya vi el comprobante» o «Salió aprobada». «Confirmar» queda gris hasta que el pago esté completo.
- **Venta lista:** el cambio en grande, imprimir, enviar por WhatsApp y «Nueva venta» (Enter). En el computador se ve el recibo al lado; en el celular, plegado. Si pasan un código con la pistola, empieza la venta siguiente.

### La sesión dura todo el día
- **Ya no saca a cada rato.** El servidor cambia la llave de la sesión cada vez que la renueva y la app guardaba la vieja: la siguiente renovación fallaba y tocaba volver a entrar.
- Cuando vencía el acceso y varias pantallas pedían datos a la vez, todas renovaban con la misma llave y las que perdían cerraban la sesión. Ahora renuevan una sola vez y las demás esperan.
- Un error del servidor o la falta de internet ya no cierran la sesión; solo se cierra si el servidor la rechaza de verdad. Al abrir la app sin internet, la sesión se conserva.

### Cierre de caja: el recibo sale siempre
- **Imprime primero**, antes del PDF y de WhatsApp. Antes esperaba a todo eso (hasta un minuto con internet lento) y si se cerraba la app el recibo no salía.
- Si la impresora no responde, avisa con el botón **«Reintentar»**, sin ir a reimprimir.
- También imprime en el navegador (impresora por USB), que antes no imprimía al terminar el cierre.
- El aviso de actualización espera a que termine de imprimir.

### Cobro más seguro
- **Sin ventas dobles con internet lento:** si la venta salía y no llegaba la respuesta, la app la reenviaba sola hasta 3 veces. Ahora no la reenvía y dice que se revise en Ventas antes de cobrar otra vez.
- El botón «Confirmar» ya no se queda girando después de un error.
- Si se marca «Ya vi el comprobante» y luego cambia el descuento o el efectivo del pago mixto, la casilla se desmarca para revisar el monto nuevo.

### Proveedores: crear desde el celular
- **No dejaba crear un segundo proveedor sin NIT** en la misma empresa: el servidor fallaba y la app solo decía "No se pudo guardar". Ahora sin NIT se crean los que se necesiten.
- **NIT repetido:** dice cuál proveedor ya lo tiene ("Ya hay un proveedor con el NIT 900123: Accesorios Mía").
- **Formulario nuevo para el celular** (antes era el del computador, con dos campos por fila): una hoja desde abajo con un campo por fila, teclado de números para el teléfono y de correo para el correo, y el botón siempre a la vista con el teclado abierto. El superadmin elige solo la empresa (la tienda no se usaba).
- Si no se puede guardar, en el celular y en el computador **se dice por qué** y el formulario queda abierto para corregir.

### Recibir mercancía (celular), en 5 pasos
- **① Factura del proveedor (PDF):** se sube y queda guardada con la orden. Si se puede leer, se compara sola con la orden y dice qué cambió («Collar perla: cuesta $9.000 (la orden decía $8.500)», «llegan 30 de 36»). Es opcional: se puede seguir sin ella, con aviso.
- **② Lo que llegó:** lo que cuadra queda cerrado; lo distinto se marca («Subió el costo», «Faltan 6») y se puede corregir. Si llegó menos, se elige si lo que falta **llega después** o **ya no va a llegar**.
- **③ Precios con % de ganancia:** costo, ganancia y precio de venta van unidos (cambias uno y se ajusta el otro). Botones para poner 30/50/80/100 % a todos. Si subió el costo, propone el precio para ganar lo mismo que antes. También el precio por mayor.
- **④ Bodega o tiendas:** cuánto va a cada tienda y cuánto a la **bodega central** (cada empresa tiene una; se crea sola la primera vez). Botones «Como en la orden» y «Todo a bodega». Lo de la bodega se pasa luego a las tiendas con Transferir, en Inventario.
- **⑤ Confirmar:** cuánto pagas, cuánto vendes y cuánto ganas. Si es de contado se paga solo lo que llegó.
- **Recibir en partes:** si llegó una parte, la orden queda «Llegó en parte» y luego se recibe lo que falta. A crédito, se paga cuando llega todo.
- La bodega central no vende ni tiene caja: no sale en ventas, cierres ni reportes por tienda.

### Recibir mercancía en el computador
- **Una sola pantalla completa** en vez de la ventanita de precios: a la izquierda la **factura PDF abierta**, para compararla con lo que llegó; a la derecha una **tarjeta por producto** con 3 preguntas: ① ¿cuántos llegaron? ② ¿a cuánto lo vendes? ③ ¿a dónde va? (tiendas o bodega central). Lo que se puede cambiar va en recuadro; lo demás es solo para ver.
- **Las tarjetas se pliegan:** las que cuadran con la factura empiezan cerradas, con un resumen en una línea. Botones «Ver solo lo que hay que revisar», «Abrir todos» y «Cerrar todos», y un buscador para órdenes largas.
- Arriba, una lista de revisión (factura, diferencias, precios, reparto); abajo, siempre a la vista, cuánto pagas, vendes y ganas, lo que va a cada tienda y a la bodega, el pago si es de contado y «Confirmar recepción», que solo se activa cuando todo cuadra.
- Las órdenes que llegaron en parte salen como «Llegó en parte» y tienen «Recibir lo que falta». En el resumen de la orden se ve su factura PDF (Ver o Subir).

### Mercancía nueva con código propio
- **Antes de crear productos nuevos** (en una orden de compra, en el computador o el celular, y en Inventario › Nuevo producto) se revisa:
  - **Si el código ya lo tiene otro producto** (por ejemplo el código por precio que comparten todos los de $44.900): avisa cuáles lo usan y propone **darle su propio código**. También se puede «Usar el código igual».
  - **Si ya existe un producto con ese nombre** (sin importar tildes ni mayúsculas): pregunta **«¿es el mismo diseño?»** y muestra precio, código y unidades de cada uno. Si es el mismo, la orden pide ese producto en vez de crear otro (y si ya estaba en la orden, se juntan las cantidades); en Inventario no se crea otro. Si es otro diseño, se puede escribir qué lo hace distinto y se agrega al nombre.
- **El campo de código se puede dejar vacío:** el sistema le pone uno propio de la serie interna (10000001, 10000002…), que no se repite.
- La serie interna ya no salta si hay un código de fábrica de 13 dígitos que empieza por 1.
- Al recibir, si un código de la serie interna lo tomó otro producto entre tanto, se le pone uno libre.
- Si no hay conexión para revisar, se sigue sin preguntar.

### Reorganizar inventario con plantilla de Excel (admin)
- **Inventario › Reorganizar** (computador y celular): pantalla en 3 pasos para corregir los códigos por precio que venían de Eleventa. La regla: un producto = mismo tipo + mismo diseño + mismo precio.
- **① Descargar la plantilla** de la tienda. Sale con:
  - **Separar por diseño:** cada producto con unidades (gris) y filas amarillas para escribir los diseños y cuántos hay. Dice si lo contado cuadra con el sistema y qué código queda.
  - **Agotados:** los que están en 0, primero los que más se vendían (últimos 90 días, última venta). Se marca si sí hay (y cuántos), si se vuelve a pedir o si ya no se vende.
  - **Productos nuevos:** mercancía que no está en el sistema, con costo, precio, precio por mayor y la ganancia.
- **② Subirla llena:** antes de guardar muestra lo que va a cambiar: productos que se separan y en qué diseños, cuáles quedan con código nuevo, lo que no cuadra, agotados que sí había, productos nuevos. Si hay errores (falta una cantidad, un precio, dos diseños con el mismo nombre, la plantilla es de otra tienda) dice la fila y no deja guardar.
- **③ Guardar:** las unidades quedan como las contaron (movimiento «ajuste» de tipo reorganizar, se ve en el kardex y en el cuadre). Al final sale la lista de **etiquetas nuevas** que hay que poner, con código, precio y cuántas.
- **Qué código queda:** de los productos que comparten un código, se lo queda el que tiene más unidades en la tienda; los demás que se llenen reciben código propio. Lo que no se llena queda igual, para que una etiqueta vieja no lea otro producto.
- **Productos con unidades en otra tienda:** allá quedan igual; en esta tienda quedan en 0 y los diseños salen como productos nuevos.
- «Ya no se vende» solo da de baja si no hay unidades en ninguna tienda.
- **Corregir aquí** (otra pestaña de la misma pantalla): lo mismo sin Excel, desde la app.
  - Arriba, recuadros con cuántos hay de cada problema; al tocarlos se filtra la lista: códigos repetidos, productos duplicados, agotados, sin código y ya con código propio. Buscador y orden.
  - Los productos salen agrupados por código, plegables, con las unidades por tienda y cuál se queda con el código.
  - **Separar por diseño:** se escriben los diseños, el color y cuántos hay en cada tienda; abajo dice cuántos contaron contra lo que tenía el sistema. El primer diseño se queda con el producto.
  - **Código propio:** a uno o a todos los del grupo menos al que se queda con el código.
  - **Unir duplicados:** solo si tienen el mismo nombre y precio; se suman las unidades por tienda y los demás se desactivan.
  - **Dar de baja** agotados que no tienen unidades en ninguna tienda.
  - Arriba se va armando **Etiquetas por imprimir** con todo lo que recibió código nuevo.
- **Imprimir las etiquetas nuevas** desde «Etiquetas por imprimir» (vale para Corregir aquí y para la plantilla):
  - Se elige en qué tienda se van a pegar y la cantidad sale según las unidades que hay allá; se puede subir o bajar con − y +.
  - «Imprimir N etiquetas» las manda todas juntas con el diseño, la impresora y el rollo guardados en Etiquetas (3 por fila con su espacio).
  - Si la impresora falla lo dice y no se pierde la lista; lo ya impreso queda marcado.

### Etiquetas: diseño centrado y rollo de varias por fila
- **Diseño centrado** (el nuevo por defecto): nombre arriba, código de barras al medio y «código · precio» abajo, con 1,5 mm de margen para que no salga cortado. El diseño **Libre** (arrastrar cada cosa) sigue estando.
- En el editor se ve el mismo PDF que se manda a la impresora.
- Las barras se ajustan a los puntos de la impresora (203 ppp) para que salgan parejas y el lector las lea.
- **Rollo de 2, 3 o 4 por fila:** antes las etiquetas se ponían pegadas una a la otra y la 2.ª y la 3.ª salían corridas y cortadas. Ahora se deja el **espacio entre etiquetas** y el **borde del rollo** (por defecto 2 mm y 0,8 mm, se pueden cambiar) y hay un botón **Imprimir prueba** que dibuja el borde de cada sticker.
- «Imprimir lote» usa el mismo rollo.
- Los precios salen con punto: $44.900.

### Proveedores: acciones
- La hoja del proveedor ahora tiene **Nueva orden** (ya con el proveedor elegido), **Pagar lo que le debemos**, las órdenes **por recibir** con su botón Recibir, y **órdenes y facturas**: ver el PDF o subirlo después.
- El admin puede **desactivar o activar** el proveedor desde el menú ⋮.
- En el detalle de la orden se ve su factura PDF, «Llegaron X de Y» y lo que cambió contra la orden.

### Para actualizar el servidor
Archivos: `bonos/views.py`, `configuracion/views.py`, `contabilidad/views.py`, `productos/cuadre.py`, `productos/models.py`, `productos/urls.py`, `productos/views.py`, `productos/plantilla_reorg.py` (nuevo), `productos/reorganizar_views.py` (nuevo), `proveedores/models.py`, `proveedores/serializers.py`, `proveedores/urls.py`, `proveedores/views.py`, `tiendas/models.py`, `tiendas/serializers.py`, `tiendas/urls.py`, `tiendas/views.py`, `ventas/models.py`, `ventas/serializers.py`, `ventas/views.py`.

**Lleva tres migraciones:** `proveedores/0010` (lo pedido y lo recibido de cada producto, la factura PDF de la orden y el estado «Llegó en parte»), `tiendas/0004` (la bodega central, una por empresa) y `ventas/0013` (qué productos se cobraron por mayor a mano). Railway las aplica solo al desplegar. **Subir el servidor antes que la app.**

## 1.6.4

### Aviso de versión nueva
- **Revisa cada minuto** si hay versión nueva, y también al volver a la app. Antes se veía solo al abrirla.
- **El mensaje sale solo** cuando llega una versión, con el logo de SIS POS y la lista de lo que trae. Sale una vez por versión; si llega una más nueva, vuelve a salir.
- **No interrumpe:** si hay una venta o un cierre de caja en curso, el mensaje espera a que termine y no deja instalar mientras tanto.
- **«Más tarde»** deja un aviso arriba con el logo, lo nuevo en una línea y el botón Actualizar.
- **El aviso se puede contraer:** en el computador queda un botoncito abajo a la derecha («Versión X · Actualizar»); en el celular, un chip con el logo en la barra de arriba. Tocarlo abre el mensaje.
- **Al descargar** se ve cuántos MB van y una barra de progreso.
- **Tocar la versión busca de una vez** (en el inicio de sesión, el perfil y el botón de la barra): sale «Buscando actualizaciones…» y luego «Ya tienes la última versión», el mensaje de la nueva o «No se pudo revisar» con Reintentar.
- Solo cambia la app; el servidor queda igual.

### Bonos para el admin y el superadmin (celular)
- **Pantalla nueva para revisar los bonos** (el cajero sigue igual, con Vender y Validar):
  - **Saldo por usar:** lo que los clientes aún pueden gastar; es plata que ya entró y se debe en mercancía.
  - Vendidos y usados en el período, los que vencen en 30 días y el saldo a favor de separados cancelados.
  - Cómo pagaron los bonos.
  - Lista con buscador (código, cliente o factura) y estados: con saldo, por vencer, usados, vencidos y cancelados.
- **Detalle de cada bono:** dónde y cuándo se vendió, con qué se pagó y su factura, el cliente y cada compra en que se usó con el saldo que quedó.
- **El superadmin ve todas las empresas** y elige empresa o tienda, cada una con su saldo. Antes le salía la lista vacía. El admin ve toda su empresa (antes solo su tienda).
- **Cancelar un bono pide el motivo** y guarda quién y cuándo, también en el computador.

### Bonos: errores corregidos
- **Se podía vender un bono recibiendo menos plata en efectivo** (un bono de $50.000 recibiendo $20.000). Ahora no deja.
- **Se podía gastar un bono con una venta de otra empresa** desde el servicio de redimir. Ahora la venta tiene que ser de la misma empresa y tienda, y no estar anulada.
- **Un bono vencido seguía diciendo "activo"** y se sumaba a lo que hay por usar. Ahora sale como vencido.
- Si falla la conexión, la lista de bonos lo dice (antes salía vacía, como si no hubiera bonos).

### Devoluciones: cada tienda pone sus reglas
- **Pestaña nueva "Devoluciones" en Configuración** (solo el admin la cambia):
  - **¿Se le puede devolver la plata al cliente?** Sí / Solo con autorización / No. Las tiendas que ya existen quedan en "Sí", como antes.
  - **Saldo a favor (bono):** en vez de plata, queda un bono a nombre del cliente que vence en los días que se pongan (365 por defecto). No sale plata de la caja.
  - **Cuando el cambio vale menos:** la diferencia puede quedar como saldo a favor y/o devolverse en plata. Si no se marca ninguna, el cliente tiene que llevarse algo que valga lo mismo o más.
- **Con autorización:** al devolver plata se escribe el motivo (hay motivos rápidos) y, si quien la hace no es supervisor ni admin, se elige quién autoriza y se pone su contraseña. Después de 5 contraseñas malas se bloquea 10 minutos.
- **En el celular y en el computador** el flujo muestra solo lo que la tienda permite: "Devolver la plata", "Dejarlo como saldo a favor" o "Llevarse otro producto", y en un cambio más barato pregunta qué hacer con lo que sobra.
- **El comprobante, el detalle y el cierre de caja** muestran el código del bono, hasta cuándo vale, quién autorizó y por qué.
- **En Bonos** el saldo a favor de una devolución sale como saldo a favor (no como bono vendido).
- **Cancelar una devolución o un cambio** cancela también el bono de saldo a favor que creó. Si el cliente ya usó ese bono, no deja cancelar.
- Si la tienda pide autorización y alguien usa una versión vieja de la app, le sale "Actualiza la app".

### Devoluciones: errores corregidos
- **El precio que se devolvía lo mandaba la app.** Ahora lo calcula el servidor con lo que de verdad se pagó, repartiendo el descuento y el impuesto de la factura (antes se podía devolver más de lo pagado).
- **En una venta a crédito, el cambio por algo más barato devolvía plata** aunque el cliente debía. Ahora primero abona a la deuda, igual que la devolución.
- **Lo que se pagó con un bono se podía devolver en efectivo.** Ahora siempre vuelve como saldo a favor.
- **El cambio desde el POS** (el viejo) saltaba estas reglas; ahora dice que los cambios se hacen en Devoluciones.
- Al guardar en Configuración, la app no volvía a leer lo guardado (seguía mostrando lo de antes hasta reabrir).

### Inventario: entradas que no quedaban registradas
- **Al crear un producto con stock, ese stock no salía como entrada** ni en el kardex: subía el número pero no había registro. Ahora queda como "Stock inicial · producto nuevo".
- Lo mismo al **importar productos desde Excel** ("Stock inicial · importado de Excel").
- **Cambiar el stock desde Editar producto** tampoco dejaba rastro. Ahora, si el stock **sube**, queda como **entrada** por lo que se agregó ("Agregado al editar el producto · antes X, ahora Y") y cuenta en Entradas del mes. Si **baja**, queda como ajuste con lo que había antes. En los dos casos sale en el cuadre para revisar.
- **Las tarjetas de arriba de Inventario** (Valor inventario, Entradas del mes, movimientos recientes) no se actualizaban después de crear o editar un producto: seguían con el número viejo hasta volver a entrar. Ahora se recargan solas.
- Los productos creados antes de este arreglo siguen sin esa entrada (no se corrige lo viejo).
- **Nuevo orden "Más recientes"** en Inventario (en el computador, botón "Orden" junto a Filtros; en el celular, en Filtros → Ordenar): arriba sale lo último que se creó o importó.

### Inventario: cuadre contra ventas (nuevo, admin y superadmin)
- **Botón "Cuadre" en Inventario** (en el celular, "Cuadre contra ventas" en el menú). Se elige la tienda y el período: hoy, esta semana, este mes o desde una fecha.
- **Stock que debería haber:** por cada producto, lo que había al empezar + lo que entró − lo vendido − otras salidas ± averías y ajustes, contra lo que dice el sistema. Si no coincide, algo cambió el stock sin dejar movimiento. Primero salen los que faltan, con la diferencia a precio de costo.
- **Ventas contra salidas:** las facturas en que lo facturado no coincide con lo que salió del inventario (una venta que no descontó o una anulación que no devolvió).
- **Movimientos para revisar:** salidas manuales sin motivo, averías sin motivo, ajustes a mano, cambios de stock al editar y averías repetidas, con quién y cuándo.
- **Detalle de cada producto:** la cuenta paso a paso, por qué no cuadra y sus movimientos del período, con "Contar y ajustar" y el kardex completo.
- **Exportar:** Excel con las hojas que se elijan (y si se quiere, solo los productos que no cuadran) o un PDF de una hoja para enviar.
- Los productos sin un stock inicial registrado (los creados antes del arreglo de entradas) no se cuentan como faltante: salen aparte, para contarlos y ajustarlos una vez.

### Contabilidad: pestaña Cuentas (nueva, admin y superadmin)
- **Lo que entró y salió de cada cuenta** (Nequi, DaviPlata, datáfono, banco) en el período: hoy, esta semana, este mes o las fechas que se elijan. Reemplaza a Finanzas › Cuentas (y a la sección Cuentas de Finanzas en el celular), que solo mostraba lo que entraba.
- **Entra:** la parte por transferencia o tarjeta de las ventas (en una venta mixta, solo esa parte), abonos de separado, abonos a crédito y lo que se cobró en un cambio. **Sale:** gastos pagados desde la cuenta, pagos a proveedores, nómina, lo que se devolvió en un cambio y lo que se devolvió en una devolución.
- **Saldo inicial y "debería haber":** se pone lo que tenía la cuenta un día (según el banco) y desde ahí se suma y se resta. El extracto lleva el saldo después de cada movimiento. Se puede cambiar después; queda quién lo puso y el anterior no se borra.
- **¿Cuánto dice la app del banco?** Se escribe y dice "Cuadra" o "Faltan / Sobran $X".
- **Exportar** a Excel: una hoja de resumen y una por cuenta.
- **Compras › Marcar pagada (computador)** ahora pregunta cómo se pagó (efectivo o transferencia), de qué cuenta y qué día, como en el celular. Antes se marcaba sin preguntar y el pago no quedaba en ninguna cuenta.
- **Abonos a crédito** por transferencia o tarjeta (ficha del cliente y Contabilidad › Cartera) preguntan a qué cuenta entraron.
- El supervisor no ve la pestaña Cuentas.

### Para actualizar el servidor
Archivos: `bonos/models.py`, `bonos/migrations/0003_bono_cancelacion.py` (nueva), `bonos/serializers.py`, `bonos/views.py`, `bonos/urls.py`. **Lleva una migración:** tres campos nuevos y vacíos en los bonos (quién canceló, cuándo y por qué). Railway la aplica solo al desplegar (`migrate` en el Procfile).

Devoluciones: `configuracion/models.py`, `configuracion/serializers.py`, `configuracion/views.py`, `configuracion/migrations/0005_reglas_devoluciones.py` (nueva), `devoluciones/models.py`, `devoluciones/reglas.py` (nuevo), `devoluciones/views.py`, `devoluciones/serializers.py`, `devoluciones/urls.py`, `devoluciones/migrations/0011_saldo_favor_y_autorizacion.py` (nueva), `ventas/views.py`, `caja/serializers.py`, `caja/views.py`, `productos/views.py` (y los de bonos de arriba). **Lleva dos migraciones:** las reglas de cada tienda (quedan en "todo permitido") y en las devoluciones lo que fue a bono, el bono creado, quién autorizó y el motivo. **Subir el servidor antes que la app:** la app nueva pide `/devoluciones/autorizadores/`; con el servidor viejo asume todo permitido.

Cuadre de inventario: `productos/cuadre.py` (nuevo), `productos/cuadre_views.py` (nuevo), `productos/urls.py`. Sin migración. Con el servidor viejo, la pantalla del cuadre dice que no se pudo hacer.

Cuentas: `configuracion/models.py`, `configuracion/migrations/0006_saldo_cuenta.py` (nueva), `configuracion/cuentas_extracto.py` (nuevo), `configuracion/cuentas_views.py` (nuevo), `configuracion/urls.py`, `ventas/models.py`, `ventas/migrations/0012_abono_credito_cuenta.py` (nueva), `ventas/views.py`, `clientes/views.py`. **Lleva dos migraciones:** la tabla de saldos iniciales y, en los pagos de las ventas, la cuenta, quién y cuándo (vacíos en los pagos viejos). Los abonos a crédito anteriores no tienen cuenta, así que no salen en ningún extracto. **Subir el servidor antes que la app:** con el servidor viejo la pestaña Cuentas dice que no pudo cargar.

Proveedores: `proveedores/serializers.py`, `proveedores/views.py`. Sin migración.

Inventario (stock al editar): `productos/views.py`, `productos/cuadre.py`. Sin migración.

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
