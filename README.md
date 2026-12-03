# Gastos en Pareja

App Android (Flutter + Firebase) para llevar el control de gastos en pareja
cuando cada uno tiene un sueldo distinto. Los dos cargan datos desde su celular
y ven todo sincronizado en tiempo real.

| Resumen | Movimientos | Nuevo gasto | Planificación | Ajustes | Modo oscuro |
|---|---|---|---|---|---|
| ![](docs/capturas/1-resumen.png) | ![](docs/capturas/2-movimientos.png) | ![](docs/capturas/5-nuevo-gasto.png) | ![](docs/capturas/3-planificacion.png) | ![](docs/capturas/4-ajustes.png) | ![](docs/capturas/6-resumen-oscuro.png) |

## Qué hace

- **Hogar compartido**: uno crea el hogar y la pareja se une con un código de invitación.
  Una misma cuenta puede estar en **varios hogares** y cambiar entre ellos desde Ajustes.
- **Gastos compartidos o personales**. Los personales no afectan el saldo entre ustedes.
- **Reparto elegido en cada gasto**: 50/50, según ingresos del mes (ej. 60/40),
  todo de uno, o un porcentaje personalizado.
- **Fondo común** (opcional, se activa en Ajustes): una bolsa de plata para los gastos
  de la casa. Cualquiera de los dos pone plata (queda registrado quién) y cada gasto dice
  de dónde sale: **del fondo** (descuenta del fondo, no genera deudas, se ve quién hizo la
  compra), **compartido** (lo pagó uno y se reparte) o **personal**. Lo que sobra pasa al
  mes siguiente; si se gasta de más, el fondo queda en rojo. Los gastos del fondo cuentan
  para los presupuestos.
- **"Me hago cargo yo"**: un gasto que pagó la pareja (por ejemplo, con su tarjeta en
  cuotas) puede quedar a cargo de uno; cada cuota suma a lo que le debe.
- **Saldo "quién le debe a quién"**, separado por moneda, y registro de pagos para saldar.
- **Pagos confirmados por los dos**: al tocar "Saldar" el pago queda pendiente hasta que
  la otra persona lo confirma desde su celular (o lo rechaza). Mientras tanto no cuenta
  para el saldo. Las reglas de Firestore no dejan que uno se confirme su propio pago.
- **Borrar gastos de la pareja con su permiso**: un gasto que pagó la otra persona no se
  borra directo; se le pide y ella lo acepta o lo deja. Las reglas de Firestore solo
  dejan borrar un gasto a quien lo pagó. Si la pareja modifica un gasto, llega un aviso.
- **Registro de gastos borrados**: todo gasto compartido o personal visible que se borra
  queda registrado (qué era, quién lo pagó, quién lo borró, cuándo y quién lo pidió), y
  la otra persona recibe un aviso. Nadie puede editar ni borrar el registro, y las reglas
  de Firestore no dejan borrar un gasto visible sin registrarlo. Desde el registro se
  puede restaurar un gasto. Los personales privados no entran. Un gasto compartido
  tampoco se puede pasar a personal (se borra y se carga de nuevo).
- **Avisos push**: llegan al instante aunque la app esté cerrada (pagos para confirmar,
  confirmados o rechazados, gastos nuevos o modificados, pedidos de borrado, gastos
  borrados, plata del fondo y pedidos de borrar datos). Los manda un servidor chico de
  Firebase (`functions/`, Cloud Functions + Cloud Messaging; requiere el plan Blaze, con
  este uso cuesta USD 0). Con la app abierta, la app muestra el mismo aviso y Android no
  lo duplica. Los de presupuestos los calcula la app. Se pueden apagar en Ajustes.
- **Ingresos** de cada uno por mes y una **tabla del mes** con ingresos, gastos y cuánto
  **le queda** a cada uno, más el total de los dos y el % del ingreso que se gastó.
- **Gastos fijos mensuales** (alquiler, servicios, suscripciones) que se repiten solos.
  El monto se puede **ajustar para un mes puntual** (la luz que varía) o marcar
  que ese mes no se paga, sin tocar los demás meses.
- **Compras en cuotas**: el total se reparte en los meses que corresponden.
  El saldo solo cuenta las cuotas ya vencidas.
- **Monedas configurables por hogar**: una principal y las adicionales que usen
  (ARS, USD, EUR, BRL, UYU, CLP, MXN).
- **Montos con formato mientras se escriben** (`200000` → `200.000`) y centavos opcionales.
- **Presupuesto por categoría** con aviso al 80% y al pasarse.
- **Privacidad configurable por persona**: cada uno elige si su pareja ve todos sus
  gastos personales, ninguno, o si lo decide en cada gasto. Se aplica en el
  servidor (reglas de Firestore), no solo en la app.
- **Movimientos filtrables**: por quién pagó, compartidos o personales, y agrupados
  por día, por persona o por categoría, con el subtotal de cada grupo.
- **Detalle por categoría**: en el Resumen, tocar una categoría muestra sus gastos del mes.
- **Evolución mes a mes** del gasto compartido (últimos 6 meses).
- **Categorías propias** del hogar, además de las que trae la app.
- **Cotización del dólar** configurable (oficial BCRA, oficial bancos, blue, MEP, tarjeta
  o un valor manual) para ver en pesos los gastos en dólares. Usa las APIs públicas y
  gratuitas del BCRA y de dolarapi.com.
