# Catálogo comercial: estructura en Firebase y esquema JSON

Estado (rama `claude/catalogo-comercial`, versión 2.3.0):
- **La app ya usa Firebase** (`FuenteFirebaseCatalogo`). `FuenteLocalCatalogo` se conserva solo para las pruebas.
- Las reglas del catálogo están **publicadas en producción desde el 18 dic 2026** (ver [`PUBLICAR-REGLAS.md`](PUBLICAR-REGLAS.md)); la primera publicación real tiene los 31 productos.
- Alta incremental de 14 artículos (§10): importada como borradores; las 3 tablets esperan una decisión sobre las reglas.
- La importación, la confirmación y la publicación son manuales. La app nunca publica sola.

## 1. Separación respecto a lo que ya existe

| Nodo | Quién lo usa | ¿Cambia? |
|---|---|---|
| `ca_clientes`, `ca_users`, `ca_accesos`, `ca_auditoria`, `ca_mensajes_pred`, … | Centro de datos (app y web) | No |
| `ca_catalogo_productos` (catálogo interno para mensajes de PR) | Centro de datos (app y web) | No |
| `catalogo_comercial_publico` | Catálogo web (solo lectura) y administradores (escritura) | **Nuevo** |
| `catalogo_comercial_admin` | Solo administradores | **Nuevo** |

Son dos nodos de primer nivel, separados a propósito. En Firebase, un permiso de lectura dado en un nodo padre se hereda a todos sus hijos. Si se separan, la lectura pública de `catalogo_comercial_publico` no se extiende a los borradores, al historial ni a la raíz.

## 2. Estructura

```
catalogo_comercial_publico/            ← lectura pública
  meta/
    esquema: 1                         versión de este formato
    version: 3                         sube en cada publicación
    publicado: 1765584000000           ms desde 1970
    totalProductos: 3
    publicacionId: "-Nx…"              id del registro en publicaciones/ e historial/
  productos/
    <id>/                              ver §3

catalogo_comercial_admin/              ← solo administradores
  borradores/<id>/                     producto completo en edición (incluye datos privados)
  historial/<pushId>/                  { ts, accion, productoId, producto, autorUid, autorNombre, cambios[] }
  publicaciones/<pushId>/              { ts, version, total, autorUid }
  ajustes/ocultarAgotados: true
```

### Identificadores
Cada producto tiene un `id` único, legible y seguro para Firebase, en el formato `<prefijo>-<marca>-<modelo>`. Lleva solo minúsculas, números y guiones.

- El prefijo depende de la categoría: `cel`, `pan`, `mot`, `bic` u `otr`.
- Si el `id` ya existe, se le agrega `-2`, `-3`, etc.
- El `id` no cambia aunque después se edite el nombre.

Ejemplo: `cel-samsung-galaxy-a15-128-gb`.

## 3. Producto público (lo que lee el catálogo web)

| Campo | Tipo | Notas |
|---|---|---|
| `id` | string | Igual a la clave del nodo |
| `categoria` | string | `celulares` · `pantallas` · `motos` · `bicis` · `otros` (iPhone va en `celulares`, marca Apple) |
| `marca` | string | Puede ir vacía solo en `otros` |
| `modelo` | string | |
| `nombre` | string | `marca + " " + modelo`, listo para mostrar |
| `descripcion` | string | Puede ir vacía |
| `precioContado` | número entero (pesos) | |
| `oferta` | objeto, **opcional** | Solo existe si hay oferta activa con descuento real |
| `oferta.precioAnterior` | entero | Siempre mayor que `precioContado` |
| `oferta.descuentoPorcentaje` | entero | `round((anterior − contado) / anterior × 100)` |
| `financiamiento` | objeto, **opcional** | No existe si no hay financiamiento |
| `financiamiento.semanas` | entero | En celulares siempre es 52 |
| `financiamiento.enganche` | entero | |
| `financiamiento.pagoSemanal` | entero | |
| `financiamiento.calculado` | bool | `true` = sale de la fórmula; `false` = se capturó a mano |
| `disponibilidad` | string | `disponible` · `pocasPiezas` · `agotado` |
| `imagenURL` | string | Vacío o `https://…` |
| `orden` | entero | Orden sugerido dentro de la categoría |

