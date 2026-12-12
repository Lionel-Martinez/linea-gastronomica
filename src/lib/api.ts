import { prepareImage } from './images'
import { db } from './supabase'
import type {
  BlockedPhone,
  Category,
  DeliveryZone,
  Modality,
  Order,
  OrderStatus,
  Product,
  PaymentMethod,
  PaymentState,
  PublicOrder,
  Settings,
  TableConfig,
  TableOrder,
  TrackedOrder
} from './types'

/* ---------- Errores ---------- */

// Convierte cualquier error técnico en un mensaje entendible para la persona.
export function friendlyError(error: unknown): string {
  const message = (error as { message?: string } | null)?.message ?? ''

  if (message.includes('not_image') || message.includes('image_unreadable'))
    return 'No pude leer esa imagen. Probá con otra foto (JPG, PNG o WebP).'
  if (message.includes('image_too_big')) return 'La foto es demasiado pesada. Probá con una más chica.'
  if (message.toLowerCase().includes('row-level security') || message.includes('Unauthorized'))
    return 'No tenés permiso para subir fotos. Solo el encargado puede hacerlo.'
  if (message.includes('no_google'))
    return 'Esa cuenta no entró con Google. Usá el botón «Continuar con Google».'
  if (message.includes('plan_not_supported'))
    return 'El plan de este local no incluye empleados con acceso propio. Consultá con LM Studio.'
  if (message.includes('access_pending'))
    return 'Listo: le avisamos al encargado. Cuando te asigne un rol en «Equipo», volvé a entrar con Google.'
  if (message.includes('too_many_requests'))
    return 'Hay demasiadas solicitudes pendientes en este local. Avisale al encargado para que las revise.'
  if (message.includes('unknown_tenant'))
    return 'No se pudo identificar el local. Entrá desde la dirección web del local.'
  if (message.includes('not_invited') || message.includes('Database error saving new user') || message.includes('Error saving new user'))
    return 'Esa cuenta de Google todavía no tiene acceso. Pedile al encargado que cargue tu email en «Equipo».'
  if (message.toLowerCase().includes('rate limit') || message.includes('over_email_send_rate_limit'))
    return 'Se pidieron muchos correos seguidos. Esperá unos minutos e intentá de nuevo.'
  if (message.toLowerCase().includes('same password') || message.includes('same_password'))
    return 'La contraseña nueva tiene que ser distinta de la anterior.'
  if (message.toLowerCase().includes('weak') || message.toLowerCase().includes('at least'))
    return 'La contraseña es muy corta o muy simple. Usá al menos 8 caracteres.'
  if (/signups? not allowed/i.test(message))
    return 'Esa cuenta de Google todavía no tiene acceso. Pedile al encargado que cargue tu email en «Equipo».'
  if (message.includes('invalid_email')) return 'Escribí un email válido.'
  if (message.includes('role_not_allowed')) return 'Ese rol no está disponible en el plan de este local.'
  if (message.includes('already_staff')) return 'Ese email ya tiene acceso.'
  if (message.includes('email_in_use')) return 'Ese email ya está cargado en otro local.'
  if (message.includes('too_many_invites')) return 'Llegaste al máximo de invitaciones pendientes. Quitá alguna para cargar otra.'
  if (message.includes('plan_not_allowed'))
    return 'Tu plan no incluye esta acción. Consultá con LM Studio si querés ampliarlo.'
  if (message.includes('service_suspended'))
    return 'Este servicio está suspendido por el momento. Comunicate con el local.'
  if (message.includes('invalid_table'))
    return 'Esta mesa no existe. Avisale al personal para que revise el código QR.'
  if (message.includes('too_many_pending'))
    return 'Ya hay varios pedidos esperando confirmación. Esperá a que el local los confirme o avisale al personal.'
  if (message.includes('gate_denied') || message.includes('server_misconfigured') || message.includes('bad_origin'))
    return 'El pedido no se pudo enviar por un problema del local. Avisale al personal.'
  if (message.includes('table_limit'))
    return 'Esta mesa ya tiene un pedido en curso por cada persona. Esperá a que entreguen alguno o avisale al personal.'
  if (message.includes('invalid_proof'))
    return 'La foto del comprobante no se pudo usar. Probá con otra o avisá por WhatsApp.'
  if (message.includes('phone_hour_limit'))
    return 'Hiciste varios pedidos en poco tiempo. Probá de nuevo más tarde o comunicate con el local.'
  if (message.includes('local_hour_limit'))
    return 'El local recibió muchos pedidos en esta hora. Probá de nuevo en un rato o comunicate con el local.'
  if (message.includes('modality_disabled') || message.includes('invalid_modality'))
    return 'Por ahora el local no recibe pedidos de esta forma. Elegí otra o consultá con el local.'
  if (message.includes('invalid_phone'))
    return 'Escribí un teléfono válido, con código de área (entre 8 y 15 números).'
  if (message.includes('phone_blocked'))
    return 'No pudimos recibir tu pedido. Comunicate con el local.'
  if (message.includes('invalid_code'))
    return 'El código no coincide. Pedíselo de nuevo al cliente, o confirmá su nombre si no lo tiene.'
  if (message.includes('code_required'))
    return 'Este pedido se entrega con el código del cliente.'
  if (message.includes('invalid_zone'))
    return 'Elegí una zona de entrega de la lista.'
  if (message.includes('invalid_address'))
    return 'Completá la calle y el número de la entrega.'
  if (message.includes('invalid_cash'))
    return 'El monto con el que pagás tiene que cubrir el total del pedido.'
  if (message.includes('invalid_run'))
    return 'Los pedidos elegidos ya no están listos para salir. Actualizá y probá de nuevo.'
  if (message.includes('invalid_status'))
    return 'Ese pedido ya cambió de estado. Actualizá la pantalla.'
  if (message.includes('invalid_position'))
    return 'No pudimos leer la ubicación del celular. Revisá el permiso de ubicación.'
  if (message.includes('zone_duplicate'))
    return 'Ya hay una zona con ese nombre.'
  if (message.includes('invalid_eta'))
    return 'La hora estimada tiene que ser de las próximas horas.'
  if (message.includes('product_unavailable'))
    return 'Algún producto ya no está disponible. Actualizamos la carta, revisá tu pedido.'
  if (message.includes('ordering_disabled'))
    return 'Por ahora este local no recibe pedidos desde la mesa. Pedile al personal.'
  if (message.includes('invalid_payment'))
    return 'Elegí una forma de pago de las disponibles.'
  if (message.includes('invalid_name'))
    return 'Escribí tu nombre (al menos 2 letras) para que el personal sepa de quién es el pedido.'
  if (message.includes('invalid_items'))
    return 'Hay un problema con el pedido. Revisalo e intentá de nuevo.'
  if (message.includes('Invalid login credentials'))
    return 'El email o la contraseña no son correctos.'
  if (message.includes('claim_staff_access') || message.includes('PGRST202') || message.includes('Could not find the function'))
    return 'Falta una actualización en Supabase: correr update-17-equipo-google.sql en el SQL Editor.'
  if (message.toLowerCase().includes('provider is not enabled') || message.includes('Unsupported provider'))
    return 'El ingreso con Google no está activado en Supabase (Authentication → Providers → Google).'
  if (message.includes('redirect_uri_mismatch') || message.toLowerCase().includes('redirect url'))
    return 'La dirección de este sitio no está permitida en Supabase (Authentication → URL Configuration → Redirect URLs).'
  if (message.includes('not_staff'))
    return 'Tu cuenta existe, pero no tiene permiso de personal.'
  if (message.includes('not_saved'))
    return 'Los cambios no quedaron guardados en la base. Probá de nuevo; si sigue igual, avisá a soporte.'
  if (message.includes('not_allowed'))
    return 'No se pudo guardar: no tenés permiso o el registro ya no existe.'
  if (message.includes('not_configured'))
    return 'Falta configurar la conexión con Supabase.'
  if (/fetch|network|load failed/i.test(message))
    return 'No hay conexión con el servidor. Revisá tu internet e intentá de nuevo. Si sigue igual, puede ser que el proyecto de Supabase esté pausado o mal configurado (avisá a soporte).'

  if (message.includes('PGRST116') || message.includes('multiple (or no) rows'))
    return 'Este local no está bien conectado a la base de datos: el nombre del local (VITE_TENANT) no coincide con el que se creó en Supabase. Avisá a soporte.'

  // Sin causa conocida: se agrega el texto original (corto) para poder diagnosticarlo.
  return message
    ? `Ocurrió un error inesperado. Intentá de nuevo. (Detalle: ${message.slice(0, 140)})`
    : 'Ocurrió un error inesperado. Intentá de nuevo.'
}

