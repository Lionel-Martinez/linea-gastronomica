import { businessName, formatClock } from './format'
import type { Order } from './types'

// Comanda para la cocina: se imprime en una impresora común o de tickets (ancho 80 mm).
// Va sin precios ni datos del cliente: solo lo que hay que preparar.

const esc = (text: string) =>
  text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;')

export function comandaHtml(order: Order, title: string): string {
  const items = [...order.order_items]
    .sort((a, b) => a.name.localeCompare(b.name))
    .map(
      (item) =>
        `<li><span class="q">${item.quantity}×</span> ${esc(item.name)}${
          item.note ? `<div class="n">» ${esc(item.note)}</div>` : ''
        }</li>`
    )
    .join('')

  return `<!doctype html><html lang="es"><head><meta charset="utf-8"><title>Comanda</title>
<style>
  @page { size: 80mm auto; margin: 4mm; }
  * { box-sizing: border-box; }
  body { margin: 0; width: 72mm; font: 15px/1.35 'Courier New', monospace; color: #000; }
  h1 { margin: 0 0 2mm; font-size: 26px; line-height: 1.1; }
  .s { font-size: 13px; }
  hr { border: 0; border-top: 2px dashed #000; margin: 3mm 0; }
  ul { list-style: none; margin: 0; padding: 0; }
  li { margin: 0 0 2.5mm; font-size: 17px; font-weight: 700; }
  .q { display: inline-block; min-width: 9mm; }
  .n { font-size: 14px; font-weight: 400; margin-left: 9mm; }
</style></head><body>
<div class="s">${esc(businessName)} · COMANDA</div>
<h1>${esc(title)}</h1>
<div class="s">${esc(order.customer_name)}${order.customer_name ? ' · ' : ''}${formatClock(order.created_at)}</div>
<hr><ul>${items}</ul><hr>
<div class="s">Impreso ${formatClock(new Date().toISOString())}</div>
</body></html>`
}

/** Abre el cuadro de impresión con la comanda del pedido (sin ventanas emergentes). */
export function printComanda(order: Order, title: string): void {
  const frame = document.createElement('iframe')
  frame.setAttribute('aria-hidden', 'true')
  frame.style.cssText = 'position:fixed;right:0;bottom:0;width:0;height:0;border:0;'
  document.body.appendChild(frame)

  const doc = frame.contentDocument
  const win = frame.contentWindow
  if (!doc || !win) {
    frame.remove()
    return
  }

  doc.open()
  doc.write(comandaHtml(order, title))
  doc.close()

  const done = () => window.setTimeout(() => frame.remove(), 1000)
  win.addEventListener('afterprint', done)
  window.setTimeout(() => {
    win.focus()
    win.print()
    // Respaldo: algunos navegadores no avisan cuando termina la impresión.
    window.setTimeout(() => frame.remove(), 60_000)
  }, 150)
}
