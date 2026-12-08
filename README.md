# Restaurante Tontotiuh

Sistema de reservaciones, pedidos y cuentas para restaurante, con base de datos en **SQL Server** e interfaz de escritorio en **Python** (CustomTkinter).

Cada persona entra con **su propio usuario de SQL Server** y ve solo lo que le corresponde:

| Rol | Qué hace |
|---|---|
| **Administrador** | Crea usuarios (LOGIN + USER + permisos), los habilita o deshabilita, cambia contraseñas, respalda y restaura la base. |
| **Gerente** | Administra meseros, sueldos, asistencias y permisos; aprueba o desaprueba menús y cambia precios; ve reportes (quién vendió más y menos, platillos, faltas) y hace el corte de caja. |
| **Mesero** | Ve las mesas de su zona, abre mesas (también las reservadas), toma la orden, cobra y entrega recibo o factura. Puede pedir permiso para faltar. |
| **Cliente** | Reserva mesa, llega a su mesa, ordena, paga, ve sus recibos, pide factura y actualiza sus datos. |

```
 Mesero 1 ─┐
 Mesero 2 ─┼──▶  Servidor de BD (SQL Server)  ◀── Gerente
 Cliente  ─┘              ▲
                     Administrador
```

---

## Archivos

| Archivo | Contenido |
|---|---|
| `sql/01_base_y_tablas.sql` | Crea la base `RestauranteTontotiuh`, los 5 esquemas y las 20 tablas. **Borra la base si ya existía.** |
| `sql/02_datos.sql` | Datos de prueba: zonas, meseros, mesas, menú, clientes, ventas de días anteriores y dos mesas ocupadas. |
| `sql/03_vistas.sql` | Vistas: estado de las mesas, menú aprobado y todos los reportes del gerente. |
| `sql/04_procedimientos.sql` | Procedimientos almacenados que usa la interfaz (con transacciones COMMIT / ROLLBACK). |
| `sql/05_usuarios.sql` | LOGIN, USER y GRANT de cada usuario de prueba. |
| `sql/06_respaldo_y_restauracion.sql` | BACKUP y RESTORE a mano (lo mismo que hace el panel del administrador). |
| `app/main.py` | Inicio de sesión; abre el panel según el rol. |
| `app/panel_admin.py`, `panel_gerente.py`, `panel_mesero.py`, `panel_cliente.py` | Un panel por rol. |
| `app/orden.py` | Pantalla de la orden (menú + “Tu orden” + cobro). La usan mesero y cliente. |
| `app/ui.py` | Diseño compartido: colores, botones, tablas, recibo y diálogo de pago. |
| `app/db.py` | Conexión a SQL Server. |
| `app/permisos.py` | Los mismos GRANT de `05_usuarios.sql`; el administrador los usa al crear usuarios. |
| `config.ejemplo.ini` | Servidor y base. Cópienlo como `config.ini` para cambiar la IP. |
| `docs/esquema_bd.png` | Diagrama entidad-relación.. |

---

## Instalación

### 1. Preparar SQL Server (una sola vez)

Sin esto ningún usuario con contraseña puede entrar (es el error *“No hay ningún proceso en el otro extremo de la canalización”*).

1. **Servicio encendido:** `Windows + R` → `services.msc` → **SQL Server (MSSQLSERVER)** o **(SQLEXPRESS)** debe estar *En ejecución*.
2. **Modo mixto:** en SSMS, clic derecho sobre el servidor → **Properties** → **Security** → **SQL Server and Windows Authentication mode** → OK.
3. **Reiniciar el servicio** (clic derecho en el servidor → Restart). Sin reiniciar, el modo mixto no aplica.
4. Para conectarse desde otras computadoras: en **SQL Server Configuration Manager** → *SQL Server Network Configuration* → *Protocols* → habilitar **TCP/IP**, reiniciar el servicio y abrir el puerto **1433** en el Firewall de Windows.

Para revisar el modo: `SELECT SERVERPROPERTY('IsIntegratedSecurityOnly');` → **0** = mixto (bien), **1** = solo Windows.

### 2. Crear la base

En SSMS, conectado con **Windows Authentication**, ejecuten en orden:

```
sql/01_base_y_tablas.sql
sql/02_datos.sql
sql/03_vistas.sql
sql/04_procedimientos.sql
sql/05_usuarios.sql
```

