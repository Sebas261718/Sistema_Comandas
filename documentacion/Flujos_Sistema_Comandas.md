# User & System Flows — Sistema de Comandas (KDS FIFO)

**Documento:** User & System Flows  
**Proyecto:** Taquería Los Pepes  
**Versión base:** 2.0  
**Versión documental:** 2.1  
**Actores:** Mesero, Taquero, Dueño / Administrador  
**Estado:** Definición previa al desarrollo  
**Alcance exclusivo:** Sistema de comandas. No incluye menú QR ni portal de pedidos a domicilio.

> **Nota de conservación:** Se mantienen los recorridos y procesos de la versión 2.0, ajustando los puntos donde se mezclaban sincronización, aceptación de servidor, preparación, entrega y corte financiero.

## 1. Diagramas de Flujo de Usuario Principal (Navegación UI/UX)

Se documentan los recorridos de interacción para los tres roles operativos que utilizan el sistema durante el servicio: Mesero (captura en piso), Taquero (producción en plancha) y Dueño/Administrador (supervisión y corte neto).

### 1.1 Flujo de Navegación del Mesero (Comandero Móvil)

```mermaid
flowchart TD
    A[Mesero abre Web App / PWA en celular] --> B[Selecciona destino]
    B --> C{Mesa o Para Llevar}
    C --> D[Selecciona categoría: Tacos / Burritos / Bebidas]
    D --> E[Selecciona producto y cantidad]
    E --> F[Agrega modificadores y nota opcional]
    F --> G[Revisa resumen y subtotal neto]
    G --> H{¿Carrito válido?}
    H -- No --> E
    H -- Sí --> I[Genera client_order_id UUID]
    I --> J[Guarda borrador / pendiente en IndexedDB]
    J --> K[Enviar a servidor]
    K --> L{¿Servidor confirma?}
    L -- No --> M[Muestra pendiente de sincronización]
    M --> N[Reintento automático con mismo UUID]
    N --> K
    L -- Sí --> O[Muestra folio y comanda aceptada]
    O --> P[Limpia carrito y vuelve a selección de destino]
```

**Elementos de captura:**
- Selección de mesa activa o `Para Llevar`.
- Categorías: Tacos, Burritos y Bebidas.
- Producto y cantidad (+/-).
- Modificadores: `Con todo`, `Sin cebolla`, `Sin cilantro`, `Con copia`, `Salsa aparte`.
- Nota corta opcional por ítem.
- Resumen de ítems y subtotal neto.

**Reglas de interacción:**
- El envío se bloquea si falta el destino o el carrito está vacío.
- Se bloquea la doble pulsación visualmente, pero la protección definitiva contra duplicados es la idempotencia del servidor.
- Cada intento de reenvío conserva el mismo `client_order_id`.
- La interfaz no afirma que una comanda está en cocina hasta recibir confirmación.
- Al quedar aceptada, muestra folio y confirmación; después limpia el carrito.

### 1.2 Flujo de Navegación del Taquero (Pantalla KDS en Plancha)

```mermaid
flowchart TD
    A[Tablet fija en plancha abre KDS] --> B[Consulta comandas activas al servidor]
    B --> C[Ordena por queue_sequence ASC]
    C --> D[Renderiza tarjetas FIFO]
    D --> E[Recibe evento Realtime]
    E --> F[Actualiza cola y orden]
    D --> G[Taquero inicia preparación]
    G --> H[Estado PREPARING]
    H --> I[Taquero pulsa MARCAR LISTO]
    I --> J[Servidor registra ready_at y estado READY]
    J --> K[Comanda sale de cola de preparación]
    K --> L[Mesero visualiza pedido listo]
```

**Lectura de cada tarjeta:**
- Folio.
- Origen (mesa / para llevar).
- Cronómetro desde aceptación del servidor.
- Semáforo SLA: verde 0–5 min, amarillo 5–10 min, rojo +10 min.
- Platillos, cantidades y modificadores resaltados.
- Acción `Marcar listo`.

La tablet debe recuperar la cola desde el servidor al recargar o reiniciar. Realtime actualiza la vista, pero no sustituye la persistencia central.

### 1.3 Flujo de Navegación del Mesero — Entrega

```mermaid
flowchart TD
    A[Mesero consulta pedidos READY] --> B[Identifica folio y destino]
    B --> C[Entrega pedido al cliente]
    C --> D[Confirma ENTREGADO]
    D --> E[Servidor valida rol y transición]
    E --> F[Registra delivered_at]
    F --> G[Actualiza historial y métricas]
```

La confirmación de entrega es independiente de la finalización de preparación. La confirmación de entrega tampoco demuestra por sí sola que el pago haya sido recibido.

### 1.4 Flujo de Navegación del Dueño / Encargado (Dashboard)