- **Metas de ahorro en común** con aportes de cada uno y cuánto falta juntar por mes.
- **Estilos**: 4 estilos listos (Clásico, Libreta, Rosa y malva, Mosaico) o una mezcla a
  gusto de colores, letra y diseño del Resumen, en claro, oscuro o como el celular. Cada uno
  elige el suyo. Las tipografías van incluidas en la app (licencia OFL, ver
  `assets/fonts/LICENCIAS.md`).
- **Cambiar de mes deslizando** hacia los costados en Resumen y Movimientos.
- **Borrar datos y empezar de cero**: uno lo pide y el otro lo tiene que aceptar
  (si el hogar tiene una sola persona, es inmediato).

## Probarla sin configurar nada (modo demo)

Si Firebase no está configurado, la app arranca sola en **modo demo** con datos de
ejemplo en memoria. Con el botón "Ver como Juan" se ve la app desde el otro celular.

```bash
flutter run                      # en un emulador o celular Android conectado
flutter run -d chrome            # en el navegador
```

## Configurar Firebase (para usarla de verdad)

1. Crear un proyecto en <https://console.firebase.google.com>.
2. En el proyecto, activar:
   - **Authentication › Sign-in method › Correo electrónico/contraseña**.
   - **Firestore Database** (modo producción).
3. Instalar las herramientas y vincular la app:
   ```bash
   npm install -g firebase-tools
   dart pub global activate flutterfire_cli
   firebase login
   flutterfire configure            # elegir el proyecto y la plataforma Android
   ```
   Esto reemplaza `lib/firebase_options.dart` y agrega `android/app/google-services.json`.
4. Publicar las reglas de seguridad (hay que repetirlo **cada vez que cambia
   `firestore.rules`**; también se puede pegar el archivo en la consola de
   Firebase › Firestore › Reglas):
   ```bash
   firebase use --add               # elegir el proyecto
   firebase deploy --only firestore:rules
   ```
5. Generar el APK e instalarlo en los dos celulares:
   ```bash
   flutter build apk --release
   # queda en build/app/outputs/flutter-apk/app-release.apk
   ```

## Avisos push (servidor)

1. Pasar el proyecto de Firebase al plan **Blaze** (pide tarjeta; con dos personas el uso
   entra en la capa gratuita). Conviene crear una alerta de presupuesto de USD 1 en
   Google Cloud › Facturación › Presupuestos y alertas.
2. Firebase › Configuración del proyecto › Cuentas de servicio › **Generar nueva clave
   privada**. A esa cuenta (`firebase-adminsdk-…`) darle el rol **Propietario** en Google
   Cloud › IAM, para que pueda instalar las funciones.
3. Guardar el contenido del JSON como secreto de GitHub **`FIREBASE_SERVICE_ACCOUNT`**.
4. GitHub › Actions › **Instalar en Firebase** › Run workflow. Desde ahí, cada cambio en
   `functions/` o en `firestore.rules` se instala solo (también las reglas).

## Estructura del código

```
lib/
  models/models.dart          Modelo de datos (gastos, ingresos, cuotas, recurrentes…)
  logic/finance.dart          Cálculos: cuotas, saldos, reparto, resumen, presupuestos
  logic/money.dart            Formato y lectura de montos ($ 1.234,56)
  logic/plan.dart             Planes y permisos (base para monetizar más adelante)
  theme.dart                  Tema Material 3 y paletas
  widgets/common.dart         Componentes compartidos
  data/repository.dart        Interfaz de acceso a datos
  data/firestore_repository.dart   Implementación con Firebase
  data/memory_repository.dart      Implementación en memoria (demo y tests)
  app_state.dart              Estado del hogar en vivo para las pantallas
  screens/                    Pantallas
firestore.rules               Reglas de seguridad (acceso por hogar y privacidad)
test/                         Tests de la lógica y de la app en modo demo
```

Los montos se guardan en centavos (enteros) para evitar errores de redondeo.

```bash
flutter analyze && flutter test
```

## Preparado para monetizar (a futuro)

Hoy todo es gratis, pero la base ya está:

- Cada hogar tiene un campo `plan` (`free` / `premium`). Las reglas de Firestore
  **no dejan que la app lo cambie**: solo lo puede escribir un servidor.
- `lib/logic/plan.dart` concentra qué habilita cada plan (`Entitlements`): cantidad
  de hogares, monedas extra, presupuestos, etc. Las pantallas consultan ahí.
- Para cobrar faltaría: publicar en Google Play, integrar compras (Google Play
  Billing o RevenueCat) y una Cloud Function que valide la compra y escriba `plan`.

## Ideas para próximas versiones

- Recordatorio unos días antes de que venza un gasto fijo.
- Exportar a Excel o PDF el resumen del mes.
- Adjuntar foto del ticket.
- Buscador de movimientos por texto.
- Widget en la pantalla de inicio con el saldo entre ustedes.
- Colores tomados del fondo de pantalla del celular (Material You).
- Elegir otro nombre en vez de "hogar" (por ejemplo, "grupo").
- Versión iPhone (el código ya es compatible; falta configurar Firebase para iOS).
