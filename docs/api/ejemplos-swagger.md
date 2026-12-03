# Ejemplos JSON para probar la API en Swagger

Base de la API: `http://localhost:8080/api/v1`
Swagger UI: `http://localhost:8080/swagger-ui.html`
OpenAPI JSON: `http://localhost:8080/v3/api-docs`

> Los `id`, correos y tokens son **ejemplos**. Antes de ejecutar una petición, usa ids reales
> obtenidos con `GET /productos`, `GET /categorias`, `GET /usuarios` o `GET /pedidos`.
> Las fechas de entrega deben ser **hoy o posteriores**.

## 1. Cómo autenticarse en Swagger

1. Ejecuta `POST /api/v1/auth/login` con el JSON de la sección 2.1.
2. Copia el valor de `token` de la respuesta.
3. Pulsa **Authorize** (arriba a la derecha).
4. Pega **solo el token**, sin la palabra `Bearer`.
5. Cierra el diálogo y prueba los endpoints protegidos.

Usuarios de prueba (se crean al arrancar el backend con la base vacía):

| Rol | Correo | Contraseña |
|---|---|---|
| `ADMIN` | `admin@canelaymiel.cl` | `Admin1234` |
| `CLIENTE` | `cliente@canelaymiel.cl` | `Cliente1234` |

---

## 2. Autenticación

### 2.1 `POST /auth/login`

```json
{
  "correo": "admin@canelaymiel.cl",
  "password": "Admin1234"
}
```

Respuesta `200`:

```json
{
  "token": "eyJhbGciOiJIUzI1NiJ9...",
  "refreshToken": "eyJhbGciOiJIUzI1NiJ9...",
  "usuario": {
    "id": 1,
    "nombre": "Administrador",
    "correo": "admin@canelaymiel.cl",
    "telefono": null,
    "direccion": null,
    "fechaNacimiento": null,
    "codigoPromocional": null,
    "correoInstitucional": false,
    "preferencias": [],
    "avatar": null,
    "premium": false,
    "activo": true,
    "rol": "ADMIN"
  }
}
```

### 2.2 `POST /auth/registro`

```json
{
  "nombre": "Ana Pérez",
  "correo": "ana@duoc.cl",
  "password": "Clave1234",
  "fechaNacimiento": "2000-05-20",
  "codigoPromocional": "FELICES50"
}
```

Respuesta `201`: mismo formato que el login (`token`, `refreshToken`, `usuario`).

### 2.3 `POST /auth/refresh`

```json
{
  "refreshToken": "eyJhbGciOiJIUzI1NiJ9..."
}
```

Respuesta `200`: mismo formato que el login.

### 2.4 `GET /auth/perfil`

Sin cuerpo. Requiere `Authorization: Bearer <token>`.

Respuesta `200`:

```json
{
  "id": 2,
  "nombre": "Cliente Demo",
  "correo": "cliente@canelaymiel.cl",
  "telefono": null,
  "direccion": null,
  "fechaNacimiento": "1990-05-20",
  "codigoPromocional": null,
  "correoInstitucional": false,
  "preferencias": [],
  "avatar": null,
  "premium": true,
  "activo": true,
  "rol": "CLIENTE"
}
```

---

## 3. Productos

### 3.1 `POST /productos` (ADMIN)

```json
{
  "codigo": "TC001",
  "nombre": "Torta Cuadrada de Chocolate",
  "descripcion": "Deliciosa torta de chocolate con capas de ganache y un toque de avellanas.",
  "precio": 45000,
  "stock": 10,
  "porciones": 20,
  "imagen": "/img/chocolate.jpg",
  "categoriaId": 1,
  "activo": true
}
```

Respuesta `201`:

```json
{
  "id": 1,
  "codigo": "TC001",
  "nombre": "Torta Cuadrada de Chocolate",
  "descripcion": "Deliciosa torta de chocolate con capas de ganache y un toque de avellanas.",
  "precio": 45000,
  "stock": 10,
  "porciones": 20,
  "imagen": "/img/chocolate.jpg",
  "activo": true,
  "categoriaId": 1,
  "categoria": "Tortas Cuadradas"
}
```

### 3.2 `PUT /productos/{id}` (ADMIN)

Mismo cuerpo que `POST /productos`. Respuesta `200` con el producto actualizado.

### 3.3 `GET /productos`

Respuesta `200`:

```json
[
  {
    "id": 1,
    "codigo": "TC001",
    "nombre": "Torta Cuadrada de Chocolate",
    "descripcion": "Deliciosa torta de chocolate con capas de ganache y un toque de avellanas.",
    "precio": 45000,
    "stock": 10,
    "porciones": 20,
    "imagen": "/img/chocolate.jpg",
    "activo": true,
    "categoriaId": 1,
    "categoria": "Tortas Cuadradas"
  }
]
```

### 3.4 `DELETE /productos/{id}` (ADMIN)