export function isProductUnavailable(error: unknown) {
  return ((error as { message?: string } | null)?.message ?? '').includes('product_unavailable')
}

/* ---------- Público ---------- */

export interface MenuData {
  categories: Category[]
  products: Product[]
  settings: Settings
}

export async function loadMenu(): Promise<MenuData> {
  const client = db()

  const [categories, products, settings] = await Promise.all([
    client.from('categories').select('*').order('sort_order'),
    client.from('products').select('*').order('sort_order').order('name'),
    client.from('settings').select('*').eq('id', 1).single()
  ])

  const failed = categories.error ?? products.error ?? settings.error
  if (failed) throw failed

  return {
    categories: categories.data as Category[],
    products: products.data as Product[],
    settings: settings.data as Settings
  }
}

export async function loadSettings(): Promise<Settings> {
  const { data, error } = await db().from('settings').select('*').eq('id', 1).single()

  if (error) throw error
  return data as Settings
}

/** Zonas de entrega con su precio de envío (las carga el encargado). */
export async function loadZones(): Promise<DeliveryZone[]> {
  const { data, error } = await db()
    .from('delivery_zones')
    .select('*')
    .order('sort_order')
    .order('name')

  if (error) throw error
  return data as DeliveryZone[]
}

export interface OrderLinePayload {
  product_id: string
  quantity: number
  note: string
}

