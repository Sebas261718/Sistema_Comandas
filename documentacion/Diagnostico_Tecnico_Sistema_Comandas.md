# ARQUITECTURA TÉCNICA
**Sistema de Comandas Los Pepes — Diseño de solución**  
*Versión 1.0 | Sprint 0 | 04 de diciembre de 2026*

---

## 1. Propósito y alcance
Definir la arquitectura técnica objetivo para implementar el PRD v3.0. La arquitectura mantiene Vercel como plataforma obligatoria de despliegue y utiliza Supabase como servicio administrado de PostgreSQL, autenticación y comunicación en tiempo real. No se requiere un servidor WebSocket propio en Railway.

---

## 2. Stack tecnológico acordado

| Capa | Tecnología | Responsabilidad |
| :--- | :--- | :--- |
| **Aplicación web** | Astro | Rutas, páginas, layouts y endpoints de servidor. |
| **Lenguaje** | TypeScript | Contratos, tipos de dominio y validación estática. |
| **UI** | HTML semántico + CSS | Interfaces responsive para móvil, tablet y escritorio. |
| **Base de datos** | Supabase PostgreSQL | Persistencia relacional y transacciones. |
| **Hosting/despliegue** | Vercel | Build, despliegue, dominios y funciones server-side compatibles. |
| **PWA** | Service Worker | Cache de recursos estáticos e instalación. |
| **Offline** | IndexedDB | Bandeja local de comandas no confirmadas. |
| **Autenticación** | Supabase Auth | Identidad y sesiones; los roles operativos de mesero, taquero y administrador se mantienen en el modelo de la aplicación. |
| **Realtime** | Supabase Realtime | Suscripción a cambios/eventos de PostgreSQL para actualizar KDS y vistas operativas; requiere spike técnico de autorización, latencia y reconexión. |
| **Repositorio** | GitHub | Control de versiones, revisiones y despliegues. |

Supabase proporciona PostgreSQL, Auth y Realtime; Vercel conserva el hosting, despliegue y ejecución de Astro. Son servicios complementarios. El dominio existente se conserva en Vercel.

---

## 3. Arquitectura lógica

```text
Mesero PWA ──HTTPS──> Astro API en Vercel ──TLS/SQL──> Supabase PostgreSQL
       │                         │                         │
       └── IndexedDB             └── commit confirmado ────┴──> Supabase Realtime
                                                               │
KDS Tablet <───────────────────────────────────────────────────┘
Dashboard Admin ──HTTPS/API──> Astro API ──> Supabase PostgreSQL
```

Supabase PostgreSQL es la fuente de verdad. Supabase Realtime notifica cambios confirmados; una pantalla que se reconecta debe consultar nuevamente el estado actual desde la API.

---

## 4. Comunicación en tiempo real con Supabase
Se utilizará Supabase Realtime para notificar cambios de comandas y jornadas a las interfaces conectadas. No se desplegará un servidor WebSocket propio. El mecanismo concreto (Postgres Changes y/o Broadcast) se definirá en el spike técnico según el patrón de eventos, volumen y permisos requeridos. La API de Astro en Vercel seguirá siendo responsable de ejecutar y validar las operaciones de negocio.

* **Requisito:** publicar evento de comanda creada, modificada, lista, entregada, cancelada y jornada cerrada.
* **Requisito:** reconexión con resincronización desde API.
* **Requisito:** autenticación/autorización de canales; no exponer credenciales de base de datos al navegador.
* **Requisito:** las notificaciones deben corresponder a cambios confirmados en PostgreSQL; no se debe anunciar una comanda antes de confirmar su transacción.
* **Requisito:** si realtime falla, el KDS debe poder recuperar la cola mediante consulta API y un mecanismo de respaldo.

---

## 5. Módulos de aplicación

| Módulo | Responsabilidad |
| :--- | :--- |
| **Auth** | Sesiones, identidad, roles y autorización server-side. |
| **Comandero** | Catálogo, carrito, modificadores, borradores y envío idempotente. |
| **Orders API** | Creación, consulta, edición solicitada, cancelación y estados. |
| **KDS** | Cola FIFO, ventana de preparación, tarjetas completas y pedidos listos. |
| **Delivery** | Confirmación de entrega y trazabilidad. |
| **Payments** | Pagos parciales/múltiples, cambio, saldo y confirmación manual. |
| **Shifts** | Jornadas, cierre atómico y snapshots del dashboard. |
| **Reports** | Ventas por categoría/producto, pagos, tiempos y cancelaciones. |
| **Audit** | Registro inmutable de eventos y actor. |

---

