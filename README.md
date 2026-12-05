# Sistema de Comandas — Taquería Los Pepes

Sistema web progresivo (PWA) para gestionar comandas en tiempo real, organizar la preparación en cocina mediante una cola FIFO verificable, controlar el cobro en caja (incluyendo pagos mixtos) y consolidar métricas operativas por jornada.

> Este repositorio corresponde exclusivamente al **Sistema de Comandas**. Es un proyecto independiente del menú digital QR y no incluye portal de pedidos a domicilio ni pasarelas de pago.

---

## Objetivo

Digitalizar el ciclo completo de una comanda desde su captura por el mesero hasta su preparación en plancha, entrega, cobro y cierre de jornada. La prioridad es reducir errores de comunicación, evitar la priorización arbitraria de pedidos, agilizar el cobro manual y ofrecer visibilidad confiable sobre ventas netas y tiempos operativos.

---

## Módulos

| Módulo | Descripción |
| :--- | :--- |
| **Comandero móvil** | Captura ágil por folio (sin exigir mesa, conservando modalidad *Para llevar*), categorías, cantidades, modificadores, notas y envío idempotente. |
| **KDS de cocina** | Visualización en tablet de tarjetas completas por comanda aceptadas por el servidor, ordenadas estrictamente mediante FIFO. |
| **Preparación y entrega** | Seguimiento independiente de estados operativos (`en_cola`, `en_preparacion`, `lista`, `entregada`, `cancelada`). |
| **Cobro y caja** | Calculadora para registrar uno o varios pagos por comanda (efectivo, transferencia y tarjeta), cálculo de cambio y saldo pendiente. |
| **Dashboard y jornadas** | Métricas de ventas netas por categoría, ranking de productos, tiempos SLA, control de desperdicio y cierre atómico de jornada. |
| **Administración** | Gestión de usuarios, roles, catálogo de platillos y auditoría de eventos y ajustes. |

---

## Actores y permisos

* **Mesero:** Crea comandas, solicita modificaciones (solo desde la posición 3 en adelante de la cola FIFO), confirma entregas, registra pagos y ejecuta cancelaciones con motivo y confirmación.
* **Taquero:** Consulta la fila FIFO de cocina, marca el inicio de preparación y marca los pedidos como `LISTA`. No edita ni cancela comandas.
* **Administrador:** Tiene acceso total a los módulos administrativos y operativos (sin crear identidades ficticias), consulta el dashboard, administra catálogo/usuarios, autoriza ajustes sobre comandas pagadas y ejecuta el **Cierre de Jornada**.

---

## Reglas operativas principales

* **Identificación por folio:** Los pedidos operan por folio diario asignado por el servidor (no se exige número de mesa; se conserva la opción *Para llevar*).
* **Cola FIFO estricta:** El orden lo determina `received_at` en el servidor. No existe reordenamiento manual.
* **Edición controlada:** Las posiciones **1 y 2** de la cola activa están bloqueadas para edición. A partir de la **posición 3**, el mesero puede solicitar cambios (validados transaccionalmente en el servidor sin alterar el folio ni la posición original).
* **Resiliencia Offline:** Las comandas capturadas sin internet se guardan localmente en `IndexedDB` como `PENDIENTE DE SINCRONIZAR` con un `UUID` idempotente y no ocupan posición FIFO hasta que el servidor las confirma.
* **Estados desacoplados:** Preparación, entrega y pago son dimensiones independientes. Una comanda entregada puede seguir pendiente de pago.
* **Pagos mixtos y manuales:** Se admiten múltiples métodos de pago por comanda. El sistema calcula saldos y cambio en efectivo, pero la verificación de transferencias o terminal bancaria es manual. Los importes netos excluyen propinas.
* **Cancelación y trazabilidad:** Ninguna comanda o pago se borra físicamente (`DELETE`). Las cancelaciones posteriores al inicio de preparación se registran como desperdicio operativo.
* **Cierre de jornada atómico:** El cierre es una acción explícita del administrador que genera snapshots inmutables. La siguiente comanda recibida inicia automáticamente una nueva jornada con folio `#001`.

---

## Stack tecnológico acordado (Sprint 0)

