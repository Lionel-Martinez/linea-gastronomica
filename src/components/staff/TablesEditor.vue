<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { friendlyError, listTableConfig, saveTableConfig } from '../../lib/api'
import { ZONE_LABEL, type TableZone } from '../../lib/types'

// Zona (adentro / afuera) y personas de cada mesa. Lo que no se toca queda como «adentro»
// y con la cantidad general de personas.
const props = defineProps<{ count: number; defaultSeats: number }>()

interface Row {
  number: number
  zone: TableZone
  seats: string
}

const rows = ref<Row[]>([])
const loading = ref(true)
const busy = ref(false)
const error = ref('')
const saved = ref(false)
const stored = ref(new Map<number, { zone: TableZone; seats: number | null }>())

function build() {
  rows.value = Array.from({ length: Math.max(0, Math.min(200, props.count)) }, (_, i) => {
    const number = i + 1
    const kept = stored.value.get(number)
    return { number, zone: kept?.zone ?? 'indoor', seats: kept?.seats ? String(kept.seats) : '' }
  })
}

async function load() {
  try {
    const data = await listTableConfig()
    stored.value = new Map(data.map((row) => [row.number, { zone: row.zone, seats: row.seats }]))
    build()
  } catch (e) {
    error.value = friendlyError(e)
  } finally {
    loading.value = false
  }
}
void load()

// Si cambia la cantidad de mesas, se conserva lo ya cargado en pantalla.
watch(
  () => props.count,
  () => {
    const keep = new Map(rows.value.map((row) => [row.number, row]))
    build()
    rows.value = rows.value.map((row) => keep.get(row.number) ?? row)
  }
)

const summary = computed(() => {
  const outdoor = rows.value.filter((row) => row.zone === 'outdoor').map((row) => row.number)
  return {
    indoor: rows.value.length - outdoor.length,
    outdoor: outdoor.length
  }
})

function setAll(zone: TableZone) {
  for (const row of rows.value) row.zone = zone
  saved.value = false
}

async function save() {
  if (busy.value) return
  error.value = ''
  saved.value = false

  const out = []
  for (const row of rows.value) {
    const seats = row.seats.trim() === '' ? null : Math.trunc(Number(row.seats))
    if (seats !== null && (!Number.isFinite(seats) || seats < 1 || seats > 30)) {
      error.value = `Las personas de la mesa ${row.number} tienen que ser un número entre 1 y 30 (o dejalo vacío).`
      return
    }
    out.push({ number: row.number, zone: row.zone, seats })
  }

  busy.value = true
  try {
    await saveTableConfig(out, props.count)
    saved.value = true
  } catch (e) {
    error.value = friendlyError(e)
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <section class="border-t border-ink pt-5" data-tables-editor>
    <h2 class="font-display pr-3 text-xl font-semibold">Mesas: adentro, afuera y personas</h2>
    <p class="mt-1 text-sm text-ink-soft">
      Indicá dónde está cada mesa y cuántas personas entran. Cada mesa puede tener tantos pedidos en curso
      como personas (si la dejás vacía vale la cantidad general: {{ defaultSeats }}).
    </p>

    <p v-if="loading" class="mt-3 text-ink-soft">Cargando…</p>

    <template v-else>
      <p class="mt-3 text-sm">
        <span class="font-medium">Adentro:</span> {{ summary.indoor }} ·
        <span class="font-medium">Afuera:</span> {{ summary.outdoor }}
        <button type="button" class="btn-line btn-small ml-3" @click="setAll('indoor')">Todas adentro</button>
        <button type="button" class="btn-line btn-small ml-2" @click="setAll('outdoor')">Todas afuera</button>
      </p>

      <ul class="mt-3 divide-y divide-ink/15 border-y border-ink/15" data-tables-list>
        <li v-for="row in rows" :key="row.number" class="flex flex-wrap items-center gap-3 py-2" data-table-row>
          <span class="w-20 font-medium">Mesa {{ row.number }}</span>
          <select v-model="row.zone" class="field !w-auto !py-1.5 text-sm" :aria-label="`Zona de la mesa ${row.number}`" @change="saved = false">
            <option v-for="(label, zone) in ZONE_LABEL" :key="zone" :value="zone">{{ label }}</option>
          </select>
          <label class="flex items-center gap-2 text-sm">
            <input
              v-model="row.seats"
              type="number"
              inputmode="numeric"
              min="1"
              max="30"
              class="field !w-20 !py-1.5 text-sm"
              :placeholder="String(defaultSeats)"
              :aria-label="`Personas de la mesa ${row.number}`"
              @input="saved = false"
            />
            personas
          </label>
        </li>
      </ul>

      <p v-if="error" class="mt-3 text-sm font-medium text-accent-deep" role="alert">{{ error }}</p>
      <p v-if="saved" class="mt-3 text-sm font-medium text-open" role="status">Mesas guardadas.</p>

      <button type="button" class="btn-solid mt-4" :disabled="busy" @click="save">
        {{ busy ? 'Guardando…' : 'Guardar mesas' }}
      </button>
    </template>
  </section>
</template>
