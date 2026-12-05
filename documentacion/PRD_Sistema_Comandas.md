# SISTEMA DE COMANDAS LOS PEPES
**Product Requirements Document (PRD) — Operación, KDS y control de caja**  
*Versión 3.0 | Sprint 0 | 04 de diciembre de 2026*

---

## Control del documento

| Campo | Definición |
| :--- | :--- |
| **Producto** | Sistema de comandas en tiempo real para Taquería Los Pepes |
| **Versión base** | PRD v2.0 actualizado con acuerdos del Sprint 0 |
| **Estado** | Documento de alcance funcional para revisión y entrega a desarrollo |
| **Metodología** | Scrum / entregas incrementales |
| **Plataforma** | Aplicación web responsive con experiencia PWA |
| **Alcance de esta actualización** | Reglas funcionales, pagos mixtos, roles, FIFO, jornada y trazabilidad |

---

## 1. Resumen ejecutivo
El sistema digitaliza el ciclo de una comanda desde su captura por el mesero hasta su preparación, entrega, cobro y consolidación en el cierre de jornada. La prioridad es reducir errores de comunicación, mantener una fila FIFO verificable en plancha, agilizar el cobro y proporcionar información confiable de ventas y operación.

El sistema no incluye pasarela de pagos ni validación bancaria automática. Los pagos en efectivo, transferencia y tarjeta se registran manualmente por el personal autorizado. La aplicación calcula importes, saldos y cambio, pero no certifica que una transferencia o cargo bancario haya sido recibido.

---

## 2. Objetivos y métricas

| Objetivo | Indicador de aceptación |
| :--- | :--- |
| **Captura ágil** | Flujo de captura optimizado para uso móvil; meta inicial de referencia: hasta 15 segundos para una comanda sencilla. |
| **FIFO verificable** | El servidor asigna folio y orden de recepción; no existe reordenamiento manual. |
| **Preparación medible** | Registrar inicio y finalización de preparación y calcular duración. |
| **Entrega trazable** | Registrar quién confirma la entrega y cuándo. |
| **Cobro confiable** | Registrar uno o varios pagos por comanda, método e importe; calcular saldo y cambio. |
| **Cierre conciliable** | Corte por jornada con ventas, pagos, cancelaciones y desglose por categoría/producto. |

---

## 3. Alcance funcional

### 3.1 Incluido
* Comandero móvil para meseros: catálogo, categorías, cantidades, modificadores, notas y envío a plancha.
* Pedidos por folio, sin exigir número de mesa. Se conserva la modalidad *Para llevar*.
* KDS en tablet con tarjetas completas por comanda, ordenadas por FIFO.
* Estados separados de preparación, disponibilidad para recoger, entrega, pago y cancelación.
* Edición controlada de comandas según su posición en la cola.
* Cancelación con confirmación, motivo y trazabilidad, incluso después de iniciar preparación y antes del pago.
* Calculadora de cobro con efectivo, transferencia, tarjeta y pagos mixtos.
* Dashboard de jornada, cierre, reportes por categoría/producto y métricas de preparación.
* Roles de mesero, taquero y administrador; el administrador puede acceder a todos los módulos sin suplantar identidades.
* Persistencia offline de comandas pendientes en IndexedDB y sincronización posterior cuando se recupere Internet.

### 3.2 Fuera de alcance del MVP
* Pasarela de pago, conexión bancaria y confirmación automática de transferencias o cargos de tarjeta.
* Servidor local dentro de la taquería para operar la base de datos sin Internet.
* Gestión obligatoria de mesas, planos del establecimiento o asignación fija de mesas.
* Modificación retroactiva de comandas cerradas o de jornadas ya cerradas.
* Contabilidad fiscal, facturación electrónica, nómina o control de inventario completo.

---

## 4. Actores y permisos

| Acción | Mesero | Taquero | Administrador |
| :--- | :---: | :---: | :---: |
| Crear comanda | Sí | No | Sí |
| Consultar comandas activas e historial | Sí | Sí | Sí |
| Solicitar modificación | Sí, si está habilitada por FIFO | No | No |
| Editar directamente comanda | No; cambios sujetos a regla de cola | No | No |
| Marcar preparación iniciada | No | Sí | Sí |
| Marcar comanda lista | No | Sí | Sí |
| Confirmar entrega | Sí | No | Sí |
| Registrar pagos | Sí | No | Sí |
| Cancelar comanda | Sí, con confirmación y motivo | No | Sí, con confirmación y motivo |
| Consultar dashboard/cierre | No | No | Sí |
| Administrar catálogo | No | No | Sí |
| Consultar históricos | Sí | Sí | Sí |
| Cerrar jornada | No | No | Sí |