| Capa | Tecnología | Responsabilidad |
| :--- | :--- | :--- |
| **Aplicación web** | Astro | Rutas, páginas, layouts y endpoints de servidor. |
| **Lenguaje** | TypeScript | Contratos, tipos de dominio y validación estática. |
| **UI** | HTML semántico + CSS | Interfaces responsive para móvil, tablet y escritorio. |
| **Base de datos** | Supabase PostgreSQL | Persistencia relacional, integridad financiera (`NUMERIC`) y transacciones. |
| **Hosting / Despliegue** | Vercel | Build, despliegue, dominios y funciones server-side. |
| **PWA y Offline** | Service Worker + IndexedDB | Caché de recursos estáticos y bandeja local de comandas pendientes. |
| **Tiempo real** | Supabase Realtime | Notificación de cambios de PostgreSQL a mesero y KDS; resincronización mediante API. |
| **Versionado** | Git y GitHub | Control de versiones, revisiones y flujo de despliegue. |

> **Nota arquitectónica:** Supabase concentra PostgreSQL, autenticación y Realtime. Railway no forma parte del stack propuesto y no se implementará un servidor local dentro del establecimiento para el MVP. Supabase Realtime deberá validarse mediante un spike técnico antes del Sprint 3.

---

## Documentación

La documentación funcional y técnica actualizada al **Sprint 0** se encuentra en este repositorio en formato Markdown:

* [`PRD_Sistema_Comandas_Los_Pepes_v3.md`](./PRD_Sistema_Comandas_Los_Pepes_v3.md): Alcance funcional, actores, reglas de negocio, métricas de dashboard y criterios de aceptación (`CA-01` a `CA-13`).
* [`Arquitectura_Tecnica_Comandas_Los_Pepes_v1.md`](./Arquitectura_Tecnica_Comandas_Los_Pepes_v1.md): Stack tecnológico, arquitectura lógica, estrategia offline, seguridad, estructura de carpetas y pruebas técnicas obligatorias.
* [`Modelo_Datos_y_Flujos_Comandas_Los_Pepes_v1.md`](./Modelo_Datos_y_Flujos_Comandas_Los_Pepes_v1.md): Esquema relacional SQL en PostgreSQL, diagrama de relaciones, máquina de estados, reglas transaccionales y pruebas de integridad.

---

## Estado del proyecto

* **Etapa actual:** Sprint 0 — Documentación funcional, arquitectura técnica y modelo de datos completados.
* **Desarrollo:** Pendiente de validación técnica (spike de Realtime y concurrencia en Vercel/Supabase) e inicio de implementación incremental.

---

## Alcance y exclusiones (MVP)

Este repositorio contempla exclusivamente el sistema interno de comandas. **Queda fuera de alcance:**
* Menú digital QR para clientes.
* Portal de pedidos a domicilio.
* Pasarelas de pago, conexión con bancos o validación automática de transferencias/tarjetas.
* Servidor local o base de datos autónoma dentro de la taquería sin salida a internet.
* Gestión obligatoria de mesas o planos del local.
* Facturación electrónica, contabilidad fiscal, nómina o control de inventario.
* Gestión de propinas dentro del corte de ventas netas.

---

## Flujo de trabajo y criterios de aceptación

El desarrollo se ejecuta mediante **Scrum / entregas incrementales**. Cualquier cambio de código, arquitectura o ampliación de alcance requiere revisión y autorización previa antes de integrarse.

### Criterios generales de verificación
1. **Idempotencia:** Los reintentos de red o dobles toques no duplican comandas (`idempotency_key`).
2. **Integridad FIFO:** Dos altas simultáneas no duplican folios ni alteran el orden confirmado por servidor; no se permiten ediciones en posiciones 1 y 2.
3. **Inmutabilidad histórica:** Cambiar precios o categorías en el catálogo no altera las ventas ni los snapshots de jornadas pasadas.
4. **Precisión financiera:** Los pagos mixtos y el cambio en efectivo se calculan sin alterar el total de venta; propinas y cancelaciones quedan excluidas de los ingresos netos.
5. **Atomicidad de jornada:** Ninguna comanda queda dividida entre una jornada cerrada y una nueva.