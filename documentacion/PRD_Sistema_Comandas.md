# PRD — Sistema de Comandas en Tiempo Real (KDS FIFO) y Control de Corte Neto

**Documento:** Product Requirements Document  
**Proyecto:** Sistema de Comandas para Taquería Los Pepes  
**Tier:** Growth  
**Versión base:** 2.0  
**Versión documental:** 2.1  
**Metodología:** Scrum / Entregas incrementales  
**Estado:** Definición funcional y técnica previa al desarrollo  
**Alcance exclusivo:** Sistema de comandas. No incluye menú QR, portal de pedidos a domicilio ni funcionalidades del proyecto de menú digital.

> **Nota de conservación:** Se mantienen las cuatro épicas, objetivos, reglas originales y criterios de aceptación de la versión 2.0. Las precisiones de esta versión se agregan para resolver ambigüedades técnicas y operativas; no se eliminan funcionalidades originales salvo la separación necesaria del estado combinado `LISTO_ENTREGADO`.

## 1. Resumen Ejecutivo y Objetivos del Producto

El presente Product Requirements Document (PRD) define las especificaciones funcionales y reglas de negocio bajo el estándar Growth para la digitalización operativa de taquerías mediante un Sistema de Comandas en Tiempo Real (KDS - Kitchen Display System). El proyecto está diseñado para desplegarse sin interrumpir la operación física actual del negocio, resolviendo de raíz el desorden en plancha, la priorización arbitraria de órdenes sencillas sobre pedidos anteriores y la falta de visibilidad financiera neta al cierre del turno.

### 1.1 Ficha del producto

| Producto | Segmento objetivo | Nivel de alcance | Metodología | Versión |
|---|---|---|---|---|
| Sistema de Comandas KDS & Corte Neto | Taquerías y negocios de alimentos rápidos | Growth (Escalable) | Scrum / Entregas incrementales | v2.1 |

### 1.2 Propuesta de valor central

Garantizar justicia operativa en plancha mediante una cola estricta FIFO (First-In, First-Out) sincronizada en tiempo real entre meseros y taqueros, complementada con un tablero de cierre diario 100% neto (excluyendo propinas) desglosado por pedido, categoría y demanda de productos.

### 1.3 Objetivos y KPI

| Objetivo estratégico | Métrica / KPI de éxito | Impacto operativo esperado |
|---|---|---|
| Justicia y orden en plancha (FIFO) | 0% de alteraciones manuales en el orden de entrada de comandas | Eliminación de quejas por prioridad injusta |
| Velocidad de captura en piso | Tiempo de levantamiento de comanda <= 15 segundos por mesa | Agilidad en horas pico |
| Control de tiempos de preparación | 100% de órdenes monitoreadas con semáforo SLA automático | Detección visual de cuellos de botella |
| Conciliación de ventas netas | 100% de cuadre diario neto por categoría, sin propinas | Visibilidad de ventas de productos |

**Precisión financiera:** hasta que exista una confirmación explícita de pago, el indicador representa ventas o pedidos entregados netos, no necesariamente efectivo o dinero efectivamente recaudado.

## 2. Historias de Usuario de Alto Nivel (Epics)

El sistema se desglosa en cuatro épicas funcionales diseñadas para cubrir el ciclo operativo completo dentro de la taquería.

| ID Epic | Módulo operativo | Historia de usuario (alto nivel) | Valor de negocio |
|---|---|---|---|
| EP-01 | Comandero móvil (Meseros) | Como mesero, quiero capturar rápidamente en mi celular la mesa o tipo de orden (para llevar), la cantidad de tacos, burritos o bebidas y sus modificadores (con todo, sin cebolla, copia), para enviarlos al instante a cocina sin gritar ni caminar a la plancha. | Reduce errores de comunicación, acelera la toma de pedidos y estandariza cada orden. |
| EP-02 | Fila digital FIFO (Plancha / Taquero) | Como taquero, quiero visualizar en una tablet en plancha todas las comandas ordenadas estrictamente conforme van siendo aceptadas por el servidor, con un semáforo por tiempo de espera, para preparar primero la comanda que primero ingresó a la cola central. | Elimina el cherry-picking y asegura tiempos de atención justos. |
| EP-03 | Despacho y tiempos de producción | Como taquero y mesero, quiero marcar una comanda como lista y posteriormente confirmar su entrega, para medir preparación y despacho por separado. | Mantiene la pantalla despejada y genera métricas reales de eficiencia. |
| EP-04 | Dashboard de corte neto y demanda | Como dueño, quiero consultar el historial de pedidos y los importes netos por categoría, sin propinas, además del ranking de productos más vendidos. | Control operativo y visibilidad de demanda. |

## 3. Reglas de Negocio y Validaciones del Sistema por Módulo