/**
 * `token` identifica este intento de envío: si se corta la respuesta y se reintenta
 * con el mismo token, la base devuelve el pedido ya creado en lugar de duplicarlo.
 */
export async function createOrder(
  table: number,
  items: OrderLinePayload[],
  name: string,
  token: string,
  method: PaymentMethod
): Promise<string> {
  const { data, error } = await placeOrder('table', 'create_order', {
    p_table: table,
    p_items: items,
    p_name: name,
    p_token: token,
    p_method: method
  })

  if (error) throw error
  return data as string
}

/** Crea el pedido directo en la base (los topes por mesa/teléfono/hora los aplica la base). */
async function placeOrder(
  _kind: 'table' | 'remote',
  fn: 'create_order' | 'create_remote_order',
  args: Record<string, unknown>
): Promise<{ data: unknown; error: { message: string } | null }> {
  return db().rpc(fn, args)
}

export interface RemoteOrderInput {
  modality: Exclude<Modality, 'dine_in'>
  items: OrderLinePayload[]
  name: string
  phone: string
  method: PaymentMethod
  token: string
  zone?: string | null
  street?: string
  number?: string
  reference?: string
  cashFrom?: number | null
  /** Ubicación opcional del cliente (solo delivery). */
  destLat?: number | null
  destLng?: number | null
}

/** Pedido para retirar o delivery. Devuelve el id y el código de seguimiento. */
export async function createRemoteOrder(input: RemoteOrderInput) {
  const { data, error } = await placeOrder('remote', 'create_remote_order', {
    p_modality: input.modality,
    p_items: input.items,
    p_name: input.name,
    p_phone: input.phone,
    p_method: input.method,
    p_token: input.token,
    p_zone: input.zone ?? null,
    p_street: input.street ?? null,
    p_number: input.number ?? null,
    p_reference: input.reference ?? null,
    p_cash_from: input.cashFrom ?? null,
    p_dest_lat: input.destLat ?? null,
    p_dest_lng: input.destLng ?? null
  })

  if (error) throw error
  return data as { id: string; tracking_code: string }
}

/** Seguimiento de un pedido a distancia con su código (null si no existe). */
export async function getOrderByCode(code: string): Promise<TrackedOrder | null> {
  const { data, error } = await db().rpc('get_order_by_code', { p_code: code })

  if (error) throw error
  return (data as TrackedOrder | null) ?? null
}

/** Pedidos activos de una mesa (sin nombres). Sirve para volver a ver el estado desde cualquier celular. */
export async function getTableOrders(table: number): Promise<TableOrder[]> {
  const { data, error } = await db().rpc('table_orders', { p_table: table })

  if (error) throw error
  return (data as TableOrder[] | null) ?? []
}

