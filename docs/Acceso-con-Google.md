# Acceso del equipo con Google

**Carpeta recomendada:** `linea-gastronomica/Tecnico` · **Archivo:** `Acceso-con-Google.md`

## Cómo funciona
- **Encargado (dueño):** entra con email + contraseña. Lo crea LM Studio (`add_staff`). Solo LM Studio crea encargados.
- **Empleados (mozo, mostrador, cocina, repartidor):** entran solo con **Continuar con Google**.
- **Primera vez:** el empleado entra con su Google y ve "le avisamos al encargado". En el panel del encargado, la pestaña **Equipo** muestra un número con las solicitudes pendientes. El encargado elige el rol y toca **Aprobar** (o **Rechazar**). Después el empleado vuelve a entrar y ya ve el panel.
- **Directo:** el encargado también puede cargar el Gmail de antemano en Equipo; esa persona entra sin esperar aprobación.
- Mientras no esté aprobada, la persona no ve ningún dato del local.
- El rol decide qué pantallas ve: Mozo y Cocina solo Pedidos; Mostrador Pedidos y Reparto; Repartidor solo Reparto; el encargado todo.
- Disponible en las ediciones Mesa, Delivery y Completo (Carta y Panel no tienen empleados).
- Roles según plan: Mesa → mostrador, mozo, cocina; Delivery/Completo → además repartidor.
- Límites: un mail pertenece a un solo local; máximo 30 invitaciones pendientes por local.

## Puesta en marcha (una sola vez, la hace LM Studio)
1. **Supabase → SQL Editor:** ejecutar `supabase/update-17-equipo-google.sql` y después `supabase/update-18-solicitudes-de-acceso.sql` (proyectos nuevos ya lo traen en `schema.sql`).
2. **Google Cloud Console** → proyecto → *APIs y servicios → Pantalla de consentimiento*: tipo Externo, nombre "LM Studio", **publicar en producción** (scopes básicos: email y perfil, no requiere verificación).
3. *Credenciales → Crear ID de cliente OAuth → Aplicación web*. En **URI de redireccionamiento autorizados** poner la de Supabase: `https://<tu-proyecto>.supabase.co/auth/v1/callback`.
4. **Supabase → Authentication → Sign In / Providers → Google:** activar y pegar Client ID y Client Secret.
5. **Supabase → Authentication → URL Configuration:** en *Redirect URLs* agregar `https://*.lm-studio.com.ar/**` (y los dominios `workers.dev` si se usan, y `http://localhost:5173/**` para pruebas).
6. Probar: encargado carga un Gmail en Equipo → ese Gmail entra con el botón.

## Para tener en cuenta
- Cualquiera puede crear su cuenta de Google en el sitio del local, pero queda sin acceso hasta que el encargado la apruebe. Máximo 30 solicitudes pendientes por local; el encargado puede rechazarlas.
- Si se quita a un empleado, su cuenta Google queda pero sin acceso a ningún dato.
- No probado contra un Google/Supabase real (solo base simulada y OAuth simulado): probar el paso 6 antes de ofrecerlo a un cliente.
- Apple: pospuesto (requiere cuenta Apple Developer paga).

## Decisiones
| Fecha | Decisión |
|---|---|
| 2026-12-04 | Empleados solo con Google; encargado con email + contraseña |
| 2026-12-04 | El encargado no puede crear otros encargados (solo LM Studio) |
| 2026-12-04 | Sin registro abierto; clientes siguen sin cuenta |
| 2026-12-06 | Cambio: los empleados pueden solicitar acceso con Google y el encargado los aprueba y asigna el rol (reemplaza el bloqueo de cuentas no invitadas) |

## Si el botón de Google no aparece
El botón solo existe en las ediciones **Mesa, Delivery y Completo**. En Carta y Panel no hay empleados, así que no se muestra. Si estás en una de esas tres y no aparece, el sitio publicado es un build viejo: en Cloudflare, Deployments → Retry deployment (o un nuevo push) y recargá con Ctrl+F5.

## Olvidé mi contraseña (encargado)
En el login, escribir el email y tocar «Olvidé mi contraseña». Llega un correo con un enlace a `/staff/restablecer` para elegir una nueva (mínimo 8 caracteres).
- Los redirect URLs de Supabase (`https://*.lm-studio.com.ar/**`) ya cubren este enlace.
- El correo integrado de Supabase gratis manda muy pocos por hora. Para producción conviene configurar un SMTP propio (Authentication → SMTP Settings).
- Los empleados no tienen contraseña: entran siempre con Google.

## Diagnóstico: «todavía no tiene acceso» aunque cargué el mail
Correr en Supabase → SQL Editor y mirar los resultados:

```sql
-- 1) ¿Sigue el bloqueo viejo? Debe dar 0 filas (si da una, falta correr update-18)
select tgname from pg_trigger where tgname = 'auth_block_uninvited';

-- 2) Invitaciones cargadas (el email debe ser EXACTAMENTE el de la cuenta de Google)
select email, role, (select slug from tenants t where t.id = tenant_id) as local from staff_invites;

-- 3) Últimas cuentas creadas: con qué email y proveedor entraron
select u.email, u.raw_app_meta_data->>'provider' as proveedor,
       (select string_agg(provider, ',') from auth.identities i where i.user_id = u.id) as identidades
from auth.users u order by u.created_at desc limit 5;

-- 4) Plan de cada local (para empleados debe ser table, orders o full)
select t.slug, s.plan from tenants t left join settings s on s.tenant_id = t.id;

-- 5) Solicitudes pendientes
select email, (select slug from tenants t where t.id = tenant_id) as local from staff_requests;
```

Mensajes de la pantalla: «no tiene acceso» = cuenta bloqueada por el trigger viejo (falta update-18); «el plan de este local no incluye empleados» = el plan de la base no es table/orders/full; «no entró con Google» = se usó otra forma de ingreso.
