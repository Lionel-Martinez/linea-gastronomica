<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { Pencil, Trash2, UserPlus } from '@lucide/vue'
import { friendlyError } from '../../lib/api'
import { sessionEmail } from '../../lib/auth'
import { panel, refreshPanel } from '../../lib/panel'
import { allowedRoutes } from '../../lib/plans'
import { ROLE_LABEL } from '../../lib/roles'
import {
  approveRequest,
  inviteMember,
  listTeam,
  rejectRequest,
  removeMember,
  setMemberName,
  setMemberRole,
  type TeamMember,
  type TeamRole
} from '../../lib/team'

const members = ref<TeamMember[]>([])
const loading = ref(true)
const busy = ref(false)
const error = ref('')
const notice = ref('')
const me = ref('')

const email = ref('')
const fullName = ref('')
const role = ref<TeamRole>('waiter')

// Los roles que ofrece cada plan (mismo criterio que la base de datos).
// Solo se ofrecen roles que tengan alguna pantalla en este sitio (plan y edición).
const roles = computed<TeamRole[]>(() =>
  (['counter', 'waiter', 'kitchen', 'courier'] as TeamRole[]).filter((r) => allowedRoutes(r, panel.plan).length > 0)
)

// Si alguien ya tiene un rol que este sitio no ofrece, se sigue mostrando para poder cambiarlo.
const rolesFor = (m: TeamMember): TeamRole[] =>
  roles.value.includes(m.role as TeamRole) || !m.role ? roles.value : [...roles.value, m.role as TeamRole]

async function load() {
  try {
    members.value = await listTeam()
  } catch (e) {
    error.value = friendlyError(e)
  } finally {
    loading.value = false
  }
}

async function run(action: () => Promise<void>, done = '') {
  if (busy.value) return
  busy.value = true
  error.value = ''
  notice.value = ''
  try {
    await action()
    notice.value = done
    await load()
    void refreshPanel()
  } catch (e) {
    error.value = friendlyError(e)
  } finally {
    busy.value = false
  }
}

const add = () =>
  run(async () => {
    await inviteMember(email.value.trim(), role.value, fullName.value.trim())
    email.value = ''
    fullName.value = ''
  }, 'Listo. Esa persona ya puede entrar con «Continuar con Google» usando ese email.')

const change = (member: TeamMember, value: string) => run(() => setMemberRole(member, value as TeamRole), 'Rol actualizado.')

const remove = (member: TeamMember) => {
  const text =
    member.kind === 'invite'
      ? `¿Cancelar la invitación de ${member.email}?`
      : `¿Quitar el acceso de ${member.email}? Ya no podrá entrar al panel.`
  if (!window.confirm(text)) return
  return run(() => removeMember(member), member.kind === 'invite' ? 'Invitación cancelada.' : 'Acceso quitado.')
}

const managers = computed(() => members.value.filter((m) => m.role === 'manager'))
const team = computed(() => members.value.filter((m) => m.role !== 'manager' && m.kind !== 'request'))
const requests = computed(() => members.value.filter((m) => m.kind === 'request'))

// Rol elegido para cada solicitud (por defecto, mozo).
const picked = ref<Record<string, TeamRole>>({})
const pickedRole = (m: TeamMember): TeamRole => picked.value[m.ref] ?? 'waiter'

// Nombre de cada solicitud: viene de la cuenta de Google y el encargado lo puede corregir.
const names = ref<Record<string, string>>({})
const pickedName = (m: TeamMember) => names.value[m.ref] ?? m.full_name

const approve = (m: TeamMember) =>
  run(() => approveRequest(m, pickedRole(m), pickedName(m).trim()), `${m.full_name || m.email} ya puede entrar al panel.`)

const rename = (m: TeamMember) => {
  const value = window.prompt(`Nombre de ${m.email}`, m.full_name)
  if (value === null) return
  return run(() => setMemberName(m, value.trim()), 'Nombre actualizado.')
}

const label = (m: TeamMember) => m.full_name || m.email

const reject = (m: TeamMember) => {
  if (!window.confirm(`¿Rechazar la solicitud de ${m.email}?`)) return
  return run(() => rejectRequest(m), 'Solicitud rechazada.')
}

onMounted(async () => {
  document.title = 'Equipo'
  me.value = await sessionEmail()
  await load()
})
</script>

