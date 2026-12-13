# TRONCO DICOM para iPhone y iPad

Es el mismo visor `tronco-dicom.html` del programa de escritorio, empaquetado como app nativa de iOS
con Capacitor 8. La compila una Mac en la nube de GitHub Actions, así que no hace falta tener una Mac.

## Qué agrega la app nativa al visor web

- **Abrir estudios desde otras apps.** Un `.zip` o `.dcm` recibido por WhatsApp, Mail o AirDrop, o guardado en la app Archivos, se abre en TRONCO con «Compartir → TRONCO DICOM».
- **Bloqueo con Face ID / Touch ID / código.** Se activa en ⚙ Configuración → Logo → «Seguridad en este iPhone/iPad». Al volver a la app pide desbloquear, y en el selector de apps no se ven las imágenes.
- **Imprimir con AirPrint.** Funciona para las hojas de impresión del estudio y para el código QR.
- **Guardar y compartir.** Capturas, estudios en ZIP y PDF abren el menú Compartir del iPhone: «Guardar en Archivos», «Guardar imagen», WhatsApp o Mail.
- **WhatsApp, Mail y Gmail.** Se abren en su propia app.
- **Sin conexión.** Funciona sin internet desde el primer uso, porque el visor va dentro de la app.

## Cómo se compila

Cada cambio en la rama `main` dispara la compilación. También se puede lanzar a mano en **Actions → «Compilar app iOS» → Run workflow**.

- **Sin los secretos de Apple:** compila la app sin firmar. Sirve para comprobar que todo está bien. El resultado queda en la pestaña Actions como `TRONCO-DICOM-sin-firmar.ipa`.
- **Con los secretos de Apple:** firma la app y la sube a App Store Connect. A los pocos minutos aparece en TestFlight.

## Puesta en marcha con la cuenta de Apple (una vez, todo desde Windows)

1. **Inscribirse en el Apple Developer Program** (USD 99 al año) en <https://developer.apple.com/programs/enroll/>.
   - Como empresa (por ejemplo SMI) hace falta el número D-U-N-S, y en la App Store aparece el nombre de la empresa.
   - Como persona aparece tu nombre.
   - La aprobación puede tardar de 1 a varios días.
2. **Registrar el identificador de la app.** Ir a developer.apple.com → Certificates, IDs & Profiles → Identifiers → «+» → App IDs → App.
   - Bundle ID explícito: `uy.com.smi.troncodicom`.
   - Para usar otro, crear en GitHub la variable `BUNDLE_ID`: Settings → Secrets and variables → Actions → Variables.
3. **Crear la app en App Store Connect.** Ir a <https://appstoreconnect.apple.com> → Apps → «+» → New App.
   - Plataforma: iOS. Nombre: «TRONCO DICOM» (o el nombre libre que elijas). Idioma: Español.
   - Bundle ID: el del paso 2. SKU: `tronco-dicom`.
4. **Crear la clave de la API.** Ir a App Store Connect → Users and Access → Integrations → App Store Connect API → «+».
   - Acceso: **Admin**. Hace falta para que GitHub pueda crear los certificados de firma él solo.
   - Descargar el archivo `AuthKey_XXXXXXXXXX.p8`. Se descarga **una sola vez**.
   - Anotar el **Key ID** y el **Issuer ID**, que aparecen arriba de la lista.
5. **Buscar el Team ID.** Está en developer.apple.com → Account → Membership details. Son 10 caracteres.
6. **Cargar los secretos en GitHub.** Ir al repositorio → Settings → Secrets and variables → Actions → New repository secret:

   | Secreto           | Valor                                                   |
   |-------------------|---------------------------------------------------------|
   | `ASC_KEY_ID`      | Key ID del paso 4                                       |
   | `ASC_ISSUER_ID`   | Issuer ID del paso 4                                    |
   | `ASC_PRIVATE_KEY` | Todo el texto del archivo `.p8` (abrirlo con el Bloc de notas) |
   | `APPLE_TEAM_ID`   | Team ID del paso 5                                      |

7. **Compilar y subir.** Actions → «Compilar app iOS» → Run workflow. A los 10–20 minutos la compilación aparece en App Store Connect → TestFlight.
8. **Probar en el iPhone con TestFlight.** Instalar la app «TestFlight» de la App Store. En App Store Connect → TestFlight → Internal Testing, agregarte como probador.

## Envío a la App Store

En App Store Connect, dentro de la app:

- **Capturas de pantalla.** Hacen falta de iPhone de 6,9" y de iPad de 13" si se publica para iPad. Se pueden sacar con TestFlight en el propio equipo.
- **Descripción y uso previsto.** Hay que aclarar que es un visor de imágenes DICOM y si es o no para diagnóstico primario. Apple revisa con cuidado las apps médicas. No conviene prometer en la ficha funciones de diagnóstico que no estén respaldadas.
- **Política de privacidad (URL obligatoria).** Debe decir que los estudios se procesan en el equipo, y qué se envía al servidor de links y al PACS cuando el usuario lo pide.
- **Privacidad de la app («App Privacy»).** La app no recopila datos para el desarrollador ni hace seguimiento. Si el servidor de links es tuyo, declarar lo que guarda.
- **Notas para el revisor.** Explicar cómo probarla, por ejemplo con el botón «Demo» o con un ZIP de ejemplo que se pueda descargar. Si el PACS o el servidor de links no son accesibles desde internet, aclararlo.
- **Clasificación por edad y categoría.** Categoría: Medicina.

Después: «Add for Review» → «Submit». La revisión suele tardar de 1 a 3 días.

## Actualizar el visor

1. Reemplazar `web/tronco-dicom.html` por el de la versión nueva. Es el mismo archivo que se instala con el programa en `C:\Program Files\TRONCO DICOM\`.
2. Si cambió la versión, subir `MARKETING_VERSION` en `ios/App/App.xcodeproj/project.pbxproj`.
3. Hacer commit en `main`: GitHub compila y sube la compilación nueva a TestFlight.

`scripts/preparar-web.mjs` agrega al visor la adaptación a iOS (`web/tronco-ios.js`). Si un cambio grande en el visor
la rompe, el script avisa con un error en vez de generar una app que no funciona.

## Estructura

```
web/tronco-dicom.html      visor (igual al del programa de escritorio)
web/tronco-ios.js          adaptación del visor a la app nativa
scripts/preparar-web.mjs   arma www/ para Capacitor
ios/App/App/               proyecto Xcode: AppDelegate.swift (plugin propio, bloqueo, archivos recibidos), Info.plist, íconos
.github/workflows/ios.yml  compilación en la Mac de GitHub, firma y subida a App Store Connect
```
