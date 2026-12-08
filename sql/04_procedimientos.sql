-- ============================================================
-- RESTAURANTE TONTOTIUH
-- 04. Procedimientos almacenados
-- ------------------------------------------------------------
-- Cada procedimiento sabe quién lo llama con USER_NAME(): el usuario de la
-- base se llama igual que su LOGIN y está ligado a su persona en
-- seguridad.usuario. Así un mesero no puede tocar mesas de otra zona y un
-- cliente no puede tocar órdenes de otro cliente.
--
-- Los errores se avisan con RAISERROR y la interfaz los muestra tal cual.
-- Las operaciones que escriben en varias tablas van dentro de una
-- transacción (BEGIN TRAN ... COMMIT) y se deshacen con ROLLBACK si algo
-- no cuadra.
-- ============================================================

USE RestauranteTontotiuh;
GO

-- ============================================================
-- seguridad
-- ============================================================

-- Dice quién inició sesión y con qué rol (la interfaz lo usa para abrir el panel correcto)
CREATE OR ALTER PROCEDURE seguridad.sp_mi_usuario
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @v_rol VARCHAR(10);

    -- El administrador (sysadmin) entra a la base como dbo
    IF USER_NAME() = 'dbo'
    BEGIN
        SELECT 'admin' AS rol, 0 AS id, 'Administrador' AS nombre, '' AS apellido,
               '' AS zona, 0 AS id_zona;
        RETURN;
    END

    SELECT @v_rol = rol FROM seguridad.usuario WHERE login_sql = USER_NAME() AND activo = 1;

    IF @v_rol = 'gerente'
        SELECT 'gerente' AS rol, G.id_gerente AS id, G.nombre, G.apellido,
               G.sucursal AS zona, 0 AS id_zona
        FROM seguridad.usuario AS U
             INNER JOIN personal.gerente AS G ON G.id_gerente = U.id_gerente
        WHERE U.login_sql = USER_NAME();

    IF @v_rol = 'mesero'
        SELECT 'mesero' AS rol, M.id_mesero AS id, M.nombre, M.apellido,
               Z.nombre AS zona, M.id_zona
        FROM seguridad.usuario AS U
             INNER JOIN personal.mesero AS M ON M.id_mesero = U.id_mesero
             INNER JOIN personal.zona AS Z ON Z.id_zona = M.id_zona
        WHERE U.login_sql = USER_NAME()
          AND M.activo = 1;

    IF @v_rol = 'cliente'
        SELECT 'cliente' AS rol, C.id_cliente AS id, C.nombre, C.apellido,
               '' AS zona, 0 AS id_zona
        FROM seguridad.usuario AS U
             INNER JOIN reservaciones.cliente AS C ON C.id_cliente = U.id_cliente
        WHERE U.login_sql = USER_NAME();
END;
GO

-- ============================================================
-- pedidos: mesas y órdenes
-- ============================================================

-- Mesas de la zona del mesero, con su estado
CREATE OR ALTER PROCEDURE pedidos.sp_mesas_mesero
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    IF @v_rol IS NULL OR @v_rol <> 'mesero'
    BEGIN
        RAISERROR('Solo un mesero puede hacer esto.', 16, 1);
        RETURN;
    END

    SELECT V.id_mesa, V.numero_mesa, V.zona, V.capacidad,
           V.ordenes_abiertas, V.reservas_hoy, V.hora_reserva
    FROM reservaciones.vw_estado_mesas AS V
    WHERE V.id_zona = (SELECT id_zona FROM personal.mesero WHERE id_mesero = @v_yo_mesero)
    ORDER BY V.numero_mesa;
END;
GO

-- Mesas libres en este momento
CREATE OR ALTER PROCEDURE pedidos.sp_mesas_libres
AS
BEGIN
    SET NOCOUNT ON;
    -- Mesas sin orden abierta y sin reservación para hoy (para el cliente que llega sin reservar)
    SELECT id_mesa, numero_mesa, zona, capacidad
    FROM reservaciones.vw_estado_mesas
    WHERE ordenes_abiertas = 0
      AND reservas_hoy = 0
    ORDER BY capacidad, numero_mesa;
END;
GO

-- Reservación de hoy de una mesa (si tiene)
CREATE OR ALTER PROCEDURE reservaciones.sp_reservacion_hoy
    @p_id_mesa INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP 1 R.id_reservacion,
           C.nombre + ' ' + C.apellido AS cliente,
           R.fecha_hora,
           R.num_personas
    FROM reservaciones.reservacion AS R
         INNER JOIN reservaciones.cliente AS C ON C.id_cliente = R.id_cliente
    WHERE R.id_mesa = @p_id_mesa
      AND R.estado IN ('pendiente', 'confirmada')
      AND CAST(R.fecha_hora AS DATE) = CAST(GETDATE() AS DATE)
    ORDER BY R.fecha_hora;
END;
GO

