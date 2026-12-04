---
proyecto: linea-gastronomica
tipo: guía técnica
fecha: 2026-12-04
---

# Guía del código (para entenderlo y modificarlo)

Carpeta recomendada: `linea-gastronomica/Tecnico/` · Archivo: `Guia-del-codigo.md`

Para quién: Lionel (y, en la sección 4, la diseñadora). Objetivo: que puedas leer, cambiar y extender el sistema sin depender de nadie. No hace falta leer todo: usá el índice y las «recetas» de la sección 9.

## 1. Mapa general en 60 segundos

El sistema es **una página web** (Vue 3 + Vite + Tailwind) que habla con **una base de datos** (Supabase). Todo vive en un repositorio:

```
linea-gastronomica/
├─ index.html            ← la página única; Vue se «monta» acá
├─ src/                  ← EL CÓDIGO DEL SITIO (lo que más vas a tocar)
├─ supabase/             ← la base de datos: tablas, reglas, funciones (SQL)
├─ public/               ← archivos que se publican tal cual (_headers = cabeceras de seguridad)
├─ plantillas/           ← planilla modelo de productos (CSV)
├─ scripts/              ← herramientas: importar productos, exportar zips, publicar ramas
├─ docs/                 ← documentación
├─ vite.config.ts        ← cómo se compila (y las 5 ediciones)
├─ wrangler.jsonc        ← cómo se publica en Cloudflare
└─ package.json          ← comandos (npm run ...) y librerías
```

Analogía: **el sitio** es el salón y la caja del restaurante; **Supabase** es el cuaderno donde se anota todo (productos, pedidos, usuarios) y además el encargado de seguridad que decide quién puede leer o escribir cada hoja.

## 2. Tecnologías (qué es cada una y para qué)

| Pieza | Qué es | Dónde se nota |
|---|---|---|
| **Vue 3** | Librería para armar pantallas con «componentes» reutilizables | archivos `.vue` |
| **TypeScript** | JavaScript con tipos: avisa errores antes de ejecutar | archivos `.ts`, `<script setup lang="ts">` |
| **Vite** | Compila y sirve el sitio (`npm run dev` / `build`) | `vite.config.ts` |
| **Tailwind v4** | Estilos con clases en el HTML (`px-5`, `bg-paper`) | `class="..."` y `src/style.css` |
| **Vue Router** | Cada dirección (`/staff`, `/mesa/3`) muestra una pantalla | `src/router/index.ts` |
| **Supabase** | Base de datos Postgres + login + fotos + tiempo real | `src/lib/supabase.ts`, carpeta `supabase/` |
| **Leaflet** | Mapa del delivery | `components/order/DriverMap.vue` |
| **qrcode** | Genera los QR | `lib/qrStyle.ts`, `views/staff/QrView.vue` |
| **Cloudflare** | Publica el sitio (Workers + dominio) | `wrangler.jsonc` |

Un archivo `.vue` tiene hasta tres partes: `<script>` (la lógica), `<template>` (lo que se ve) y a veces `<style>`. Casi todo el diseño va en las clases de Tailwind dentro del `<template>`.

## 3. Cómo arranca y cómo llega una dirección a una pantalla

1. El navegador abre `index.html` → carga `src/main.ts`.
2. `main.ts` crea la app Vue, le conecta el router y los estilos (`style.css`).
3. `App.vue` primero pregunta «¿el local está suspendido?» (`lib/suspension.ts`). Si sí, muestra `SuspendedView`; si no, muestra `<RouterView>`.
4. `router/index.ts` mira la dirección y carga la pantalla (`views/...`). Las pantallas se cargan **perezosamente** (`() => import(...)`): solo se baja lo que se usa.

Rutas principales:

| Dirección | Pantalla | Para quién |
|---|---|---|
| `/` | `views/public/MenuView.vue` (carta) | clientes |
| `/mesa/:n` | `views/order/OrderMenuView.vue` | cliente en la mesa |
| `/pedir` | `views/order/OrderMenuView.vue` (modo a distancia) | cliente desde casa |
| `/seguimiento/:codigo` | `views/order/TrackView.vue` | cliente (seguimiento) |
| `/pedido/:id` | `views/order/OrderStatusView.vue` | estado del pedido |
| `/staff/login` | `views/staff/StaffLoginView.vue` | personal |
| `/staff` … | `StaffLayout.vue` + `OrdersView`, `ProductsView`, `RunView`, `SettingsView`, `QrView` | personal |