## 6. Identidad, roles y acceso
* Las credenciales identifican a una persona/cuenta; los roles determinan permisos.
* El administrador puede abrir vistas operativas desde la misma sesión, sin cerrar sesión ni crear una identidad ficticia.
* El servidor valida permisos en cada endpoint. Ocultar botones en frontend no constituye seguridad.
* El usuario que ejecuta la acción queda registrado en auditoría, incluso cuando el administrador usa el módulo de mesero o KDS.
* Se recomienda PIN corto de reautenticación para acciones sensibles (cancelar, cerrar jornada o registrar ajustes), sujeto a diseño de UX y seguridad.

---

## 7. Estrategia offline y conectividad

### 7.1 Comportamiento esperado
1. El cliente intenta enviar la comanda por HTTPS.
2. Si no hay conexión, guarda el payload y un UUID idempotente en IndexedDB.
3. La interfaz muestra estado `PENDIENTE DE SINCRONIZAR`; no muestra folio definitivo ni confirma recepción en cocina.
4. Al recuperar conectividad, reintenta el envío.
5. El servidor valida el UUID; si ya fue procesado, devuelve la comanda existente en lugar de crear otra.
6. Al recibir confirmación, la app actualiza el estado local y elimina la tarea pendiente.

### 7.2 Límites
Un hotspot móvil sirve como respaldo únicamente si tiene datos móviles y acceso a Internet. Una red Wi-Fi local aislada puede conectar dispositivos entre sí, pero no permite llegar a Vercel o Supabase. El MVP no incluirá un servidor local ni una base de datos autónoma dentro del establecimiento.

---

## 8. Seguridad y protección de datos
* Claves privilegiadas de Supabase solo en variables de entorno server-side de Vercel; nunca exponer `service_role` en el navegador.
* Aplicar políticas RLS a las tablas expuestas por la API de Supabase. Las operaciones privilegiadas se ejecutan exclusivamente desde el backend y con autorización explícita.
* Separar variables de desarrollo, preview y producción.
* Usar TLS y consultas parametrizadas.
* Validar tipos, cantidades, precios y transiciones de estado en backend.
* Aplicar autorización por rol y auditoría de operaciones sensibles.
* No guardar datos completos de tarjeta ni credenciales bancarias.
* Limitar datos personales del cliente a lo estrictamente necesario.
* Configurar backups de Supabase y probar periódicamente restauración.

---

## 9. Integridad y concurrencia
* Creación de comanda, asignación de folio y vínculo con jornada deben ejecutarse en una transacción.
* El cierre de jornada debe bloquear nuevas asignaciones a esa jornada y producir el snapshot de forma atómica.
* La regla de bloqueo de las dos primeras comandas se valida en servidor con bloqueo/aislamiento transaccional adecuado.
* Los cambios de estado deben validar el estado anterior permitido.
* Los importes se almacenan en `NUMERIC`/`DECIMAL`, nunca en punto flotante binario.
* El total de comanda se calcula en servidor con precios vigentes al momento de crearla; el navegador no es autoridad financiera.

---

## 10. Observabilidad y operación
* Registrar errores de API, fallos de sincronización y desconexiones realtime.
* Mostrar indicadores de estado: conectado, sin conexión, pendientes de sincronizar y último sync.
* Monitorear latencia de recepción de comanda y entrega de eventos.
* Configurar alertas de errores de producción y límites de consumo.
* Disponer de entornos Preview/Staging y Production separados.
* Definir procedimiento de rollback de despliegue y recuperación de backup.

---

## 11. Estructura de proyecto sugerida

```text
src/
  components/
    shared/
    order/
    kds/
    payments/
  layouts/
  pages/
    api/
      auth/
      orders/
      payments/
      shifts/
      reports/
    mesero/
    kds/
    admin/
  lib/
    auth/
    db/
    validation/
    realtime/
    offline/
    domain/
  styles/
  types/
  middleware.ts
```

La estructura es una guía inicial; no obliga a introducir capas o abstracciones innecesarias. Se ajustará al repositorio real antes de implementar.

---

## 12. Prueba técnica obligatoria antes de Sprint 3

| Prueba | Criterio de salida |
| :--- | :--- |
| **Deploy en Vercel** | API y variables de entorno operan en Preview y Production. |
| **Supabase Realtime** | KDS recibe evento autorizado en tiempo real y resincroniza al reconectar. |
| **Concurrencia FIFO** | Dos meseros crean comandas simultáneamente sin folios duplicados ni inversión arbitraria. |
| **Cierre concurrente** | No se asignan comandas a jornada ya cerrada. |
| **Offline** | Reintentos no duplican comandas. |

---

## 13. Decisiones explícitas
* Se mantiene Vercel como hosting y despliegue.
* Supabase será el proveedor administrado de PostgreSQL, Auth y Realtime.
* Railway no forma parte de la arquitectura propuesta.
* No se añade framework frontend adicional por defecto.
* No se implementa servidor local en el MVP.
* Supabase Realtime queda sujeto a spike técnico antes del Sprint 3.