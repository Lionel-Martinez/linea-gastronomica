<script setup lang="ts">
import { onMounted, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import ConfigMissing from '../../components/ui/ConfigMissing.vue'
import { HAS_ORDERS } from '../../edition'
import { supabase, takeLandingUrl } from '../../lib/supabase'
import { friendlyError } from '../../lib/api'
import { finishGoogleLogin, requestPasswordReset, signIn, signInWithGoogle } from '../../lib/auth'
import { businessName } from '../../lib/format'
import { isSupabaseConfigured } from '../../lib/supabase'

const route = useRoute()
const router = useRouter()

const email = ref('')
const password = ref('')
const busy = ref(false)
const error = ref('')
const notice = ref('')

async function submit() {
  if (busy.value) return

  busy.value = true
  error.value = ''

  try {
    await signIn(email.value.trim(), password.value)

    // Solo se acepta volver a rutas internas del panel.
    const target = route.query.redirect
    const redirect =
      typeof target === 'string' && target.startsWith('/staff') && !target.startsWith('//')
        ? target
        : '/staff'

    await router.replace(redirect)
  } catch (e) {
    error.value = friendlyError(e)
  } finally {
    busy.value = false
  }
}

async function forgot() {
  if (busy.value) return
  error.value = ''
  notice.value = ''
  const value = email.value.trim()
  if (!value || !value.includes('@')) {
    error.value = 'Escribí tu email arriba y volvé a tocar «Olvidé mi contraseña».'
    document.getElementById('staff-email')?.focus()
    return
  }
  busy.value = true
  try {
    await requestPasswordReset(value)
    notice.value = 'Listo. Si ese email tiene una cuenta, te mandamos un enlace para elegir una contraseña nueva. Revisá también el correo no deseado.'
  } catch (e) {
    error.value = friendlyError(e)
  } finally {
    busy.value = false
  }
}

function goAfterLogin() {
  const target = route.query.redirect
  const redirect =
    typeof target === 'string' && target.startsWith('/staff') && !target.startsWith('//') ? target : '/staff'
  return router.replace(redirect)
}

async function google() {
  if (busy.value) return
  busy.value = true
  error.value = ''
  try {
    await signInWithGoogle() // redirige a Google
  } catch (e) {
    error.value = friendlyError(e)
    busy.value = false
  }
}

// Al volver de Google se termina el ingreso: la dirección trae un código, un token o un error.
// Si Supabase ya la limpió, se sigue por la sesión: una cuenta de Google con sesión que todavía no es personal.
async function handleGoogleReturn() {
  const raw = takeLandingUrl() || `${window.location.search}${window.location.hash}`
  const fromGoogle = /[?&#](code|access_token|error)=/.test(raw)

  const params = new URLSearchParams(raw.replace(/^[?#]/, '').replace('#', '&'))
  const problem = fromGoogle ? (params.get('error_description') ?? params.get('error')) : null

  if (!fromGoogle) {
    // Sin parámetros: solo seguimos si hay una sesión de Google pendiente de alta.
    const user = (await supabase?.auth.getSession())?.data.session?.user
    if (!user || user.app_metadata?.provider !== 'google') return
  }

  busy.value = true
  try {
    if (problem) throw new Error(problem)
    if (await finishGoogleLogin()) await goAfterLogin()
  } catch (e) {
    error.value = friendlyError(e)
    // Si el mensaje no se reconoce, se muestra el detalle técnico para poder diagnosticarlo.
    const detail = (e as { message?: string } | null)?.message
    if (problem && detail && !error.value.includes('Detalle')) error.value += ` (Detalle: ${detail})`
    if (detail && error.value.startsWith('Ocurrió un error inesperado')) {
      error.value = problem
        ? `No se pudo ingresar con Google. Si esa cuenta no fue cargada en «Equipo», pedile al encargado que la agregue. (Detalle: ${detail})`
        : `${error.value} (Detalle: ${detail})`
    }
  } finally {
    window.history.replaceState({}, '', window.location.pathname)
    busy.value = false
  }
}

// Si su rol no tiene pantallas en este sitio, el router lo manda de vuelta acá con este aviso.
watch(
  () => route.query.sin_acceso,
  (value) => {
    if (value)
      error.value = 'Tu rol no tiene pantallas disponibles en este sitio. Pedile al encargado que te cambie el rol en «Equipo».'
  },
  { immediate: true }
)

onMounted(() => {
  void handleGoogleReturn()
  document.title = `Personal · ${businessName}`
})
</script>

<template>
  <div class="min-h-dvh bg-paper text-ink">
    <div class="wrap max-w-md pb-16 pt-14 sm:pt-20">
      <p class="text-[13px] font-medium text-ink-soft">{{ businessName }}</p>

      <h1
        class="font-display mt-2 text-[clamp(3rem,14vw,4.5rem)] font-semibold leading-[0.92] tracking-[-0.02em]"
      >
        Personal
      </h1>

      <p class="font-display mt-4 text-lg italic text-ink-soft">
        Ingresá para ver los pedidos y editar la carta.
      </p>

      <ConfigMissing v-if="!isSupabaseConfigured" />

      <form v-else class="mt-8 space-y-5" @submit.prevent="submit">
        <div>
          <label for="staff-email" class="mb-1.5 block text-sm font-medium">Email</label>
          <input
            id="staff-email"
            v-model="email"
            type="email"
            required
            autocomplete="username"
            class="field"
          />
        </div>

        <div>
          <label for="staff-password" class="mb-1.5 block text-sm font-medium">Contraseña</label>
          <input
            id="staff-password"
            v-model="password"
            type="password"
            required
            autocomplete="current-password"
            class="field"
          />
        </div>

        <p v-if="error" class="text-sm font-medium text-accent-deep" role="alert">{{ error }}</p>
        <p v-if="notice" class="text-sm font-medium text-ink" role="status" data-reset-sent>{{ notice }}</p>

        <button type="submit" class="btn-solid w-full" :disabled="busy">
          {{ busy ? 'Ingresando…' : 'Ingresar' }}
        </button>

        <button type="button" class="text-sm text-ink-soft underline underline-offset-4" :disabled="busy" data-forgot @click="forgot">
          Olvidé mi contraseña
        </button>

        <div v-if="HAS_ORDERS" class="flex items-center gap-3 pt-2 text-sm text-ink-soft" aria-hidden="true">
          <span class="h-px flex-1 bg-ink/20"></span>
          <span>o</span>
          <span class="h-px flex-1 bg-ink/20"></span>
        </div>

        <button v-if="HAS_ORDERS" type="button" class="btn-line w-full" :disabled="busy" data-google @click="google">
          Continuar con Google
        </button>
        <p v-if="HAS_ORDERS" class="text-center text-xs text-ink-soft">
          Empleados: entrá con tu cuenta de Google. La primera vez, el encargado te asigna un rol desde «Equipo».
        </p>
      </form>
    </div>
  </div>
</template>