Los campos opcionales se **omiten**; no se mandan como `null`. Nunca se publican `notasInternas`, `visible`, autores ni historial.

### Qué se publica
Un borrador entra al nodo público solo si cumple todo esto:
- es válido;
- tiene `visible = true`;
- no está agotado mientras `ajustes.ocultarAgotados` esté activado.

Cada publicación reemplaza **todo** `productos` en una sola escritura atómica, junto con `meta`, `publicaciones` e `historial`. Un producto que deja de cumplir las condiciones o que se elimina desaparece de la web en esa misma publicación.

### Fórmulas (celulares, tablets y pantallas, 52 semanas)
- Enganche = precio de contado × 0.08
- Pago semanal = precio de contado × 0.0591 si el contado es de $8,000 o menos; × 0.0545 si es mayor. No hay interpolación.

Los dos se redondean al peso más cercano (medios hacia arriba), sobre el precio de contado vigente (el promocional si hay oferta). La app calcula con enteros para evitar errores de punto flotante. Tablets = categoría `otros` con id `tab-`.

- Celulares: `calculado: true`. Las reglas publicadas hoy solo aceptan la fórmula anterior (× 0.046875); la propuesta de [`propuesta-formulas/`](propuesta-formulas/LEEME.md) acepta las dos.
- Tablets y pantallas: `calculado: false` (financiamiento manual del esquema v1); las reglas vigentes ya aceptan los valores nuevos.
- La cotización se guarda en el borrador y solo se recalcula al cambiar el contado o con «Actualizar fórmulas». Publicar nunca recalcula.
- Motos, bicis y los demás artículos de `otros` siguen con captura manual o solo de contado.

Ejemplo completo: [`ejemplo-publico.json`](ejemplo-publico.json), con los 31 productos reales como una publicación válida (versión 1). Se genera con `pruebas-reglas/generar-ejemplo.mjs`, y el emulador comprueba que las reglas lo aceptan y que un visitante lo lee tal cual.

## 4. Cómo lo lee el catálogo web

Solo lectura, sin iniciar sesión y sin credenciales. Los detalles están en [`CONEXION-CATALOGO-WEB.txt`](CONEXION-CATALOGO-WEB.txt).

```
GET https://basededatos-29c60-default-rtdb.firebaseio.com/catalogo_comercial_publico.json
```

- Responde `{ meta, productos }`, unos 16 KB con los 31 productos.
- Hasta que se publiquen las reglas y se haga la primera publicación, responde `401 Permission denied`. En ese caso la web debe conservar su catálogo actual.
- Conviene leerlo con `fetch` al cargar la página. Una escucha en tiempo real por cada visitante abriría muchas conexiones simultáneas.
- Revisar que `meta.esquema === 1` antes de dibujar, e ignorar los campos desconocidos.
- Ordenar por `categoria` y luego por `orden`.
- No calcular precios en la web. Mostrar `financiamiento` y `oferta` tal como vienen.
- Si falta `financiamiento` (los 8 plazos pendientes), mantener los importes que la web muestra hoy.
- Un producto ausente fue retirado.
- Las imágenes, fichas y galerías actuales se asocian por `id` con `mapa_imagenes_web.json`. Ese mapa no se publica en Firebase.
- Mostrar los textos con `textContent`, no con `innerHTML`.

### `meta`

| Campo | Tipo | Notas |
|---|---|---|
| `esquema` | entero | Siempre `1` para este formato |
| `version` | entero | Sube exactamente 1 en cada publicación |
| `publicado` | entero | ms desde 1970 |
| `totalProductos` | entero | Número de productos publicados |
| `publicacionId` | string | Id del registro en `catalogo_comercial_admin/publicaciones/` y `historial/` creado en la misma escritura. Las reglas rechazan cualquier cambio en `productos` o `meta` que no cree ese registro. La web puede ignorarlo |

## 5. Borrador privado (`catalogo_comercial_admin/borradores/<id>`)

Es el producto completo tal como se edita en la app (`ProductoComercial`). Nunca se publica tal cual.

