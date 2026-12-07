# Distribución de productos para tiendas: inventario, pedidos y entregas

Aplicación móvil (Flutter) de gestión de inventario, pedidos y distribución de productos para tiendas. Sirve para **cualquier tipo de producto** (helados, bebidas, snacks, abarrotes). Caso de ejemplo: distribuidor de helados.

> **Estado:** en desarrollo. Proyecto académico de la Carrera de Computación, sexto semestre, ESPAM MFL.

## Repositorios del proyecto

| Parte | Repositorio | Descripción |
| --- | --- | --- |
| **Backend** | (pega aquí el enlace) | API REST en Node.js + Express y base de datos MySQL |
| **Frontend** | (pega aquí el enlace) | Aplicación móvil en Flutter (Dart) |
| **AdminWeb** | (pega aquí el enlace) | Panel web de administración |

## ¿Qué problema resuelve?

Los distribuidores que abastecen tiendas suelen llevar pedidos, entregas y cobros en cuadernos, WhatsApp o Excel. Eso causa errores en los pedidos, stock sin control, productos vencidos sin detectar y cobros olvidados. Esta aplicación centraliza esa información.

## Funcionalidades

- Inicio de sesión con roles: **administrador** y **repartidor**.
- Productos e inventario: categorías y unidades configurables, entradas de mercadería, alertas de stock bajo y de caducidad (opcional por categoría).
- Tiendas clientes con ruta y límite de crédito.
- Pedidos con validación automática de stock y de crédito. Estados: pendiente, despachado, entregado.
- Rutas de reparto, entrega y nota de entrega en PDF.
- Cobros: contado, crédito y abonos, con saldo pendiente por tienda.
- Reportes de ventas, stock y cuentas por cobrar.

## Flujo principal

`Login → Pedido → Validación de stock y crédito → Despacho → Ruta del repartidor → Entrega → Cobro → Reportes`

## Arquitectura

`App Flutter → API REST (Node.js + Express) → MySQL`

Las aplicaciones cliente nunca acceden directo a la base de datos: todo pasa por el backend.

## Tecnologías

| Uso | Tecnología |
| --- | --- |
| App móvil | Flutter (Dart) |
| Backend | Node.js + Express (patrón MVC) |
| Seguridad | bcrypt y JWT |
| Base de datos | MySQL |
| Herramientas | Git y GitHub, Postman, Figma, draw.io, VS Code |

## Cómo ejecutarlo (backend)

Requisitos: Node.js y MySQL instalados.

```bash
git clone <enlace-del-repositorio-backend>
cd <carpeta-del-repositorio>
npm install
```

Crea un archivo `.env` en la raíz con tus valores (**nunca lo subas a GitHub**):

```
PORT=3000
DB_HOST=localhost
DB_USER=tu_usuario
DB_PASSWORD=tu_contraseña
DB_NAME=nombre_de_la_base
JWT_SECRET=una_clave_larga_y_secreta
ANTHROPIC_API_KEY=tu_clave_de_la_api_de_ia
```

Luego inicia el servidor con `npm start` (o el comando definido en el `package.json`).

## Cómo ejecutarlo (app móvil)

Requisitos: Flutter instalado y un emulador de Android o un teléfono real.

```bash
git clone <enlace-del-repositorio-frontend>
cd <carpeta-del-repositorio>
flutter pub get
flutter run
```

### Configuración de la API

La dirección del backend se define con `--dart-define=API_URL=...` (en `lib/config/config_api.dart`). Si no se indica:

| Plataforma | URL por defecto |
| --- | --- |
| Web y Windows | `http://localhost:3000/api` |
| Emulador de Android | `http://10.0.2.2:3000/api` (el emulador ve así el `localhost` del PC) |

La URL **siempre termina en `/api`**: sin ella el login responde 404 y la app muestra "Ocurrió un error inesperado".

En desarrollo (debug y profile) Android permite `http://`; en release se exigirá HTTPS.

### Preparar Android (una sola vez)

