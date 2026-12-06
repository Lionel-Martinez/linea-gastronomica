<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import ConfigMissing from '../../components/ui/ConfigMissing.vue'
import { friendlyError } from '../../lib/api'
import { currentStaff, hasRecoverySession, signOut, updatePassword } from '../../lib/auth'
import { businessName } from '../../lib/format'
import { isSupabaseConfigured } from '../../lib/supabase'

const router = useRouter()
const ready = ref(false)
const valid = ref(false)
const password = ref('')
const repeat = ref('')
const busy = ref(false)
const error = ref('')

async function submit() {
  if (busy.value) return
  error.value = ''

  if (password.value.length < 8) {
    error.value = 'Usá al menos 8 caracteres.'
    return
  }
  if (password.value !== repeat.value) {
    error.value = 'Las contraseñas no coinciden.'
    return
  }

  busy.value = true
  try {
    await updatePassword(password.value)
    if (await currentStaff()) await router.replace('/staff')
    else {
      await signOut()
      await router.replace({ name: 'staff-login' })
    }
  } catch (e) {
    error.value = friendlyError(e)
  } finally {
    busy.value = false
  }
}

onMounted(async () => {
  document.title = `Nueva contraseña · ${businessName}`
  // Supabase toma la sesión del enlace del correo; esperamos un momento a que se cargue.
  for (let i = 0; i < 6 && !valid.value; i++) {
    valid.value = await hasRecoverySession()
    if (!valid.value) await new Promise((r) => setTimeout(r, 400))
  }
  ready.value = true
})
</script>

<template>
  <div class="min-h-dvh bg-paper text-ink">
    <div class="wrap max-w-md pb-16 pt-14 sm:pt-20">
      <p class="text-[13px] font-medium text-ink-soft">{{ businessName }}</p>
      <h1 class="font-display mt-2 text-[clamp(2.5rem,12vw,4rem)] font-semibold leading-[0.95] tracking-[-0.02em]">
        Nueva contraseña
      </h1>

      <ConfigMissing v-if="!isSupabaseConfigured" />

      <p v-else-if="!ready" class="mt-8 text-ink-soft">Verificando el enlace…</p>

      <div v-else-if="!valid" class="mt-8" data-reset-expired>
        <p class="font-medium text-accent-deep" role="alert">Este enlace venció o ya se usó.</p>
        <RouterLink :to="{ name: 'staff-login' }" class="btn-line mt-4">Volver a pedir uno</RouterLink>
      </div>

      <form v-else class="mt-8 space-y-5" novalidate @submit.prevent="submit">
        <div>
          <label for="new-pass" class="mb-1.5 block text-sm font-medium">Contraseña nueva</label>
          <input id="new-pass" v-model="password" type="password" required minlength="8" autocomplete="new-password" class="field" />
        </div>
        <div>
          <label for="new-pass2" class="mb-1.5 block text-sm font-medium">Repetila</label>
          <input id="new-pass2" v-model="repeat" type="password" required autocomplete="new-password" class="field" />
        </div>
        <p v-if="error" class="text-sm font-medium text-accent-deep" role="alert">{{ error }}</p>
        <button type="submit" class="btn-solid w-full" :disabled="busy">{{ busy ? 'Guardando…' : 'Guardar y entrar' }}</button>
      </form>
    </div>
  </div>
</template>