| Campo | Notas |
|---|---|
| `id`, `categoria`, `marca`, `modelo`, `descripcion`, `precioContado`, `disponibilidad`, `imagenURL`, `orden` | Igual que en la versión pública |
| `oferta.activa`, `oferta.precioAnterior` | El precio anterior se guarda aunque la oferta esté apagada |
| `semanasManual`, `engancheManual`, `pagoSemanalManual` | Solo en categorías que no son celulares. **Plazo pendiente**: si hay enganche y pago pero no hay semanas, los importes se conservan y no se publica financiamiento hasta capturar las semanas |
| `visible` | Privado. Si es `false`, el producto no sale en la web |
| `confirmado` | Privado. Es `false` en los productos importados hasta que se confirmen existencias y visibilidad; con algún producto sin confirmar no se puede publicar |
| `notasInternas` | Privado |
| `actualizado` | ms de la última edición |

## 6. Seguridad (propuesta en `reglas-propuestas.json`)

Las observaciones de revisión que ya se corrigieron:

- **El nodo padre ya no da permiso de escritura.** Antes, `catalogo_comercial_admin` daba `.write` a nivel de nodo padre. Eso se heredaba y permitía borrar el historial y las publicaciones, porque `.validate` no se ejecuta al borrar. Ahora la escritura se da solo donde hace falta:
  - `borradores/$id` y `ajustes`: administrador activo.
  - `historial/$entrada` y `publicaciones/$p`: administrador activo, y **solo altas** (`!data.exists() && newData.exists()`). Además, `autorUid === auth.uid`.
  - En el nodo público, la escritura está en `productos` y en `meta`, no en el nodo padre.
  - Por lo tanto, ni siquiera un administrador puede borrar `catalogo_comercial_publico`, `catalogo_comercial_admin`, `historial`, `publicaciones` o `borradores` completos, ni modificar entradas ya escritas.
- **Ningún cambio al catálogo público sin publicación registrada.** `productos` y `meta` solo se pueden escribir o borrar si, en la misma escritura:
  - `meta.version` sube exactamente 1;
  - `meta.publicacionId` apunta a un registro de `publicaciones/` que se está creando ahora y que tiene su entrada de historial.

  Por eso nadie, ni siquiera un administrador, puede borrar productos sueltos, todos los productos o `meta`, ni cambiar un precio sin publicar. Retirar productos sí funciona dentro de una publicación normal, incluso dejando el catálogo vacío; `meta` nunca se borra.
- **Publicación atómica.** Todo se escribe en una sola actualización de varias rutas: `productos` completo, `meta`, `publicaciones/<id>` e `historial/<id>`, con el mismo `<id>`.
  - Cualquier cambio en `productos` exige que `meta.version` suba exactamente 1.
  - El registro de publicación debe llevar esa misma versión y tener su entrada de historial.
  - Si un dato no es válido, no se escribe nada.
- **Enteros.** Precios, importes, semanas, orden y porcentajes deben ser enteros (`val() % 1 === 0`).
- **Consistencia en el nodo público:**
  - El descuento corresponde al redondeo de `(anterior − contado) / anterior × 100`, y el precio anterior es mayor que el de contado.
  - Un celular siempre lleva financiamiento a 52 semanas, `calculado: true`, con los importes exactos de la fórmula.
  - Las demás categorías llevan `calculado: false`, y el enganche es menor que el precio.
  - El `nombre` es la marca más el modelo.
  - El prefijo del id corresponde a la categoría.
  - `imagenURL` está vacía o empieza con `https://`.
- **Campos privados.** En el nodo público se rechaza cualquier campo no listado (`$otro: false`): `notasInternas`, `visible`, `confirmado`, rutas de imágenes, etc. Tampoco se permiten rutas desconocidas en ninguno de los dos nodos.
- **Metadatos.** `esquema === 1`, `version` = anterior + 1, y `publicado` es un entero no mayor que `now + 5 min`.
  - Límite: las reglas de Realtime Database no pueden contar hijos, así que `totalProductos` no se puede comprobar contra el número real de productos. Lo calcula la app.