### 3.1 Módulo A: Comandero Móvil (Interfaz del Mesero)

- **RN-A01 (Identificación de origen):** Toda comanda debe asociarse obligatoriamente a un número de mesa activo o etiquetarse explícitamente como `Para Llevar` antes de permitir su envío.
- **RN-A02 (Estructura de ítems y modificadores):** Cada línea debe seleccionar producto, cantidad (>= 1) y modificadores preconfigurados de toque rápido (`con todo`, `sin cebolla`, `sin cilantro`, `con copia`, `salsa aparte`), más un campo opcional de nota breve.
- **RN-A03 (Inmutabilidad de prioridad):** El mesero no puede asignar urgencia ni alterar la posición en la fila. El orden central lo determina la recepción confirmada por el servidor.
- **RN-A04 (Resiliencia ante caídas de Wi-Fi):** Si se pierde la red, el dispositivo conserva la comanda localmente y la sincroniza al recuperar conexión. Una comanda pendiente no se considera aceptada por cocina hasta recibir confirmación del servidor.
- **RN-A05 (Identificador idempotente):** Cada comanda recibe un `client_order_id` UUID generado en el dispositivo. El servidor impide duplicados mediante una restricción única o mecanismo equivalente.
- **RN-A06 (Persistencia offline):** Las comandas pendientes se guardan en IndexedDB. LocalStorage puede utilizarse para preferencias no críticas, pero no como cola transaccional principal.
- **RN-A07 (Visibilidad de sincronización):** La interfaz muestra al menos `Pendiente de sincronizar`, `Sincronizando`, `Aceptada` y `Error`; no debe mostrar como enviada una comanda sin confirmación.
- **RN-A08 (Reintentos seguros):** Los reintentos conservan el mismo `client_order_id`; un envío repetido no crea una nueva comanda.

### 3.2 Módulo B: Pantalla de Control en Plancha — KDS

- **RN-B01 (Ordenamiento estricto FIFO):** Las tarjetas se ordenan por `queue_sequence ASC`, asignada por el servidor al aceptar la comanda. `server_received_at` registra la hora oficial. En caso de igualdad de timestamp, la secuencia resuelve el orden.
- **RN-B02 (Semáforo visual SLA):** Verde: 0–5 min; amarillo: 5 min 01 s–10 min; rojo: más de 10 min. El tiempo se calcula desde la aceptación del servidor (`server_received_at`).
- **RN-B03 (Separación de preparación y entrega):** El taquero utiliza `Marcar listo`, que registra `ready_at`. El pedido permanece disponible para que el mesero confirme `Entregado`, registrando `delivered_at`. La acción de entrega se limita al rol autorizado.
- **RN-B04 (Alerta de nueva comanda):** Cada nuevo pedido aceptado en la cola genera una notificación sonora discreta y resalta brevemente la tarjeta.
- **RN-B05 (Recuperación KDS):** Al recargar o reiniciar la tablet, el tablero consulta las comandas activas al servidor y reconstruye la cola; Realtime funciona como mecanismo de actualización, no como única fuente de persistencia.
- **RN-B06 (Transiciones válidas):** El backend valida cada cambio de estado y rechaza transiciones no permitidas.

### 3.3 Módulo C: Dashboard de Cierre de Caja y Métricas Netas

- **RN-C01 (Exclusión total de propinas):** El sistema no captura, calcula ni suma propinas.
- **RN-C02 (Bitácora cronológica por pedido):** El reporte muestra folio, hora de entrada, hora de salida/entrega, artículos y monto neto.
- **RN-C03 (Sumatorias independientes por categoría):** Se calculan Total Tacos, Total Burritos, Total Bebidas y Gran Total Neto de la jornada.
- **RN-C04 (Escalabilidad dinámica del catálogo):** Las categorías y productos pueden administrarse sin modificar fórmulas del dashboard.
- **RN-C05 (Ranking de productos más vendidos):** Se contabilizan unidades por producto y se ordenan de mayor a menor.
- **RN-C06 (Definición del indicador):** Mientras no exista confirmación de pago, el dashboard identifica sus totales como ventas/despachos netos, no como dinero recaudado o pagos confirmados.
- **RN-C07 (Exclusión de cancelaciones):** Las comandas canceladas no suman a los totales, pero permanecen en el historial con motivo, responsable y fecha.
- **RN-C08 (Base temporal del corte):** El corte de ventas entregadas se agrupa por `delivered_at` y la jornada acordada. Si posteriormente se incorpora registro de pagos, la recaudación se agrupa por `paid_at`.

### 3.4 Módulo D: Administración, seguridad y catálogo

La administración necesaria para mantener el catálogo y proteger el dashboard se implementa con alcance acotado al sistema.