El administrador es el dueño y dispone de acceso a los módulos operativos y administrativos. La selección de un módulo desde su sesión no debe crear una identidad falsa de mesero o taquero: toda acción conserva el usuario real y el rol efectivo en auditoría.

---

## 5. Reglas de negocio

### 5.1 Captura y envío
* Una comanda requiere al menos un artículo con cantidad mayor o igual a uno.
* Cada artículo conserva nombre, categoría y precio unitario como fotografía histórica al momento de la venta.
* El mesero puede editar libremente el borrador antes de enviarlo.
* Al confirmar el envío, el servidor registra la comanda, genera folio de jornada y fija la posición FIFO.
* Cada envío lleva un identificador UUID idempotente para impedir duplicados por doble toque o reintentos de red.
* El orden FIFO se determina por la recepción confirmada por el servidor; los registros offline se muestran como pendientes y no ocupan una posición definitiva hasta sincronizarse.

### 5.2 Edición según posición FIFO
* Las posiciones 1 y 2 de la cola activa quedan bloqueadas para modificación porque se consideran dentro de la ventana inmediata de preparación.
* Las comandas desde la posición 3 en adelante pueden solicitar modificación por el mesero.
* El servidor valida la posición al momento de ejecutar la solicitud, dentro de una transacción. La interfaz no es la autoridad.
* Una modificación aceptada conserva el folio y la posición FIFO original; no reinicia su antigüedad ni permite saltar la fila.
* Si la comanda avanza a posición 1 o 2 antes de que se procese la solicitud, la modificación se rechaza y se informa al mesero.
* El taquero no modifica comandas. El administrador tampoco edita comandas históricas ni altera registros cerrados.

### 5.3 Preparación, entrega y cancelación
* El KDS presenta una tarjeta completa por comanda, con todos sus productos, cantidades, modificadores y notas.
* El taquero puede marcar preparación iniciada y posteriormente marcar `LISTA`.
* Al marcar `LISTA`, la comanda sale de la cola de preparación activa y pasa a la vista de pedidos listos.
* El mesero recoge el pedido y confirma `ENTREGADA`. El sistema registra actor y hora.
* El cliente puede cancelar antes de liquidar la comanda, incluso si ya está en preparación o lista. Se requiere confirmación explícita y motivo.
* Una cancelación no elimina físicamente la comanda. Si ya había comenzado la preparación, se conserva el costo/registro operativo como desperdicio o preparación cancelada, pero no se contabiliza como venta cobrada.
* Si una comanda ya fue pagada, una cancelación posterior requiere un flujo administrativo de ajuste o reembolso manual; no se borra el pago original ni se reescribe el histórico.

### 5.4 Pagos y calculadora
* Los métodos permitidos son efectivo, transferencia y tarjeta.
* Una comanda admite uno o varios registros de pago. La suma de pagos confirmados debe cubrir el total antes de marcarla como liquidada.
* El pago mixto permite distribuir el importe entre métodos; por ejemplo, $100 efectivo y $50 transferencia para una cuenta de $150.
* Para efectivo, la calculadora recibe el importe entregado por el cliente y muestra `cambio = efectivo recibido menos saldo asignado a efectivo`.
* Para transferencia y tarjeta, el mesero registra el importe y confirma manualmente que verificó el comprobante o terminal. El sistema no consulta bancos ni procesadores.
* Se conserva quién registró cada pago, método, importe, hora y referencia opcional no sensible.
* No se almacenan números completos de tarjeta, NIP, CVV, contraseñas bancarias ni credenciales.
* Las propinas quedan fuera del cálculo de ventas netas y del corte de caja del producto.