1. Instale Android Studio (`winget install Google.AndroidStudio`) y, en su primer arranque, elija *Standard* (instala el SDK en `%LOCALAPPDATA%\Android\Sdk`). Android Studio trae su propio Java; no hace falta cambiar el Java del sistema.
2. En Android Studio, *More Actions → SDK Manager → SDK Tools*, marque *Show Package Details* e instale **Android SDK Command-line Tools (latest)** y **NDK (Side by side) 28.2.13676358**. La herramienta nueva de Google ya no descarga el NDK sola y sin él la compilación falla.
3. `flutter doctor --android-licenses` y luego `flutter doctor`: "Android toolchain" debe salir en verde.

La primera compilación tarda unos 10 a 15 minutos (Gradle descarga sus dependencias y las plataformas 35/36 y CMake); las siguientes, alrededor de un minuto.

### Probar en un teléfono real por USB (recomendado)

1. En el teléfono: *Ajustes → Acerca del teléfono*, toque 7 veces "Número de compilación"; luego, en *Opciones de desarrollador*, active **Depuración USB** (en Honor/Huawei también "Permitir depuración ADB solo en modo de carga").
2. Conéctelo por USB en modo "Transferir archivos" y acepte el aviso "¿Permitir depuración USB?" marcando "Permitir siempre desde esta computadora". `flutter devices` debe listarlo.
3. Con el backend en marcha, lleve el puerto 3000 del teléfono al PC por el cable (no hace falta tocar el firewall ni estar en la misma red):

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" reverse tcp:3000 tcp:3000
flutter run -d <id-del-telefono> --dart-define=API_URL=http://localhost:3000/api
```

Repita el `adb reverse` cada vez que desconecte el cable. En la terminal de `flutter run`, `r` recarga los cambios y `q` cierra la app.

Alternativa por Wi-Fi: `--dart-define=API_URL=http://<IP-LAN-del-PC>:3000/api`, con el backend en `HOST=0.0.0.0` y el puerto 3000 permitido en el firewall de Windows.

Emulador: cree un dispositivo en *Device Manager* de Android Studio y use `flutter run -d emulator-5554` (la URL por defecto `http://10.0.2.2:3000/api` ya apunta al PC). Necesita unos 2 a 3 GB de RAM libres.

### Probar en el navegador (Chrome o Edge)

1. Inicie el backend (`npm run dev` en `App_DistriGo_Backen`). Su `.env` debe incluir el origen de la app web: `CORS_ORIGENES=http://localhost:5173,http://localhost:5175` (reinicie el backend si lo cambia).
2. En esta carpeta: `flutter run -d chrome --web-port 5175` (o `-d edge`). El puerto 5175 es fijo para que coincida con CORS.
3. Para ver el tamaño de un teléfono, abra las herramientas de desarrollo (F12) y active la vista de dispositivo (por ejemplo 390x844).

Flutter web sirve solo para desarrollo y pruebas; el producto objetivo es Android. En web, `flutter_secure_storage` usa WebCrypto y `localStorage`.

### Windows de escritorio

`flutter run -d windows` exige activar el Modo de desarrollador de Windows (los plugins necesitan enlaces simbólicos). Hasta entonces use Chrome o Edge.

### Pruebas

```bash
flutter analyze
flutter test --exclude-tags integracion          # unitarias y de widgets
flutter test --tags integracion --concurrency=1  # contra el backend real (debe estar en marcha); un archivo a la vez
```

Las pruebas de integración leen las credenciales `TEST_REPARTIDOR_*` y `TEST_ADMIN_*` del `.env` del backend (o de las variables `E2E_*`) y no las imprimen. Si el backend no responde, se marcan como omitidas.

`test/integracion/entregas_backend_test.dart` (Módulo 5) prueba el flujo completo contra el backend real: crea por la API, con nombres `E2E Flutter <marca>`, una unidad, una categoría, un producto con stock, una ruta, una tienda, la asignación de hoy al repartidor de prueba y un pedido despachado; el repartidor lo ve (I06), abre su nota, confirma la entrega y el administrador lo ve entregado (TP-05); además comprueba el 403 en `/asignaciones` (I07). **I10 (Módulo 6):** crea en la misma tienda un pedido **al contado** de 1 unidad, lo despacha y lo confirma con el `RutaControlador` de la app enviando el cobro por el total; comprueba que queda entregado con **un pago de tipo contado por ese monto** (lo ve el administrador, cobrado por el repartidor), que "Cobrado hoy" del backend sube exactamente el total y que el cobro no trae saldo, límite ni crédito de la tienda. La limpieza borra también ese pago. Al terminar, aunque algo falle, ejecuta `node scripts/limpiar-datos-e2e.js` del backend, que borra en una transacción todo lo que empieza por "E2E " (no toca usuarios), y comprueba que el pedido y la ruta ya no existen. Requiere Node en el PATH y el backend en `../App_DistriGo_Backen`.