- **RN-D01 (Roles):** Se contemplan `WAITER` (mesero), `COOK` (taquero) y `ADMIN` (administrador).
- **RN-D02 (Autenticación):** Cada operador accede mediante una identidad individual. El PIN administrativo, si se conserva, será una confirmación adicional y no el único mecanismo de seguridad.
- **RN-D03 (Autorización):** Las operaciones se validan en backend/base de datos; ocultar controles en frontend no sustituye permisos.
- **RN-D04 (Seguridad de datos):** Si se utiliza Supabase, las tablas expuestas deben contar con políticas RLS adecuadas. Las claves privilegiadas nunca se publican en frontend.
- **RN-D05 (Auditoría):** Cancelaciones y modificaciones administrativas relevantes registran actor, fecha, motivo y valores afectados.

## 4. Modelo de datos y reglas de integridad

El modelo lógico conserva las entidades originales `orders`, `products` y `order_items`. Los siguientes campos son recomendaciones de diseño que deben validarse en Sprint 0 antes de crear la base definitiva.

### 4.1 Entidades principales

| Entidad | Responsabilidad | Datos relevantes recomendados |
|---|---|---|
| `orders` | Encabezado de comanda | `id`, `client_order_id`, `daily_folio`, `queue_sequence`, `status`, `origin`, `server_received_at`, `ready_at`, `delivered_at`, `cancelled_at`, `total_net` |
| `order_items` | Detalle histórico de productos | `order_id`, `product_id`, `product_name_snapshot`, `category_snapshot`, `unit_price_snapshot`, `quantity`, `modifiers`, `note`, `line_total` |
| `products` | Catálogo vigente | Nombre, categoría, precio actual, disponibilidad |
| `profiles` / usuarios | Identidad y rol | Usuario autenticado, rol operativo |
| `order_events` | Auditoría de transiciones | Comanda, estado anterior/nuevo, actor, fecha, motivo |

### 4.2 Integridad

- El servidor asigna folios diarios de forma transaccional; no se calcula el siguiente folio en el navegador.
- Debe existir unicidad para el folio dentro de la jornada y para `client_order_id`.
- Los importes usan tipo decimal exacto (`numeric` en PostgreSQL), no `float`.
- Las cantidades deben ser enteros positivos y una comanda no puede enviarse vacía.
- Cada ítem conserva nombre, categoría y precio unitario al momento de la venta.
- Los registros operativos no se borran físicamente para corregir errores; se cancelan y auditan.
- Se almacena el timestamp en UTC y se presenta en zona `America/Mexico_City`.
- El negocio debe definir si la jornada es fecha calendario o turno operativo que puede cruzar medianoche.

## 5. Ciclo de vida de la comanda

| Estado | Descripción | Actor |
|---|---|---|
| `PENDING_SYNC` | Capturada localmente, pendiente de confirmación del servidor | Sistema/PWA |
| `QUEUED` | Aceptada por servidor y colocada en FIFO | Backend |
| `PREPARING` | Preparación iniciada | Taquero |
| `READY` | Preparación terminada | Taquero |
| `DELIVERED` | Pedido entregado al cliente | Mesero |
| `CANCELLED` | Comanda anulada con motivo | Administrador |

`PENDING_SYNC` vive inicialmente en el dispositivo y no forma parte de la cola central. Las alertas SLA son indicadores visuales derivados del tiempo y no estados persistentes independientes.

### 5.1 Marcas de tiempo

- `server_received_at`: aceptación del servidor y origen del SLA/FIFO temporal.
- `preparation_started_at`: inicio de preparación.
- `ready_at`: fin de preparación.
- `delivered_at`: entrega al cliente.
- `cancelled_at`: cancelación.

## 6. Criterios de Aceptación Funcionales

Se conservan los escenarios originales y se amplían para cubrir los riesgos identificados.

