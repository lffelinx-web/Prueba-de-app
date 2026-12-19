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

## Si se autoriza
1. Respaldar las reglas actuales y comprobar que no cambiaron.
2. Publicar `reglas-combinadas-con-tablets.json` desde la consola.
3. En la app, `ReglasPublicadas.prefijos` debe aceptar `tab-` en `otros` (cambio de una línea,
   con nueva compilación); hasta entonces la app no intenta publicar las tablets.