El router también **protege** el panel: antes de entrar a `/staff` verifica sesión, rol y plan (`beforeEach`). Ojo: eso solo evita mostrar pantallas de más; **la seguridad real está en la base** (sección 7).

## 4. Para la diseñadora: dónde está lo visual

Lo visual se concentra en **tres lugares**. No hace falta tocar la lógica.

1. **`src/style.css` — bloque `@theme`** (colores y tipografías). Es el «tablero de control» del diseño:
   ```css
   @theme {
     --color-paper: #f4efe6;      /* fondo */
     --color-ink: #1b1814;        /* texto */
     --color-accent: #c8381a;     /* color de acento (botones, enlaces) */
     --font-display: "Fraunces Variable", Georgia, serif;   /* títulos */
     --font-sans: "Instrument Sans Variable", ui-sans-serif; /* textos */
   }
   ```
   Cambiar estos valores cambia toda la carta. Debajo, `@layer components` define botones (`.btn-solid`, `.btn-line`), campos (`.field`) y los puntos guía entre nombre y precio (`.leader`).
2. **`src/views/public/MenuView.vue`** (carta pública). El `<template>` está dividido y comentado: Cabecera → Accesos rápidos → Buscador → Categorías → Favoritos → Carta por categorías → Pie → Ventana inferior (horarios, Wi‑Fi, opinión). Los estilos son clases de Tailwind (ej. `text-[15px]`, `border-rule`, `bg-paper-deep`).
3. **`src/data/menu.json`** — datos del local para la carta: nombre, descripción, dirección, horarios, Wi‑Fi y los productos de ejemplo (y los reales en la edición Carta).

Tipografías: se instalan como paquetes (`@fontsource-variable/...`) y se importan arriba en `style.css`. Para cambiar de fuente: instalar el paquete (`npm install @fontsource-variable/<nombre>`), importarlo en `style.css` y cambiar `--font-display` / `--font-sans`.

Qué NO tocar sin hablar: `lib/`, `composables/`, `router/`, `supabase/`, `edition.ts`.

Cómo ver los cambios: `npm run dev:carta` (o `dev:completo`, etc.) y abrir la dirección que muestra la terminal (normalmente `http://localhost:5173`). Se actualiza solo al guardar.

## 5. Las 5 ediciones (un código, cinco productos)

El mismo código se compila en cinco versiones. La edición se decide **al compilar** (`vite build --mode <edicion>`) y lo que no corresponde **no entra en el sitio**.

- `src/edition.ts` define las banderas: `HAS_BACKEND`, `HAS_PUBLIC_MENU`, `HAS_TABLE_ORDERING`, `HAS_REMOTE_ORDERING`, `HAS_QR_PAGE`.
- `vite.config.ts` convierte el modo en esas constantes (`__EDITION__`, etc.) y, al terminar, borra los archivos que ninguna pantalla de esa edición usa (`dropUnreachable`).
- El router solo crea las rutas que la edición incluye.
- `lib/plans.ts` cruza **edición + plan de la base + rol** para decidir qué pantallas ve cada persona (`allowedRoutes`).

| Edición | Modo | Base de datos | Qué incluye |
|---|---|---|---|
| Carta | `carta` | No | Carta estática (datos en `menu.json`) y página `/qr` |
| Carta + Panel | `panel` | Sí | Carta + panel de productos (solo precio y «disponible») |
| Carta + Panel + Mesa | `mesa` | Sí | + pedidos desde el QR de cada mesa, panel de pedidos y ajustes |
| Pedidos y delivery | `delivery` | Sí | Retiro y delivery, seguimiento, reparto (sin carta pública) |
| Completo | `completo` | Sí | Todo |

Comandos: `npm run dev:<edicion>`, `npm run build:<edicion>`, `npm run build:all`. En Cloudflare cada proyecto usa su **rama** `edicion/<nombre>` (generadas con `python3 scripts/publicar_ramas.py`; **no se editan a mano**).

