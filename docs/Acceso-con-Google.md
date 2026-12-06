# Acceso del equipo con Google

**Carpeta recomendada:** `linea-gastronomica/Tecnico` · **Archivo:** `Acceso-con-Google.md`

## Cómo funciona
- **Encargado (dueño):** entra con email + contraseña. Lo crea LM Studio (`add_staff`). Solo LM Studio crea encargados.
- **Empleados (mozo, mostrador, cocina, repartidor):** entran solo con **Continuar con Google**.
- El encargado va a **Equipo**, escribe el Gmail del empleado y elige su rol. Puede cambiar el rol o quitar el acceso cuando quiera.
- Si alguien entra con un Google que no fue cargado, no se crea la cuenta y ve: "Esa cuenta de Google todavía no tiene acceso".
- Disponible en las ediciones Mesa, Delivery y Completo (Carta y Panel no tienen empleados).
- Roles según plan: Mesa → mostrador, mozo, cocina; Delivery/Completo → además repartidor.
- Límites: un mail pertenece a un solo local; máximo 30 invitaciones pendientes por local.

## Puesta en marcha (una sola vez, la hace LM Studio)
1. **Supabase → SQL Editor:** ejecutar `supabase/update-17-equipo-google.sql` (proyectos nuevos ya lo traen en `schema.sql`).
2. **Google Cloud Console** → proyecto → *APIs y servicios → Pantalla de consentimiento*: tipo Externo, nombre "LM Studio", **publicar en producción** (scopes básicos: email y perfil, no requiere verificación).
3. *Credenciales → Crear ID de cliente OAuth → Aplicación web*. En **URI de redireccionamiento autorizados** poner la de Supabase: `https://<tu-proyecto>.supabase.co/auth/v1/callback`.
4. **Supabase → Authentication → Sign In / Providers → Google:** activar y pegar Client ID y Client Secret.
5. **Supabase → Authentication → URL Configuration:** en *Redirect URLs* agregar `https://*.lm-studio.com.ar/**` (y los dominios `workers.dev` si se usan, y `http://localhost:5173/**` para pruebas).
6. Probar: encargado carga un Gmail en Equipo → ese Gmail entra con el botón.

## Para tener en cuenta
- Sin invitación no hay cuenta (lo impone un trigger en `auth.users`). Si algo falla en Supabase con "Database error saving new user", es ese bloqueo funcionando.
- Si se quita a un empleado, su cuenta Google queda pero sin acceso a ningún dato.
- No probado contra un Google/Supabase real (solo base simulada y OAuth simulado): probar el paso 6 antes de ofrecerlo a un cliente.
- Apple: pospuesto (requiere cuenta Apple Developer paga).

## Decisiones
| Fecha | Decisión |
|---|---|
| 2026-12-04 | Empleados solo con Google; encargado con email + contraseña |
| 2026-12-04 | El encargado no puede crear otros encargados (solo LM Studio) |
| 2026-12-04 | Sin registro abierto; clientes siguen sin cuenta |

## Si el botón de Google no aparece
El botón solo existe en las ediciones **Mesa, Delivery y Completo**. En Carta y Panel no hay empleados, así que no se muestra. Si estás en una de esas tres y no aparece, el sitio publicado es un build viejo: en Cloudflare, Deployments → Retry deployment (o un nuevo push) y recargá con Ctrl+F5.

## Olvidé mi contraseña (encargado)
En el login, escribir el email y tocar «Olvidé mi contraseña». Llega un correo con un enlace a `/staff/restablecer` para elegir una nueva (mínimo 8 caracteres).
- Los redirect URLs de Supabase (`https://*.lm-studio.com.ar/**`) ya cubren este enlace.
- El correo integrado de Supabase gratis manda muy pocos por hora. Para producción conviene configurar un SMTP propio (Authentication → SMTP Settings).
- Los empleados no tienen contraseña: entran siempre con Google.
