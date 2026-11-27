# Diagnóstico técnico y plan de mejoras — Sistema de Comandas Los Pepes

**Documento:** Diagnóstico técnico complementario  
**Proyecto:** Sistema de Comandas en Tiempo Real (KDS FIFO)  
**Versión:** 1.0  
**Estado:** Preparación técnica previa al desarrollo  
**Alcance:** Revisión de riesgos técnicos y reglas de negocio. No autoriza cambios de código ni ampliaciones de alcance.

## 1. Propósito

Este documento consolida los puntos débiles identificados en el PRD Growth v2.0 y en los User & System Flows v2.0, junto con las soluciones recomendadas. Su objetivo es que las decisiones queden documentadas antes de iniciar la implementación correspondiente al Hito 1.

Se conserva el alcance funcional existente. Las recomendaciones siguientes precisan reglas, resuelven ambigüedades y agregan controles necesarios para que el sistema sea consistente y verificable.

## 2. Hallazgos y soluciones

### P1. FIFO y sincronización offline — Crítico

**Situación detectada:** los documentos mencionan almacenamiento local y reenvío automático, pero conservar `timestamp_local` no permite garantizar un orden global cuando dos o más dispositivos trabajan desconectados. Los relojes de los celulares pueden diferir y una comanda offline no puede ocupar de forma definitiva una posición en la cola central hasta ser recibida por el servidor.

**Solución propuesta:**
- Generar un `client_order_id` UUID en el dispositivo antes de guardar o enviar la comanda.
- Guardar las comandas pendientes en IndexedDB. No usar LocalStorage como cola transaccional principal.
- Al recibir una comanda, el backend asigna `server_received_at` y una secuencia monotónica de recepción (`queue_sequence`).
- Ordenar la cola central por `queue_sequence` ascendente. `server_received_at` queda como marca temporal oficial y dato de auditoría.
- Implementar idempotencia mediante restricción única sobre `client_order_id`; reintentar el mismo envío no debe crear otra comanda.
- Mostrar estados visibles: pendiente de sincronización, sincronizando, aceptada por servidor y error de sincronización.
- La hora local puede conservarse como dato informativo, nunca como fuente de verdad FIFO.

**Regla operativa:** las comandas capturadas offline se incorporan a la cola en el orden en que el servidor las recibe. No es técnicamente posible garantizar el orden real de captura entre dispositivos desconectados sin una autoridad central disponible.

**Criterios de aceptación adicionales:**
1. Un mismo `client_order_id` enviado varias veces produce una sola comanda.
2. La cola se ordena por `queue_sequence`, incluso si dos registros comparten timestamp.
3. Una comanda offline no aparece como aceptada por cocina hasta recibir confirmación del servidor.
4. La reconexión reintenta los pendientes sin duplicar registros.

### P2. Estados de la comanda — Crítico

**Situación detectada:** `LISTO_ENTREGADO` combina la finalización de preparación con la entrega al cliente. Esto impide medir por separado los tiempos de cocina y despacho, y asigna al taquero una acción que puede corresponder al mesero.

**Solución propuesta:** separar el estado operativo de la sincronización y el ciclo de vida de la comanda.

| Estado | Responsable / origen | Significado |
|---|---|---|
| `PENDING_SYNC` | PWA del mesero | Capturada localmente, aún no confirmada por servidor |
| `QUEUED` | Backend | Aceptada y asignada a la cola FIFO |
| `PREPARING` | Taquero | Preparación iniciada |
| `READY` | Taquero | Preparación terminada; pendiente de entrega |
| `DELIVERED` | Mesero | Pedido entregado al cliente |
| `CANCELLED` | Administrador autorizado | Comanda anulada con motivo y auditoría |

`PENDING_SYNC` es un estado de sincronización local y no debe confundirse con un estado persistido centralmente antes de que exista conexión.

**Marcas de tiempo recomendadas:** `server_received_at`, `preparation_started_at`, `ready_at`, `delivered_at`, `cancelled_at`. `completed_at` puede mantenerse temporalmente por compatibilidad documental, pero debe definirse si representa `ready_at` o `delivered_at`; se recomienda sustituir su uso ambiguo por las marcas específicas.

**Criterios de aceptación adicionales:**
1. Marcar una comanda como `READY` no la registra como entregada.
2. Solo un rol autorizado puede marcar `DELIVERED`.
3. Las transiciones no permitidas son rechazadas por el backend.
4. Cada transición registra actor, fecha y estado anterior/nuevo.

