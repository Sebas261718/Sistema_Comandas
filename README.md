# Starter de interfaz — Sistema de Comandas Los Pepes

Este paquete agrega una pantalla de login visual a un proyecto Astro existente. No implementa autenticación ni conecta todavía con Supabase.

## Archivos

- `src/pages/login.astro`: página disponible en `/login`.
- `src/styles/login.css`: estilos responsive.
- `.env.example`: plantilla de variables para Supabase.
- `.gitignore.example`: reglas sugeridas para proteger variables locales.

## Integración

Copia `src/pages/login.astro` y `src/styles/login.css` dentro del proyecto Astro, conservando las rutas.

Copia las variables de `.env.example` a un archivo `.env` en la raíz del proyecto y sustituye los valores por los de tu proyecto Supabase:

1. Abre Supabase Dashboard.
2. Selecciona el proyecto.
3. Entra a Project Settings > API Keys.
4. Copia Project URL y la Publishable key.
5. Pega los valores en `.env`.

No compartas ni subas `.env`. Sube únicamente `.env.example` sin credenciales reales. No uses `service_role` ni una Secret key en variables `PUBLIC_`.

## Ejecutar

Desde la raíz del proyecto:

```bash
npm install
npm run dev
```

Abre `http://localhost:4321/login`.

## Estructura básica de Astro

```text
proyecto/
├── public/             # imágenes, iconos y archivos estáticos
├── src/
│   ├── components/     # piezas reutilizables de interfaz
│   ├── layouts/        # estructura compartida de páginas
│   ├── pages/          # rutas: cada .astro crea una URL
│   └── styles/         # CSS
├── .env                # variables locales; no subir a Git
├── .env.example        # plantilla segura; sí se sube a Git
├── package.json        # dependencias y comandos
└── astro.config.mjs    # configuración de Astro
```

## HTML, JavaScript y Python

- HTML: se escribe dentro de archivos `.astro`; Astro permite usar etiquetas HTML directamente.
- CSS: archivos `.css`, importados desde las páginas o layouts.
- JavaScript/TypeScript: dentro de `<script>` en `.astro` para interacciones del navegador, o en archivos `.js`/`.ts` dentro de `src`.
- Python: no es necesario para esta interfaz. Solo tendría sentido si después se decide construir un servicio backend independiente en Python; no reemplaza el runtime de Astro.

La pantalla incluye campos de correo y contraseña, botón para mostrar/ocultar contraseña y confirmación visual al enviar. El formulario no transmite datos.