```mermaid
flowchart TD
    A[Usuario abre dashboard] --> B[Autenticación]
    B --> C{¿Rol ADMIN?}
    C -- No --> D[Acceso denegado]
    C -- Sí --> E[Selecciona jornada / fecha]
    E --> F[Consulta indicadores netos]
    F --> G[Consulta bitácora cronológica]
    G --> H[Consulta ranking por unidades]
```

**Bloques del dashboard:**
1. Indicadores netos por categoría: Tacos, Burritos, Bebidas y Gran Total.
2. Bitácora: folio, hora de entrada, hora listo, hora entrega, tiempo de preparación, detalle e importe neto.
3. Ranking: productos más vendidos por categoría.

Mientras no exista confirmación de pago, los indicadores se rotulan como **ventas/despachos netos**, no como dinero recaudado o pagos confirmados.

## 2. Diagramas de Procesos Críticos (System & Edge Flows)

### 2.1 Proceso Crítico A: Transmisión FIFO y Resiliencia Offline

```mermaid
flowchart TD
    A[Mesero pulsa ENVIAR A PLANCHA] --> B[Validar destino e ítems]
    B --> C[Generar o recuperar client_order_id UUID]
    C --> D[Persistir comanda en IndexedDB]
    D --> E{¿Hay conexión?}
    E -- No --> F[Marcar pendiente de sincronización]
    F --> G[Esperar evento online / reintento]
    G --> E
    E -- Sí --> H[Enviar solicitud al backend]
    H --> I{¿UUID ya procesado?}
    I -- Sí --> J[Devolver comanda existente]
    I -- No --> K[Validar usuario, rol, catálogo y cantidades]
    K --> L[Transacción: asignar folio y queue_sequence]
    L --> M[Registrar server_received_at]
    M --> N[Guardar orders y order_items]
    N --> O[Confirmar aceptación]
    O --> P[Emitir evento Realtime]
    P --> Q[KDS actualiza cola por queue_sequence]
    Q --> R[Mesero recibe folio y confirmación]
```

**Reglas técnicas:**
- `client_order_id` se genera una sola vez por comanda y se conserva en todos los reintentos.
- IndexedDB conserva las comandas no confirmadas incluso si se cierra la PWA.
- El servidor asigna `queue_sequence` y `server_received_at`; no se confía en el reloj del celular.
- El orden FIFO garantizado es el de recepción confirmada por el servidor.
- Dos comandas que se capturaron offline en dispositivos distintos no pueden ordenarse con certeza por hora real de captura mientras no exista conexión central. Se incorporan a la cola según recepción del servidor.
- Una restricción única sobre `client_order_id` evita duplicados.
- La asignación de folio y secuencia debe ser transaccional para evitar colisiones.

**Estados visibles de sincronización:**

| Estado de interfaz | Significado |
|---|---|
| Pendiente de sincronizar | Guardada localmente, sin confirmación central |
| Sincronizando | Solicitud en curso |
| Aceptada | Servidor confirmó folio y posición FIFO |
| Error | No pudo sincronizarse; se conserva para reintento o revisión |

### 2.2 Proceso Crítico B: Preparación, Despacho y Consolidación del Corte

```mermaid
flowchart TD
    A[Comanda QUEUED aparece en KDS] --> B[Taquero inicia preparación]
    B --> C[Servidor registra PREPARING y preparation_started_at]
    C --> D[Taquero pulsa MARCAR LISTO]
    D --> E[Servidor registra READY y ready_at]
    E --> F[Pedido aparece para entrega]
    F --> G[Mesero entrega al cliente]
    G --> H[Mesero confirma ENTREGADO]
    H --> I[Servidor valida rol y transición]
    I --> J[Registra DELIVERED y delivered_at]
    J --> K[Actualiza ventas/despachos netos]
    K --> L[Actualiza agregados por categoría y producto]
    L --> M[KDS retira tarjeta de cola activa]
    M --> N[Dashboard actualiza bitácora y métricas]
```

**Reglas de consolidación:**
- `ready_at - preparation_started_at` permite medir preparación.
- `delivered_at - ready_at` permite medir espera de entrega.
- `delivered_at - server_received_at` permite medir tiempo total hasta entrega.
- El importe neto se calcula con los precios históricos de los ítems.
- No se suman propinas.
- Una comanda cancelada no suma al corte.
- Entrega no equivale a pago confirmado. Si se necesita medir recaudación real, debe existir un registro de pago separado.

## 3. Matriz de Estados y Transiciones de la Comanda