<template>
  <main class="wrap max-w-3xl py-8" data-team>
    <h1 class="font-display text-3xl font-semibold">Equipo</h1>
    <p class="mt-2 text-ink-soft">
      Los empleados entran con «Continuar con Google». La primera vez aparecen acá como solicitud: elegí su
      rol y aprobalo. También podés cargar el Gmail de antemano para que entre directo.
    </p>

    <section v-if="requests.length" class="mt-6 border-2 border-ink p-4" aria-labelledby="req-title" data-team-requests>
      <h2 id="req-title" class="font-display text-xl font-semibold">Solicitudes de acceso ({{ requests.length }})</h2>
      <p class="mt-1 text-sm text-ink-soft">Estas personas entraron con Google y esperan que les asignes un rol.</p>
      <ul class="mt-3 divide-y divide-ink/15">
        <li v-for="m in requests" :key="m.ref" class="flex flex-wrap items-center justify-between gap-3 py-3" data-team-request>
          <span class="min-w-0 flex-1">
            <input
              class="field !py-1.5 text-sm"
              type="text"
              maxlength="60"
              placeholder="Nombre"
              :value="pickedName(m)"
              :aria-label="`Nombre de ${m.email}`"
              data-request-name
              @input="names[m.ref] = ($event.target as HTMLInputElement).value"
            />
            <span class="mt-0.5 block truncate text-xs text-ink-soft">{{ m.email }}</span>
          </span>
          <span class="flex shrink-0 items-center gap-2">
            <select class="field !w-auto !py-1.5 text-sm" :value="pickedRole(m)" :aria-label="`Rol para ${m.email}`" @change="picked[m.ref] = ($event.target as HTMLSelectElement).value as TeamRole">
              <option v-for="r in roles" :key="r" :value="r">{{ ROLE_LABEL[r] }}</option>
            </select>
            <button type="button" class="btn-solid btn-small" :disabled="busy" @click="approve(m)">Aprobar</button>
            <button type="button" class="btn-line btn-small" :disabled="busy" @click="reject(m)">Rechazar</button>
          </span>
        </li>
      </ul>
    </section>

    <form class="mt-6 grid gap-3 sm:grid-cols-[1fr_1fr_auto_auto] sm:items-end" @submit.prevent="add">
      <div>
        <label for="team-name" class="mb-1.5 block text-sm font-medium">Nombre</label>
        <input id="team-name" v-model="fullName" type="text" maxlength="60" class="field" placeholder="Valentina Ruiz" />
      </div>
      <div>
        <label for="team-email" class="mb-1.5 block text-sm font-medium">Email de Google</label>
        <input id="team-email" v-model="email" type="email" required class="field" placeholder="mozo@gmail.com" />
      </div>
      <div>
        <label for="team-role" class="mb-1.5 block text-sm font-medium">Rol</label>
        <select id="team-role" v-model="role" class="field">
          <option v-for="r in roles" :key="r" :value="r">{{ ROLE_LABEL[r] }}</option>
        </select>
      </div>
      <button type="submit" class="btn-solid" :disabled="busy">
        <UserPlus class="size-4" aria-hidden="true" />
        Dar acceso
      </button>
    </form>

    <p v-if="error" class="mt-4 text-sm font-medium text-accent-deep" role="alert" data-team-error>{{ error }}</p>
    <p v-if="notice" class="mt-4 text-sm font-medium text-ink" role="status">{{ notice }}</p>

    <p v-if="loading" class="mt-8 text-ink-soft">Cargando…</p>

    <template v-else>
      <h2 class="font-display mt-10 text-xl font-semibold">Con acceso</h2>
      <ul class="mt-3 divide-y divide-ink/15 border-y border-ink/15" data-team-list>
        <li v-for="m in managers" :key="m.ref" class="flex items-center justify-between gap-3 py-3">
          <span class="min-w-0">
            <span class="block truncate font-medium">{{ m.full_name || m.email }}<span v-if="m.email === me" class="font-normal text-ink-soft"> (vos)</span></span>
            <span v-if="m.full_name" class="block truncate text-xs text-ink-soft">{{ m.email }}</span>
          </span>
          <span class="text-sm text-ink-soft">{{ ROLE_LABEL.manager }}</span>
        </li>
        <li v-for="m in team.filter((x) => x.kind === 'staff')" :key="m.ref" class="flex items-center justify-between gap-3 py-3" data-team-member>
          <span class="min-w-0">
            <span class="block truncate font-medium">{{ label(m) }}</span>
            <span v-if="m.full_name" class="block truncate text-xs text-ink-soft">{{ m.email }}</span>
          </span>
          <span class="flex shrink-0 items-center gap-2">
            <button type="button" class="btn-line btn-small" :aria-label="`Cambiar el nombre de ${m.email}`" @click="rename(m)">
              <Pencil class="size-4" aria-hidden="true" />
            </button>
            <select class="field !w-auto !py-1.5 text-sm" :value="m.role" :aria-label="`Rol de ${m.email}`" @change="change(m, ($event.target as HTMLSelectElement).value)">
              <option v-for="r in rolesFor(m)" :key="r" :value="r">{{ ROLE_LABEL[r] }}</option>
            </select>
            <button type="button" class="btn-line btn-small" :aria-label="`Quitar a ${m.email}`" @click="remove(m)">
              <Trash2 class="size-4" aria-hidden="true" />
            </button>
          </span>
        </li>
      </ul>

      <h2 class="font-display mt-8 text-xl font-semibold">Invitaciones pendientes</h2>
      <p class="mt-1 text-sm text-ink-soft">Todavía no entraron con Google.</p>
      <ul class="mt-3 divide-y divide-ink/15 border-y border-ink/15" data-team-invites>
        <li v-if="!team.some((x) => x.kind === 'invite')" class="py-3 text-ink-soft">No hay invitaciones pendientes.</li>
        <li v-for="m in team.filter((x) => x.kind === 'invite')" :key="m.ref" class="flex items-center justify-between gap-3 py-3">
          <span class="min-w-0">
            <span class="block truncate font-medium">{{ label(m) }}</span>
            <span v-if="m.full_name" class="block truncate text-xs text-ink-soft">{{ m.email }}</span>
          </span>
          <span class="flex shrink-0 items-center gap-2">
            <button type="button" class="btn-line btn-small" :aria-label="`Cambiar el nombre de ${m.email}`" @click="rename(m)">
              <Pencil class="size-4" aria-hidden="true" />
            </button>
            <select class="field !w-auto !py-1.5 text-sm" :value="m.role" :aria-label="`Rol de ${m.email}`" @change="change(m, ($event.target as HTMLSelectElement).value)">
              <option v-for="r in rolesFor(m)" :key="r" :value="r">{{ ROLE_LABEL[r] }}</option>
            </select>
            <button type="button" class="btn-line btn-small" :aria-label="`Cancelar invitación de ${m.email}`" @click="remove(m)">
              <Trash2 class="size-4" aria-hidden="true" />
            </button>
          </span>
        </li>
      </ul>
    </template>
  </main>
</template>