### 3. Correr la interfaz

```bash
pip install -r requirements.txt
python app/main.py
```

Requiere Python 3.10+ y el **ODBC Driver 17 o 18 for SQL Server**. Si SQL Server no está en la misma computadora (o es SQL Express), copien `config.ejemplo.ini` como `config.ini` y cambien `servidor` (por ejemplo `192.168.1.50` o `localhost\SQLEXPRESS`). `config.ini` no se sube al repo.

### Usuarios de prueba

Contraseña de todos: **`Tontotiuh2026*`**

| Usuario | Rol | Persona |
|---|---|---|
| `admin` | Administrador | — |
| `gerente` | Gerente | Rosa Hernández |
| `lionel` | Mesero | Zona 1 (tiene la mesa 1 ocupada) |
| `gigi` | Mesero | Zona 2 |
| `leo` | Mesero | Zona 3 (tiene la mesa 11 ocupada) |
| `lupita` | Mesero | Zona 4 |
| `amaury` | Mesero | Terraza |
| `ana` | Cliente | Tiene RFC: puede pedir factura |
| `carlos` | Cliente | Tiene una reservación el 19/12 |
| `sofia` | Cliente | Tiene una reservación el 24/12 |

### Si no pueden iniciar sesión

| Mensaje en la app | Qué revisar |
|---|---|
| El servidor rechazó la conexión… modo mixto | Pasos 2 y 3 de *Preparar SQL Server*. |
| Usuario o contraseña incorrectos | Que se haya corrido `05_usuarios.sql`. |
| No se pudo conectar a … | Que el servicio esté encendido y la IP de `config.ini` (y TCP/IP + firewall si es en red). |
| Tu usuario está deshabilitado | El administrador lo habilita en *Usuarios*. |
| Falta instalar el ODBC Driver | Instalar *ODBC Driver 18 for SQL Server*. |

También se puede probar el usuario en SSMS: *Connect → Database Engine → SQL Server Authentication*.

---

# Esquema de base de datos

20 tablas en 5 esquemas de SQL Server. Cada esquema agrupa las tablas de un sistema del pizarrón, y los permisos se dan por esquema o por procedimiento.

**Colores por esquema:** gris `seguridad` · azul `personal` · ocre `menu` · verde `reservaciones` · vino `pedidos`
N = muchos · 1 = uno · PK llave primaria · FK llave foránea · PF ambas

![Diagrama entidad-relación de Restaurante Tontotiuh: 20 tablas en 5 esquemas](docs/esquema_bd.png)

La orden es el centro: une mesa, mesero y, si se identificó, al cliente; de ella salen el detalle (con el precio congelado), la cuenta, los pagos y el comprobante; cada cuenta queda dentro de un corte de caja. Las FK de `seguridad.usuario` y las de auditoría hacia gerente (quién aprobó o cambió algo) se marcan en la columna y no con línea.

## Esquemas

| Esquema | Pizarrón | Tablas | Quién escribe |
|---|---|---|---|
| `seguridad` | Usuarios creados en SQL Server | usuario, bitacora_admin | Administrador |
| `personal` | BD Restaurant | gerente, zona, mesero, asistencia, historial_sueldo | Gerente |
| `menu` | BD Restaurant | menu, platillo, historial_precio | Gerente |
| `reservaciones` | Sistema de reservaciones | cliente, mesa, reservacion | Cliente (vía procedimientos) |
| `pedidos` | Proyecto pedidos / cuenta | orden, detalle_orden, cuenta, pago, forma_pago, comprobante, corte_caja | Mesero y cliente (vía procedimientos); gerente hace el corte |

## Usuarios y permisos

Igual que el ejemplo de clase: **CREATE LOGIN** (servidor) → **CREATE USER** (base) → **GRANT** (permisos).

1. La app se conecta con el usuario y la contraseña que se escriben; **SQL Server** los valida.
2. Ya conectada, llama `seguridad.sp_mi_usuario`, que con `USER_NAME()` busca al usuario en `seguridad.usuario` y regresa su rol y quién es. La app abre ese panel.
3. Los procedimientos también usan `USER_NAME()`: un mesero solo toca mesas de su zona y un cliente solo sus órdenes y reservaciones, aunque alguien llame el procedimiento a mano.