| Estado | Evento disparador | Actor responsable | Visible en KDS | Efecto en reporte |
|---|---|---|---|---|
| `PENDING_SYNC` | Captura sin confirmación de red/servidor | PWA del mesero | No | No se contabiliza |
| `QUEUED` | Recepción confirmada y secuencia asignada | Backend | Sí | No se considera entregada |
| `PREPARING` | Taquero inicia elaboración | Taquero | Sí | Registra inicio |
| `READY` | Taquero termina preparación | Taquero | Sale de cola de preparación; queda pendiente de entrega | Registra fin de preparación |
| `DELIVERED` | Mesero confirma entrega | Mesero | No | Se incluye en ventas/despachos netos |
| `CANCELLED` | Anulación autorizada con motivo | Administrador | No | No se incluye; se conserva auditoría |

### 3.1 Transiciones permitidas

```mermaid
stateDiagram-v2
    [*] --> PENDING_SYNC
    PENDING_SYNC --> QUEUED: servidor acepta
    QUEUED --> PREPARING: iniciar preparación
    PREPARING --> READY: marcar listo
    READY --> DELIVERED: confirmar entrega
    QUEUED --> CANCELLED: cancelación autorizada
    PREPARING --> CANCELLED: cancelación autorizada
    READY --> CANCELLED: cancelación autorizada
    DELIVERED --> [*]
    CANCELLED --> [*]
```

`PENDING_SYNC` es un estado local previo a la aceptación. La cancelación posterior a la entrega no se resuelve mediante borrado o cambio silencioso: requeriría una regla de ajuste/ devolución que no forma parte del alcance actual.

## 4. Roles y permisos

| Operación | Mesero (`WAITER`) | Taquero (`COOK`) | Administrador (`ADMIN`) |
|---|---:|---:|---:|
| Crear comanda | Sí | No | Sí, si se autoriza |
| Consultar estado de comanda | Sí | Sí | Sí |
| Iniciar preparación | No | Sí | Sí |
| Marcar listo | No | Sí | Sí |
| Confirmar entrega | Sí | No | Sí |
| Cancelar comanda | No | No | Sí |
| Consultar dashboard | No | No | Sí |
| Administrar catálogo y usuarios | No | No | Sí |

Los permisos se validan en servidor/base de datos. La interfaz solo refleja los permisos; no los impone por sí sola.

## 5. Reglas de datos y auditoría

- Folios diarios generados en servidor dentro de una transacción.
- Restricción única para folio por jornada y `client_order_id`.
- Zona horaria de presentación `America/Mexico_City`; timestamps persistidos en UTC.
- Definición de jornada (fecha calendario o turno) pendiente de confirmación del negocio.
- Snapshot de nombre, categoría y precio en cada `order_item`.
- Importes con precisión decimal exacta.
- Cancelaciones y cambios administrativos con actor, fecha y motivo.
- No borrar físicamente comandas para corregir errores operativos.

## 6. Pruebas de operación y casos límite

| ID | Prueba | Resultado esperado |
|---|---|---|
| EF-01 | Dos meseros envían al mismo tiempo | Secuencia FIFO única asignada por servidor |
| EF-02 | Un dispositivo pierde Wi-Fi al enviar | Comanda queda pendiente local, no confirmada |
| EF-03 | Vuelve la conexión y se reintenta | Se crea/recupera un solo registro por UUID |
| EF-04 | Usuario pulsa dos veces enviar | No se duplican comandas |
| EF-05 | PWA se cierra con pendientes | IndexedDB conserva la cola |
| EF-06 | Tablet KDS se reinicia | Recupera cola desde backend |
| EF-07 | Taquero marca listo | Registra `ready_at`, no `delivered_at` |
| EF-08 | Mesero confirma entrega | Registra `delivered_at` |
| EF-09 | Usuario intenta acción no permitida | Backend rechaza la operación |
| EF-10 | Administrador cancela | Se guarda motivo y auditoría; se excluye del corte |
| EF-11 | Cambia precio del catálogo | Pedidos históricos conservan importe original |
| EF-12 | Jornada cruza medianoche | Se aplica la regla de jornada acordada |

## 7. Decisiones pendientes de confirmación en Sprint 0

1. ¿La jornada termina por fecha calendario o por cierre de turno, incluso si cruza medianoche?
2. ¿El sistema registrará pagos confirmados o únicamente ventas/despachos netos?
3. ¿El mesero confirma la entrega en todos los casos o habrá una persona encargada del despacho?
4. ¿Qué roles pueden crear comandas de corrección o cancelar y bajo qué condiciones?
5. ¿Cuáles son las mesas activas y cómo se administran?
6. ¿Qué productos/categorías y modificadores estarán disponibles en el catálogo inicial?

## 8. Control de cambios y autorización

Los flujos describen el comportamiento acordado, no una autorización para implementar cambios por cuenta propia. Toda modificación del código, arquitectura o alcance debe presentarse al responsable del proyecto para revisión y aprobación antes de integrarse.