export async function getOrder(id: string): Promise<PublicOrder | null> {
  const { data, error } = await db().rpc('get_order', { p_id: id })

  if (error) throw error
  return (data as PublicOrder | null) ?? null
}

/* ---------- Personal ---------- */

export async function listOrders(): Promise<Order[]> {
  // Todos los pedidos activos, más lo entregado o cancelado desde las 00:00 de hoy.
  const startOfDay = new Date()
  startOfDay.setHours(0, 0, 0, 0)

  const { data, error } = await db()
    .from('orders')
    .select('*, order_items(*)')
    .or(`status.in.(pending,preparing,ready,on_the_way),created_at.gte.${startOfDay.toISOString()}`)
    .order('created_at', { ascending: true })
    .limit(300)

  if (error) throw error

  const orders = data as Order[]
  const ids = orders.filter((order) => order.modality !== 'dine_in').map((order) => order.id)

  // Los datos de contacto viven aparte: la base solo los entrega a quien corresponde por rol.
  const contacts = new Map<string, ContactRow>()

  if (ids.length) {
    const { data: rows, error: contactError } = await db()
      .from('order_contacts')
      .select('order_id, phone, street, number, reference, cash_change_from, dest_lat, dest_lng')
      .in('order_id', ids)

    if (contactError) throw contactError
    for (const row of (rows ?? []) as ContactRow[]) contacts.set(row.order_id, row)
  }

  return orders.map((order) => {
    const contact = contacts.get(order.id)

    return {
      ...order,
      customer_phone: contact?.phone ?? '',
      delivery_street: contact?.street ?? '',
      delivery_number: contact?.number ?? '',
      delivery_reference: contact?.reference ?? '',
      cash_change_from: contact?.cash_change_from ?? null,
      dest_lat: contact?.dest_lat ?? null,
      dest_lng: contact?.dest_lng ?? null
    }
  })
}

interface ContactRow {
  order_id: string
  phone: string
  street: string
  number: string
  reference: string
  cash_change_from: number | null
  dest_lat: number | null
  dest_lng: number | null
}

export async function setOrderStatus(id: string, status: OrderStatus) {
  const { data, error } = await db()
    .from('orders')
    .update({ status })
    .eq('id', id)
    .select('id')

  if (error) throw error
  if (!data?.length) throw new Error('not_allowed')
}

/** Entrega un delivery comprobando el código del cliente (o, sin código, confirmando su nombre). */
export async function completeDelivery(id: string, code: string | null, byName = false) {
  const { error } = await db().rpc('complete_delivery', { p_id: id, p_code: code, p_by_name: byName })
  if (error) throw error
}

/** Código de entrega de 4 dígitos, visible solo para quien tiene el código de seguimiento. */
export async function getDeliveryCode(trackingCode: string): Promise<string | null> {
  const { data, error } = await db().rpc('get_delivery_code', { p_code: trackingCode })
  if (error) throw error
  return (data as string | null) ?? null
}

/** Pide al servidor que borre los datos personales vencidos (el servidor decide si ya toca). */
export async function purgeIfDue() {
  try {
    await db().rpc('purge_if_due')
  } catch {
    // Es un respaldo: si falla, el borrado automático diario sigue su curso.
  }
}

export interface ProductInput {
  id: string | null
  category_id: string
  name: string
  description: string
  price: number
  image: string
  available: boolean
  featured: boolean
  sort_order?: number
}

export async function saveProduct(product: ProductInput) {
  const row = {
    category_id: product.category_id,
    name: product.name,
    description: product.description,
    price: product.price,
    image: product.image,
    available: product.available,
    featured: product.featured
  }

  const query = product.id
    ? db().from('products').update(row).eq('id', product.id).select('id')
    : db()
        .from('products')
        .insert({ ...row, sort_order: product.sort_order ?? 0 })
        .select('id')

  const { data, error } = await query

  if (error) throw error
  if (!data?.length) throw new Error('not_allowed')
}

export async function setProductAvailable(id: string, available: boolean) {
  const { data, error } = await db()
    .from('products')
    .update({ available })
    .eq('id', id)
    .select('id')

  if (error) throw error
  if (!data?.length) throw new Error('not_allowed')
}

