# Centro de datos

**App de iPhone para llevar la cartera de créditos de un negocio: clientes, pagos de la semana, atrasos y recordatorios por WhatsApp.**

Centro de datos ayuda a un negocio que vende a crédito a saber, cada día, quién tiene que pagar, quién va atrasado y a quién hay que escribirle. Es la versión nativa para iPhone de una web app que el negocio ya usaba, y trabaja sobre la misma base de datos, así que el equipo puede usar las dos al mismo tiempo sin perder información.

**Para quién:** negocios que dan crédito o cobran en pagos semanales y hoy llevan el control en hojas de cálculo, libretas o mensajes sueltos.

**Qué hace:**

- Muestra en la pantalla de inicio los pagos de hoy, los atrasos, las liquidaciones de la semana y los clientes en seguimiento.
- Guarda la ficha completa de cada cliente con búsqueda y filtros, y avisa si alguien intenta sacar un segundo crédito.
- Prepara recordatorios de pago y mensajes masivos de WhatsApp con plantillas, y deja en pausa a quien ya recibió uno hace poco.
- Controla quién entra y qué puede hacer: usuarios con rol de administrador o asesor, PIN, Face ID y bloqueo por inactividad.
- Registra cada cambio en una bitácora de auditoría y exporta la información a Excel o CSV.

<!--
## Capturas

Agrega aquí 3 o 4 capturas o un GIF corto con datos de prueba (nunca con clientes reales): la pantalla de inicio, la ficha de un cliente, la lista de pagos y un recordatorio de WhatsApp.
Por ejemplo, guarda las imágenes en docs/capturas/ y quita este comentario:

| Inicio | Ficha de cliente | Pagos | Recordatorio |
| --- | --- | --- | --- |
| ![Inicio](docs/capturas/inicio.png) | ![Ficha](docs/capturas/ficha.png) | ![Pagos](docs/capturas/pagos.png) | ![Recordatorio](docs/capturas/recordatorio.png) |
-->

## Tecnologías

- **Swift y SwiftUI**, iOS 17 o posterior.
- **Firebase Authentication** y **Firebase Realtime Database**, compartidas con la web app.
- **WhatsApp** con enlaces que abren cada mensaje ya escrito, listo para enviar.
- **Face ID / Touch ID** (LocalAuthentication) para desbloquear la app.
- **XcodeGen**, **GitHub Actions** y **fastlane** para compilar, probar y subir a TestFlight sin una Mac propia.

## Cómo probarla

- **Necesitas** un iPhone con iOS 17 o posterior y un usuario dado de alta en el proyecto de Firebase.
- **Sin Mac:** cada push compila la app en GitHub Actions. Descarga el IPA sin firmar desde la pestaña *Actions* o instala la versión de TestFlight (ver [Compilación](#compilación)).
- **Con Mac y Xcode:**

  ```bash
  brew install xcodegen
  xcodegen generate
  ```

  Abre `CentroDeDatos.xcodeproj`, elige tu equipo de firma y ejecuta con `⌘R`. Firebase se descarga solo con Swift Package Manager.

---

## Fases

1. **Núcleo (esta versión):** inicio de sesión con los mismos usuarios, permisos por rol (admin/asesor), PIN de bloqueo y bloqueo por inactividad; Inicio con pagos de hoy, PR aprobadas, liquidaciones de la semana, seguimiento y pagos atrasados; Base de datos con las 6 categorías, búsqueda, filtros, ficha completa, altas y ediciones (incluida la detección de doble financiamiento, renovaciones, referencias y PR adjuntas), pagos, estatus, macropesos, seguimiento y notificaciones.
2. **Herramientas:** ver pagos, recordatorios y mensajes masivos por WhatsApp con plantillas y días de bloqueo.
3. **Administración:** catálogos, usuarios, asesores, auditoría, exportación a Excel/CSV.

## Compatibilidad con la web

- Los registros se guardan como JSON sin perder campos que la app no conozca.
- Cada guardado escribe solo los campos que cambiaron y sube la revisión `_rev` de cada cliente, igual que la web, para que las reglas de Firebase rechacen ediciones simultáneas en conflicto.
- Cada guardado deja su entrada en `ca_auditoria`.
- El mantenimiento automático (créditos finalizados, PR que pasan a prospecto, PR adjuntas expiradas) lo ejecuta la sesión del administrador, como en la web.
- A diferencia de la web, editar un cliente conserva todos sus demás datos (doble financiamiento, pagos marcados como no pagados, envíos, etc.).

`Referencia/Centro-de-datos.html` es la web app original, que sirve como referencia funcional.

## Firebase

Para que la app quede registrada como app iOS en el proyecto `basededatos-29c60`, añade `App/Resources/GoogleService-Info.plist` (Firebase console → Configuración del proyecto → Agregar app iOS con el ID `com.lfaz.centrodedatos`). Mientras no exista, la app usa la configuración del proyecto web.

## Compilación

El proyecto se genera con XcodeGen y se compila en GitHub Actions sobre macOS, sin necesidad de una Mac propia. Firebase se descarga con Swift Package Manager.

- **Cualquier rama:** ejecuta las pruebas unitarias en el simulador y genera un IPA sin firmar, que se descarga como artefacto desde la pestaña *Actions*.
- **`main`:** además firma la app con fastlane `match` (certificado guardado en la rama `certificados`) y la sube a TestFlight. Necesita estos secrets del repositorio: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` y `APPLE_TEAM_ID`.