| ID | Módulo | Escenario / condición de prueba | Resultado esperado |
|---|---|---|---|
| CA-01 | Comandero | Envío sin mesa/Para Llevar o carrito vacío | Bloquea envío y conserva ítems |
| CA-02 | FIFO | A envía 7 tacos antes que B envíe 1 burrito | La secuencia del servidor coloca A primero |
| CA-03 | Realtime | Comanda confirmada con red estable | Aparece en KDS sin recargar; objetivo de latencia a validar |
| CA-04 | Offline | Se pierde Wi-Fi al enviar y luego vuelve | Se conserva localmente, se reintenta y se confirma sin duplicar |
| CA-05 | SLA | Comanda supera 5:01 y 10:01 min | Cambia de verde a amarillo y rojo según umbrales |
| CA-06 | Despacho | Taquero marca pedido listo | Sale de la cola de preparación y registra `ready_at`; no se considera entregado |
| CA-07 | Corte neto | Se entregan 10 órdenes y existen propinas en efectivo | Totales por categoría sin propinas; indicador rotulado como ventas/despachos netos |
| CA-08 | Demanda | Se venden 45 pastor, 30 suadero y 20 refrescos | Ranking correcto por unidades |
| CA-09 | Idempotencia | El mismo UUID se envía repetidamente | Se crea una sola comanda |
| CA-10 | FIFO concurrente | Dos dispositivos envían simultáneamente | Secuencia única y orden determinista asignado por servidor |
| CA-11 | Estados | Taquero marca listo y mesero confirma entrega | Se registran `ready_at` y `delivered_at` por separado |
| CA-12 | Permisos | Usuario intenta operación fuera de su rol | Backend rechaza la operación |
| CA-13 | Auditoría | Administrador cancela una comanda | Se conserva motivo, actor y fecha; no suma al corte |
| CA-14 | Folios | Dos comandas se registran simultáneamente | No se repiten folios dentro de la jornada |
| CA-15 | Precio histórico | Se modifica precio de producto tras una venta | La comanda anterior conserva su precio original |
| CA-16 | Recuperación KDS | Tablet se reinicia | Recupera comandas activas desde servidor |
| CA-17 | Jornada | Se consulta corte en cambio de fecha/turno | Se aplica la definición de jornada y zona horaria acordadas |

## 7. Requisitos no funcionales

- **Consistencia:** el servidor es la fuente de verdad para estados, secuencia FIFO, folios y totales.
- **Idempotencia:** reintentos de red no crean comandas duplicadas.
- **Disponibilidad operativa:** una caída temporal de red no debe borrar la captura local.
- **Recuperación:** KDS y dashboard reconstruyen información desde la base persistente.
- **Seguridad:** autenticación y permisos aplicados en backend/base de datos.
- **Usabilidad:** controles táctiles legibles en celular y tablet.
- **Auditoría:** las acciones relevantes conservan actor y marca temporal.
- **Rendimiento:** la latencia objetivo de Realtime debe medirse en el entorno real y acordarse como criterio de aceptación; el objetivo inicial es menos de un segundo en red estable.

## 8. Decisión de stack tecnológico

| Componente | Tecnología propuesta | Justificación |
|---|---|---|
| Frontend | HTML5, CSS3, JavaScript Vanilla | Ligero y suficiente |
| Aplicación | PWA | Acceso desde celular y tablet |
| Base de datos | PostgreSQL (Supabase) | Integridad relacional |
| Backend | Supabase Auth, Database y funciones/RPC cuando aplique | Reduce infraestructura propia |
| Tiempo real | Supabase Realtime | Sincronización entre dispositivos |
| Offline | IndexedDB | Cola local estructurada |
| Versionado | Git / GitHub | Trazabilidad |
| Hosting | Hosting estático compatible | Separación frontend/backend |

FastAPI y WebSockets propios quedan fuera de la primera implementación, salvo aprobación explícita de un cambio técnico justificado. Las operaciones críticas de asignación de folio, secuencia e idempotencia deben ejecutarse de forma transaccional en servidor/base de datos.

## 9. Alcance y exclusiones

### Incluido
- Comandero móvil para meseros.
- KDS para cocina.
- Flujo de preparación y entrega.
- FIFO central.
- Sincronización en tiempo real.
- Persistencia y reintento offline básico.
- Dashboard de ventas netas y demanda.
- Catálogo y roles necesarios.
- Pruebas, despliegue y documentación del sistema de comandas.

### Excluido
- Menú digital QR y pagos/transferencias del proyecto independiente de menú.
- Portal de pedidos a domicilio.
- Pasarelas de pago o conciliación bancaria automática.
- Gestión de propinas.
- Hardware y conectividad física.
- Funcionalidades nuevas no descritas en este PRD.

Cualquier ampliación requiere evaluación y aprobación previa mediante control de cambios.

## 10. Entregas y aceptación

El proyecto se organiza en entregas incrementales. Cada entrega requiere demostración y validación contra sus criterios de aceptación. La aprobación del responsable del proyecto es requisito para integrar cambios y avanzar al siguiente alcance.

### Definition of Done
- Funcionalidad implementada conforme al alcance aprobado.
- Validaciones de negocio completas.
- Pruebas funcionales satisfactorias.
- Integridad de datos comprobada.
- Interfaz responsive en dispositivos objetivo.
- Documentación actualizada.
- Revisión y autorización del responsable del proyecto antes de integrar cambios.

## 11. Control de cambios

Las aclaraciones que resuelven ambigüedades de requisitos se incorporan en esta versión. Una funcionalidad que incremente el alcance, costo o tiempo requiere:
1. Descripción del cambio.
2. Impacto técnico y comercial.
3. Aprobación del cliente y responsable del proyecto.
4. Actualización de PRD/flujo antes de implementar.