| Rol | Nivel en SQL Server | Permisos |
|---|---|---|
| **Administrador** | Login en el rol de servidor `sysadmin` (entra a la base como `dbo`) | Todo: crear logins y usuarios, BACKUP y RESTORE. Cada acción queda en `seguridad.bitacora_admin`. |
| **Gerente** | Login con base por defecto `RestauranteTontotiuh` (no tiene usuario en otras bases) | `SELECT, INSERT, UPDATE` en `personal` y `menu`; `EXECUTE` de sus procedimientos; `SELECT` en `pedidos` y `reservaciones` (reportes); `EXECUTE` de `sp_corte_caja`. No modifica cuentas cobradas. |
| **Mesero** | Usuario de la base | Solo `EXECUTE` de los procedimientos de mesas, órdenes, cobro y permisos, y `SELECT` del menú aprobado. No lee tablas directamente. |
| **Cliente** | Usuario de la base | Solo `EXECUTE` de los procedimientos de reservaciones, su orden, cobro, consumos y datos, y `SELECT` del menú aprobado. |

> RESTORE se ejecuta desde `master` y con la base en `SINGLE_USER`, por eso el panel del administrador abre una segunda conexión a `master` para respaldar y restaurar.

## Vistas (reportes)

Se calculan con lo que ya está guardado, así nunca se desfasan. Solo el corte de caja se guarda: al cerrarlo, cada cuenta cobrada queda ligada a ese corte y el total del día ya no cambia.

| Vista | Responde |
|---|---|
| `reservaciones.vw_estado_mesas` | Si cada mesa está libre, reservada hoy u ocupada |
| `menu.vw_menu_aprobado` | Platillos que se pueden pedir (activos y de menús aprobados) |
| `pedidos.vw_corte_dia` | Efectivo, tarjeta, propinas y órdenes cobradas sin corte |
| `pedidos.vw_cortes` | Cortes de caja anteriores |
| `personal.vw_ventas_mesero` / `vw_ventas_mesero_hoy` | Quién vendió más y quién menos (histórico y de hoy) |
| `personal.vw_asistencia` / `vw_resumen_asistencia` | Quién faltó, llegó tarde o pidió permiso, y si se aprobó |
| `menu.vw_platillos_vendidos` | Platillos más y menos vendidos |
| `menu.vw_cambios_precio` / `personal.vw_cambios_sueldo` | Historial de precios y sueldos, y quién los cambió |

## Procedimientos con transacción

| Procedimiento | Qué protege el ROLLBACK |
|---|---|
| `pedidos.sp_abrir_mesa` | Si dos meseros abren la misma mesa al mismo tiempo, se deshace la segunda orden. |
| `pedidos.sp_cobrar` | Cuenta + pago + recibo + orden pagada van juntos; si el pago no cuadra con el total, no se guarda nada. |
| `pedidos.sp_corte_caja` | Si alguien cobra mientras se hace el corte, se deshace y se pide repetirlo. |
| `personal.sp_guardar_mesero`, `menu.sp_guardar_platillo` | El cambio y su registro en el historial se guardan juntos. |

## Decisiones de diseño

- **El precio se congela en `detalle_orden.precio_unitario`.** Si el gerente cambia un precio, las cuentas viejas no cambian.
- **El estado de la mesa se calcula, no se guarda.** Una mesa está ocupada si tiene una orden abierta y reservada si tiene una reservación para hoy (`vw_estado_mesas`).
- **Sin datos que se puedan deducir de otra tabla.** No hay `mesero.id_gerente` (una sola sucursal) ni `orden.id_reservacion` (la reservación ya guarda cliente y mesa; al llegar el cliente pasa a “cumplida” y la orden queda a su nombre).
- **Tabla `zona`.** La mesa y el mesero se relacionan por zona; el gerente reasigna zonas sin tocar mesas.
- **`cliente` es una persona** con contacto y datos fiscales; el número de personas está en `reservacion` (esperadas) y `orden` (las que llegaron).
- **`pago`** guarda monto, efectivo recibido y solo los últimos 4 dígitos de la tarjeta.
- **`comprobante`**: recibo automático al cobrar; factura con folio propio y copia de los datos fiscales del momento.
- **Una sola sucursal, gerente y mesero en tablas separadas, y un login de SQL Server por usuario** (también para los clientes de prueba).