-- Abre una mesa: crea la orden. La usa el mesero y también el cliente que llega
CREATE OR ALTER PROCEDURE pedidos.sp_abrir_mesa
    @p_id_mesa INT,
    @p_num_personas INT,
    @p_id_reservacion INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    DECLARE @v_zona INT, @v_capacidad INT, @v_mesero INT, @v_cliente INT;
    DECLARE @v_origen VARCHAR(10), @v_orden INT;

    SELECT @v_zona = id_zona, @v_capacidad = capacidad
    FROM reservaciones.mesa WHERE id_mesa = @p_id_mesa;

    IF @v_zona IS NULL
    BEGIN
        RAISERROR('La mesa no existe.', 16, 1);
        RETURN;
    END
    IF @p_num_personas IS NULL OR @p_num_personas <= 0
    BEGIN
        RAISERROR('Escribe un número de personas válido.', 16, 1);
        RETURN;
    END
    IF @p_num_personas > @v_capacidad
    BEGIN
        RAISERROR('El número de personas excede la capacidad de la mesa.', 16, 1);
        RETURN;
    END
    IF EXISTS (SELECT * FROM pedidos.orden WHERE id_mesa = @p_id_mesa AND estado = 'abierta')
    BEGIN
        RAISERROR('La mesa ya está ocupada.', 16, 1);
        RETURN;
    END

    IF @v_rol = 'mesero'
    BEGIN
        IF @v_zona <> (SELECT id_zona FROM personal.mesero WHERE id_mesero = @v_yo_mesero)
        BEGIN
            RAISERROR('La mesa no pertenece a tu zona.', 16, 1);
            RETURN;
        END
        SET @v_mesero = @v_yo_mesero;
        SET @v_origen = 'mesero';
    END
    ELSE
    BEGIN
        -- Cliente (o administrador probando): se asigna un mesero activo de la zona
        SELECT TOP 1 @v_mesero = id_mesero
        FROM personal.mesero
        WHERE id_zona = @v_zona AND activo = 1
        ORDER BY id_mesero;

        IF @v_mesero IS NULL
        BEGIN
            RAISERROR('No hay mesero activo en esa zona.', 16, 1);
            RETURN;
        END
        SET @v_origen = 'cliente';
    END

    IF @v_rol = 'cliente'
    BEGIN
        SET @v_cliente = @v_yo_cliente;
        IF EXISTS (SELECT * FROM pedidos.orden WHERE id_cliente = @v_cliente AND estado = 'abierta')
        BEGIN
            RAISERROR('Ya tienes una mesa abierta.', 16, 1);
            RETURN;
        END
    END

    -- Si llegó el cliente de una reservación, la orden queda a su nombre
    IF @p_id_reservacion IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT * FROM reservaciones.reservacion
                       WHERE id_reservacion = @p_id_reservacion
                         AND id_mesa = @p_id_mesa
                         AND estado IN ('pendiente', 'confirmada'))
        BEGIN
            RAISERROR('La reservación no es de esta mesa o ya no está activa.', 16, 1);
            RETURN;
        END
        IF @v_rol = 'cliente' AND NOT EXISTS (SELECT * FROM reservaciones.reservacion
                                              WHERE id_reservacion = @p_id_reservacion
                                                AND id_cliente = @v_yo_cliente)
        BEGIN
            RAISERROR('Esa reservación no es tuya.', 16, 1);
            RETURN;
        END
        SELECT @v_cliente = id_cliente FROM reservaciones.reservacion
        WHERE id_reservacion = @p_id_reservacion;
    END

    BEGIN TRAN;
        INSERT INTO pedidos.orden (id_mesa, id_mesero, id_cliente, num_personas, origen)
        VALUES (@p_id_mesa, @v_mesero, @v_cliente, @p_num_personas, @v_origen);
        SET @v_orden = SCOPE_IDENTITY();

        IF @p_id_reservacion IS NOT NULL
            UPDATE reservaciones.reservacion SET estado = 'cumplida'
            WHERE id_reservacion = @p_id_reservacion;

        -- Si otro mesero abrió la misma mesa al mismo tiempo, se deshace todo
        IF (SELECT COUNT(*) FROM pedidos.orden WHERE id_mesa = @p_id_mesa AND estado = 'abierta') > 1
        BEGIN
            ROLLBACK;
            RAISERROR('Alguien más acaba de abrir esta mesa.', 16, 1);
            RETURN;
        END
    COMMIT;

    SELECT @v_orden AS id_orden;
END;
GO

-- Orden abierta de una mesa
CREATE OR ALTER PROCEDURE pedidos.sp_orden_de_mesa
    @p_id_mesa INT
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    DECLARE @v_orden INT;

    SELECT TOP 1 @v_orden = id_orden
    FROM pedidos.orden
    WHERE id_mesa = @p_id_mesa AND estado = 'abierta'
    ORDER BY id_orden DESC;

    IF @v_orden IS NULL
    BEGIN
        RAISERROR('La mesa no tiene una orden abierta.', 16, 1);
        RETURN;
    END
    -- Un cliente solo toca sus órdenes; un mesero, solo las de su zona
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @v_orden)
    BEGIN
        RAISERROR('La orden no existe.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'cliente' AND NOT EXISTS (SELECT * FROM pedidos.orden
                                          WHERE id_orden = @v_orden AND id_cliente = @v_yo_cliente)
    BEGIN
        RAISERROR('Esta orden no es tuya.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'mesero' AND NOT EXISTS (SELECT * FROM pedidos.orden AS O
                                              INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
                                         WHERE O.id_orden = @v_orden
                                           AND M.id_zona = (SELECT id_zona FROM personal.mesero
                                                            WHERE id_mesero = @v_yo_mesero))
    BEGIN
        RAISERROR('La orden es de una mesa fuera de tu zona.', 16, 1);
        RETURN;
    END

    SELECT O.id_orden, O.num_personas, O.id_cliente,
           ISNULL((SELECT C.nombre + ' ' + C.apellido
                   FROM reservaciones.cliente AS C
                   WHERE C.id_cliente = O.id_cliente), '') AS cliente
    FROM pedidos.orden AS O
    WHERE O.id_orden = @v_orden;
END;
GO

-- Orden abierta del cliente que llama (si tiene)
CREATE OR ALTER PROCEDURE pedidos.sp_mi_orden
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    IF @v_rol IS NULL OR @v_rol <> 'cliente'
    BEGIN
        RAISERROR('Solo un cliente puede hacer esto.', 16, 1);
        RETURN;
    END

    SELECT TOP 1 O.id_orden, O.num_personas, M.numero_mesa, Z.nombre AS zona,
           ME.nombre + ' ' + ME.apellido AS mesero
    FROM pedidos.orden AS O
         INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
         INNER JOIN personal.zona AS Z ON Z.id_zona = M.id_zona
         INNER JOIN personal.mesero AS ME ON ME.id_mesero = O.id_mesero
    WHERE O.id_cliente = @v_yo_cliente
      AND O.estado = 'abierta'
    ORDER BY O.id_orden DESC;
END;
GO

