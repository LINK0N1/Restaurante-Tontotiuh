# InsantServiceMTH

Sistema de pedidos y cuentas para restaurante, con base de datos en **SQL Server** e interfaz de escritorio en **Python** (CustomTkinter).

Cada tipo de usuario entra con su propio login de SQL Server y ve solo lo que le corresponde:

| Rol | Qué hace |
|---|---|
| **Administrador** | Crea logins y usuarios, asigna roles, respalda y restaura la base de datos. |
| **Gerente** | Administra meseros, sueldos, asistencias y permisos; aprueba menús y cambia precios; consulta reportes (corte del día, ventas por mesero, faltas). |
| **Mesero** | Abre mesas de su zona, toma pedidos, cobra y emite el recibo. |
| **Cliente** | Hace reservaciones, ordena, paga y pide recibo o factura. |

> **Estado:** la interfaz del mesero funciona con el script actual. El esquema de este README es el nuevo diseño (aprobado); el SQL que lo implementa está pendiente.

## Requisitos

- SQL Server (Express o superior) y el ODBC Driver 17 o 18 for SQL Server.
- Python 3.10+ con:

```bash
pip install customtkinter pyodbc
```

## Cómo ejecutar (versión actual)

1. Ejecuta `Restaurante_Procedures.sql` en SQL Server Management Studio; crea la base, las tablas, los datos de prueba y los procedimientos.
2. Revisa la sección `CONFIGURACIÓN` de `interfaz_mesero.py` (`SERVER`, `DATABASE` y el tipo de autenticación).
3. Ejecuta:

```bash
python interfaz_mesero.py
```

4. Entra con el nombre de un mesero (`Leo`, `Amaury`, `Gigi`, `Lupita`, `Lionel`) y la clave de prueba `1234`.

## Archivos

| Archivo | Contenido |
|---|---|
| `interfaz_mesero.py` | Interfaz del mesero: mesas, pedidos, cobro y recibo. |
| `Restaurante_Procedures.sql` | Base de datos actual: tablas, datos de prueba y procedimientos almacenados. |
| `README.md` | Este documento, con el diseño del nuevo esquema. |
| `docs/esquema_bd.png` | Diagrama entidad-relación del nuevo esquema. |

---

# Base `restaurante`: 20 tablas en 5 esquemas, un rol por tipo de usuario

Propuesta de esquema para pasar de la interfaz del mesero a un sistema con administrador, gerente, meseros y clientes. Cada esquema de SQL Server agrupa las tablas que un rol puede tocar, así los permisos se dan por esquema y no tabla por tabla.

**Colores por esquema:** gris `seguridad` · azul `personal` · ocre `menu` · verde `reservaciones` · vino `pedidos`
N = muchos · 1 = uno · PK llave primaria · FK llave foránea · PF ambas

