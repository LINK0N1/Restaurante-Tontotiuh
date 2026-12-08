# Diccionario de datos — Restaurante Tontotiuh

Diseño de la base `RestauranteTontotiuh` (SQL Server) para el sistema con cuatro tipos de usuario: **administrador**, **gerente**, **mesero** y **cliente**.

- 20 tablas agrupadas en 5 esquemas de SQL Server.
- Cada usuario recibe permisos (GRANT) por esquema o por procedimiento.
- Los reportes del gerente son vistas; solo el corte de caja se guarda.

> Corresponde a los scripts de la carpeta `sql/` (01 a 06).

## Contenido

1. [Esquemas](#1-esquemas)
2. [Diagrama entidad-relación](#2-diagrama-entidad-relación)
3. [Diccionario de datos](#3-diccionario-de-datos)
4. [Relaciones](#4-relaciones)
5. [Roles y permisos](#5-roles-y-permisos)
6. [Vistas y reportes](#6-vistas-y-reportes)
7. [Decisiones de diseño](#7-decisiones-de-diseño)
8. [Decisiones tomadas](#8-decisiones-tomadas)

---

## 1. Esquemas

| Esquema | Sistema (pizarrón) | Tablas | Quién escribe |
|---|---|---|---|
| `seguridad` | Usuarios creados en SQL Server | `usuario`, `bitacora_admin` | Administrador |
| `personal` | BD Restaurant | `gerente`, `zona`, `mesero`, `asistencia`, `historial_sueldo` | Gerente |
| `menu` | BD Restaurant | `menu`, `platillo`, `historial_precio` | Gerente |
| `reservaciones` | Sistema de reservaciones | `cliente`, `mesa`, `reservacion` | Cliente (sus reservas) |
| `pedidos` | Proyecto pedidos / cuenta | `orden`, `detalle_orden`, `cuenta`, `pago`, `forma_pago`, `comprobante`, `corte_caja` | Mesero y cliente (vía procedimientos); gerente hace el corte |

“BD Restaurant” se divide en `personal` y `menu`, y se agrega `seguridad` para el administrador.

---

## 2. Diagrama entidad-relación

GitHub y GitLab dibujan este bloque automáticamente. Los nombres van sin el prefijo de esquema; el esquema de cada tabla está en la sección 3.

```mermaid
erDiagram
    %% ---------- seguridad ----------
    usuario {
        int id_usuario PK
        varchar login_sql UK
        varchar rol "admin | gerente | mesero | cliente"
        int id_gerente FK "NULL"
        int id_mesero FK "NULL"
        int id_cliente FK "NULL"
        bit activo
        datetime creado
    }
    bitacora_admin {
        int id_bitacora PK
        varchar accion "CREAR_USUARIO | RESPALDO | RESTAURACION | ..."
        varchar detalle
        varchar ejecutado_por
        datetime fecha
    }

    %% ---------- personal ----------
    gerente {
        int id_gerente PK
        varchar nombre
        varchar apellido
        varchar sucursal
        decimal sueldo
    }
    zona {
        int id_zona PK
        varchar nombre UK "1, 2, 3, 4, Terraza"
    }
    mesero {
        int id_mesero PK
        varchar nombre
        varchar apellido
        int id_zona FK
        decimal sueldo
        bit activo
    }
    asistencia {
        int id_asistencia PK
        int id_mesero FK
        date fecha
        varchar tipo "asistio | falta | permiso | retardo"
        varchar motivo
        varchar estado_permiso "pendiente | aprobado | rechazado"
        int id_gerente FK "quien aprobo"
    }
    historial_sueldo {
        int id_hist_sueldo PK
        int id_mesero FK
        decimal sueldo_anterior
        decimal sueldo_nuevo
        datetime fecha
        int id_gerente FK
    }

    %% ---------- menu ----------
    menu {
        int id_menu PK
        varchar nombre
        varchar estado "borrador | aprobado | rechazado"
        date vigente_desde
        int id_gerente FK "quien aprobo"
    }
    platillo {
        int id_platillo PK
        int id_menu FK
        varchar categoria
        varchar nombre
        varchar descripcion
        decimal precio
        bit activo
    }
    historial_precio {
        int id_hist_precio PK
        int id_platillo FK
        decimal precio_anterior
        decimal precio_nuevo
        datetime fecha
        int id_gerente FK
    }

    %% ---------- reservaciones ----------
    cliente {
        int id_cliente PK
        varchar nombre
        varchar apellido
        varchar telefono
        varchar email UK
        varchar rfc
        varchar razon_social
        varchar regimen_fiscal
        char cp_fiscal
    }
    mesa {
        int id_mesa PK
        int numero_mesa UK
        int id_zona FK
        int capacidad
    }
    reservacion {
        int id_reservacion PK
        int id_cliente FK
        int id_mesa FK
        datetime fecha_hora
        int num_personas
        varchar estado "pendiente | confirmada | cancelada | cumplida"
        datetime creada
    }

    %% ---------- pedidos ----------
    orden {
        int id_orden PK
        int id_mesa FK
        int id_mesero FK
        int id_cliente FK "NULL"
        int num_personas
        varchar origen "mesero | cliente"
        varchar estado "abierta | pagada | cancelada"
        datetime fecha
    }
    detalle_orden {
        int id_orden PK, FK
        int id_platillo PK, FK
        int cantidad
        decimal precio_unitario "precio al momento de ordenar"
    }
    cuenta {
        int id_cuenta PK
        int id_orden FK, UK
        decimal subtotal
        int descuento_pct "0 a 10"
        decimal monto_descuento
        int propina_pct "0 a 25"
        decimal monto_propina
        decimal total
        datetime fecha
        int id_corte FK "NULL hasta el corte"
    }
    pago {
        int id_pago PK
        int id_cuenta FK
        int id_forma_pago FK
        decimal monto
        decimal recibido "efectivo"
        char ultimos4 "tarjeta"
        datetime fecha
    }
    forma_pago {
        int id_forma_pago PK
        varchar descripcion "Efectivo | Tarjeta"
    }
    comprobante {
        int id_comprobante PK
        int id_cuenta FK
        varchar tipo "recibo | factura"
        varchar folio UK
        varchar rfc
        varchar razon_social
        varchar uso_cfdi
        datetime fecha
    }
    corte_caja {
        int id_corte PK
        date fecha UK
        int id_gerente FK
        decimal total_efectivo
        decimal total_tarjeta
        decimal total_propinas
        int num_ordenes
        datetime cerrado_en
    }

    %% ---------- relaciones ----------
    gerente  |o--o| usuario : "tiene login"
    mesero   |o--o| usuario : "tiene login"
    cliente  |o--o| usuario : "tiene login"

    zona     ||--o{ mesero : "asigna"
    zona     ||--o{ mesa : "contiene"
    mesero   ||--o{ asistencia : "registra"
    gerente  |o--o{ asistencia : "aprueba"
    mesero   ||--o{ historial_sueldo : "cambia"
    gerente  ||--o{ historial_sueldo : "autoriza"

    gerente  |o--o{ menu : "aprueba"
    menu     ||--o{ platillo : "incluye"
    platillo ||--o{ historial_precio : "cambia"
    gerente  ||--o{ historial_precio : "autoriza"

    cliente  ||--o{ reservacion : "hace"
    mesa     ||--o{ reservacion : "se reserva"

    mesa     ||--o{ orden : "recibe"
    mesero   ||--o{ orden : "atiende"
    cliente  |o--o{ orden : "pide"
    orden    ||--o{ detalle_orden : "contiene"
    platillo ||--o{ detalle_orden : "aparece en"
    orden    ||--o| cuenta : "se cobra en"
    cuenta   ||--|{ pago : "se paga con"
    forma_pago ||--o{ pago : "tipo"
    cuenta   ||--o{ comprobante : "genera"
    corte_caja |o--o{ cuenta : "cierra"
    gerente  ||--o{ corte_caja : "realiza"
```

---

## 3. Diccionario de datos

Convenciones: **PK** llave primaria · **FK** llave foránea · **UQ** único · `NULL` = opcional. Todas las PK de un solo campo son `INT IDENTITY(1,1)`.

### 3.1 `seguridad`

**`seguridad.usuario`**: liga cada login de SQL Server con la persona que lo usa.

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_usuario | INT | PK | |
| login_sql | VARCHAR(50) | UQ | Mismo nombre del LOGIN y del USER en SQL Server |
| rol | VARCHAR(10) | | `admin`, `gerente`, `mesero`, `cliente` |
| id_gerente | INT | FK → `personal.gerente` | NULL |
| id_mesero | INT | FK → `personal.mesero` | NULL |
| id_cliente | INT | FK → `reservaciones.cliente` | NULL |
| activo | BIT | | |
| creado | DATETIME | | DEFAULT GETDATE() |

Según el `rol`, se llena la FK de su persona (`admin` no tiene ninguna).

**`seguridad.bitacora_admin`**: registro de lo que hace el administrador.

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_bitacora | INT | PK | |
| accion | VARCHAR(20) | | `CREAR_USUARIO`, `HABILITAR`, `DESHABILITAR`, `CONTRASEÑA`, `RESPALDO`, `RESTAURACION` |
| detalle | VARCHAR(500) | | |
| ejecutado_por | VARCHAR(50) | | Login del administrador (lo llena la app) |
| fecha | DATETIME | | DEFAULT GETDATE() |

### 3.2 `personal`

**`personal.gerente`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_gerente | INT | PK | |
| nombre | VARCHAR(50) | | |
| apellido | VARCHAR(50) | | |
| sucursal | VARCHAR(50) | | |
| sueldo | DECIMAL(10,2) | | CHECK ≥ 0 |

**`personal.zona`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_zona | INT | PK | |
| nombre | VARCHAR(30) | UQ | `1`, `2`, `3`, `4`, `Terraza` |

**`personal.mesero`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_mesero | INT | PK | |
| nombre | VARCHAR(50) | | |
| apellido | VARCHAR(50) | | |
| id_zona | INT | FK → `personal.zona` | El gerente la reasigna |
| sueldo | DECIMAL(10,2) | | CHECK ≥ 0; cada cambio va a `historial_sueldo` |
| activo | BIT | | DEFAULT 1 |

**`personal.asistencia`**: un registro por mesero por día.

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_asistencia | INT | PK | |
| id_mesero | INT | FK → `personal.mesero` | UQ (`id_mesero`, `fecha`) |
| fecha | DATE | | |
| tipo | VARCHAR(10) | | `asistio`, `falta`, `permiso`, `retardo` |
| motivo | VARCHAR(200) | | NULL |
| estado_permiso | VARCHAR(10) | | `pendiente`, `aprobado`, `rechazado`; solo si `tipo = 'permiso'` |
| id_gerente | INT | FK → `personal.gerente` | Quién aprobó o rechazó; NULL |

**`personal.historial_sueldo`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_hist_sueldo | INT | PK | |
| id_mesero | INT | FK → `personal.mesero` | |
| sueldo_anterior | DECIMAL(10,2) | | |
| sueldo_nuevo | DECIMAL(10,2) | | |
| fecha | DATETIME | | DEFAULT GETDATE() |
| id_gerente | INT | FK → `personal.gerente` | Quién lo cambió |

### 3.3 `menu`

**`menu.menu`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_menu | INT | PK | |
| nombre | VARCHAR(50) | | |
| estado | VARCHAR(10) | | `borrador`, `aprobado`, `rechazado` |
| vigente_desde | DATE | | NULL hasta aprobarse |
| id_gerente | INT | FK → `personal.gerente` | Quién aprobó o rechazó; NULL |

**`menu.platillo`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_platillo | INT | PK | |
| id_menu | INT | FK → `menu.menu` | |
| categoria | VARCHAR(50) | | |
| nombre | VARCHAR(100) | | |
| descripcion | VARCHAR(MAX) | | NULL |
| precio | DECIMAL(10,2) | | CHECK > 0; cada cambio va a `historial_precio` |
| activo | BIT | | DEFAULT 1 |

**`menu.historial_precio`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_hist_precio | INT | PK | |
| id_platillo | INT | FK → `menu.platillo` | |
| precio_anterior | DECIMAL(10,2) | | |
| precio_nuevo | DECIMAL(10,2) | | |
| fecha | DATETIME | | DEFAULT GETDATE() |
| id_gerente | INT | FK → `personal.gerente` | Quién lo cambió |

### 3.4 `reservaciones`

**`reservaciones.cliente`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_cliente | INT | PK | |
| nombre | VARCHAR(50) | | |
| apellido | VARCHAR(50) | | |
| telefono | VARCHAR(15) | | |
| email | VARCHAR(100) | UQ | |
| rfc | VARCHAR(13) | | NULL; solo para factura |
| razon_social | VARCHAR(150) | | NULL |
| regimen_fiscal | VARCHAR(3) | | NULL |
| cp_fiscal | CHAR(5) | | NULL |

**`reservaciones.mesa`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_mesa | INT | PK | |
| numero_mesa | INT | UQ | |
| id_zona | INT | FK → `personal.zona` | |
| capacidad | INT | | CHECK > 0 |

El estado (libre / reservada / ocupada) **no se guarda**: lo calcula `vw_estado_mesas`.

**`reservaciones.reservacion`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_reservacion | INT | PK | |
| id_cliente | INT | FK → `reservaciones.cliente` | |
| id_mesa | INT | FK → `reservaciones.mesa` | |
| fecha_hora | DATETIME | | |
| num_personas | INT | | Personas esperadas; ≤ capacidad de la mesa |
| estado | VARCHAR(10) | | `pendiente`, `confirmada`, `cancelada`, `cumplida` |
| creada | DATETIME | | DEFAULT GETDATE() |

### 3.5 `pedidos`

**`pedidos.orden`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_orden | INT | PK | |
| id_mesa | INT | FK → `reservaciones.mesa` | |
| id_mesero | INT | FK → `personal.mesero` | Quién atendió (se guarda aunque luego cambie la zona) |
| id_cliente | INT | FK → `reservaciones.cliente` | NULL si el cliente no se identificó |
| num_personas | INT | | Personas que llegaron |
| origen | VARCHAR(10) | | `mesero`, `cliente` |
| estado | VARCHAR(10) | | `abierta`, `pagada`, `cancelada` |
| fecha | DATETIME | | DEFAULT GETDATE() |

Regla: solo una orden `abierta` por mesa. Lo valida `pedidos.sp_abrir_mesa`; si dos meseros la abren al mismo tiempo, hace ROLLBACK.

**`pedidos.detalle_orden`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_orden | INT | PK, FK → `pedidos.orden` | |
| id_platillo | INT | PK, FK → `menu.platillo` | |
| cantidad | INT | | CHECK > 0 |
| precio_unitario | DECIMAL(10,2) | | Copia de `platillo.precio` al agregarlo |

**`pedidos.cuenta`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_cuenta | INT | PK | |
| id_orden | INT | FK → `pedidos.orden`, UQ | 1:1 con la orden |
| subtotal | DECIMAL(10,2) | | Σ cantidad × precio_unitario |
| descuento_pct | INT | | CHECK 0–10 |
| monto_descuento | DECIMAL(10,2) | | |
| propina_pct | INT | | CHECK 0–25 |
| monto_propina | DECIMAL(10,2) | | |
| total | DECIMAL(10,2) | | subtotal − descuento + propina |
| fecha | DATETIME | | DEFAULT GETDATE() |
| id_corte | INT | FK → `pedidos.corte_caja` | NULL hasta que se hace el corte |

**`pedidos.pago`**: permite pagar una cuenta en partes (efectivo + tarjeta).

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_pago | INT | PK | |
| id_cuenta | INT | FK → `pedidos.cuenta` | |
| id_forma_pago | INT | FK → `pedidos.forma_pago` | |
| monto | DECIMAL(10,2) | | |
| recibido | DECIMAL(10,2) | | Solo efectivo; el cambio = recibido − monto |
| ultimos4 | CHAR(4) | | Solo tarjeta; nunca se guarda el número completo |
| fecha | DATETIME | | DEFAULT GETDATE() |

**`pedidos.forma_pago`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_forma_pago | INT | PK | |
| descripcion | VARCHAR(50) | | `Efectivo`, `Tarjeta` |

**`pedidos.comprobante`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_comprobante | INT | PK | |
| id_cuenta | INT | FK → `pedidos.cuenta` | |
| tipo | VARCHAR(10) | | `recibo`, `factura` |
| folio | VARCHAR(20) | UQ | |
| rfc | VARCHAR(13) | | Copia del cliente al emitir; NULL en recibo |
| razon_social | VARCHAR(150) | | Copia del cliente al emitir; NULL en recibo |
| uso_cfdi | VARCHAR(4) | | NULL en recibo |
| fecha | DATETIME | | DEFAULT GETDATE() |

**`pedidos.corte_caja`**

| Columna | Tipo | Llave | Notas |
|---|---|---|---|
| id_corte | INT | PK | |
| fecha | DATE | UQ | Un corte por día |
| id_gerente | INT | FK → `personal.gerente` | Quién hizo el corte |
| total_efectivo | DECIMAL(10,2) | | Suma de las cuentas ligadas a este corte |
| total_tarjeta | DECIMAL(10,2) | | |
| total_propinas | DECIMAL(10,2) | | |
| num_ordenes | INT | | |
| cerrado_en | DATETIME | | |

---

## 4. Relaciones

| Tabla hija (N) | FK | Tabla padre (1) | Cardinalidad |
|---|---|---|---|
| usuario | id_gerente / id_mesero / id_cliente | gerente / mesero / cliente | 0..1 : 0..1 |
| mesero | id_zona | zona | N : 1 |
| mesa | id_zona | zona | N : 1 |
| asistencia | id_mesero | mesero | N : 1 |
| asistencia | id_gerente | gerente | N : 0..1 |
| historial_sueldo | id_mesero, id_gerente | mesero, gerente | N : 1 |
| menu | id_gerente | gerente | N : 0..1 |
| platillo | id_menu | menu | N : 1 |
| historial_precio | id_platillo, id_gerente | platillo, gerente | N : 1 |
| reservacion | id_cliente | cliente | N : 1 |
| reservacion | id_mesa | mesa | N : 1 |
| orden | id_mesa | mesa | N : 1 |
| orden | id_mesero | mesero | N : 1 |
| orden | id_cliente | cliente | N : 0..1 |
| detalle_orden | id_orden | orden | N : 1 |
| detalle_orden | id_platillo | platillo | N : 1 |
| cuenta | id_orden | orden | 1 : 1 |
| cuenta | id_corte | corte_caja | N : 0..1 |
| pago | id_cuenta | cuenta | N : 1 |
| pago | id_forma_pago | forma_pago | N : 1 |
| comprobante | id_cuenta | cuenta | N : 1 |
| corte_caja | id_gerente | gerente | N : 1 |

---

## 5. Usuarios y permisos

Igual que el ejemplo de clase: **CREATE LOGIN** (servidor) → **CREATE USER** (base) → **GRANT** (permisos). Script: `sql/05_usuarios.sql`.

### Inicio de sesión

1. La app se conecta a SQL Server con el usuario y la contraseña escritos (ya no existe la clave fija `1234`).
2. Si SQL Server rechaza la conexión, la app muestra el mensaje de error.
3. Si conecta, llama `seguridad.sp_mi_usuario`, que con `USER_NAME()` busca al usuario en `seguridad.usuario` y regresa su rol y quién es. La app abre ese panel.
4. Los procedimientos también usan `USER_NAME()`: un mesero solo toca mesas de su zona y un cliente solo sus órdenes y reservaciones.

### Matriz

| Rol | Nivel en SQL Server | Puede | No puede |
|---|---|---|---|
| **Administrador** | Login en el rol de servidor `sysadmin` (entra a la base como `dbo`) | Crear logins y usuarios, habilitarlos o deshabilitarlos, cambiar contraseñas, BACKUP y RESTORE. Todo se registra en `seguridad.bitacora_admin`. | Su panel no muestra la operación del restaurante. |
| **Gerente** | Login con base por defecto `RestauranteTontotiuh` (no tiene usuario en otras bases) | `SELECT, INSERT, UPDATE` y `EXECUTE` en `personal` y `menu` (meseros, sueldos, zonas, asistencias y permisos, aprobar menús, precios). `SELECT` en `pedidos` y `reservaciones` (reportes). `EXECUTE` de `sp_corte_caja`. | Crear logins, restaurar, entrar a otras bases, modificar cuentas cobradas. |
| **Mesero** | Usuario de la base | `EXECUTE` de los procedimientos de mesas, órdenes, cobro, factura y permisos; `SELECT` de `menu.vw_menu_aprobado`. Solo mesas de su zona. | Leer tablas directamente, ver sueldos, asistencias o reportes, cambiar precios. |
| **Cliente** | Usuario de la base | `EXECUTE` de los procedimientos de reservaciones, su orden, cobro, factura, consumos y datos; `SELECT` de `menu.vw_menu_aprobado`. | Ver datos de personal o de otros clientes. |

Los permisos se dan directo a cada usuario con GRANT (no se usan roles de base de datos). La misma lista está en `app/permisos.py` para cuando el administrador crea un usuario desde la app.

### Restauración

`RESTORE DATABASE` se ejecuta desde `master` y con la base sin otras conexiones (`ALTER DATABASE RestauranteTontotiuh SET SINGLE_USER WITH ROLLBACK IMMEDIATE`). Por eso el panel del administrador abre una conexión a `master` para respaldar y restaurar. Script: `sql/06_respaldo_y_restauracion.sql`.

---

## 6. Vistas y reportes

| Vista | Responde | Sale de |
|---|---|---|
| `reservaciones.vw_estado_mesas` | Si cada mesa está libre, reservada hoy u ocupada | mesa, zona, orden, reservacion |
| `menu.vw_menu_aprobado` | Platillos que se pueden pedir (activos y de menús aprobados) | platillo, menu |
| `pedidos.vw_corte_dia` | Efectivo, tarjeta, propinas y órdenes cobradas que aún no tienen corte | pago, cuenta |
| `pedidos.vw_cortes` | Cortes de caja anteriores | corte_caja, gerente |
| `personal.vw_ventas_mesero` | Quién vendió más y quién menos (todo el historial) | mesero, orden, cuenta |
| `personal.vw_ventas_mesero_hoy` | Lo mismo, solo lo cobrado hoy | mesero, orden, cuenta |
| `personal.vw_asistencia` | Detalle de asistencias, faltas, retardos y permisos | asistencia, mesero |
| `personal.vw_resumen_asistencia` | Conteo por mesero: asistencias, retardos, faltas y permisos | asistencia, mesero |
| `menu.vw_platillos_vendidos` | Platillos más y menos vendidos | detalle_orden, orden, platillo |
| `menu.vw_cambios_precio` | Historial de precios y quién los cambió | historial_precio, platillo, gerente |
| `personal.vw_cambios_sueldo` | Historial de sueldos y quién los cambió | historial_sueldo, mesero, gerente |

**Corte de caja:** `pedidos.sp_corte_caja` crea el registro en `corte_caja` y marca con su `id_corte` todas las cuentas cobradas que aún no tienen corte. Los totales salen de esas cuentas, así que el corte no cambia después.

**Estado de una mesa** (`vw_estado_mesas`):
- `ocupada` si tiene una orden con `estado = 'abierta'`.
- `reservada` si tiene una reservación `pendiente` o `confirmada` para hoy.
- `libre` en cualquier otro caso.

---

## 7. Decisiones de diseño

Cambios respecto al script anterior (`Restaurante_Procedures.sql`):

| Cambio | Motivo |
|---|---|
| `detalle_orden.precio_unitario` | Antes el subtotal se calculaba con el precio actual del platillo; si el gerente cambiaba un precio, cambiaban las cuentas viejas. |
| `orden.id_mesa` reemplaza a `orden_mesa` | Una orden pertenece a una sola mesa; basta una FK. |
| Tabla `zona` | La zona era texto repetido en `mesero` y `mesa`. `mesa.id_mesero` ya no hace falta: la mesa y el mesero se relacionan por zona. |
| `cliente` es una persona | Antes solo guardaba el número de comensales. Ahora tiene contacto y datos fiscales. El número de personas está en `reservacion` (esperadas) y en `orden` (las que llegaron). |
| `cuenta.id_orden` (1:1) | La cuenta apunta a su orden y guarda también el descuento. |
| `pago` reemplaza a `tiene` | Guarda monto, efectivo recibido y últimos 4 dígitos; permite dividir el pago. |
| `comprobante` | Recibo o factura con folio único y copia de los datos fiscales del momento. |
| `cuenta.id_corte` | Liga cada cuenta con su corte de caja. |
| Logins de SQL Server | Reemplazan la clave fija `1234`. |

Redundancias eliminadas:

| Se quitó | Por qué |
|---|---|
| `mesero.id_gerente` | Con una sola sucursal todos los meseros tienen el mismo gerente. Quién aprueba queda en `asistencia` e historiales. |
| `orden.id_reservacion` | La reservación ya guarda cliente y mesa; al llegar el cliente solo cambia a `cumplida`. |
| `mesa.estado` | Se deduce de las órdenes abiertas y las reservaciones; guardarlo permitía contradicciones. |

Lo que parece repetido pero se queda:

| Se queda | Por qué |
|---|---|
| `orden.id_mesero` | Una zona puede tener varios meseros, y el reporte de ventas necesita saber quién atendió aunque las zonas cambien. |
| `detalle_orden.precio_unitario` | Es el precio del momento de la venta, no el actual. |
| `num_personas` en `reservacion` y en `orden` | Personas esperadas contra personas que llegaron. |
| `id_zona` + `nombre`, `id_mesa` + `numero_mesa` | La llave interna no cambia si se renombra la zona o se renumera la mesa. |

---

## 8. Decisiones tomadas

- **Una sola sucursal:** no hay tabla `sucursal`; el gerente guarda su sucursal como texto.
- **Gerente y mesero en tablas separadas**, como en el diagrama de la libreta.
- **Un login de SQL Server por usuario**, también para los clientes de prueba (`ana`, `carlos`, `sofia`).
