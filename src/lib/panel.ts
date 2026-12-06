import { reactive } from 'vue'
import { loadSettings } from './api'
import { currentRole } from './auth'
import { EDITION, EDITION_PLAN } from '../edition'
import { canOpen, effectivePlan } from './plans'
import type { Plan, Role } from './types'

// Estado del panel que comparten el menú de navegación y las pantallas:
// qué formas de pedido tiene el local y si la persona es encargada.
export const panel = reactive({
  ready: false,
  ordering: true, // pedidos por mesa
  pickup: false,
  delivery: false,
  remote: false, // retiro o delivery
  manager: false,
  requests: 0, // solicitudes de acceso pendientes (solo las ve el encargado)
  role: null as Role | null,
  plan: EDITION_PLAN[EDITION] as Plan
})

export async function refreshPanel() {
  panel.role = await currentRole()
  panel.manager = panel.role === 'manager'

  try {
    const settings = await loadSettings()
    panel.plan = effectivePlan(settings.plan)
    panel.ordering = settings.ordering_enabled
    panel.pickup = settings.pickup_enabled
    panel.delivery = settings.delivery_enabled
    panel.remote = settings.pickup_enabled || settings.delivery_enabled
  } catch {
    // Sin conexión: se conserva el último valor conocido.
  }

  panel.requests = 0
  if (panel.manager && canOpenTeam()) {
    try {
      const { listTeam } = await import('./team')
      panel.requests = (await listTeam()).filter((m) => m.kind === 'request').length
    } catch {
      // Sin conexión o sin la actualización de Supabase: no se muestra el aviso.
    }
  }

  panel.ready = true
}

function canOpenTeam() {
  return canOpen(panel.role, panel.plan, 'staff-team')
}

/** Carga el rol y el plan una vez; las pantallas del panel y el router lo usan para decidir qué mostrar. */
let loading: Promise<void> | null = null
export function ensurePanel() {
  if (panel.ready) return Promise.resolve()
  loading ??= refreshPanel().finally(() => (loading = null))
  return loading
}