### Revisión de las reglas actuales de producción (18 dic 2026)

Se revisó la copia en `reglas-produccion-actuales.json`:
- La raíz está cerrada: `.read: false` y `.write: false`.
- Lo único público es `ca_app_updates/android`, de solo lectura.
- Ninguna regla superior da permisos que se hereden a los nodos nuevos, y los nombres `catalogo_comercial_publico` y `catalogo_comercial_admin` no existen todavía.
- La condición de administrador del fragmento es la misma que usan las reglas actuales: `activo === true` y `rol === 'admin'` en `ca_accesos`.

El archivo listo para revisar es `reglas-combinadas-propuestas.json`: las reglas actuales sin cambios más los dos nodos del catálogo. Lo genera `pruebas-reglas/preparar.mjs`, que se niega a sobrescribir un nodo que ya exista, y es exactamente el que se probó en el emulador. **Todavía no se ha publicado en producción.**

Observaciones sobre las reglas actuales, que no se tocaron ni afectan al catálogo comercial:
- `ca_clientes/$cliente/$other: { ".write": false }` no frena al administrador, porque `$cliente` ya le da escritura y los permisos se heredan. Hoy solo limita a los asesores, que de todos modos no tienen ese permiso.
- En `ultimoMarcadoNoPagado`, `ultimoEnvioMasivo`, `ultimoEnvioRec` y `ultimoEnvioSinRenovar`, el administrador se salta la validación de fecha y podría escribir cualquier tipo de valor.
- `ca_notificaciones`, `ca_asesores`, `ca_catalogo_productos` y `ca_catalogo_celulares` permiten al administrador reemplazar o borrar el nodo completo, sin validación.

La app revisa `Store.esAdmin` en la interfaz y otra vez en cada escritura (`CatalogoComercialStore`). Aun así, la protección real la dan estas reglas en el servidor.

## 7. Pruebas de reglas con el emulador

Están en `pruebas-reglas/`:
- `preparar.mjs` arma `reglas-emulador.json` a partir de las **reglas reales de producción** más el fragmento propuesto.
- `pruebas.test.mjs` contiene las pruebas.

Para correrlas se necesita Node 18 o superior y Java 11 o superior:

```
cd Referencia/CatalogoComercial/pruebas-reglas
npm install
npm test
```

Qué cubren (32 pruebas):
- **Reglas existentes sin cambios:** la raíz sigue cerrada; clientes, accesos y catálogo interno se comportan igual que antes.
- **Visitante:** lee solo el nodo público; no lee la raíz, `ca_clientes` ni `ca_accesos`.
- **Asesor y administrador inactivo:** no leen borradores, historial ni ajustes, y no escriben.
- **Administrador activo:**
  - guarda borradores, incluido uno con plazo pendiente, junto con su historial;
  - borra borradores y guarda ajustes;
  - publica los 31 productos reales en una sola escritura atómica;
  - una publicación con un producto inválido no escribe nada.
- **Historial y publicaciones:** nadie las altera ni las borra, y tampoco los nodos superiores (con y sin escrituras de varias rutas).
- **Sin publicación registrada:** no se borran productos ni `meta`, ni se modifica nada sin el registro, sin historial, con otro id o con un registro reutilizado. Retirar productos con una publicación atómica sí funciona: de 31 a 29 productos, y después a 0.
- **Nodo público:** rechaza campos privados, decimales, descuentos y fórmulas incongruentes, metadatos incorrectos y rutas no permitidas.

## 8. Catálogo real e importación

- El catálogo real viene en `Recursos/CatalogoComercialReal/` y está incluido en la app como carpeta: `catalogo_real.json`, `cotizaciones_manuales_pendientes.json`, `mapa_imagenes_web.json` y `assets/` (77 imágenes).
- **Importación:**
  - Se hace desde *Catálogo comercial → Importar catálogo real*, con vista previa: nuevos, sin cambios, con ediciones locales y errores.
  - Respeta los 31 ids del archivo; no genera ids nuevos.
  - Una reimportación no duplica. Un producto editado en la app no se sobrescribe a menos que se active «Reemplazar mis ediciones».
  - Importar no publica nada.
