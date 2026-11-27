# API de Fresas del Oriente

Backend Express/PostgreSQL adaptado al script de base de datos proporcionado. No crea ni migra tablas: usa `public.usuarios`, `productos`, `lotes`, `ventas`, `detalle_venta`, `v_lotes` y `v_stock_producto`, entre otras tablas y vistas definidas por ese script.

## Requisitos y configuración

- Node.js 20 o superior.
- PostgreSQL con el script de base de datos ya ejecutado.
- En `backend`, instala dependencias con `npm install`.
- Copia `backend/.env.example` a `backend/.env` y configura `DATABASE_URL` y `JWT_SECRET`. En desarrollo, `PGSSL=auto` desactiva SSL; en producción lo activa automáticamente.
- Inicia en desarrollo con `npm run dev` o en producción con `npm start`.
- Comprueba `GET /api/health`.

El script no inserta usuarios. Por compatibilidad solicitada, `POST /api/usuarios` guarda `contrasenia` en texto plano y el login compara ese mismo valor. Esto contradice el comentario de bcrypt del script SQL y no es seguro para producción; migra a hashes antes de desplegar con datos reales.

## Despliegue en Render

Configura el directorio raíz del servicio como `backend`, el comando de compilación como `npm install` y el comando de inicio como `npm start`. Render asigna `PORT`; el servidor escucha en `process.env.PORT` y usa `3000` como respaldo local.

Carga estas variables en Render (no subas `.env`):

- `NODE_ENV=production`
- `DATABASE_URL`: URL interna de tu servicio PostgreSQL de Render, o la URL de conexión que corresponda a tu proveedor.
- `JWT_SECRET`: secreto aleatorio de al menos 32 caracteres. Puedes generarlo con `node -e "console.log(require('crypto').randomBytes(48).toString('base64url'))"`.
- `JWT_EXPIRES_IN=12h` (opcional).
- `AUTH_BYPASS_LOCAL=false`.
- `PGSSL=auto`: en producción activa TLS y valida el certificado; en desarrollo local lo desactiva. Si tu base privada no acepta SSL, configura `PGSSL=false`. `PGSSL=require` habilita TLS sin validar el certificado; usa ese modo solo si el proveedor requiere TLS con una CA no confiable. `PGSSL=verify-full` exige validación del certificado en cualquier entorno.
- `CORS_ORIGIN`: origen exacto del frontend web, por ejemplo `https://tu-frontend.example.com`; acepta varios orígenes separados por comas. Para una app móvil nativa, CORS no suele aplicar.

El proceso se detiene al iniciar si falta `DATABASE_URL` o `JWT_SECRET`, si el secreto JWT de producción tiene menos de 32 caracteres, o si `AUTH_BYPASS_LOCAL=true` en producción. La autenticación JWT sigue siendo obligatoria allí. `backend/.gitignore` excluye `.env` y `node_modules`; `.env.example` contiene solo valores de muestra.

## Rutas

Salvo login y health, las rutas requieren `Authorization: Bearer <JWT>`.

Para pruebas **solo en desarrollo local**, puedes omitir temporalmente el token configurando `NODE_ENV=development` y `AUTH_BYPASS_LOCAL=true`. El middleware acepta ese bypass únicamente cuando la conexión llega desde loopback (`127.0.0.1` o `::1`) y asigna un usuario de prueba con ID `1`. En producción o desde otra dirección, JWT sigue siendo obligatorio; no actives este modo para una API expuesta.

- `POST /api/auth/login` con `{"correo":"admin@fresas.co","contrasenia":"..."}`. También acepta `email`/`password`.
- `GET /api/productos`; `POST /api/productos`; `PUT /api/productos/:id`; `DELETE /api/productos/:id`.
- `GET /api/lotes?id_producto=1`; `PATCH /api/lotes/:id/cantidad` con `{"cantidad_disponible":12.5}`.
- `GET /api/ventas`; `POST /api/ventas`; `POST /api/ventas/:id/anular` con `{"motivo_anulacion":"..."}`.
- `GET /api/dashboard`.
- `GET /api/usuarios?estado=true&q=...`; `GET /api/usuarios/:id`; `POST /api/usuarios`; `PUT /api/usuarios/:id`; `PATCH /api/usuarios/:id/estado`.
- `GET /api/roles`; `GET /api/roles/permisos-disponibles`; `GET /api/roles/:id`; `POST /api/roles`; `PUT /api/roles/:id`; `PATCH /api/roles/:id/estado`.
- `GET /api/clientes?estado=true&q=...`; `GET /api/clientes/:numero_documento`; `POST /api/clientes`; `PUT /api/clientes/:numero_documento`; `PATCH /api/clientes/:numero_documento/estado`.
- `GET /api/produccion?estado=En%20proceso`; `GET /api/produccion/:id`; `POST /api/produccion`; `POST /api/produccion/:id/finalizar`; `POST /api/produccion/:id/anular`.
- `GET /api/compras?estado=true`; `GET /api/compras/:id`; `POST /api/compras`; `POST /api/compras/:id/anular`.
- `GET /api/categorias?estado=true|false`; `GET /api/categorias/:id`; `POST /api/categorias`; `PUT /api/categorias/:id`; `PATCH /api/categorias/:id/estado`.