### 5.5 Jornada y cierre
* La jornada es un periodo operativo, no necesariamente un día calendario. Puede iniciar un jueves y terminar el viernes de madrugada.
* El administrador ejecuta `CERRAR JORNADA` desde el dashboard. La acción calcula y guarda el resumen, registra fecha/hora de cierre y deja la jornada inmutable.
* El cierre y la asignación de nuevas comandas deben ser atómicos: una comanda aceptada después del cierre pertenece a la siguiente jornada.
* No se requiere botón manual de abrir jornada. La siguiente jornada se crea automáticamente al recibirse la primera comanda posterior al cierre.
* Si el administrador genera una vista previa del dashboard, eso no cierra la jornada; debe existir una acción explícita y confirmada de `CERRAR JORNADA`.
* El sistema usa la zona horaria `America/Mexico_City` para presentación y límites operativos; los timestamps se almacenan con zona horaria.

---

## 6. Dashboard y métricas

| Indicador | Definición |
| :--- | :--- |
| **Unidades por producto** | Suma de cantidades de artículos no cancelados y válidos en la jornada. |
| **Producto más vendido** | Ranking descendente por unidades vendidas, con desglose por categoría. |
| **Ventas por categoría** | Suma de cantidad × precio histórico por categoría, excluyendo comandas canceladas. |
| **Total vendido** | Valor de productos vendidos, sin propinas. |
| **Total cobrado** | Suma de pagos registrados y confirmados manualmente. |
| **Saldo pendiente** | Total de venta menos pagos aplicados. |
| **Tiempo de preparación** | Hora `LISTA` menos hora de inicio de preparación; si no existe inicio, se usa recepción como referencia y se identifica como estimado. |
| **Tiempo hasta entrega** | Hora `ENTREGADA` menos hora `LISTA`. |
| **Cancelaciones/desperdicio** | Conteo y valor operativo de comandas canceladas, separado de ventas. |

El dashboard debe distinguir siempre ventas, pagos recibidos, saldo pendiente y cancelaciones. No debe presentar una venta como dinero recaudado si no existe un pago registrado.

---

## 7. Criterios de aceptación principales

| ID | Escenario | Resultado verificable |
| :--- | :--- | :--- |
| **CA-01** | Enviar carrito vacío | Se bloquea el envío. |
| **CA-02** | Doble toque/reintento | Se crea una sola comanda por UUID idempotente. |
| **CA-03** | FIFO | La recepción confirmada por servidor determina el orden. |
| **CA-04** | Edición posición 1 o 2 | Se rechaza la modificación. |
| **CA-05** | Edición posición 3 o posterior | Se permite solicitar; servidor vuelve a validar posición. |
| **CA-06** | Comanda lista | Sale de cola de preparación y aparece en pedidos listos. |
| **CA-07** | Entrega | Mesero registra actor y hora de entrega. |
| **CA-08** | Pago mixto | Se registran varios métodos y el saldo se calcula correctamente. |
| **CA-09** | Efectivo | El cambio se calcula correctamente sin alterar el total de venta. |
| **CA-10** | Cancelación en preparación | Se conserva historial y se excluye de ventas cobradas. |
| **CA-11** | Cierre de jornada | Se guarda resumen y siguientes comandas pertenecen a nueva jornada. |
| **CA-12** | Desconexión | Comanda queda pendiente localmente y se sincroniza sin duplicarse. |
| **CA-13** | Histórico | Cambios de precio/categoría posteriores no alteran ventas pasadas. |

---

## 8. Supuestos y decisiones pendientes de validación técnica
* Los umbrales SLA originales (verde `0–5 min`, amarillo `>5–10 min`, rojo `>10 min`) se conservan como parámetros iniciales y podrán ajustarse.
* La conexión principal será Internet mediante módem; el respaldo será hotspot móvil con datos. Una red Wi-Fi local sin Internet no puede alcanzar Vercel ni Supabase.
* El almacenamiento offline cubre captura pendiente; no equivale a operación multiusuario completamente autónoma sin Internet.
* Supabase Realtime será el servicio previsto para notificar cambios a mesero y KDS; su autorización, latencia, reconexión y comportamiento bajo concurrencia deberán validarse mediante un spike técnico en el entorno Vercel/Supabase.
* Las mesas no son requisito ni identificador operativo; el folio de comanda es el identificador visible principal.

---

## 9. Control de alcance y autorización
Este documento actualiza el PRD funcional para el Sprint 0. Cualquier función nueva, cambio de reglas o ampliación posterior debe revisarse y autorizarse antes de incorporarse al desarrollo. La documentación no autoriza por sí sola cambios sobre el repositorio o la infraestructura.