# Propuesta: publicar tablets con identificador `tab-` (NO publicada)

Estado: **solo propuesta**. Las reglas de producción no se han modificado.

## Por qué
El alta de 14 artículos trae tres tablets con identificadores `tab-…` en la categoría
`otros`. Las reglas vigentes exigen que un producto de `otros` empiece con `otr-`, así que
Firebase rechazaría cualquier publicación que las incluya (la publicación es atómica: fallaría
completa). Mientras tanto la app las conserva como borradores y publica el resto.

## Cambio único
En `catalogo_comercial_publico/productos/$id/.validate`, la cláusula del prefijo pasa de

    $id.beginsWith(<prefijo de la categoría>)

a

    ($id.beginsWith(<prefijo de la categoría>) || (newData.child('categoria').val() === 'otros' && $id.beginsWith('tab-')))

Nada más cambia: ni las reglas de Centro de Datos, ni el nodo de administración, ni el esquema
público v1. `reglas-combinadas-con-tablets.json` es el archivo completo resultante (se genera con
`VARIANTE_TABLETS=1 node pruebas-reglas/preparar.mjs`).

## Pruebas
`npm run test:tablets` en `pruebas-reglas/` ejecuta la suite completa (37 pruebas) contra esta
variante: todo lo anterior sigue igual, se publican los 45 productos, y `tab-` sigue rechazándose
fuera de `otros` o con `calculado: true`.

## Qué no cambia
- Ninguna regla de Centro de Datos (`ca_*`): idénticas a la copia revisada.
- Ningún `.read` ni `.write`: quién puede leer o escribir es exactamente igual. El cambio está dentro de un
  `.validate`, que solo decide qué datos son válidos.
- Las demás categorías siguen exigiendo su prefijo; `tab-` solo vale con `categoria: "otros"`; la fórmula,
  los campos permitidos, el historial y el registro obligatorio de cada publicación quedan igual.

## Cómo publicarla (cuando lo revisemos)
1. Copiar las reglas actuales de la consola y enviármelas para comprobar que no cambiaron desde la revisión.
2. Guardar ese respaldo.
3. Publicar `reglas-combinadas-con-tablets.json`.
4. En la app (2.3.0, compilación con el alta de 14): ⋯ → «Las reglas ya admiten tablets». Es un ajuste del
   dispositivo, apagado por omisión; no hace falta otra compilación. Si se activara antes de publicar las reglas,
   Firebase rechazaría la publicación completa sin escribir nada.
5. Revertir = volver a pegar el respaldo y apagar el ajuste; las tablets publicadas se retirarían en la siguiente
   publicación.
