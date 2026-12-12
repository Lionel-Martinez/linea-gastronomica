<script setup lang="ts">
import { onMounted, onUnmounted, ref } from 'vue'
import { friendlyError, getPaymentState, notifyPayment } from '../../lib/api'
import { prepareProof } from '../../lib/images'
import type { PaymentState } from '../../lib/types'

// «Ya transferí»: el cliente avisa al personal (con o sin foto del comprobante).
const props = defineProps<{ orderId: string }>()

const state = ref<PaymentState | null>(null)
const busy = ref(false)
const error = ref('')
const picked = ref<File | null>(null)
let timer: number | undefined

async function load() {
  try {
    state.value = await getPaymentState(props.orderId)
  } catch {
    /* si falla, se sigue mostrando el botón */
  }
}

async function send(withPhoto: boolean) {
  if (busy.value) return
  busy.value = true
  error.value = ''
  try {
    const proof = withPhoto && picked.value ? await prepareProof(picked.value) : null
    await notifyPayment(props.orderId, proof)
    picked.value = null
    await load()
  } catch (e) {
    error.value =
      e instanceof Error && (e.message === 'image_unreadable' || e.message === 'not_image' || e.message === 'image_too_big')
        ? 'No pudimos usar esa foto. Probá con otra o avisá solo con el botón.'
        : friendlyError(e)
  } finally {
    busy.value = false
  }
}

function pick(event: Event) {
  picked.value = (event.target as HTMLInputElement).files?.[0] ?? null
}

onMounted(() => {
  void load()
  timer = window.setInterval(load, 15_000)
})
onUnmounted(() => window.clearInterval(timer))
</script>

<template>
  <section class="mt-4 border border-ink p-4" data-payment-notice>
    <template v-if="state?.payment_status === 'paid'">
      <h3 class="font-display text-xl font-semibold leading-none">Pago confirmado</h3>
      <p class="mt-2 text-[15px]" data-paid>El local ya registró tu pago. ¡Gracias!</p>
    </template>

    <template v-else-if="state?.payment_status === 'notified'">
      <h3 class="font-display text-xl font-semibold leading-none">Aviso enviado</h3>
      <p class="mt-2 text-[15px]" data-notified>
        Le avisamos al local que ya transferiste{{ state.has_proof ? ' y le llegó tu comprobante' : '' }}. Lo van a verificar.
      </p>
      <label class="mt-3 block text-sm font-medium" for="proof-again">¿Querés mandar o cambiar la foto del comprobante?</label>
      <input id="proof-again" type="file" accept="image/*" class="mt-1 block w-full text-sm" @change="pick" />
      <button v-if="picked" type="button" class="btn-line btn-small mt-3" :disabled="busy" @click="send(true)">
        {{ busy ? 'Enviando…' : 'Enviar la foto' }}
      </button>
    </template>

    <template v-else>
      <h3 class="font-display text-xl font-semibold leading-none">¿Ya transferiste?</h3>
      <p class="mt-2 text-[15px]">Avisale al local para que lo vea enseguida. Podés sumar la foto del comprobante.</p>
      <label class="mt-3 block text-sm font-medium" for="proof-file">Foto del comprobante (opcional)</label>
      <input id="proof-file" type="file" accept="image/*" class="mt-1 block w-full text-sm" data-proof-file @change="pick" />
      <button type="button" class="btn-solid mt-3 w-full" :disabled="busy" data-notify-payment @click="send(!!picked)">
        {{ busy ? 'Enviando…' : picked ? 'Ya transferí: avisar y enviar foto' : 'Ya transferí: avisar al local' }}
      </button>
    </template>

    <p v-if="error" class="mt-3 text-sm font-medium text-accent-deep" role="alert">{{ error }}</p>
  </section>
</template>
