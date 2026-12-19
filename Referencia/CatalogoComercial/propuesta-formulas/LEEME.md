# Propuesta: reglas que aceptan la fórmula escalonada en celulares

**Estado: solo propuesta. No está publicada. Requiere tu autorización expresa.**

## Por qué hace falta

Las reglas publicadas validan el financiamiento de cada celular (`calculado: true`) con la fórmula anterior:

```
pagoSemanal = round(contado × 3 / 64)      (× 0.046875)
```

Con esas reglas, un celular con el pago semanal nuevo (× 0.0591 / × 0.0545) es rechazado. Como la publicación es atómica, **un solo celular con el valor nuevo hace fallar toda la publicación** y no se escribe nada. Para evitarlo, la app lo bloquea antes y muestra un aviso, hasta que actives «Las reglas ya admiten la fórmula nueva».

Tablets y pantallas no necesitan cambio: se publican como financiamiento manual (`calculado: false`) y las reglas vigentes ya aceptan sus valores nuevos.

## Qué cambia

Cambia una sola línea de 361: el `.validate` de `catalogo_comercial_publico/productos/$id/financiamiento`. Solo se sustituye la cláusula del pago semanal de celulares.

Antes:

```
P * 3 + 32 - W * 64 >= 0 && P * 3 + 32 - W * 64 < 64
```

Después:

```
((P * 3 + 32 - W * 64 >= 0 && P * 3 + 32 - W * 64 < 64)
 || (P <= 8000 && P * 591 + 5000 - W * 10000 >= 0 && P * 591 + 5000 - W * 10000 < 10000)
 || (P > 8000 && P * 545 + 5000 - W * 10000 >= 0 && P * 545 + 5000 - W * 10000 < 10000))
```

Donde `P = newData.parent().child('precioContado').val()` y `W = newData.child('pagoSemanal').val()`.

Lo que no cambia:
- Enganche (× 0.08), 52 semanas y `calculado: true` para celulares.
- Las reglas de tablets, pantallas, motos, bicis y otros.
- Ningún `.read` ni `.write`, permisos, roles, nodos `ca_*`, historial, publicaciones ni versionado.

La fórmula anterior sigue siendo válida. Así se mantiene lo publicado hoy (v8), la compilación 512 de TestFlight puede seguir publicando y la reversión es inmediata.

## Archivos

- `reglas-combinadas-con-formula-escalonada.json`: el conjunto completo que se pegaría en la consola de Firebase (361 líneas).
- `../reglas-combinadas-propuestas.json`: las reglas vigentes. Es idéntico, byte a byte, a `../propuesta-tablets/reglas-combinadas-con-tablets.json`, que es lo que publicaste.

## Pruebas (emulador local)

```
cd Referencia/CatalogoComercial/pruebas-reglas
npm test                 # reglas vigentes: 43/43
npm run test:formulas    # propuesta:       43/43
```

La propuesta acepta:
- los 45 productos con los valores nuevos;
- los valores anteriores;
- los límites $7,999 → 473, $8,000 → 473 y $8,001 → 436.

Rechaza:
- el factor equivocado a cada lado de $8,000;
- importes desfasados ±1;
- otro enganche, 26 semanas o un celular marcado como manual.

Las reglas existentes (raíz, `ca_*`, catálogo interno, accesos) pasan las mismas pruebas que antes.

## Orden recomendado (cuando lo autorices)

1. Copiar las reglas actuales de la consola como respaldo y pegarlas en el chat, para comprobar que son idénticas a `../reglas-combinadas-propuestas.json`.
2. Publicar `reglas-combinadas-con-formula-escalonada.json`.
3. Instalar la nueva compilación y activar «Las reglas ya admiten la fórmula nueva».
4. «Actualizar fórmulas…»: revisar la lista de antes → después, guardar los borradores y revisar la vista previa.
5. Publicar.

## Reversión

- **Reglas:** volver a publicar `../reglas-combinadas-propuestas.json`. Si ya se publicaron celulares con la fórmula nueva, primero hay que publicar el catálogo con los valores anteriores (paso siguiente). Si no, cualquier publicación posterior fallaría.
- **Catálogo:** en «Actualizar fórmulas…», usar «Deshacer fórmulas no publicadas» si aún no se publicó. Si ya se publicó, `../respaldos/publico-v8-antes-de-formulas-2026.json` tiene los valores de antes.
- **App:** la compilación 512 (2.3.0) sigue en TestFlight. Con la propuesta publicada, también sigue funcionando.