## 6. La capa de datos del sitio (`src/lib/`)

| Archivo | Qué hace |
|---|---|
| `supabase.ts` | Crea el cliente de Supabase con las 3 variables (`VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`, `VITE_TENANT`). Manda `x-tenant` (el local) solo a la API de datos. |
| `api.ts` | **Todas** las operaciones con la base: `loadMenu`, `createOrder`, `listOrders`, `setOrderStatus`, `saveProduct`, `saveSettings`, zonas, teléfonos bloqueados, reparto, tiempo real (`subscribeOrders`). Además `friendlyError`, que traduce errores técnicos a frases claras. |
| `types.ts` | Los «moldes» de los datos: `Product`, `Order`, `Settings`, `Plan`, `Role`, estados del pedido… Si agregás una columna, se agrega acá. |
| `auth.ts` | Iniciar/cerrar sesión; saber si la cuenta es personal y qué rol tiene. |
| `roles.ts` | Qué puede hacer cada rol (pantallas y cambios de estado). Espejo de las reglas de la base. |
| `plans.ts` | Qué incluye cada plan y `effectivePlan` (edición + plan de la base). |
| `panel.ts` | Estado compartido del panel (rol, plan, formas de pedido). |
| `suspension.ts` | Consulta si el local está suspendido por falta de pago. |
| `format.ts` | Precios en pesos, teléfonos y enlaces de WhatsApp. |
| `geo.ts`, `alert.ts` | Ubicación del navegador; vibración y sonido de «estoy cerca». |
| `images.ts` | Achica y comprime las fotos antes de subirlas. |
| `lastOrder.ts` | Recuerda en el navegador el nombre y un token para no duplicar pedidos si se reintenta. |
| `qrStyle.ts` | Colores y formas de los QR. |

Regla de oro: **las pantallas no hablan con Supabase directamente; llaman a funciones de `api.ts`**. Así, si algo cambia en la base, se arregla en un solo lugar.

Otros: `composables/useCart.ts` (carrito, se guarda en el navegador), `useLocationSharing.ts` (GPS del repartidor), `useDialogFocus.ts` (accesibilidad de ventanas).

## 7. La base de datos (`supabase/`)

- `schema.sql`: instala todo desde cero (incluye todas las actualizaciones). `update-NN-*.sql`: cambios históricos para bases ya instaladas. `seed.sql`: datos de ejemplo del local `demo`. `editions/*.sql`: alta de un local con su plan.
- **Tablas principales:** `tenants` (locales), `staff` (usuarios del personal y su rol), `settings` (ajustes y plan de cada local), `categories`, `products`, `orders`, `order_items`, `order_contacts` (teléfono y dirección, aparte por privacidad), `delivery_zones`, `blocked_phones`, entre otras.
- **Multi‑local:** casi todas las tablas llevan `tenant_id`. La función `tid()` decide a qué local pertenece cada consulta: si la persona está en `staff`, es su local; si no, el que indica la cabecera `x-tenant`.
- **RLS (Row Level Security):** reglas dentro de la base que dicen quién ve y modifica cada fila. Es la **seguridad real**: aunque alguien manipule el sitio, la base rechaza lo que no le corresponde.
- **Funciones (RPC):** acciones con reglas, como `create_order` (valida topes, precios y estado), `create_remote_order`, `get_order_by_code`. El sitio las llama con `db().rpc(...)`.
- **Triggers:** reglas automáticas (por ejemplo, suspensión o código de seguimiento al crear un pedido).
- **Administración (solo SQL Editor):** `create_tenant`, `set_tenant_plan`, `suspend_tenant`, `add_staff`, `use_tenant`. Ver `Guia-facil-Supabase.md`.

## 8. Flujo de ejemplo: un pedido desde la mesa

1. El cliente escanea `/mesa/3` → `OrderMenuView.vue` carga productos con `loadMenu()` (`api.ts`).
2. Arma el carrito (`useCart.ts`) y toca «Pedir».
3. `createOrder()` llama a la función `create_order` de la base, que valida (mesa, topes, producto disponible, local no suspendido) y guarda el pedido.
4. El pedido aparece en `/staff` (`OrdersView.vue`) en tiempo real (`subscribeOrders`).
5. Mozo/cocina cambian el estado con `setOrderStatus()`; `roles.ts` decide qué botones ven y la base vuelve a validarlo.
6. El cliente ve el avance en `/pedido/:id` (`OrderStatusView.vue`).