| Archivo | Qué prueba |
| --- | --- |
| `test/models/entrega_test.dart` | U19: lectura de la ruta y la nota |
| `test/services/entregas_servicio_test.dart` | U20: rutas, métodos, Bearer y errores |
| `test/services/formato_test.dart` | U21: fechas en hora de Ecuador, dinero y cantidades |
| `test/services/mensajes_test.dart` | U22: textos de `ENTREGA_*` y 403 |
| `test/services/ruta_controlador_test.dart` | U23: estados, una sola petición, confirmación y sesión vencida |
| `test/screens/mi_ruta_pantalla_test.dart` | W12-W14: lista, vacío, error con Reintentar, deslizar para actualizar |
| `test/screens/entrega_detalle_pantalla_test.dart` | W15-W19: nota, confirmar, 404/409/sin red, 401, letra grande |
| `test/models/cobro_entrega_test.dart` | U24: lectura del cobro, de los pagos y de "Cobrado hoy"; sin `cobro`, sin error |
| `test/services/cobro_servicio_test.dart` | U25: cuerpo de `confirmar` con y sin `cobro` |
| `test/services/monto_test.dart` | U26: `parsearMonto`, `validarMonto` y `validarComprobante` |
| `test/services/mensajes_cobro_test.dart` | U27: `ABONO_EXCEDE_SALDO`, 400 del cobro y "Entrega confirmada y cobro de $X registrado." |
| `test/services/ruta_cobro_test.dart` | U28: el controlador envía el cobro, un 409 no recarga ni cierra, doble toque = 1 petición, "Cobrado hoy" del backend |
| `test/services/formato_monto_test.dart` | U29: el monto no admite letras ni signos; un separador y 2 decimales |
| `test/screens/cobro_entrega_pantalla_test.dart` | W20-W25 y W27: sección Cobro, "Recibí $X", abono, comprobante, 409, letra grande |
| `test/screens/mi_ruta_cobro_test.dart`, `cobrado_hoy_test.dart` | W26: "Cobrado hoy" y chips Contado/Crédito; 360x640 sin desbordes |
| `test/services/foto_comprobante_test.dart` | U30-U32 (plan R2): tipo de la foto por sus primeros bytes y 5 MB; pedir URL, subir sin token (`SUBIDA_FALLIDA`) y `cobro.archivo`; el controlador sube antes de confirmar y no confirma si la subida falla |
| `test/screens/foto_comprobante_pantalla_test.dart` | W28-W30 (plan R2): "Adjuntar foto (opcional)" solo con Transferencia, Cámara o Galería, miniatura y Quitar; "Subiendo comprobante…"; error de subida sin confirmar y reintento; servidor sin almacenamiento; letra al 200 % |
| `test/services/avisos_controlador_test.dart` | U33-U43 (plan Firebase): registrar el token tras el login y con sesión guardada (una vez por sesión), token renovado, permiso negado y sin token, PUT fallido sin afectar la sesión, nada en web/Windows, DELETE antes del logout y logout aunque el DELETE falle o tarde, avisos con la app abierta y tocados |
| `test/screens/avisos_pantalla_test.dart` | W31-W33 (plan Firebase): aviso con la app abierta -> SnackBar y recarga; tocar el aviso con otra pantalla encima vuelve a Mi ruta y recarga; permiso negado sin errores |
| `test/integracion/entregas_backend_test.dart` | I06, I07, TP-05, I08 (contrato del cobro sin saldo), I09 (403 en pagos y cuentas), I10 (contado con cobro), I11 (plan R2: transferencia con foto, con R2 simulado y un segundo backend en el puerto 3122) e I12 (plan Firebase: PUT/DELETE `/repartidor/dispositivo`, 400 y 403) contra el backend real |

### Alcance actual