Usuarios aceptan `id_rol`, `nombre`, `apellido`, `correo`, `telefono` y `contrasenia`. Las contraseñas se excluyen de todas las respuestas.

Roles aceptan `nombre_rol` y una lista `permisos` de pares `{"id_permiso":1,"id_privilegio":1}`. Las asociaciones se validan contra `permisos_privilegios` y se reemplazan en la misma transacción al editar.

Clientes usan `numero_documento`, `tipo_documento` (`CC`, `CE`, `NIT` o `PAS`), `nombre_cliente`, `telefono`, `correo`, `direccion` e `id_municipio`.

Para iniciar una producción envía `id_lote_origen`, `cantidad_a_procesar` y opcionalmente `observaciones`. El lote de origen debe estar activo, no vencido, ser de producto Fresca y tener `es_transformable=true`; su stock se descuenta transaccionalmente. Para finalizar envía `productos_obtenidos`, una lista de objetos con `id_producto`, `cantidad_obtenida` (bolsas), `id_ubicacion` y `fecha_vencimiento` (`YYYY-MM-DD`). Se crean los detalles y lotes de salida, y se calcula `merma` a partir del peso de las bolsas. `POST /api/produccion/:id/anular` solo admite procesos aún en curso y repone el lote de origen; las producciones finalizadas no se anulan para evitar reponer materia prima de producto que pudo venderse.

Para registrar una compra envía `id_proveedor`, opcionalmente `iva`, `descuento` y `observaciones`, y `items`. Cada línea requiere `id_producto`, `cantidad` (kg), `precio_unitario`, `id_ubicacion`, `fecha_vencimiento` y `tipo_empaque` (`Bulto`, `Caja` o `Bolsa`); `es_transformable` es opcional y por defecto `false`. Según el esquema, compras solo ingresan producto Fresca en kg; cada línea crea su `detalle_compra` y un lote con número generado. El total se calcula en el servidor y la compra, sus líneas y lotes se guardan en una transacción. Se puede anular solo si ningún lote de esa compra ha sido consumido o ajustado; los lotes se desactivan y se guarda el motivo opcional en `observaciones`.

Los IDs son enteros, como en el esquema. Un producto acepta `id_categoria`, `tipo_producto`, `presentacion`, `unidad_medida`, `peso_unidad_kg`, `precio_compra`, `precio_venta_detal`, `precio_venta_mayorista` y `stock_minimo`. `Fresca` debe llevar `unidad_medida: "kg"` y `peso_unidad_kg: null`; `Congelada` debe llevar `unidad_medida: "bolsa"` y `peso_unidad_kg > 0`.

Para registrar una venta se envían `numero_documento`, `tipo_venta` (`Detal` o `Mayorista`), `iva`, `descuento_total` y `items`, donde cada ítem tiene `id_producto`, `cantidad` y opcionalmente `id_lote`. El precio se toma del catálogo según el tipo de venta, no del cliente. Si no se indica lote, el stock se asigna por vencimiento más próximo. La venta, sus detalles y los descuentos de inventario se confirman en una sola transacción. La anulación repone lo registrado en `detalle_venta` y guarda el motivo en otra transacción.

Los lotes no tienen un endpoint de creación, porque el esquema obliga a que provengan de una compra o una producción. El endpoint de ajuste solo modifica la cantidad de un lote ya existente. El dashboard agrega el stock vendible desde la vista existente y alerta por lotes activos con stock que vencen hoy o dentro de los próximos dos días.

Los errores siguen el formato `{"error":{"code":"...","message":"..."}}`. Ejecuta `npm test` desde `backend` para las pruebas automatizadas.
