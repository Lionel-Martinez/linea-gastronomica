# Mesas, aviso de pago, nombres en equipo e impresión de comanda

**Antes de usar:** Supabase → SQL Editor → ejecutar `supabase/update-19-mesas-pagos-equipo.sql` (se puede correr más de una vez; proyectos nuevos ya lo traen en `schema.sql`).

## Qué hay
- **Personas por mesa:** Ajustes → «Personas por mesa (general)» y, por mesa, cantidad propia. El límite de pedidos en curso de una mesa = cantidad de personas (un pedido por persona). Reemplaza al viejo «pedidos activos por mesa».
- **Adentro / Afuera:** Ajustes → editor de mesas. Se ve en Pedidos (solo si el local tiene mesas afuera) y en la pantalla de QR (adentro primero).
- **Aviso de pago:** en el seguimiento del pedido, si paga por transferencia, el cliente puede tocar «Ya transferí» con foto opcional del comprobante. En Pedidos aparece «Avisó que transfirió: verificar», «Ver comprobante» y «Marcar pagado» (gerente, mostrador, mozo en mesa). El comprobante es una imagen chica guardada en la base y se borra con el pedido.
- **Equipo con nombre:** al invitar se carga nombre + email + rol; las solicitudes de Google traen el nombre y se puede corregir; lápiz para renombrar.
- **Imprimir comanda:** roles gerente y mostrador. «Confirmar e imprimir» pasa a preparando e imprime (80 mm, sin precios ni datos del cliente); «Imprimir comanda» reimprime.