**Módulo 1:** inicio de sesión del repartidor (la app rechaza cuentas de administrador), cierre de sesión y cierre automático por inactividad (el límite lo entrega el backend, 30 minutos por defecto). La contraseña nunca se guarda; el token se guarda con `flutter_secure_storage`.

**Módulo 5 (despachos y entregas):**

1. En el panel web, el administrador asigna una ruta a un repartidor para un día y despacha el pedido (se descuenta el stock).
2. **Mi ruta de hoy** (RF-36): el repartidor ve sus entregas de hoy y las atrasadas, tal como las envía el backend (no filtra ni reordena). Arriba, la fecha del negocio, las rutas del día y "X de Y entregadas" con barra. Cada tarjeta muestra tienda, dirección, número de pedido, total y etiquetas con texto e icono: *Despachado*, *Entregado* y *Atrasada · del dd/mm/aaaa*. Se actualiza deslizando hacia abajo y al volver a la app; si falla, muestra el motivo y "Reintentar" (sin repetir peticiones).
3. **Detalle de la entrega** (RF-38): nota de entrega NE completa con tienda, contacto, teléfono (se copia con un toque largo), dirección, líneas con cantidad y subtotal, total y forma de pago. No muestra saldo ni crédito de la tienda.
4. **Confirmar entrega** (RF-37): diálogo de confirmación con observación opcional (hasta 255 caracteres, con contador). No se puede enviar dos veces. Al confirmar vuelve a Mi ruta con "Entrega confirmada." y la lista actualizada; en el panel el pedido pasa a *Entregado* con quién lo entregó.
5. Si la entrega ya no se puede confirmar, no aparece el botón y se explica por qué ("Esta entrega ya estaba confirmada.", "Esta entrega es para otro día.", "Esta entrega ya no está asignada a usted."). Sin conexión, el error aparece sin perder lo escrito; con la sesión vencida, la app vuelve al login con el aviso.

"Hoy" lo decide el backend en la zona del negocio (`America/Guayaquil`) y las horas se muestran en hora de Ecuador, no en la del teléfono. El cobro de las entregas se agregó en el Módulo 6 (abajo).

**Pruebas manuales del Módulo 5:** M16 el administrador despacha y el repartidor lo ve; M17 confirmar en la app y ver *Entregado* en el panel (TP-05); M18 otro repartidor no la ve; M19 modo avión al confirmar; M20 rotar la pantalla; M21 la lista carga en menos de 3 s; M22 en un teléfono real.

**Módulo 6 (cobro al entregar, RF-44, RF-39 y RF-40):** el repartidor registra el cobro de **ese pedido** al confirmar la entrega. La fecha del pago y quién cobró los pone el servidor.

1. **Mi ruta de hoy:** bajo "X de Y entregadas" aparece **"Cobrado hoy: $X"**, que es lo que el backend dice que ese repartidor cobró hoy (`resumen.cobrado_hoy`); la app no lo suma. Cada tarjeta muestra el chip **Contado** o **Crédito** junto al total.
2. **Detalle de la entrega**, sección **Cobro**:
   - Al contado y por entregar: "Cobrar al contado: **$X**". El botón dice **"Confirmar entrega y cobro"**.
   - A crédito y por entregar: "Pedido a crédito. Puede registrar un abono (opcional)." El botón dice "Confirmar entrega".
   - Entregado: "Cobrado: $X", la lista de pagos (número, método y monto) y, a crédito, "Pendiente de este pedido: $Y".