Sin cuerpo. Respuesta `204`. Si el producto tiene pedidos asociados responde `409`.

---

## 4. Categorías

### 4.1 `POST /categorias` (ADMIN)

```json
{
  "nombre": "Tortas Especiales"
}
```

Respuesta `201`:

```json
{
  "id": 8,
  "nombre": "Tortas Especiales"
}
```

### 4.2 `PUT /categorias/{id}` (ADMIN)

Mismo cuerpo que `POST /categorias`. Respuesta `200` con la categoría actualizada.

### 4.3 `GET /categorias`

Respuesta `200`:

```json
[
  {
    "id": 1,
    "nombre": "Tortas Cuadradas"
  },
  {
    "id": 2,
    "nombre": "Tortas Circulares"
  }
]
```

### 4.4 `DELETE /categorias/{id}` (ADMIN)

Sin cuerpo. Respuesta `204`. Si la categoría tiene productos asociados responde `409`.

---

## 5. Pedidos

### 5.1 `POST /pedidos` — checkout web

```json
{
  "clienteId": 2,
  "cuponCodigo": "MIEL10",
  "fechaEntrega": "2026-12-05",
  "direccion": "Av. Siempre Viva 123",
  "telefono": "912345678",
  "retiro": false,
  "detalles": [
    {
      "productoId": 1,
      "cantidad": 2,
      "mensaje": "Feliz cumpleaños"
    }
  ]
}
```

> Un `CLIENTE` solo puede usar su propio `clienteId`. Un `ADMIN` puede crear el pedido para
> cualquier cliente (por ejemplo, desde el mostrador). `cuponCodigo`, `direccion`, `telefono`
> y `mensaje` son opcionales.

### 5.2 `POST /pedidos` — mostrador (retiro en el local)

```json
{
  "clienteId": 5,
  "fechaEntrega": "2026-12-05",
  "retiro": true,
  "detalles": [
    {
      "productoId": 5,
      "cantidad": 3
    },
    {
      "productoId": 10,
      "cantidad": 2
    }
  ]
}
```

Con `retiro: true` el envío es `$0`.

### 5.3 Respuesta de `POST /pedidos` (`201`)

```json
{
  "id": 15,
  "fecha": "2026-12-01T12:00:00",
  "fechaEntrega": "2026-12-05",
  "direccion": "Av. Siempre Viva 123",
  "telefono": "912345678",
  "retiro": false,
  "cliente": "Cliente Demo",
  "correo": "cliente@canelaymiel.cl",
  "estado": "Recibido",
  "subtotal": 90000,
  "descuento": 9000,
  "envio": 8000,
  "total": 89000,
  "cuponCodigo": "MIEL10",
  "detalles": [
    {
      "productoId": 1,
      "producto": "Torta Cuadrada de Chocolate",
      "cantidad": 2,
      "precioUnitario": 45000,
      "subtotal": 90000,
      "mensaje": "Feliz cumpleaños"
    }
  ]
}
```

Cálculo del ejemplo: subtotal `2 × 45.000 = 90.000`; el cliente es Premium (10%) y además
ingresó `MIEL10` (10%), pero **solo se aplica el mayor**: `9.000`; envío `8.000`; total `89.000`.

### 5.4 `GET /pedidos`

Requiere sesión. Un `ADMIN` ve todos los pedidos; un `CLIENTE` solo los suyos.

Respuesta `200`:

```json
[
  {
    "id": 15,
    "fecha": "2026-12-01T12:00:00",
    "fechaEntrega": "2026-12-05",
    "direccion": "Av. Siempre Viva 123",
    "telefono": "912345678",
    "retiro": false,
    "cliente": "Cliente Demo",
    "correo": "cliente@canelaymiel.cl",
    "estado": "Recibido",
    "subtotal": 90000,
    "descuento": 9000,
    "envio": 8000,
    "total": 89000,
    "cuponCodigo": "MIEL10",
    "detalles": [
      {
        "productoId": 1,
        "producto": "Torta Cuadrada de Chocolate",
        "cantidad": 2,
        "precioUnitario": 45000,
        "subtotal": 90000,
        "mensaje": "Feliz cumpleaños"
      }
    ]
  }
]
```

Si responde `[]`, la sesión es válida pero no hay pedidos para ese usuario. Con un `CLIENTE`
sin pedidos es normal; para ver todos hay que entrar con el usuario `ADMIN`.

### 5.5 `PATCH /pedidos/{id}/estado` (ADMIN)

```json
{
  "estado": "En preparación"
}
```

Respuesta `200`: el pedido completo con el nuevo estado. Solo se puede avanzar al estado
siguiente del flujo: `Recibido` → `En preparación` → `Listo para despacho` → `En camino` → `Entregado`.

### 5.6 `DELETE /pedidos/{id}` (ADMIN)

Sin cuerpo. Respuesta `204`. Devuelve el stock de los productos del pedido.

---

## 6. Usuarios

### 6.1 `POST /usuarios` (ADMIN)