-- Agrega un platillo a la orden (si ya estaba, suma la cantidad)
CREATE OR ALTER PROCEDURE pedidos.sp_agregar_platillo
    @p_id_orden INT,
    @p_id_platillo INT,
    @p_cantidad INT = 1
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    -- Un cliente solo toca sus órdenes; un mesero, solo las de su zona
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @p_id_orden)
    BEGIN
        RAISERROR('La orden no existe.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'cliente' AND NOT EXISTS (SELECT * FROM pedidos.orden
                                          WHERE id_orden = @p_id_orden AND id_cliente = @v_yo_cliente)
    BEGIN
        RAISERROR('Esta orden no es tuya.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'mesero' AND NOT EXISTS (SELECT * FROM pedidos.orden AS O
                                              INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
                                         WHERE O.id_orden = @p_id_orden
                                           AND M.id_zona = (SELECT id_zona FROM personal.mesero
                                                            WHERE id_mesero = @v_yo_mesero))
    BEGIN
        RAISERROR('La orden es de una mesa fuera de tu zona.', 16, 1);
        RETURN;
    END
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @p_id_orden AND estado = 'abierta')
    BEGIN
        RAISERROR('La orden ya fue cobrada o cancelada.', 16, 1);
        RETURN;
    END
    IF @p_cantidad IS NULL OR @p_cantidad <= 0
    BEGIN
        RAISERROR('La cantidad debe ser mayor a cero.', 16, 1);
        RETURN;
    END
    -- Solo platillos activos de un menú aprobado
    IF NOT EXISTS (SELECT * FROM menu.vw_menu_aprobado WHERE id_platillo = @p_id_platillo)
    BEGIN
        RAISERROR('Ese platillo no está disponible.', 16, 1);
        RETURN;
    END

    IF EXISTS (SELECT * FROM pedidos.detalle_orden
               WHERE id_orden = @p_id_orden AND id_platillo = @p_id_platillo)
        UPDATE pedidos.detalle_orden
        SET cantidad = cantidad + @p_cantidad
        WHERE id_orden = @p_id_orden AND id_platillo = @p_id_platillo;
    ELSE
        -- Se copia el precio de hoy: si después cambia, esta orden no se mueve
        INSERT INTO pedidos.detalle_orden (id_orden, id_platillo, cantidad, precio_unitario)
        SELECT @p_id_orden, id_platillo, @p_cantidad, precio
        FROM menu.platillo
        WHERE id_platillo = @p_id_platillo;
END;
GO

-- Quita platillos de la orden (si llega a 0 se borra la línea)
CREATE OR ALTER PROCEDURE pedidos.sp_quitar_platillo
    @p_id_orden INT,
    @p_id_platillo INT,
    @p_cantidad INT = 1
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    -- Un cliente solo toca sus órdenes; un mesero, solo las de su zona
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @p_id_orden)
    BEGIN
        RAISERROR('La orden no existe.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'cliente' AND NOT EXISTS (SELECT * FROM pedidos.orden
                                          WHERE id_orden = @p_id_orden AND id_cliente = @v_yo_cliente)
    BEGIN
        RAISERROR('Esta orden no es tuya.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'mesero' AND NOT EXISTS (SELECT * FROM pedidos.orden AS O
                                              INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
                                         WHERE O.id_orden = @p_id_orden
                                           AND M.id_zona = (SELECT id_zona FROM personal.mesero
                                                            WHERE id_mesero = @v_yo_mesero))
    BEGIN
        RAISERROR('La orden es de una mesa fuera de tu zona.', 16, 1);
        RETURN;
    END
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @p_id_orden AND estado = 'abierta')
    BEGIN
        RAISERROR('La orden ya fue cobrada o cancelada.', 16, 1);
        RETURN;
    END
    -- Si se quitan todos, se borra la línea; si no, solo baja la cantidad
    DELETE FROM pedidos.detalle_orden
    WHERE id_orden = @p_id_orden AND id_platillo = @p_id_platillo
      AND cantidad <= @p_cantidad;

    UPDATE pedidos.detalle_orden
    SET cantidad = cantidad - @p_cantidad
    WHERE id_orden = @p_id_orden AND id_platillo = @p_id_platillo;
END;
GO

-- Platillos de una orden
CREATE OR ALTER PROCEDURE pedidos.sp_detalle_orden
    @p_id_orden INT
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    -- Un cliente solo toca sus órdenes; un mesero, solo las de su zona
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @p_id_orden)
    BEGIN
        RAISERROR('La orden no existe.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'cliente' AND NOT EXISTS (SELECT * FROM pedidos.orden
                                          WHERE id_orden = @p_id_orden AND id_cliente = @v_yo_cliente)
    BEGIN
        RAISERROR('Esta orden no es tuya.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'mesero' AND NOT EXISTS (SELECT * FROM pedidos.orden AS O
                                              INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
                                         WHERE O.id_orden = @p_id_orden
                                           AND M.id_zona = (SELECT id_zona FROM personal.mesero
                                                            WHERE id_mesero = @v_yo_mesero))
    BEGIN
        RAISERROR('La orden es de una mesa fuera de tu zona.', 16, 1);
        RETURN;
    END

    SELECT D.id_platillo, P.nombre, D.cantidad, D.precio_unitario,
           CAST(D.cantidad * D.precio_unitario AS DECIMAL(10,2)) AS importe
    FROM pedidos.detalle_orden AS D
         INNER JOIN menu.platillo AS P ON P.id_platillo = D.id_platillo
    WHERE D.id_orden = @p_id_orden
    ORDER BY P.id_platillo;
END;
GO

-- Libera una mesa abierta por error (solo si la orden está vacía)
CREATE OR ALTER PROCEDURE pedidos.sp_cancelar_orden
    @p_id_orden INT
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    -- Un cliente solo toca sus órdenes; un mesero, solo las de su zona
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @p_id_orden)
    BEGIN
        RAISERROR('La orden no existe.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'cliente' AND NOT EXISTS (SELECT * FROM pedidos.orden
                                          WHERE id_orden = @p_id_orden AND id_cliente = @v_yo_cliente)
    BEGIN
        RAISERROR('Esta orden no es tuya.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'mesero' AND NOT EXISTS (SELECT * FROM pedidos.orden AS O
                                              INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
                                         WHERE O.id_orden = @p_id_orden
                                           AND M.id_zona = (SELECT id_zona FROM personal.mesero
                                                            WHERE id_mesero = @v_yo_mesero))
    BEGIN
        RAISERROR('La orden es de una mesa fuera de tu zona.', 16, 1);
        RETURN;
    END
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @p_id_orden AND estado = 'abierta')
    BEGIN
        RAISERROR('La orden ya fue cobrada o cancelada.', 16, 1);
        RETURN;
    END
    IF EXISTS (SELECT * FROM pedidos.detalle_orden WHERE id_orden = @p_id_orden)
    BEGIN
        RAISERROR('Primero quita los platillos de la orden.', 16, 1);
        RETURN;
    END

    UPDATE pedidos.orden SET estado = 'cancelada' WHERE id_orden = @p_id_orden;