### P3. Control financiero y significado de “neto” — Crítico

**Situación detectada:** el PRD denomina “cobrados” o “recaudados” a pedidos que se suman al corte al pulsar `Listo / Entregado`. La finalización de preparación o entrega no demuestra que el pago haya sido recibido.

**Solución propuesta:**
- Diferenciar venta generada, preparación, entrega, pago confirmado y cancelación.
- Definir el reporte actual como **resumen de ventas/despachos netos**, no como efectivo recaudado, mientras no exista captura o conciliación de pagos.
- Si el negocio desea registrar pagos, agregar `payment_status` (por ejemplo `PENDING`, `PAID`, `REFUNDED`) y `paid_at`, además de quién confirmó el pago y el método, si el cliente lo autoriza.
- Mantener la regla original de no capturar ni sumar propinas.
- Excluir pedidos cancelados de los totales, conservando su historial.
- Definir si el corte se calcula por fecha de creación, entrega o pago. Para ventas entregadas, se recomienda agrupar por `delivered_at`; para recaudación, por `paid_at`.

**Criterios de aceptación adicionales:**
1. Una comanda `READY` no se considera automáticamente pagada.
2. Un pedido cancelado no suma al corte.
3. Los reportes distinguen ventas/despachos de pagos confirmados.
4. Propinas permanecen excluidas del cálculo.

### P4. Seguridad, autenticación y permisos — Alta

**Situación detectada:** el flujo protege el dashboard mediante un PIN administrativo, pero no define autenticación individual ni autorización en servidor.

**Solución propuesta:**
- Usar autenticación individual para cada persona que opere el sistema.
- Definir roles: `WAITER`, `COOK`, `ADMIN`.
- Aplicar permisos mínimos por operación y validar autorización en backend/base de datos; ocultar botones en frontend no es un control de seguridad.
- Si se utiliza Supabase, habilitar RLS en tablas expuestas y crear políticas por rol y operación.
- No incluir claves `service_role` ni secretos en el frontend.
- Registrar cancelaciones, cambios de productos/precios relevantes y acciones administrativas en una bitácora.
- El PIN puede mantenerse como confirmación adicional para operaciones sensibles, no como sustituto de autenticación.

**Criterios de aceptación adicionales:**
1. Un mesero no puede modificar estados exclusivos de cocina o administración.
2. Un taquero no puede consultar ni alterar configuración financiera.
3. Un usuario no autenticado no puede consultar comandas ni dashboard.
4. Las políticas de seguridad se prueban directamente contra la base de datos/API.

### P5. Integridad de datos y reglas de jornada — Alta

**Situación detectada:** se describen `orders`, `products` y `order_items`, pero faltan decisiones de integridad para folios concurrentes, precios históricos, jornada y auditoría.

**Solución propuesta:**
- Generar folios diarios en servidor con operación transaccional y restricción única; nunca calcular el siguiente folio leyendo el máximo desde el cliente.
- Definir zona horaria del negocio: `America/Mexico_City`, almacenando timestamps en UTC y presentándolos en hora local.
- Definir qué significa “jornada”: fecha calendario o turno operativo. Si el servicio cruza medianoche, el negocio debe decidir a qué jornada pertenece la venta.
- Guardar en cada `order_item` una copia de `product_name`, `unit_price` y categoría al momento de la venta. Los cambios posteriores al catálogo no alteran tickets históricos.
- Usar tipos numéricos exactos para importes (por ejemplo `numeric` en PostgreSQL), no punto flotante.
- Aplicar claves foráneas, restricciones `CHECK`, cantidades positivas y reglas para evitar órdenes vacías.
- Conservar cancelaciones y cambios mediante estado y bitácora; evitar borrado físico de operaciones.
- Definir política de respaldo y retención antes de producción.

**Criterios de aceptación adicionales:**
1. Dos comandas simultáneas no reciben el mismo folio dentro de la jornada.
2. Cambiar el precio de un producto no modifica pedidos anteriores.
3. No se aceptan cantidades menores a uno ni comandas sin artículos.
4. La fecha de corte usa una única zona horaria y una definición acordada de jornada.

### P6. Pruebas operativas y resiliencia — Alta

