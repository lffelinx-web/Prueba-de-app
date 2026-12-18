# Publicar las reglas del catálogo comercial (paso manual)

El entorno de desarrollo no tiene credenciales de administrador de Firebase. Por seguridad, la publicación de reglas la haces tú desde la consola. Son 5 pasos, sin tocar las reglas existentes.

## 1. Respaldar las reglas actuales

1. Abre la consola de Firebase, elige el proyecto **basededatos-29c60** y entra a **Realtime Database → Reglas**.
2. Selecciona todo el texto del editor y cópialo.
3. Guárdalo en un archivo con fecha, por ejemplo `reglas-respaldo-AAAA-MM-DD.json`, en tu equipo o en tu nube. Este es tu respaldo.
   - La consola también guarda un historial de versiones de las reglas. Puedes volver a una versión anterior desde ahí.

## 2. Verificar que no cambiaron

Las reglas actuales deben ser idénticas a `reglas-produccion-actuales.json`, la versión que revisamos el 18 dic 2026.

- **Forma recomendada:** pega en el chat con Code el texto que copiaste. Code lo compara campo por campo con `reglas-produccion-actuales.json` y te dice si son iguales.
- **Si hay cualquier diferencia, no continúes.** Hay que volver a armar el archivo combinado a partir de las reglas nuevas.

## 3. Publicar

1. En el mismo editor de **Reglas**, borra todo el contenido.
2. Pega el contenido completo de `reglas-combinadas-propuestas.json`.
   - Son tus reglas actuales sin ningún cambio más dos secciones nuevas: `catalogo_comercial_publico` y `catalogo_comercial_admin`.
3. Opcional: prueba antes en el **Simulador de reglas** de la consola, con tipo **lectura**, ubicación `/catalogo_comercial_publico` y sin autenticación. El resultado esperado es *permitido*. Con la ubicación `/` el resultado esperado es *denegado*.
4. Pulsa **Publicar**.

## 4. Comprobar

- Abre en el navegador, sin iniciar sesión:
  `https://basededatos-29c60-default-rtdb.firebaseio.com/catalogo_comercial_publico.json`
  - Antes de la primera publicación debe responder `null`.
  - Después de publicar debe responder `{ meta, productos }`.
- Abre `https://basededatos-29c60-default-rtdb.firebaseio.com/.json`. Debe responder `Permission denied`.
- Abre `https://basededatos-29c60-default-rtdb.firebaseio.com/catalogo_comercial_admin.json`. Debe responder `Permission denied`.
- Abre Centro de datos, tanto la app como la web, y comprueba que clientes, pagos y mensajes funcionen igual que antes.

## 5. Si algo sale mal

- En **Reglas**, pega el respaldo del paso 1, o elige la versión anterior en el historial, y pulsa **Publicar**.
- Quitar las dos secciones nuevas no afecta a Centro de datos. Solo deja de funcionar el catálogo comercial.