3. **Confirmar al contado:** el diálogo dice "Se registrará el cobro de $X al contado." Hay que marcar **"Recibí $X"** (sin marcarla, Confirmar queda deshabilitado) y elegir el método: **Efectivo** o **Transferencia**. Con transferencia se pide el **N.º de comprobante** (de 3 a 60 caracteres: letras, números, espacio y `- _ / . #`). La app envía siempre el cobro por el total exacto: el backend lo exige siempre y, sin él, responde 400 "Indique el cobro de este pedido al contado: $X.".
4. **Confirmar a crédito:** el abono es opcional. Con **"Registrar abono ahora"** aparecen el monto ("Hasta $X (pendiente de este pedido)") y el método. El campo de monto solo admite números y un separador (coma o punto), con 2 decimales como máximo: "1a2,5x05" queda "12,50" y un texto con letras no cambia el campo. Un monto en 0 o mayor que lo pendiente se avisa en el campo, sin enviar nada.
5. **Errores:** si el servidor responde 409 `ABONO_EXCEDE_SALDO` ("El monto supera lo pendiente de este pedido.") o falla la red, el diálogo sigue abierto con el mensaje y con lo escrito; no se puede enviar dos veces. Al confirmar bien, vuelve a Mi ruta con "Entrega confirmada y cobro de $X registrado." (o "Entrega confirmada." si es a crédito sin abono), y la lista se recarga con el estado y "Cobrado hoy" nuevos.
6. En el panel web el pedido aparece *Entregado* y el pago en **Cobros → Pagos** (tipo *Contado* o *Abono*, cobrado por el repartidor). Un pago al contado de una entrega no se puede anular.

**Foto del comprobante (plan R2):** con **Transferencia**, debajo del N.º de comprobante aparece **"Adjuntar foto (opcional)"**:
- Ofrece **Cámara** (la app de cámara del teléfono) o **Galería** (en Android 13 o más, el selector de fotos del sistema, sin permiso de almacenamiento). La foto se reduce a 1600 px de ancho y calidad 80, y se acepta solo si sus primeros bytes son de un JPG o PNG y pesa hasta 5 MB. El PDF se adjunta solo desde el panel.
- Se ve una miniatura con el tamaño y **Quitar**. Cambiar a Efectivo (o apagar el abono) quita la foto.
- Al tocar **Confirmar**, el botón dice **"Subiendo comprobante…"**: la app pide al backend una URL firmada de 5 minutos, sube la foto directo al almacenamiento (Cloudflare R2, sin el token de la sesión) y después confirma con la llave en `cobro.archivo`. El backend revisa el contenido real antes de guardar el pago.
- Si la subida falla (sin señal, URL vencida o almacenamiento caído), **la entrega no se confirma**: el error sale junto a la foto, que se conserva para reintentar o quitar. Si el servidor no tiene el almacenamiento configurado, rechazó la foto o ya estaba usada, la foto se quita y se puede confirmar sin ella.
- La foto es opcional: el número de comprobante sigue siendo lo obligatorio. El administrador la ve con **"Ver comprobante"** en el panel.
- **Almacenamiento:** el backend usa Cloudflare R2 o, en desarrollo, **SeaweedFS** en la PC (`http://127.0.0.1:8333`; vea "Almacenamiento local sin Cloudflare" en el README del backend). Con el teléfono por USB y SeaweedFS agregue también `adb reverse tcp:8333 tcp:8333`, porque la foto se sube directo a esa dirección. Sin almacenamiento, la app avisa y se confirma sin foto.
- **Prueba manual en el teléfono (M29):** con el backend apuntado al almacenamiento (SeaweedFS o R2), confirme un pedido por transferencia con una foto tomada con la **Cámara** y otro con una de la **Galería**; en el panel, "Ver comprobante" debe abrir cada foto. Repita en modo avión: debe salir el error de subida y la entrega seguir pendiente.

**Avisos push (plan Firebase, solo Android):** el teléfono avisa cuando el administrador despacha un pedido al repartidor o le asigna, cambia o quita una ruta (de hoy en adelante). El aviso trae número de pedido, tienda, ruta y fecha, **nunca montos**.
- Al entrar (login o sesión guardada), en Android 13 o más la app pide **una sola vez** el permiso "Notificaciones". Si lo niega, todo funciona igual, sin avisos (se puede activar después en Ajustes del teléfono).
- La app registra el token del teléfono en el backend (`PUT /repartidor/dispositivo`) y lo vuelve a registrar si Firebase lo renueva. Al **cerrar sesión** lo borra (`DELETE`) antes del logout; si no hay red, sale igual (la sesión cerrada ya no recibe avisos).
- **Con la app abierta**, el aviso aparece como un mensaje abajo ("Nuevo pedido para hoy: PED-000123 · Tienda · Ruta") y la lista se recarga. **Con la app cerrada o en segundo plano**, aparece en la barra de notificaciones; al tocarlo se abre Mi ruta de hoy, recargada (si la sesión venció, pide iniciar sesión).
- Los avisos del mismo día se agrupan: si despachan varios pedidos seguidos, se ve el último.
- **Requisitos:** un teléfono con **Google Play** y el archivo `android/app/google-services.json` del proyecto de Firebase (no se sube al repositorio, está en `.gitignore`). Sin ese archivo la app compila y funciona igual, sin avisos. En el navegador (5175) y en Windows no hay avisos. El backend debe tener `FIREBASE_CREDENCIALES` (vea "Notificaciones push" en el README del backend).
- **APK para el teléfono por USB** (con `adb reverse tcp:3000 tcp:3000`): compile con la dirección del backend; sin `API_URL` la app busca el emulador (`10.0.2.2`) y dice que no puede conectarse con el servidor:
  ```
  flutter build apk --debug --dart-define=API_URL=http://127.0.0.1:3000/api
  adb install -r build/app/outputs/flutter-apk/app-debug.apk
  ```