/** Cambia solo el precio y la disponibilidad (lo único que el plan «Carta + Panel» permite). */
export async function saveProductPrice(id: string, price: number, available: boolean) {
  const { data, error } = await db().from('products').update({ price, available }).eq('id', id).select('id')

  if (error) throw error
  if (!data?.length) throw new Error('not_allowed')
}

const IMAGE_BUCKET = 'product-images'

let cachedTenantId: string | null = null

async function tenantFolder(): Promise<string> {
  if (cachedTenantId) return cachedTenantId
  const { data, error } = await db().from('settings').select('tenant_id').single()
  if (error || !data?.tenant_id) throw error ?? new Error('unknown_tenant')
  cachedTenantId = data.tenant_id as string
  return cachedTenantId
}

/** Sube la foto de un producto y devuelve su enlace público. */
export async function uploadProductImage(file: File): Promise<string> {
  const { blob, ext } = await prepareImage(file)
  // Cada local sube a su propia carpeta (la base solo deja escribir en la del local del encargado).
  const path = `${await tenantFolder()}/${crypto.randomUUID()}.${ext}`

  const { error } = await db()
    .storage.from(IMAGE_BUCKET)
    .upload(path, blob, { contentType: blob.type, cacheControl: '31536000', upsert: false })

  if (error) throw error
  return db().storage.from(IMAGE_BUCKET).getPublicUrl(path).data.publicUrl
}

/** Borra una foto subida antes (si el enlace no es de nuestro depósito, no hace nada). */
export async function removeProductImage(url: string) {
  const marker = `/storage/v1/object/public/${IMAGE_BUCKET}/`
  const index = url.indexOf(marker)
  if (index === -1) return

  const path = decodeURIComponent(url.slice(index + marker.length).split('?')[0])
  await db().storage.from(IMAGE_BUCKET).remove([path])
}

export async function deleteProduct(id: string) {
  const { data, error } = await db().from('products').delete().eq('id', id).select('id')

  if (error) throw error
  if (!data?.length) throw new Error('not_allowed')
}

export async function saveSettings(settings: Omit<Settings, 'plan'>) {
  const { data, error } = await db()
    .from('settings')
    .update({
      table_count: settings.table_count,
      payment_alias: settings.payment_alias,
      payment_cbu: settings.payment_cbu,
      payment_holder: settings.payment_holder,
      ordering_enabled: settings.ordering_enabled,
      payment_methods: settings.payment_methods,
      whatsapp_number: settings.whatsapp_number,
      pickup_enabled: settings.pickup_enabled,
      delivery_enabled: settings.delivery_enabled,
      retention_days: settings.retention_days,
      stops_visibility: settings.stops_visibility,
      delivery_code_enabled: settings.delivery_code_enabled,
      max_active_per_table: settings.max_active_per_table,
      default_seats: settings.default_seats,
      max_pending_per_phone: settings.max_pending_per_phone,
      max_orders_per_phone_hour: settings.max_orders_per_phone_hour,
      max_remote_per_hour: settings.max_remote_per_hour,
      near_radius_m: settings.near_radius_m
    })
    .eq('id', 1)
    .select('id')

  if (error) throw error
  if (!data?.length) throw new Error('not_allowed')
}

/* ---------- Zonas, bloqueos y repartos (personal) ---------- */

export interface ZoneInput {
  id: string | null
  name: string
  fee: number
  active: boolean
  sort_order?: number
}

export async function saveZone(zone: ZoneInput) {
  const row = { name: zone.name, fee: zone.fee, active: zone.active }

  const query = zone.id
    ? db().from('delivery_zones').update(row).eq('id', zone.id).select('id')
    : db()
        .from('delivery_zones')
        .insert({ ...row, sort_order: zone.sort_order ?? 0 })
        .select('id')

  const { data, error } = await query

  if (error) {
    if (error.code === '23505') throw new Error('zone_duplicate')
    throw error
  }
  if (!data?.length) throw new Error('not_allowed')
}

export async function deleteZone(id: string) {
  const { data, error } = await db().from('delivery_zones').delete().eq('id', id).select('id')

  if (error) throw error
  if (!data?.length) throw new Error('not_allowed')
}

