# Propuesta técnica: catálogo comercial sin nuevas compilaciones

Estado: **propuesta para revisar. No está implementada.**

## 1. Por qué hoy hace falta compilar

| Qué cambia | Dónde vive hoy | ¿Requiere compilar? |
|---|---|---|
| Precio, oferta, disponibilidad, visibilidad, orden | Borradores en Firebase, editados desde la app | No |
| Producto nuevo capturado a mano | Borradores en Firebase | No |
| Lote de productos (JSON) | Dentro de la app (`Recursos/…`) | **Sí** |
| Fotografías y galerías | Dentro de la app (revisión) y en la web | **Sí** (app) y despliegue de la web |
| Especificaciones técnicas | Dentro de la app (revisión) y en la web | **Sí** (app) y despliegue de la web |
| Modalidad de financiamiento (fórmula, semanas) | Código Swift (`CalculoComercial`) y reglas | **Sí**, y además cambio de reglas |
| Categorías (p. ej. Tablets) | Código Swift (`CategoriaComercial`) y reglas | **Sí**, y además cambio de reglas |

La meta es que todo lo de esta tabla sean **datos**: administrados desde la app y validados por las reglas,
sin compilar la app ni editar las reglas cada vez.

## 2. Propuesta por fases

Cada fase se puede aprobar por separado. Ninguna toca los nodos de Centro de Datos.

### Fase 1: importar lotes desde Archivos (solo app; sin cambios de reglas)
- Agregar «Importar desde archivo…» con el selector de documentos de iOS (iCloud Drive, Archivos o un ZIP
  recibido por correo o WhatsApp).
- Se usa **el mismo formato de intercambio v1** (`catalogo_*.json` más `fichas_y_galerias.json` y `assets/`),
  con la misma vista previa, importación idempotente, conflictos y confirmación.
- Fotos y fichas del lote se guardan en el iPhone solo para revisarlas, igual que ahora.
- **Resultado:** los lotes como el de 14 artículos ya no requieren compilar. Las fotos siguen dependiendo de la web.
- Esfuerzo: bajo. Riesgo: bajo. Es una compilación, la última para este propósito.

### Fase 2: especificaciones, categorías y planes de financiamiento como datos (requiere cambio de reglas)
Nuevo nodo de configuración, de lectura pública y escritura solo para administradores mediante publicación:

```
catalogo_comercial_publico/
  config/
    categorias/<id>: { nombre, prefijo, orden }              // celulares, tablets, …
    planes/<planId>: { nombre, semanas, engancheBps, semanalNum, semanalDen }
  productos/<id>: { …v1…, planId?, especificaciones?: [{etiqueta, valor}] }
```

- **Planes.** El de hoy sería `52s`: 52 semanas, enganche 800 bps (×0.08) y semanal 3/64 (×0.046875).
  - El producto guarda `planId` y la app calcula `financiamiento` con el plan.
  - Las reglas comprueban el cálculo leyendo el plan, `root.child('…/config/planes/' + planId)`, con el mismo
    redondeo entero que hoy usan para celulares.
  - Cambiar un plan obliga a republicar, y la vista previa muestra qué precios cambian.
  - Se conserva `financiamiento.manual` para cotizaciones especiales.
- **Categorías.** Las reglas validan que la categoría exista en `config/categorias` y que el ID empiece con su
  `prefijo`. Agregar «Tablets» o «Línea blanca» sería una alta desde la app, sin editar reglas.
- **Especificaciones.** Lista corta (máximo 20 pares de hasta 60 y 120 caracteres), editable en la app y publicada.
- **Compatibilidad.**
  - Todo es aditivo y opcional y `meta.esquema` sigue en 1, así que la web actual ignora lo que no conoce
    (hay que confirmarlo en la web).
  - Las tablets actuales (`otros` + `tab-`) se pueden migrar después a la categoría `tablets` en una publicación
    revisada, coordinada con la web (que ya admite ambas formas).
- `ReglasPublicadas` deja de ser necesaria: lo que acepta la app sale de la misma configuración que leen las reglas.
- Pruebas: emulador con planes y categorías válidos e inválidos, cálculos alterados y configuración modificada
  sin publicación.

### Fase 3: fotografías desde la app (requiere decisiones de infraestructura)
- Subir fotos desde la app (cámara o carrete) a **Firebase Storage**, en `catalogo_comercial/<id>/<hash>.jpg`:
  - las fotos se reducen a unos 1600 px y se guardan en JPEG, porque iOS no genera WebP de forma nativa;
  - se nombran por contenido, así que nunca se sobrescriben y una publicación anterior sigue mostrando sus fotos;
  - la lectura es pública y la escritura solo para administradores.
- El producto publicaría `imagenURL` (ya permitido: https, máximo 500 caracteres) y una `galeria` de URL https,
  como campo aditivo.
- La web usaría esas URL cuando existan y, si no, sus fotos actuales por ID. Esto requiere un cambio en la web.

**Decisiones pendientes de esta fase:**
1. **Permisos de Storage.** Las reglas de Storage no pueden leer Realtime Database, que es donde está `ca_accesos`.
   Hay dos opciones:
   - (a) Marcar a los administradores con *custom claims*. Requiere ejecutar una vez un script con el SDK de
     administrador, y repetirlo cuando cambie un administrador.
   - (b) Una Cloud Function que revise `ca_accesos` y autorice la subida.
   La (a) es más simple. La (b) se mantiene sola, pero requiere el plan Blaze.
2. **Plan de Firebase.** Hay que verificar si el bucket del proyecto puede usarse en el plan actual. Los buckets
   nuevos requieren el plan Blaze, de pago por uso; para un catálogo de este tamaño el costo esperado es de
   centavos al mes.
3. **Alternativa sin Storage:** seguir alojando las fotos en la web y que la app solo guarde la URL https. Es más
   simple, pero las fotos nuevas seguirían requiriendo un despliegue de la web.

No se recomienda guardar imágenes dentro de Realtime Database (base64): aumenta el tamaño y la descarga de todo el
catálogo público.

## 3. Lo que se conserva en todas las fases
- Borradores, vista previa, confirmación y publicación atómica con registro e historial.
- Solo administradores activos escriben. La web y los visitantes solo leen lo publicado. Sin datos privados en público.
- Cada cambio de reglas se prepara con pruebas de emulador, sobre la copia verificada de las reglas de producción,
  y lo publicas tú.

## 4. Recomendación
1. **Fase 1 ya**: quita la necesidad de compilar para nuevos lotes, sin tocar reglas.
2. **Fase 2** después de confirmar con la web que ignora campos nuevos: precios, planes, categorías y
   especificaciones sin compilar.
3. **Fase 3** cuando decidamos Storage (permisos y plan) o confirmemos que las fotos seguirán en la web.