**Situación detectada:** los criterios existentes cubren FIFO, Realtime, offline, SLA y cierre, pero no forman todavía una matriz completa de pruebas multi-dispositivo y recuperación.

**Solución propuesta:** probar como mínimo tres clientes simultáneos: celular del mesero, tablet KDS y equipo administrativo.

| Escenario | Resultado esperado |
|---|---|
| Dos comandas simultáneas | Secuencia central única y orden determinista |
| Pérdida de Wi-Fi | Pendiente local visible, sin falsa confirmación |
| Reconexión | Reenvío idempotente sin duplicados |
| Doble toque | Una sola comanda |
| Cierre/reapertura de PWA | Pendientes persistidos en IndexedDB |
| Reinicio de tablet | KDS recupera la cola desde servidor |
| Cancelación | Motivo, actor y fecha auditables |
| Cambio de precio | Tickets históricos intactos |
| Cierre de jornada | Totales reproducibles y sin duplicados |
| Sesión expirada | Operaciones protegidas requieren autenticación |

**Criterio de aceptación global:** ninguna comanda confirmada por servidor se pierde; los reintentos no generan duplicados; los estados y totales pueden reconstruirse desde los datos persistidos.

## 3. Decisión de stack recomendada

El README original menciona Supabase y FastAPI como alternativas simultáneas. Para evitar duplicar backend, autenticación y sincronización, se recomienda elegir una sola ruta para esta primera versión.

| Capa | Decisión recomendada | Motivo |
|---|---|---|
| Interfaz | HTML, CSS y JavaScript | Ligera y suficiente para el alcance |
| Aplicación | PWA | Uso desde celular y tablet |
| Base de datos | PostgreSQL administrado por Supabase | Transacciones e integridad relacional |
| Backend | Supabase (Auth, Database y funciones/RPC cuando se requiera lógica transaccional) | Menor carga de infraestructura |
| Tiempo real | Supabase Realtime | Actualización entre dispositivos |
| Offline | IndexedDB | Persistencia estructurada de pendientes |
| Versionado | Git y GitHub | Historial y revisión de cambios |
| Hosting frontend | Servicio estático compatible | Separación del frontend y backend |

FastAPI queda como alternativa futura únicamente si una necesidad concreta justifica un backend propio. No se propone introducir Docker, microservicios o infraestructura adicional en esta etapa.

**Condición previa a implementar:** validar en una prueba técnica que el mecanismo elegido de Supabase permite asignar la secuencia FIFO, crear folios concurrentes e imponer idempotencia mediante operaciones transaccionales. La lógica crítica no debe depender de una secuencia de llamadas independientes desde el navegador.

## 4. Ajustes de consistencia documental

1. Sustituir el botón único `LISTO / ENTREGADO` por acciones separadas: `MARCAR LISTO` y `CONFIRMAR ENTREGA`.
2. Mantener el FIFO, pero precisar que el orden garantizado es el de recepción confirmada por el servidor.
3. Sustituir “dinero recaudado” por “ventas netas/despachos netos” cuando no exista confirmación de pago.
4. Mantener la exclusión de propinas.
5. Aclarar que el almacenamiento offline local no equivale a una comanda aceptada por cocina.
6. Mantener los cuatro módulos/épicas originales y sus objetivos.
7. Documentar los permisos y la auditoría sin convertir el proyecto en una arquitectura sobredimensionada.

## 5. Alcance y control de cambios

Este diagnóstico no modifica el precio aceptado ni autoriza trabajo adicional por sí mismo. Las recomendaciones que aclaren requisitos existentes deben incorporarse a los documentos. Si durante el desarrollo una recomendación implica una funcionalidad nueva no contemplada en la cotización aceptada —por ejemplo, conciliación de pagos, exportaciones avanzadas o reportes adicionales— debe evaluarse y aprobarse mediante control de cambios antes de implementarse.

## 6. Criterio de aprobación previo al código

Antes de iniciar el desarrollo del Hito 1 deben quedar acordados:
- El orden FIFO basado en recepción del servidor.
- Los estados y responsables de transición.
- El significado del corte neto y si habrá confirmación de pago.
- Los roles y permisos.
- La definición de jornada y folio.
- La ruta tecnológica definitiva basada en Supabase.
- Los escenarios mínimos de prueba.

La implementación queda sujeta al flujo de autorización del responsable del proyecto. Ningún cambio de código, alcance o arquitectura se integra sin su revisión y aprobación.
