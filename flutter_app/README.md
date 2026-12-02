# Fresas del Oriente · aplicación móvil

Aplicación Flutter Material 3 para Fresas del Oriente – Comercializadora,
Plaza Minorista José María Villa · Sector 11 · Módulos 315 y 366. Sigue los
tokens visuales, tema claro/oscuro y tipografías Outfit/Inter especificados.
Consume la API REST del backend y guarda la sesión JWT y perfil mediante
almacenamiento seguro. Usa datos de demostración en memoria solo si el servidor
no responde; esas operaciones no se sincronizan después. Requiere `http` y
`flutter_secure_storage`.

## Ejecutar

Desde esta carpeta:

```shell
flutter pub get
flutter run -d chrome --web-port 56362
```

La URL predeterminada es `https://backend-2qp8.onrender.com/api` en todas las
plataformas. El cliente agrega automáticamente `/api` si `API_BASE_URL` se
configura solo con el origen. Para usar un backend local:

```shell
flutter run --dart-define=API_BASE_URL=http://localhost:3000/api
```

En un emulador Android usa `http://10.0.2.2:3000`; en un dispositivo físico,
configura un host alcanzable. Las peticiones esperan hasta 75 segundos para
permitir que Render despierte su instancia gratuita. Las fuentes Outfit e Inter
se empaquetan localmente con sus licencias OFL.

## Acceso y configuración de la API

El login usa `POST /api/auth/login`. La pantalla también permite registro
público como Vendedor y recuperación de contraseña con código por correo; para
habilitarla, configura las variables SMTP descritas en el README raíz. El
backend crea la tabla auxiliar de recuperación al iniciar.

Los perfiles demo se aceptan como respaldo solo cuando la API no responde.
Los errores HTTP como credenciales inválidas no activan el modo demo.

## Alcance implementado

- Login JWT contra `POST /api/auth/login`. Registro y recuperación se conectan
  con `/api/auth/register` y `/api/auth/password/*`; el perfil usa
  `/api/auth/me`. La sesión se guarda de forma segura y se revalida al abrir
  la app. Las cuentas demo locales se aceptan
  únicamente cuando la API no responde; los errores HTTP (por ejemplo, 401) no
  activan el modo mock.
- Al abrir, muestra un splash animado y transiciona al login mientras restaura
  la sesión en segundo plano. La recuperación envía y valida el código real por
  correo; configura SMTP en Render según las variables del README raíz.
- Los datos operativos autenticados se cargan desde `/api/dashboard`,
  `/api/productos`, `/api/lotes`, `/api/clientes`, `/api/ventas`,
  `/api/produccion`. No se consultan compras ni ubicaciones; la ubicación de
  salida de producción se hereda del lote de origen.
- La navegación autenticada contiene exactamente Home, Producción, Ventas y
  Perfil, sin menú lateral. La barra superior incluye notificaciones, cambio
  rápido de tema y cierre de sesión; el tema también se cambia en Perfil.
- El Dashboard ofrece cuatro KPIs, comparación por periodo y solo las
  existencias de Fresa Fresca y Fresa Congelada,
  alertas de vencimiento a 2 días y últimas ventas. Los ingresos mensuales se
  calculan desde el historial de ventas, sin consumir el módulo de compras.
- POS para fresa fresca y congelada, clientes, precio detal/mayorista y
  grilla de productos en dos columnas con ilustraciones locales de fresa y
  presentación en bandeja, y asignación de inventario FEFO.
- Historial de ventas con búsqueda, filtro por estado y detalle de comprobante
  desde `GET /api/ventas`. La creación inicia con tipo de venta, IVA y
  descuento; cada detalle permite seleccionar producto, lote específico o
  asignación automática FEFO, y cantidad. La unidad y el precio provienen del
  catálogo: el API no permite sobrescribir el precio unitario. El borrador
  admite ajustes/eliminación de ítems antes de finalizar. El botón
  `Finalizar venta` registra cabecera, detalles y descuento de stock en una
  transacción; el backend genera el número y la fecha. Las ventas confirmadas
  son inmutables y se corrigen anulándolas con un motivo mediante
  `POST /api/ventas/:id/anular`, que también repone el inventario.
- Cobro en efectivo, transferencia/Nequi y datáfono; la venta se registra
  transaccionalmente en `POST /api/ventas`, calcula IVA, descuento y cambio,
  y valida stock en el servidor. La API recibe `iva` como valor en COP, pero
  actualmente no almacena el método de pago ni la referencia.
- Producción: búsqueda y filtro de órdenes, registro/edición con lote fresco,
  categoría, fecha, kilos, merma estimada y observaciones. Se pueden registrar
  varios detalles de salida por orden; sus lotes quedan inactivos hasta
  finalizar. La API calcula la merma real y la fecha de finalización. La
  anulación de una orden en proceso repone el lote. Se usan `/api/produccion`,
  `/api/produccion/:id/detalles`, `/api/produccion/:id/finalizar`,
  `/api/produccion/:id/anular`.
- Historial y comprobante compartible mediante copia de texto; no incluye
  controles de impresora o Bluetooth.

Al no responder el backend, los datos quedan en memoria y las operaciones demo
no se sincronizan posteriormente. La capa API usa `Authorization: Bearer`,
timeout de 75 segundos y errores tipados.
