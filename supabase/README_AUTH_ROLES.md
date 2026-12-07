# Sprint: Supabase Auth, roles y RLS

Rama: `feature/supabase-auth-roles-rls`

## Alcance

- Login real con Supabase Auth.
- Un rol por cuenta: `administrador`, `mesero` o `taquero`.
- Redirección a rutas independientes y provisionales.
- RLS activado en las 12 tablas del esquema inicial.
- Sin CRUD de catálogo, captura de comandas ni tablero KDS en esta entrega.

## Archivos principales

- `migrations/20261208000000_auth_roles_rls.sql`: relación Auth-perfil, trigger, funciones de autorización, RLS y grants.
- `seed_roles_pruebas.sql`: asigna los tres roles a cuentas de prueba ya creadas.
- `steadfast-saturn/src/pages/index.astro`: login.
- `steadfast-saturn/src/pages/admin.astro`: vista provisional de administrador.
- `steadfast-saturn/src/pages/mesero.astro`: vista provisional de mesero.
- `steadfast-saturn/src/pages/taquero.astro`: vista provisional de taquero.

## Configuración del frontend

En `steadfast-saturn/.env`:

```env
PUBLIC_SUPABASE_URL=https://TU-PROJECT-REF.supabase.co
PUBLIC_SUPABASE_PUBLISHABLE_KEY=sb_publishable_TU_CLAVE
```

Usar la Publishable Key (o la anon key heredada si el proyecto aún la utiliza). Nunca colocar `service_role`, Secret Key ni contraseña de PostgreSQL en variables `PUBLIC_*`.

La interfaz carga Supabase JS v2 desde jsDelivr como módulo ESM para no incorporar una dependencia ni alterar el lockfile en este sprint. Para despliegues con CSP restrictiva, conviene migrar a dependencia npm local y permitir el origen CDN o eliminarlo.

## Alta de cuentas de prueba

En Supabase Dashboard:

1. Abrir **Authentication → Users**.
2. Crear estas cuentas con contraseñas de prueba independientes:
   - `admin.pruebas@lospepes.test`
   - `mesero.pruebas@lospepes.test`
   - `taquero.pruebas@lospepes.test`
3. Para este entorno aislado, desactivar la confirmación de correo si se requiere iniciar sesión sin buzón de pruebas. No usar esta configuración en producción.

Los dominios `.test` están reservados para pruebas y no reciben correo. Si el formulario de alta de Supabase rechaza ese dominio, sustituir los tres correos por direcciones de prueba controladas y actualizar los mismos valores en `seed_roles_pruebas.sql`.

## Aplicación de migración y asignación de roles

La conexión PostgreSQL desde VS Code solo permite administrar la base de datos; crear la rama o subir SQL a GitHub **no ejecuta migraciones en Supabase**.

1. Revisar que el proyecto Supabase conectado sea el proyecto de pruebas correcto.
2. Abrir **SQL Editor**.
3. Ejecutar el contenido de `migrations/20261208000000_auth_roles_rls.sql`.
4. Crear las tres cuentas desde **Authentication → Users**. El trigger crea su perfil en `public.usuarios`.
5. Ejecutar el contenido de `seed_roles_pruebas.sql` en SQL Editor.
6. Configurar `.env` en `steadfast-saturn` y reiniciar Astro.

No ejecutar el seed de roles antes de crear las cuentas: el script detiene la operación si falta alguno de los tres perfiles.

## Rutas y autorización

| Rol | Ruta | Vista |
|---|---|---|
| Administrador | `/admin/` | Vista de administrador |
| Mesero | `/mesero/` | Vista de mesero |
| Taquero | `/taquero/` | Vista de taquero |

El login obtiene el rol mediante `public.get_my_role()`. Cada ruta vuelve a comprobar la sesión y el rol antes de mostrar su contenido. RLS sigue siendo la barrera real de acceso a los datos; ocultar o proteger rutas en el navegador no sustituye las políticas de base de datos.

## Matriz RLS implementada

| Recurso | Administrador | Mesero | Taquero |
|---|---|---|---|
| Perfiles y roles | Administración | Solo propio | Solo propio |
| Categorías y platillos | CRUD | Lectura | Sin acceso |
| Jornadas | Administración | Lectura | Lectura |
| Comandas | Administración | Crear y leer propias | Leer cola activa y actualizar estado operativo |
| Ítems y modificadores | Administración | Crear y leer propios | Leer producción |
| Pagos | Administración | Registrar y leer propios | Sin acceso |
| Eventos | Lectura y administración | Eventos de sus comandas | Lectura y registro |
| Resúmenes de jornada | Lectura | Sin acceso | Sin acceso |

## Validación pendiente en Supabase

- Confirmar que la migración se aplicó sin errores.
- Verificar que RLS aparece habilitado en las 12 tablas.
- Confirmar que los tres perfiles y roles existen.
- Probar login y redirección con cada cuenta.
- Probar acceso cruzado: mesero no debe leer comandas ajenas; taquero no debe consultar pagos; ninguna cuenta no administrativa debe leer resúmenes.
- Verificar que un usuario sin rol no pueda permanecer autenticado en una ruta operativa.

## Límites de esta entrega

- Las vistas por rol son placeholders, no módulos operativos.
- No se crean usuarios desde el frontend ni se permite autoasignación de roles.
- La asignación inicial de roles se hace desde SQL Editor con una sesión administrativa.
- La transición de estados, el cálculo de folios y las operaciones transaccionales de comanda requieren RPC/backend en el sprint de comandas.
- La migración agrega un índice único para garantizar un solo rol por usuario.