## 9. Recetas (cómo hacer cambios comunes)

| Quiero… | Dónde |
|---|---|
| Cambiar colores o tipografías | `src/style.css` → `@theme` |
| Cambiar nombre, horarios o Wi‑Fi del local | `src/data/menu.json` |
| Cambiar un texto o el orden de la carta | `src/views/public/MenuView.vue` (buscá el texto con Ctrl+Shift+F) |
| Cambiar un texto de error | `friendlyError` en `src/lib/api.ts` |
| Agregar un campo a los productos | 1) columna en SQL (nuevo `update-NN`), 2) `types.ts`, 3) `api.ts` (`loadMenu`/`saveProduct`), 4) `ProductsView.vue` y la carta |
| Agregar un medio de pago | `types.ts` (`PAYMENT_METHODS`, `PAYMENT_LABEL`), `Settings`/SQL y `SettingsView.vue` |
| Agregar una pantalla al panel | crear `views/staff/MiView.vue`, ruta en `router/index.ts`, permisos en `roles.ts` y `plans.ts`, nombre en `edition.ts` |
| Crear un rol nuevo | `types.ts` (`Role`), `roles.ts`, y SQL (permisos RLS) |
| Dar de alta un local | `Guia-facil-Supabase.md` |

Después de cualquier cambio: `npx vue-tsc -b` (revisa tipos) y `npm run build:all` (compila las 5 ediciones). Si algo falla, el mensaje indica el archivo y la línea.

## 10. Trabajo diario con git

```
git pull                 # traer lo último
git checkout -b mi-cambio
# ... editar ...
git add -A && git commit -m "Qué cambié"
git push
```
`main` es la rama de trabajo. Las ramas `edicion/*` las genera el script: no se editan a mano.

## 11. Límites conocidos y deuda técnica (honesto)

1. **Datos del local en el código:** nombre, descripción, horarios y Wi‑Fi se leen de `src/data/menu.json` **al compilar**. Si dos locales usan la misma rama de edición, mostrarían el mismo nombre y los mismos horarios. Solución a definir: una rama o carpeta por local (o mover esos datos a la base). Lo mismo aplica al diseño: hoy el estilo es único (`style.css`).
2. **Plantillas de diseño:** no existen todavía. Propuesta: archivos `src/themes/<nombre>.css` y una variable `VITE_THEME` para elegir (más una carpeta por local para el diseño a medida). Pendiente de aprobar.
3. **Pruebas automáticas:** las pruebas que usé (reglas de la base y recorridos en navegador) están fuera del repositorio. Conviene incorporarlas a una carpeta `tests/`.
4. **Sobrantes:** `components/HelloWorld.vue`, `assets/hero.png`, `vue.svg`, `vite.svg` no se usan; `axios` está en `package.json` y no se usa; `pinia` está activado en `main.ts` pero ninguna pantalla guarda estado en él. Se pueden quitar.
5. **Archivos grandes:** `MenuView.vue` (~1000 líneas) y `OrderMenuView.vue` (~870) mezclan mucha lógica; para cambios de diseño grandes conviene dividirlos en componentes.
6. **Base real:** nunca probé contra tu Supabase ni tu Cloudflare; lo que verifiqué es en simulación (ver `Auditoria-de-seguridad.md`).

## 12. Ruta de aprendizaje sugerida

1. **JavaScript/TypeScript básico** (variables, funciones, `async/await`, objetos, arrays).
2. **Vue 3** (guía oficial en español: vuejs.org): componentes, `ref`, `computed`, `v-if`, `v-for`, `v-model`.
3. **Tailwind** (tailwindcss.com): leer las clases es lo más rápido para entender el diseño.
4. **SQL básico y RLS de Supabase** (supabase.com/docs): `select`, `insert`, políticas.
5. Practicar con una edición chica: `npm run dev:carta` y cambiar colores y textos; luego `dev:panel`.

Primer ejercicio sugerido: cambiar `--color-accent` en `style.css`, ver el resultado, y cambiar el nombre del local en `menu.json`.