- **Prueba manual en el teléfono (M30, hecha el 07/12/2026 en un Honor con Android 15):** (A) app abierta en Mi ruta + despacho para hoy → mensaje abajo y la lista se recarga; (B) app en segundo plano + otro despacho → notificación arriba que abre Mi ruta; (C) app cerrada + despacho para mañana → "Nuevo pedido para el dd/mm" que abre la app; (D) cerrar sesión + despacho → no llega nada (el teléfono queda dado de baja en el backend). En algunos Honor, si con la app cerrada no llegan, permita en Ajustes → Batería que DistriGO se inicie automáticamente.

**Privacidad del saldo (D4):** la app **nunca** muestra ni recibe el saldo, el límite ni el crédito disponible de la tienda; solo el total y lo cobrado o pendiente **de este pedido** (por eso el texto dice siempre "de este pedido"). Lo comprueban I08 (ninguna clave de saldo, límite o crédito en la respuesta) y las pruebas de pantalla.

**Cómo probar el cobro:**
1. En el panel, en **Rutas del día**, asigne a su repartidor una ruta para **hoy**; cree en una tienda de esa ruta un pedido **al contado** y otro **a crédito** y despáchelos para hoy.
2. En la app (teléfono por USB con `adb reverse`, o Chrome en el puerto 5175), entre con ese repartidor. Debe ver los dos pedidos con sus chips.
3. **Contado:** abra el pedido, toque "Confirmar entrega y cobro", marque "Recibí $X", elija el método (con Transferencia escriba el comprobante) y confirme. En el panel, **Cobros → Pagos** muestra el pago *Contado* por el total y la sección Cobro del pedido dice "Cobrado al contado el … por …".
4. **Crédito:** confirme con "Registrar abono ahora" y un monto menor que el total. En el panel, el saldo de la tienda baja en ese monto (**Cobros → Cuentas por cobrar**) y el administrador puede abonar el resto.
5. "Cobrado hoy" en Mi ruta sube con cada cobro.

**Compatibilidad:** una versión vieja de la app (sin `cobro`) ya **no** puede confirmar pedidos al contado (recibe el 400 anterior; la transición que lo permitía se retiró en F8); los pedidos a crédito siguen funcionando. Instale esta versión en los teléfonos antes de usar el cobro.

**Pruebas manuales del Módulo 6:** M23 (CA-07 de punta a punta) el repartidor confirma un pedido a crédito con abono, el panel muestra el saldo reducido y el administrador abona el resto; M24 confirmar al contado y que el panel muestre "Cobrado al contado"; M25 modo avión al confirmar: se conserva el monto y no se duplican pagos; M26 teclado decimal con coma en un teléfono real; M27 rotar la pantalla con el diálogo abierto; M28 la lista y el detalle cargan en menos de 3 s.

## Documentación

- `DERCAS_Sistema_Distribucion.docx`: especificaciones, requerimientos funcionales y criterios de aceptación (metodología DERCAS).
- `AGENTES.md`: contexto y reglas para los asistentes de IA que ayuden en el desarrollo.

## Autor

**Anthony Jossue Soledispa Soledispa**
Facilitador: Ing. Alfonso Tomas Loor
Carrera de Computación, sexto semestre, ESPAM MFL, Calceta, Ecuador.