export async function listBlockedPhones(): Promise<BlockedPhone[]> {
  const { data, error } = await db()
    .from('blocked_phones')
    .select('*')
    .order('created_at', { ascending: false })

  if (error) throw error
  return data as BlockedPhone[]
}

export async function blockPhone(phone: string, note: string) {
  const { error } = await db().from('blocked_phones').insert({ phone, note })

  // Ya estaba bloqueado: no es un error para quien lo hace.
  if (error && error.code !== '23505') throw error
}

export async function unblockPhone(phone: string) {
  const { error } = await db().from('blocked_phones').delete().eq('phone', phone)

  if (error) throw error
}

/** El pedido sale a repartir: la lista da el orden de las paradas. */
export async function startRun(orderIds: string[]) {
  const { error } = await db().rpc('start_run', { p_order_ids: orderIds })

  if (error) throw error
}

/** El celular del repartidor manda su posición (solo mientras comparte). */
export async function updateRunPosition(run: string, lat: number, lng: number, accuracy: number | null) {
  const { error } = await db().rpc('update_run_position', {
    p_run: run,
    p_lat: lat,
    p_lng: lng,
    p_accuracy: accuracy
  })

  if (error) throw error
}

export async function markNear(id: string) {
  const { error } = await db().rpc('mark_near', { p_id: id })

  if (error) throw error
}

export async function setOrderEta(id: string, eta: Date | null) {
  const { error } = await db().rpc('set_order_eta', { p_id: id, p_eta: eta ? eta.toISOString() : null })

  if (error) throw error
}

/**
 * Avisa cuando cambia algo en los pedidos (tiempo real).
 * Devuelve la función para dejar de escuchar.
 */
export function subscribeOrders(
  onChange: () => void,
  onStatus: (status: string) => void
): () => void {
  const client = db()

  const channel = client
    .channel(`orders-live-${Math.random().toString(36).slice(2)}`)
    .on('postgres_changes', { event: '*', schema: 'public', table: 'orders' }, onChange)
    .on('postgres_changes', { event: '*', schema: 'public', table: 'order_items' }, onChange)
    .subscribe((status) => onStatus(status))

  return () => {
    void client.removeChannel(channel)
  }
}


/* ---------- Mesas: zona y personas ---------- */

export async function listTableConfig(): Promise<TableConfig[]> {
  const { data, error } = await db().from('table_config').select('number, zone, seats').order('number')
  if (error) throw error
  return (data ?? []) as TableConfig[]
}

/** Guarda la zona y las personas de cada mesa. Solo se guardan las que se salen de lo general. */
export async function saveTableConfig(rows: TableConfig[], tableCount: number) {
  const keep = rows.filter((row) => row.number >= 1 && row.number <= tableCount && (row.zone !== 'indoor' || row.seats !== null))

  if (keep.length) {
    const { error } = await db().from('table_config').upsert(keep, { onConflict: 'tenant_id,number' })
    if (error) throw error
  }

  const keepNumbers = new Set(keep.map((row) => row.number))
  const { data: current, error: listError } = await db().from('table_config').select('number')
  if (listError) throw listError

  const drop = ((current ?? []) as { number: number }[]).map((row) => row.number).filter((n) => !keepNumbers.has(n))
  if (drop.length) {
    const { error } = await db().from('table_config').delete().in('number', drop)
    if (error) throw error
  }
}

/* ---------- Pagos: aviso de transferencia y marca de pagado ---------- */

export async function getPaymentState(id: string): Promise<PaymentState | null> {
  const { data, error } = await db().rpc('get_payment_state', { p_id: id })
  if (error) throw error
  return (data as PaymentState | null) ?? null
}

/** El cliente avisa que transfirió; la foto del comprobante es opcional. */
export async function notifyPayment(id: string, proof: string | null = null) {
  const { error } = await db().rpc('notify_payment', { p_id: id, p_proof: proof })
  if (error) throw error
}

export async function setOrderPaid(id: string, paid: boolean) {
  const { error } = await db().rpc('set_order_paid', { p_id: id, p_paid: paid })
  if (error) throw error
}

export async function getPaymentProof(id: string): Promise<string | null> {
  const { data, error } = await db().rpc('get_payment_proof', { p_id: id })
  if (error) throw error
  return (data as string | null) ?? null
}
