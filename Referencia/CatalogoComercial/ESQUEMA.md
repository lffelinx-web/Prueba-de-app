# Catálogo comercial: estructura en Firebase y esquema JSON

Estado: **versión de prueba**. La app usa datos locales. La capa de Firebase está lista pero **no está conectada**. Las reglas de `reglas-propuestas.json` **no se han aplicado**.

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

### Fórmulas (solo celulares, incluido iPhone, 52 semanas)
- Enganche = precio de contado × 0.08
- Pago semanal = precio de contado × 0.046875

Los dos se redondean al peso más cercano. La app hace el cálculo con enteros para evitar errores de punto flotante. En las demás categorías, los tres datos se capturan a mano o se dejan vacíos.

Ejemplo completo: [`ejemplo-publico.json`](ejemplo-publico.json).

## 4. Cómo lo lee el catálogo web

Solo lectura, sin iniciar sesión:

- **SDK web:** `onValue(ref(db, 'catalogo_comercial_publico'), …)`.
- **REST:** `GET https://<base>.firebaseio.com/catalogo_comercial_publico.json`.

Recomendaciones:
- Revisar `meta.esquema === 1` antes de dibujar.
- Ordenar por `categoria` y luego por `orden`.
- No calcular precios en la web. Mostrar `financiamiento` y `oferta` tal como vienen.

## 5. Seguridad (propuesta en `reglas-propuestas.json`)

- **`catalogo_comercial_publico`:**
  - Cualquiera puede leerlo.
  - Solo pueden escribir quienes tengan `ca_accesos/<uid>.activo === true` y `rol === 'admin'`.
  - Cada campo se valida y se rechazan los campos desconocidos.
- **`catalogo_comercial_admin`:**
  - Solo los administradores activos pueden leerlo y escribirlo.
  - Las entradas de historial y de publicaciones no se pueden modificar una vez creadas. Además, `autorUid` debe ser el usuario que escribe.
- **El resto de la base no cambia.** En particular, la raíz **no** debe tener `".read": true`. Antes de aplicar la propuesta hay que comprobar que las reglas actuales no den lectura amplia en un nivel superior.

La app revisa `Store.esAdmin` en la interfaz y otra vez en cada escritura (`CatalogoComercialStore`). Aun así, la protección real la dan estas reglas en el servidor.

## 6. Pasos para conectar

1. Recibir el catálogo real y cargarlo como borradores. Puede ser con una importación o capturándolo en la app.
2. Revisar juntos las reglas actuales de producción. Después, agregar el fragmento propuesto y probarlo en el simulador de reglas de Firebase.
3. En `CatalogoComercialView`, cambiar `FuenteLocalCatalogo.compartida` por `FuenteFirebaseCatalogo(raiz: store.raiz)`.
4. Hacer una primera publicación y verificar que el catálogo web la lee.
5. Autorizar el paso a `main` para TestFlight.