**Secciones:** [Diagrama](#diagrama) · [Esquemas](#cinco-esquemas-mapeados-a-lo-del-pizarrón) · [Roles y permisos](#cada-rol-entra-con-su-propio-login-de-sql-server) · [Reportes](#los-reportes-del-gerente-son-vistas-no-tablas) · [Cambios](#qué-cambia-respecto-al-sql-actual) · [Por decidir](#por-decidir-antes-del-sql)

## Diagrama

![Diagrama entidad-relación de la base restaurante: 20 tablas en 5 esquemas](docs/esquema_bd.png)

La orden es el centro: une mesa, mesero y, si se identificó, al cliente; de ella salen el detalle (con el precio congelado), la cuenta, los pagos y el comprobante; cada cuenta queda dentro de un corte de caja. Las FK de `seguridad.usuario` y las de auditoría hacia gerente (quién aprobó o cambió algo) se marcan en la columna y no con línea, para no saturar el dibujo.

## Cinco esquemas, mapeados a lo del pizarrón

El pizarrón pide tres “esquemas de BD” (Reservaciones, Pedidos/Cuenta y BD Restaurant). El tercero se divide en dos para poder darle al gerente control total del menú sin abrirle la nómina a nadie más, y se agrega uno de seguridad para el administrador.

| Esquema | Pizarrón | Tablas | Dueño / quién escribe |
|---|---|---|---|
| `seguridad` | Usuarios creados en SQL Server | usuario, bitacora_admin | Administrador |
| `personal` | BD Restaurant | gerente, zona, mesero, asistencia, historial_sueldo | Gerente |
| `menu` | BD Restaurant | menu, platillo, historial_precio | Gerente |
| `reservaciones` | Sistema de reservaciones | cliente, mesa, reservacion | Cliente (sus reservas), mesero (estado de mesa) |
| `pedidos` | Proyecto pedidos / cuenta | orden, detalle_orden, cuenta, pago, forma_pago, comprobante, corte_caja | Mesero y cliente (vía procedimientos); gerente hace el corte |

## Cada rol entra con su propio login de SQL Server

La app ya no compara contra la clave fija `1234`: intenta conectarse con el usuario y contraseña que se escriben, SQL Server los valida y, si falla, la app muestra el error (el cuadro “Mensajes de error” del pizarrón). Ya conectado, la app pregunta `IS_ROLEMEMBER('rol_gerente')` etc. y abre el panel que toca. Los roles solo reciben `EXECUTE` sobre procedimientos y `SELECT` sobre vistas, nunca acceso directo a escribir tablas, salvo el gerente en sus esquemas.

| Rol | Nivel en SQL Server | Qué puede hacer | Qué no |
|---|---|---|---|
| **Administrador** | Login con roles de servidor `securityadmin` + `dbcreator` (o `sysadmin`) | Crear logins y usuarios, asignarlos a un rol, cambiar o deshabilitar contraseñas, hacer BACKUP y RESTORE de la base. Todo queda en `seguridad.bitacora_admin`. | No es parte del día a día del restaurante; su panel no muestra mesas ni ventas. |
| **Gerente** | Login cuyo default y *única* base es `restaurante`; rol de BD `rol_gerente` | SELECT/INSERT/UPDATE en `personal` y `menu`: datos de meseros, sueldos, zonas, asistencias y permisos; aprobar o rechazar menús; cambiar precios. SELECT en las vistas de reportes y EXECUTE de `sp_corte_caja`. | No crea logins, no restaura, no ve otras bases, no modifica cuentas ya cobradas. |
| **Mesero** | Rol de BD `rol_mesero` | Abrir mesa, agregar/quitar platillos, cobrar, emitir recibo; solo mesas de su zona (lo valida el procedimiento). | No ve sueldos, asistencias ni reportes; no cambia precios. |
| **Cliente** | Rol de BD `rol_cliente` | Crear y cancelar sus reservaciones, ver el menú aprobado, ordenar, pagar, pedir recibo o factura (con sus datos fiscales). | Solo ve sus propias reservas y cuentas; nada de personal ni de otros clientes. |

> **Nota:** RESTORE se ejecuta desde `master` y con la base sin conexiones (`SET SINGLE_USER`), así que el panel del administrador se conecta a `master`, no a `restaurante`.

## Los reportes del gerente son vistas, no tablas

Se calculan a partir de lo que ya se guarda, así nunca se desfasan. Solo el corte de caja se guarda en `corte_caja`: al cerrarlo, cada cuenta cobrada queda ligada a ese corte, así el total del día no cambia después.

| Vista | Responde | Sale de |
|---|---|---|
| `vw_estado_mesas` | Si cada mesa está libre, reservada u ocupada en este momento (la usan mesero y cliente) | mesa, orden, reservacion |
| `vw_corte_dia` | Cuánto entró hoy en efectivo, tarjeta y propinas; cuántas órdenes | pago, cuenta, forma_pago |
| `vw_ventas_mesero` | Quién vendió más y quién menos (por día, semana o mes), con ranking | orden, cuenta, mesero |
| `vw_asistencia` | Quién faltó, quién llegó tarde, quién pidió permiso y si se aprobó | asistencia, mesero |
| `vw_platillos_top` | Platillos más y menos vendidos | detalle_orden, platillo |
| `vw_cambios_precio` | Historial de precios y quién los cambió | historial_precio, gerente |

## Qué cambia respecto al SQL actual

- **El precio se congela en `detalle_orden.precio_unitario`.** Hoy el subtotal se calcula con el precio actual del platillo. Si el gerente sube un precio, las cuentas viejas cambiarían. Ahora se copia el precio al agregar el platillo.
- **Sin datos que se puedan deducir de otra tabla.** Se quitó `mesero.id_gerente`: con una sola sucursal todos los meseros tienen el mismo gerente, así que la FK solo repetía ese dato (quién aprueba queda en asistencia e historiales). También se quitó `orden.id_reservacion`: la reservación ya guarda cliente y mesa, y al llegar el cliente solo cambia a “cumplida”. `orden.id_mesero` se queda porque una zona puede tener varios meseros y el reporte de ventas necesita saber quién atendió aunque luego se cambien las zonas. `precio_unitario` tampoco es redundante: es el precio del momento.
- **El estado de la mesa se calcula, no se guarda.** `mesa.estado` repetía lo que ya dicen otras tablas: una mesa está ocupada si tiene una orden abierta y reservada si tiene una reservación confirmada para ahora. Guardarlo aparte permitía que se contradijeran (mesa “disponible” con orden abierta). Ahora lo da la vista `vw_estado_mesas`.
- **`orden.id_mesa` reemplaza a `orden_mesa`.** Una orden pertenece a una sola mesa, así que basta una FK. La tabla puente sobra.
- **Tabla `zona`.** La zona era texto repetido en mesero y mesa. Con la tabla, “la mesa es de la zona del mesero” es una FK, y `mesa.id_mesero` deja de hacer falta (el gerente reasigna zonas sin tocar mesas).
- **`cliente` ahora es una persona.** Antes solo guardaba cuántos comensales había. Ahora tiene nombre, contacto y datos fiscales para factura; el número de personas pasa a `reservacion` (esperadas) y `orden` (las que llegaron).
- **`cuenta` apunta a la orden (1:1) y `pago` reemplaza a `tiene`.** `pago` guarda monto, efectivo recibido y últimos 4 dígitos; permite dividir una cuenta entre efectivo y tarjeta. La cuenta guarda también el descuento, que hoy solo regresa el procedimiento.
- **`comprobante`: recibo o factura.** Folio único y una copia de los datos fiscales del momento, para que cambiar el RFC del cliente no altere facturas emitidas.
- **Aprobación de menú e historiales.** `menu.estado` controla qué ve el cliente; `historial_precio` e `historial_sueldo` guardan quién cambió qué y cuándo.
- **El corte de caja “cierra” cuentas.** Al hacer el corte, el gerente marca todas las cuentas cobradas que aún no tienen corte con `cuenta.id_corte`. Los totales del corte son la suma exacta de esas cuentas, y una cuenta cobrada pasada la medianoche o corregida después no se mueve de corte.
- **Asistencias y permisos.** Un registro por mesero y día (UQ `id_mesero, fecha`) con tipo, motivo y si el gerente aprobó el permiso.

## Por decidir antes del SQL

- [ ] **¿Un login de SQL Server por cliente?** Funciona para la demo, pero en un restaurante real serían miles de logins. Alternativa: un solo login `app_cliente` con `rol_cliente` y las cuentas de clientes en `seguridad.usuario`. Para la clase, propuesta: un login por cliente de prueba.
- [ ] **¿Varias sucursales?** El diagrama de la libreta pone “sucursal” en gerente. Si hay más de una, falta una tabla `sucursal` y colgar de ella zonas, menús y al gerente; el mesero llega a su gerente por zona → sucursal, sin FK directa.
- [ ] **¿El gerente también es mesero?** Se dejaron como tablas separadas, igual que en la libreta. Si comparten casi todo, se puede usar una tabla `empleado` con un campo de puesto.