```json
{
  "nombre": "Cliente Nuevo",
  "correo": "nuevo@correo.cl",
  "password": "Clave1234",
  "rol": "CLIENTE",
  "premium": false,
  "activo": true
}
```

Respuesta `201`:

```json
{
  "id": 7,
  "nombre": "Cliente Nuevo",
  "correo": "nuevo@correo.cl",
  "telefono": null,
  "direccion": null,
  "fechaNacimiento": null,
  "codigoPromocional": null,
  "correoInstitucional": false,
  "preferencias": [],
  "avatar": null,
  "premium": false,
  "activo": true,
  "rol": "CLIENTE"
}
```

### 6.2 `PUT /usuarios/{id}` (ADMIN)

Mismo cuerpo que `POST /usuarios`. En la actualización `password` es opcional.

### 6.3 `GET /usuarios` (ADMIN)

Respuesta `200`: arreglo de usuarios con el formato de la respuesta anterior.

### 6.4 `PUT /usuarios/me`

```json
{
  "nombre": "Ana Pérez",
  "telefono": "912345678",
  "direccion": "Av. Siempre Viva 123",
  "preferencias": ["Tortas Cuadradas", "Productos Vegana"],
  "avatar": "/img/avatares/avatar-2.svg"
}
```

Respuesta `200` con el perfil actualizado. El avatar debe ser uno de los 6 disponibles en
`/img/avatares/`; cualquier otra ruta responde `400`.

### 6.5 `PUT /usuarios/me/password`

```json
{
  "actual": "Cliente1234",
  "nueva": "NuevaClave123"
}
```

Respuesta `204` sin cuerpo. Si `actual` no coincide responde `400`.

### 6.6 `DELETE /usuarios/{id}` (ADMIN)

Sin cuerpo. Respuesta `204`. Si el usuario tiene pedidos asociados responde `409`.

---

## 7. Cupones

### 7.1 `POST /cupones` (ADMIN)

```json
{
  "codigo": "MIEL10",
  "porcentaje": 10,
  "activo": true
}
```

Respuesta `201`:

```json
{
  "id": 1,
  "codigo": "MIEL10",
  "porcentaje": 10,
  "activo": true
}
```

### 7.2 `PUT /cupones/{id}` (ADMIN)

Mismo cuerpo que `POST /cupones`. Respuesta `200` con el cupón actualizado.

### 7.3 `GET /cupones` (ADMIN)

Respuesta `200`:

```json
[
  {
    "id": 1,
    "codigo": "MIEL10",
    "porcentaje": 10,
    "activo": true
  },
  {
    "id": 2,
    "codigo": "CANELA20",
    "porcentaje": 20,
    "activo": false
  }
]
```

### 7.4 `GET /cupones/validar/{codigo}` (público)

Sin cuerpo. Ejemplo: `GET /cupones/validar/MIEL10`.

Respuesta `200`:

```json
{
  "id": 1,
  "codigo": "MIEL10",
  "porcentaje": 10,
  "activo": true
}
```

Si el cupón no existe o está inactivo responde `400`.

### 7.5 `DELETE /cupones/{id}` (ADMIN)

Sin cuerpo. Respuesta `204`. Si el cupón tiene pedidos asociados responde `409`.

---

## 8. Errores

Todos los errores usan la misma estructura:

```json
{
  "fecha": "2026-12-01T12:00:00",
  "estado": 409,
  "mensaje": "Stock insuficiente para Torta Cuadrada de Chocolate"
}
```

Ejemplos por código:

```json
{
  "fecha": "2026-12-01T12:00:00",
  "estado": 400,
  "mensaje": "La fecha de entrega no puede ser pasada"
}
```

```json
{
  "fecha": "2026-12-01T12:00:00",
  "estado": 401,
  "mensaje": "Correo o contraseña incorrectos"
}
```

```json
{
  "fecha": "2026-12-01T12:00:00",
  "estado": 403,
  "mensaje": "No puedes ver un pedido de otro cliente"
}
```

```json
{
  "fecha": "2026-12-01T12:00:00",
  "estado": 404,
  "mensaje": "Pedido no encontrado"
}
```

```json
{
  "fecha": "2026-12-01T12:00:00",
  "estado": 409,
  "mensaje": "El siguiente estado es En preparación"
}
```

---

## 9. Flujo mínimo recomendado en Swagger

1. `POST /auth/login` con `admin@canelaymiel.cl` / `Admin1234`.
2. **Authorize** con el `token`.
3. `GET /pedidos` → debe devolver un arreglo (puede ser `[]` si la base no tiene pedidos).
4. `GET /productos` y `GET /categorias` para obtener ids reales.
5. `POST /pedidos` con ids reales y una fecha de entrega futura.
6. `PATCH /pedidos/{id}/estado` con `{"estado": "En preparación"}`.
7. `DELETE /pedidos/{id}` para probar la devolución de stock (opcional).