END;
GO

-- Cobra la cuenta: crea cuenta, pago y recibo; la mesa queda libre
CREATE OR ALTER PROCEDURE pedidos.sp_cobrar
    @p_id_orden INT,
    @p_propina_pct INT,
    @p_descuento_pct INT,
    @p_id_forma_pago INT,
    @p_recibido DECIMAL(10,2) = NULL,
    @p_ultimos4 CHAR(4) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    -- Un cliente solo toca sus órdenes; un mesero, solo las de su zona
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @p_id_orden)
    BEGIN
        RAISERROR('La orden no existe.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'cliente' AND NOT EXISTS (SELECT * FROM pedidos.orden
                                          WHERE id_orden = @p_id_orden AND id_cliente = @v_yo_cliente)
    BEGIN
        RAISERROR('Esta orden no es tuya.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'mesero' AND NOT EXISTS (SELECT * FROM pedidos.orden AS O
                                              INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
                                         WHERE O.id_orden = @p_id_orden
                                           AND M.id_zona = (SELECT id_zona FROM personal.mesero
                                                            WHERE id_mesero = @v_yo_mesero))
    BEGIN
        RAISERROR('La orden es de una mesa fuera de tu zona.', 16, 1);
        RETURN;
    END
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @p_id_orden AND estado = 'abierta')
    BEGIN
        RAISERROR('La orden ya fue cobrada o cancelada.', 16, 1);
        RETURN;
    END
    DECLARE @v_subtotal DECIMAL(10,2), @v_descuento DECIMAL(10,2), @v_propina DECIMAL(10,2);
    DECLARE @v_total DECIMAL(10,2), @v_cuenta INT, @v_folio VARCHAR(20);

    IF @p_descuento_pct NOT BETWEEN 0 AND 10
    BEGIN
        RAISERROR('El descuento máximo es 10 por ciento.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'cliente' AND @p_descuento_pct <> 0
    BEGIN
        RAISERROR('Solo el mesero puede aplicar descuento.', 16, 1);
        RETURN;
    END
    IF @p_propina_pct NOT BETWEEN 0 AND 25
    BEGIN
        RAISERROR('La propina debe estar entre 0 y 25 por ciento.', 16, 1);
        RETURN;
    END
    IF NOT EXISTS (SELECT * FROM pedidos.forma_pago WHERE id_forma_pago = @p_id_forma_pago)
    BEGIN
        RAISERROR('Forma de pago no válida.', 16, 1);
        RETURN;
    END

    SELECT @v_subtotal = ISNULL(SUM(cantidad * precio_unitario), 0)
    FROM pedidos.detalle_orden
    WHERE id_orden = @p_id_orden;

    IF @v_subtotal = 0
    BEGIN
        RAISERROR('La orden no tiene platillos.', 16, 1);
        RETURN;
    END

    -- Descuento y propina se calculan sobre el subtotal
    SET @v_descuento = ROUND(@v_subtotal * @p_descuento_pct / 100.0, 2);
    SET @v_propina   = ROUND(@v_subtotal * @p_propina_pct / 100.0, 2);
    SET @v_total     = @v_subtotal - @v_descuento + @v_propina;

    IF @p_id_forma_pago = 1 AND @p_recibido IS NOT NULL AND @p_recibido < @v_total
    BEGIN
        RAISERROR('El efectivo recibido no cubre el total.', 16, 1);
        RETURN;
    END

    BEGIN TRAN;
        INSERT INTO pedidos.cuenta (id_orden, subtotal, descuento_pct, monto_descuento,
                                    propina_pct, monto_propina, total)
        VALUES (@p_id_orden, @v_subtotal, @p_descuento_pct, @v_descuento,
                @p_propina_pct, @v_propina, @v_total);
        SET @v_cuenta = SCOPE_IDENTITY();

        IF @p_id_forma_pago = 1
            INSERT INTO pedidos.pago (id_cuenta, id_forma_pago, monto, recibido)
            VALUES (@v_cuenta, 1, @v_total, @p_recibido);
        ELSE
            INSERT INTO pedidos.pago (id_cuenta, id_forma_pago, monto, ultimos4)
            VALUES (@v_cuenta, @p_id_forma_pago, @v_total, @p_ultimos4);

        UPDATE pedidos.orden SET estado = 'pagada' WHERE id_orden = @p_id_orden;

        SET @v_folio = 'R-' + CAST(@v_cuenta AS VARCHAR(10));
        INSERT INTO pedidos.comprobante (id_cuenta, tipo, folio)
        VALUES (@v_cuenta, 'recibo', @v_folio);

        -- Lo pagado tiene que cubrir exactamente el total; si no, se deshace todo
        IF (SELECT SUM(monto) FROM pedidos.pago WHERE id_cuenta = @v_cuenta) <> @v_total
        BEGIN
            ROLLBACK;
            RAISERROR('El pago no coincide con el total. No se cobró nada.', 16, 1);
            RETURN;
        END
    COMMIT;

    SELECT @p_id_orden     AS id_orden,
           @v_cuenta       AS id_cuenta,
           @v_folio        AS folio,
           @v_subtotal     AS subtotal,
           @p_descuento_pct AS descuento_pct,
           @v_descuento    AS monto_descuento,
           @p_propina_pct  AS propina_pct,
           @v_propina      AS monto_propina,
           @v_total        AS total;
END;
GO

-- Factura de una cuenta pagada: copia los datos fiscales del cliente
CREATE OR ALTER PROCEDURE pedidos.sp_solicitar_factura
    @p_id_cuenta INT,
    @p_uso_cfdi VARCHAR(4)
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    DECLARE @v_orden INT, @v_cliente INT, @v_rfc VARCHAR(13), @v_razon VARCHAR(150);

    SELECT @v_orden = id_orden FROM pedidos.cuenta WHERE id_cuenta = @p_id_cuenta;
    IF @v_orden IS NULL
    BEGIN
        RAISERROR('La cuenta no existe.', 16, 1);
        RETURN;
    END
    -- Un cliente solo toca sus órdenes; un mesero, solo las de su zona
    IF NOT EXISTS (SELECT * FROM pedidos.orden WHERE id_orden = @v_orden)
    BEGIN
        RAISERROR('La orden no existe.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'cliente' AND NOT EXISTS (SELECT * FROM pedidos.orden
                                          WHERE id_orden = @v_orden AND id_cliente = @v_yo_cliente)
    BEGIN
        RAISERROR('Esta orden no es tuya.', 16, 1);
        RETURN;
    END
    IF @v_rol = 'mesero' AND NOT EXISTS (SELECT * FROM pedidos.orden AS O
                                              INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
                                         WHERE O.id_orden = @v_orden
                                           AND M.id_zona = (SELECT id_zona FROM personal.mesero
                                                            WHERE id_mesero = @v_yo_mesero))
    BEGIN
        RAISERROR('La orden es de una mesa fuera de tu zona.', 16, 1);
        RETURN;
    END

    SELECT @v_cliente = id_cliente FROM pedidos.orden WHERE id_orden = @v_orden;
    IF @v_cliente IS NULL
    BEGIN
        RAISERROR('La cuenta no tiene un cliente registrado; solo se puede dar recibo.', 16, 1);
        RETURN;
    END

    SELECT @v_rfc = rfc, @v_razon = razon_social
    FROM reservaciones.cliente WHERE id_cliente = @v_cliente;
    IF @v_rfc IS NULL OR @v_razon IS NULL
    BEGIN
        RAISERROR('El cliente no tiene RFC y razón social. Captúralos en Mis datos.', 16, 1);
        RETURN;
    END

    IF NOT EXISTS (SELECT * FROM pedidos.comprobante WHERE id_cuenta = @p_id_cuenta AND tipo = 'factura')
        INSERT INTO pedidos.comprobante (id_cuenta, tipo, folio, rfc, razon_social, uso_cfdi)
        VALUES (@p_id_cuenta, 'factura', 'F-' + CAST(@p_id_cuenta AS VARCHAR(10)),
                @v_rfc, @v_razon, @p_uso_cfdi);

    SELECT folio, rfc, razon_social, uso_cfdi, fecha
    FROM pedidos.comprobante
    WHERE id_cuenta = @p_id_cuenta AND tipo = 'factura';
END;
GO

-- Cuentas pagadas del cliente, con su recibo y si ya tiene factura
CREATE OR ALTER PROCEDURE pedidos.sp_mis_consumos
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    IF @v_rol IS NULL OR @v_rol <> 'cliente'
    BEGIN
        RAISERROR('Solo un cliente puede hacer esto.', 16, 1);
        RETURN;
    END

    SELECT C.id_cuenta, C.id_orden, C.fecha, M.numero_mesa,
           ME.nombre + ' ' + ME.apellido AS mesero,
           C.subtotal, C.descuento_pct, C.monto_descuento, C.propina_pct, C.monto_propina, C.total,
           (SELECT folio FROM pedidos.comprobante AS R
            WHERE R.id_cuenta = C.id_cuenta AND R.tipo = 'recibo') AS folio,
           (SELECT COUNT(*) FROM pedidos.comprobante AS F
            WHERE F.id_cuenta = C.id_cuenta AND F.tipo = 'factura') AS tiene_factura,
           (SELECT TOP 1 FP.descripcion FROM pedidos.pago AS P
                INNER JOIN pedidos.forma_pago AS FP ON FP.id_forma_pago = P.id_forma_pago
            WHERE P.id_cuenta = C.id_cuenta) AS forma_pago
    FROM pedidos.cuenta AS C
         INNER JOIN pedidos.orden AS O ON O.id_orden = C.id_orden
         INNER JOIN reservaciones.mesa AS M ON M.id_mesa = O.id_mesa
         INNER JOIN personal.mesero AS ME ON ME.id_mesero = O.id_mesero
    WHERE O.id_cliente = @v_yo_cliente
    ORDER BY C.fecha DESC;
END;
GO

-- ============================================================
-- reservaciones
-- ============================================================

-- Mesas que se pueden reservar un día para cierto número de personas
CREATE OR ALTER PROCEDURE reservaciones.sp_mesas_disponibles
    @p_fecha DATE,
    @p_personas INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT M.id_mesa, M.numero_mesa, Z.nombre AS zona, M.capacidad
    FROM reservaciones.mesa AS M
         INNER JOIN personal.zona AS Z ON Z.id_zona = M.id_zona
    WHERE M.capacidad >= @p_personas
      AND M.id_mesa NOT IN (SELECT R.id_mesa
                            FROM reservaciones.reservacion AS R
                            WHERE CAST(R.fecha_hora AS DATE) = @p_fecha
                              AND R.estado IN ('pendiente', 'confirmada'))
    ORDER BY M.capacidad, M.numero_mesa;
END;
GO

-- El cliente reserva una mesa
CREATE OR ALTER PROCEDURE reservaciones.sp_crear_reservacion
    @p_id_mesa INT,
    @p_fecha_hora DATETIME,
    @p_num_personas INT
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    IF @v_rol IS NULL OR @v_rol <> 'cliente'
    BEGIN
        RAISERROR('Solo un cliente puede hacer esto.', 16, 1);
        RETURN;
    END
    DECLARE @v_capacidad INT;

    SELECT @v_capacidad = capacidad FROM reservaciones.mesa WHERE id_mesa = @p_id_mesa;
    IF @v_capacidad IS NULL
    BEGIN
        RAISERROR('La mesa no existe.', 16, 1);
        RETURN;
    END
    IF @p_fecha_hora <= GETDATE()
    BEGIN
        RAISERROR('La reservación tiene que ser para una fecha y hora futura.', 16, 1);
        RETURN;
    END
    IF @p_num_personas <= 0 OR @p_num_personas > @v_capacidad
    BEGIN
        RAISERROR('El número de personas no cabe en esa mesa.', 16, 1);
        RETURN;
    END
    IF EXISTS (SELECT * FROM reservaciones.reservacion
               WHERE id_mesa = @p_id_mesa
                 AND CAST(fecha_hora AS DATE) = CAST(@p_fecha_hora AS DATE)
                 AND estado IN ('pendiente', 'confirmada'))
    BEGIN
        RAISERROR('Esa mesa ya está reservada ese día.', 16, 1);
        RETURN;
    END

    INSERT INTO reservaciones.reservacion (id_cliente, id_mesa, fecha_hora, num_personas, estado)
    VALUES (@v_yo_cliente, @p_id_mesa, @p_fecha_hora, @p_num_personas, 'confirmada');

    SELECT SCOPE_IDENTITY() AS id_reservacion;
END;
GO

-- El cliente cancela una reservación suya
CREATE OR ALTER PROCEDURE reservaciones.sp_cancelar_reservacion
    @p_id_reservacion INT
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    IF @v_rol IS NULL OR @v_rol <> 'cliente'
    BEGIN
        RAISERROR('Solo un cliente puede hacer esto.', 16, 1);
        RETURN;
    END
    IF NOT EXISTS (SELECT * FROM reservaciones.reservacion
                   WHERE id_reservacion = @p_id_reservacion
                     AND id_cliente = @v_yo_cliente
                     AND estado IN ('pendiente', 'confirmada'))
    BEGIN
        RAISERROR('No tienes una reservación activa con ese número.', 16, 1);
        RETURN;
    END

    UPDATE reservaciones.reservacion SET estado = 'cancelada'
    WHERE id_reservacion = @p_id_reservacion;
END;
GO

-- Reservaciones del cliente que llama
CREATE OR ALTER PROCEDURE reservaciones.sp_mis_reservaciones
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    IF @v_rol IS NULL OR @v_rol <> 'cliente'
    BEGIN
        RAISERROR('Solo un cliente puede hacer esto.', 16, 1);
        RETURN;
    END

    SELECT R.id_reservacion, R.id_mesa, M.numero_mesa, Z.nombre AS zona,
           R.fecha_hora, R.num_personas, R.estado
    FROM reservaciones.reservacion AS R
         INNER JOIN reservaciones.mesa AS M ON M.id_mesa = R.id_mesa
         INNER JOIN personal.zona AS Z ON Z.id_zona = M.id_zona
    WHERE R.id_cliente = @v_yo_cliente
    ORDER BY R.fecha_hora DESC;
END;
GO

-- Datos del cliente que llama
CREATE OR ALTER PROCEDURE reservaciones.sp_mis_datos
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    IF @v_rol IS NULL OR @v_rol <> 'cliente'
    BEGIN
        RAISERROR('Solo un cliente puede hacer esto.', 16, 1);
        RETURN;
    END

    SELECT nombre, apellido, telefono, email, rfc, razon_social, regimen_fiscal, cp_fiscal
    FROM reservaciones.cliente
    WHERE id_cliente = @v_yo_cliente;
END;
GO

-- El cliente actualiza su contacto y datos fiscales
CREATE OR ALTER PROCEDURE reservaciones.sp_actualizar_mis_datos
    @p_telefono VARCHAR(15),
    @p_email VARCHAR(100),
    @p_rfc VARCHAR(13),
    @p_razon_social VARCHAR(150),
    @p_regimen_fiscal VARCHAR(3),
    @p_cp_fiscal CHAR(5)
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    IF @v_rol IS NULL OR @v_rol <> 'cliente'
    BEGIN
        RAISERROR('Solo un cliente puede hacer esto.', 16, 1);
        RETURN;
    END
    IF EXISTS (SELECT * FROM reservaciones.cliente
               WHERE email = @p_email AND id_cliente <> @v_yo_cliente)
    BEGIN
        RAISERROR('Ese correo ya lo usa otro cliente.', 16, 1);
        RETURN;
    END

    UPDATE reservaciones.cliente
    SET telefono = @p_telefono,
        email = @p_email,
        rfc = @p_rfc,
        razon_social = @p_razon_social,
        regimen_fiscal = @p_regimen_fiscal,
        cp_fiscal = @p_cp_fiscal
    WHERE id_cliente = @v_yo_cliente;
END;
GO

-- ============================================================
-- personal
-- ============================================================

-- El gerente da de alta o actualiza un mesero (si cambia el sueldo queda en el historial)
CREATE OR ALTER PROCEDURE personal.sp_guardar_mesero
    @p_id_mesero INT,
    @p_nombre VARCHAR(50),
    @p_apellido VARCHAR(50),
    @p_id_zona INT,
    @p_sueldo DECIMAL(10,2),
    @p_activo BIT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    IF @v_rol IS NULL OR @v_rol <> 'gerente'
    BEGIN
        RAISERROR('Solo el gerente puede hacer esto.', 16, 1);
        RETURN;
    END
    DECLARE @v_sueldo_anterior DECIMAL(10,2);

    IF @p_sueldo < 0
    BEGIN
        RAISERROR('El sueldo no puede ser negativo.', 16, 1);
        RETURN;
    END

    -- Mesero nuevo
    IF @p_id_mesero IS NULL
    BEGIN
        INSERT INTO personal.mesero (nombre, apellido, id_zona, sueldo, activo)
        VALUES (@p_nombre, @p_apellido, @p_id_zona, @p_sueldo, @p_activo);
        SELECT SCOPE_IDENTITY() AS id_mesero;
        RETURN;
    END

    SELECT @v_sueldo_anterior = sueldo FROM personal.mesero WHERE id_mesero = @p_id_mesero;
    IF @v_sueldo_anterior IS NULL
    BEGIN
        RAISERROR('El mesero no existe.', 16, 1);
        RETURN;
    END

    BEGIN TRAN;
        UPDATE personal.mesero
        SET nombre = @p_nombre,
            apellido = @p_apellido,
            id_zona = @p_id_zona,
            sueldo = @p_sueldo,
            activo = @p_activo
        WHERE id_mesero = @p_id_mesero;

        IF @v_sueldo_anterior <> @p_sueldo
            INSERT INTO personal.historial_sueldo (id_mesero, sueldo_anterior, sueldo_nuevo, id_gerente)
            VALUES (@p_id_mesero, @v_sueldo_anterior, @p_sueldo, @v_yo_gerente);
    COMMIT;

    SELECT @p_id_mesero AS id_mesero;
END;
GO

-- El gerente registra la asistencia de un mesero en un día
CREATE OR ALTER PROCEDURE personal.sp_registrar_asistencia
    @p_id_mesero INT,
    @p_fecha DATE,
    @p_tipo VARCHAR(10),
    @p_motivo VARCHAR(200) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    IF @v_rol IS NULL OR @v_rol <> 'gerente'
    BEGIN
        RAISERROR('Solo el gerente puede hacer esto.', 16, 1);
        RETURN;
    END
    IF @p_tipo NOT IN ('asistio', 'falta', 'retardo', 'permiso')
    BEGIN
        RAISERROR('Tipo de asistencia no válido.', 16, 1);
        RETURN;
    END

    IF EXISTS (SELECT * FROM personal.asistencia WHERE id_mesero = @p_id_mesero AND fecha = @p_fecha)
    BEGIN
        UPDATE personal.asistencia
        SET tipo = @p_tipo,
            motivo = @p_motivo,
            estado_permiso = NULL,
            id_gerente = @v_yo_gerente
        WHERE id_mesero = @p_id_mesero AND fecha = @p_fecha;

        -- Si el gerente lo marca como permiso, queda aprobado
        IF @p_tipo = 'permiso'
            UPDATE personal.asistencia SET estado_permiso = 'aprobado'
            WHERE id_mesero = @p_id_mesero AND fecha = @p_fecha;
    END
    ELSE
    BEGIN
        INSERT INTO personal.asistencia (id_mesero, fecha, tipo, motivo, id_gerente)
        VALUES (@p_id_mesero, @p_fecha, @p_tipo, @p_motivo, @v_yo_gerente);

        IF @p_tipo = 'permiso'
            UPDATE personal.asistencia SET estado_permiso = 'aprobado'
            WHERE id_mesero = @p_id_mesero AND fecha = @p_fecha;
    END
END;
GO

-- El mesero pide permiso para faltar un día
CREATE OR ALTER PROCEDURE personal.sp_solicitar_permiso
    @p_fecha DATE,
    @p_motivo VARCHAR(200)
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    IF @v_rol IS NULL OR @v_rol <> 'mesero'
    BEGIN
        RAISERROR('Solo un mesero puede hacer esto.', 16, 1);
        RETURN;
    END
    IF @p_fecha < CAST(GETDATE() AS DATE)
    BEGIN
        RAISERROR('El permiso tiene que ser para hoy o un día futuro.', 16, 1);
        RETURN;
    END
    IF @p_motivo IS NULL OR @p_motivo = ''
    BEGIN
        RAISERROR('Escribe el motivo del permiso.', 16, 1);
        RETURN;
    END
    IF EXISTS (SELECT * FROM personal.asistencia WHERE id_mesero = @v_yo_mesero AND fecha = @p_fecha)
    BEGIN
        RAISERROR('Ya tienes un registro para ese día.', 16, 1);
        RETURN;
    END

    INSERT INTO personal.asistencia (id_mesero, fecha, tipo, motivo, estado_permiso)
    VALUES (@v_yo_mesero, @p_fecha, 'permiso', @p_motivo, 'pendiente');
END;
GO

-- Permisos que ha pedido el mesero que llama
CREATE OR ALTER PROCEDURE personal.sp_mis_permisos
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    IF @v_rol IS NULL OR @v_rol <> 'mesero'
    BEGIN
        RAISERROR('Solo un mesero puede hacer esto.', 16, 1);
        RETURN;
    END

    SELECT fecha, motivo, estado_permiso
    FROM personal.asistencia
    WHERE id_mesero = @v_yo_mesero AND tipo = 'permiso'
    ORDER BY fecha DESC;
END;
GO

-- El gerente aprueba o rechaza un permiso
CREATE OR ALTER PROCEDURE personal.sp_resolver_permiso
    @p_id_asistencia INT,
    @p_aprobar BIT
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    IF @v_rol IS NULL OR @v_rol <> 'gerente'
    BEGIN
        RAISERROR('Solo el gerente puede hacer esto.', 16, 1);
        RETURN;
    END
    IF NOT EXISTS (SELECT * FROM personal.asistencia
                   WHERE id_asistencia = @p_id_asistencia AND estado_permiso = 'pendiente')
    BEGIN
        RAISERROR('Ese permiso ya no está pendiente.', 16, 1);
        RETURN;
    END

    IF @p_aprobar = 1
        UPDATE personal.asistencia SET estado_permiso = 'aprobado', id_gerente = @v_yo_gerente
        WHERE id_asistencia = @p_id_asistencia;
    ELSE
        UPDATE personal.asistencia SET estado_permiso = 'rechazado', id_gerente = @v_yo_gerente
        WHERE id_asistencia = @p_id_asistencia;
END;
GO

-- ============================================================
-- menu
-- ============================================================

-- Crea un menú nuevo en borrador
CREATE OR ALTER PROCEDURE menu.sp_crear_menu
    @p_nombre VARCHAR(60)
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    IF @v_rol IS NULL OR @v_rol <> 'gerente'
    BEGIN
        RAISERROR('Solo el gerente puede hacer esto.', 16, 1);
        RETURN;
    END
    INSERT INTO menu.menu (nombre, estado) VALUES (@p_nombre, 'borrador');
    SELECT SCOPE_IDENTITY() AS id_menu;
END;
GO

-- El gerente aprueba o desaprueba un menú (solo los aprobados los ve el cliente)
CREATE OR ALTER PROCEDURE menu.sp_resolver_menu
    @p_id_menu INT,
    @p_aprobar BIT
AS
BEGIN
    SET NOCOUNT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    IF @v_rol IS NULL OR @v_rol <> 'gerente'
    BEGIN
        RAISERROR('Solo el gerente puede hacer esto.', 16, 1);
        RETURN;
    END
    IF NOT EXISTS (SELECT * FROM menu.menu WHERE id_menu = @p_id_menu)
    BEGIN
        RAISERROR('El menú no existe.', 16, 1);
        RETURN;
    END

    IF @p_aprobar = 1
        UPDATE menu.menu
        SET estado = 'aprobado', vigente_desde = CAST(GETDATE() AS DATE), id_gerente = @v_yo_gerente
        WHERE id_menu = @p_id_menu;
    ELSE
        UPDATE menu.menu
        SET estado = 'rechazado', vigente_desde = NULL, id_gerente = @v_yo_gerente
        WHERE id_menu = @p_id_menu;
END;
GO

-- El gerente da de alta o actualiza un platillo (si cambia el precio queda en el historial)
CREATE OR ALTER PROCEDURE menu.sp_guardar_platillo
    @p_id_platillo INT,
    @p_id_menu INT,
    @p_categoria VARCHAR(50),
    @p_nombre VARCHAR(100),
    @p_descripcion VARCHAR(MAX),
    @p_precio DECIMAL(10,2),
    @p_activo BIT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    IF @v_rol IS NULL OR @v_rol <> 'gerente'
    BEGIN
        RAISERROR('Solo el gerente puede hacer esto.', 16, 1);
        RETURN;
    END
    DECLARE @v_precio_anterior DECIMAL(10,2);

    IF @p_precio IS NULL OR @p_precio <= 0
    BEGIN
        RAISERROR('El precio debe ser mayor a cero.', 16, 1);
        RETURN;
    END

    -- Platillo nuevo
    IF @p_id_platillo IS NULL
    BEGIN
        INSERT INTO menu.platillo (id_menu, categoria, nombre, descripcion, precio, activo)
        VALUES (@p_id_menu, @p_categoria, @p_nombre, @p_descripcion, @p_precio, @p_activo);
        SELECT SCOPE_IDENTITY() AS id_platillo;
        RETURN;
    END

    SELECT @v_precio_anterior = precio FROM menu.platillo WHERE id_platillo = @p_id_platillo;
    IF @v_precio_anterior IS NULL
    BEGIN
        RAISERROR('El platillo no existe.', 16, 1);
        RETURN;
    END

    BEGIN TRAN;
        UPDATE menu.platillo
        SET id_menu = @p_id_menu,
            categoria = @p_categoria,
            nombre = @p_nombre,
            descripcion = @p_descripcion,
            precio = @p_precio,
            activo = @p_activo
        WHERE id_platillo = @p_id_platillo;

        IF @v_precio_anterior <> @p_precio
            INSERT INTO menu.historial_precio (id_platillo, precio_anterior, precio_nuevo, id_gerente)
            VALUES (@p_id_platillo, @v_precio_anterior, @p_precio, @v_yo_gerente);
    COMMIT;

    SELECT @p_id_platillo AS id_platillo;
END;
GO

-- ============================================================
-- corte de caja
-- ============================================================

-- El gerente cierra la caja: las cuentas cobradas sin corte quedan ligadas a este corte
CREATE OR ALTER PROCEDURE pedidos.sp_corte_caja
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    -- ¿Quién está llamando? (el USER de la base se llama igual que el LOGIN)
    DECLARE @v_rol VARCHAR(10), @v_yo_mesero INT, @v_yo_cliente INT, @v_yo_gerente INT;
    SELECT @v_rol = rol, @v_yo_mesero = id_mesero, @v_yo_cliente = id_cliente, @v_yo_gerente = id_gerente
    FROM seguridad.usuario
    WHERE login_sql = USER_NAME() AND activo = 1;
    IF @v_rol IS NULL OR @v_rol <> 'gerente'
    BEGIN
        RAISERROR('Solo el gerente puede hacer esto.', 16, 1);
        RETURN;
    END
    DECLARE @v_num INT, @v_efectivo DECIMAL(10,2), @v_tarjeta DECIMAL(10,2);
    DECLARE @v_propinas DECIMAL(10,2), @v_corte INT;

    IF EXISTS (SELECT * FROM pedidos.corte_caja WHERE fecha = CAST(GETDATE() AS DATE))
    BEGIN
        RAISERROR('Ya se hizo el corte de caja de hoy.', 16, 1);
        RETURN;
    END

    SELECT @v_num = num_ordenes, @v_efectivo = total_efectivo,
           @v_tarjeta = total_tarjeta, @v_propinas = total_propinas
    FROM pedidos.vw_corte_dia;

    IF @v_num = 0
    BEGIN
        RAISERROR('No hay cuentas cobradas pendientes de corte.', 16, 1);
        RETURN;
    END

    BEGIN TRAN;
        INSERT INTO pedidos.corte_caja (fecha, id_gerente, total_efectivo, total_tarjeta,
                                        total_propinas, num_ordenes)
        VALUES (CAST(GETDATE() AS DATE), @v_yo_gerente, @v_efectivo, @v_tarjeta,
                @v_propinas, @v_num);
        SET @v_corte = SCOPE_IDENTITY();

        -- Las cuentas cobradas sin corte quedan dentro de este corte
        UPDATE pedidos.cuenta SET id_corte = @v_corte WHERE id_corte IS NULL;

        -- Si alguien cobró mientras se hacía el corte, los totales ya no cuadran: se deshace
        IF (SELECT COUNT(*) FROM pedidos.cuenta WHERE id_corte = @v_corte) <> @v_num
        BEGIN
            ROLLBACK;
            RAISERROR('Se cobró una cuenta mientras se hacía el corte. Inténtalo de nuevo.', 16, 1);
            RETURN;
        END
    COMMIT;

    SELECT * FROM pedidos.vw_cortes WHERE id_corte = @v_corte;
END;
GO