- **Al importar:**
  - Cada producto queda `confirmado: false` y `visible: true`, con `imagenURL` vacía.
  - En los celulares se comprueba que el financiamiento coincida con la fórmula.
  - Las 8 cotizaciones pendientes quedan con enganche y pago, y sin semanas.
- **Imágenes.** Solo se ven en la app para revisión: en la lista, en el editor (galería) y en la vista previa. No se escriben como URL. Para enlazarlas con las galerías y fichas actuales de la web se usan los ids y el mapa (`idWebActual`, `anclaFicha`).

## 9. Pasos para conectar

1. Confirmar las semanas de las 8 cotizaciones pendientes.
2. Confirmar existencias y visibilidad de los productos.
3. Autorizar la publicación de `reglas-combinadas-propuestas.json` en la consola de Firebase. Ya se revisaron las reglas actuales y se probó el archivo en el emulador.
4. Definir el alojamiento HTTPS de las imágenes, si la web lo va a leer desde aquí.
5. En `CatalogoComercialView`, cambiar `FuenteLocalCatalogo.compartida` por `FuenteFirebaseCatalogo(raiz: store.raiz)`.
6. Hacer una primera publicación y verificar que el catálogo web la lee como describe este documento.
7. Autorizar el paso a `main` para TestFlight.

## 10. Alta incremental de 14 artículos (19 dic 2026)

Paquete en `Recursos/CatalogoComercialAlta14` (`catalogo_14_articulos.json`, `fichas_y_galerias.json`, 31 imágenes) e
instrucciones originales en [`alta-14-articulos/LEEME_PARA_CODE.md`](alta-14-articulos/LEEME_PARA_CODE.md). Se importa
desde **Catálogo comercial → ⋯ → Importar… → Alta de 14 artículos**, con la misma vista previa y confirmación.

- **Incremental e idempotente:** solo agrega los ID que no existen. Repetirla no duplica nada; un ID existente con otros
  datos aparece como conflicto y se conserva salvo que el administrador elija reemplazarlo. Los 31 productos, sus ediciones,
  el historial y los registros de publicación no se tocan.
- **11 de contado** (`otr-…`): sin `financiamiento` en el nodo público ni importes en el borrador. La app los marca como
  «Solo contado».
- **3 tablets** (`tab-…`, categoría `otros`): 52 semanas con la fórmula de celulares, guardadas en `semanasManual`,
  `engancheManual` y `pagoSemanalManual` y publicadas con `calculado: false`, como admite el esquema v1. Si cambia el precio
  de contado, la app las recalcula. Redmi Pad 2 $4,999 → $400 / $234; TCL 10 Gen 4 $4,199 → $336 / $197;
  TCL 11 FE $5,199 → $416 / $244.
- **Imágenes y fichas:** solo se muestran en la app para revisar. `imagenURL` se publica vacío y la web usa sus galerías por ID.
- **Nombre publicado:** las reglas exigen `nombre = marca + " " + modelo`, y la app siempre lo genera así. En 11 artículos el
  archivo trae un nombre comercial distinto (p. ej. «Cafetera Oster BVSTDCS51B-013»); se publica «Oster BVSTDCS51B-013» y la
  vista previa de importación lo avisa.

### Incompatibilidad: los ID `tab-`
La regla de `productos/$id` exige que un producto de `otros` empiece con `otr-`. Una publicación que incluya una tablet `tab-`
sería rechazada completa. Por eso `ReglasPublicadas` (en `CatalogoComercial.swift`) retiene en borrador lo que las reglas
vigentes no aceptan, la vista previa lo explica, y el resto se publica: **31 + 11 = 42 productos**. Para llegar a 45 hay dos
caminos, ambos requieren autorización:

1. Ajustar una cláusula de las reglas para aceptar `tab-` en `otros`. La propuesta está en
   [`propuesta-tablets/`](propuesta-tablets/LEEME.md) y pasa las 37 pruebas (`npm run test:tablets`).
2. Cambiar los ID de las tablets a `otr-…`, lo que obliga a cambiar también la web, que asocia las fotos por ID.

