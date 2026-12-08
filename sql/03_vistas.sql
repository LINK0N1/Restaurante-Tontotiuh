-- ============================================================
-- RESTAURANTE TONTOTIUH
-- 03. Vistas (reportes y consultas que usa la interfaz)
-- ------------------------------------------------------------
-- Las vistas se calculan con lo que ya está guardado, así nunca se desfasan.
-- Se usan subconsultas para contar y sumar por mesero, por mesa o por platillo.
-- ============================================================

USE RestauranteTontotiuh;
GO

-- ------------------------------------------------------------
-- Estado de cada mesa
--   ordenes_abiertas > 0  -> ocupada
--   reservas_hoy     > 0  -> reservada
--   si no                 -> libre
-- ------------------------------------------------------------
CREATE VIEW reservaciones.vw_estado_mesas
AS
SELECT M.id_mesa,
       M.numero_mesa,
       M.id_zona,
       Z.nombre AS zona,
       M.capacidad,
       (SELECT COUNT(*)
        FROM pedidos.orden AS O
        WHERE O.id_mesa = M.id_mesa
          AND O.estado = 'abierta') AS ordenes_abiertas,
       (SELECT COUNT(*)
        FROM reservaciones.reservacion AS R
        WHERE R.id_mesa = M.id_mesa
          AND R.estado IN ('pendiente', 'confirmada')
          AND CAST(R.fecha_hora AS DATE) = CAST(GETDATE() AS DATE)) AS reservas_hoy,
       (SELECT MIN(R.fecha_hora)
        FROM reservaciones.reservacion AS R
        WHERE R.id_mesa = M.id_mesa
          AND R.estado IN ('pendiente', 'confirmada')
          AND CAST(R.fecha_hora AS DATE) = CAST(GETDATE() AS DATE)) AS hora_reserva
FROM reservaciones.mesa AS M
     INNER JOIN personal.zona AS Z ON Z.id_zona = M.id_zona;
GO

-- ------------------------------------------------------------
-- Menú que ve el cliente: solo platillos activos de menús aprobados
-- ------------------------------------------------------------
CREATE VIEW menu.vw_menu_aprobado
AS
SELECT P.id_platillo,
       P.categoria,
       P.nombre,
       P.descripcion,
       P.precio,
       MN.nombre AS menu
FROM menu.platillo AS P
     INNER JOIN menu.menu AS MN ON MN.id_menu = P.id_menu
WHERE P.activo = 1
  AND MN.estado = 'aprobado';
GO

-- ------------------------------------------------------------
-- Corte del día: lo cobrado que todavía no entra a un corte de caja
-- ------------------------------------------------------------
CREATE VIEW pedidos.vw_corte_dia
AS
SELECT (SELECT COUNT(*)
        FROM pedidos.cuenta
        WHERE id_corte IS NULL) AS num_ordenes,
       (SELECT ISNULL(SUM(P.monto), 0)
        FROM pedidos.pago AS P
             INNER JOIN pedidos.cuenta AS C ON C.id_cuenta = P.id_cuenta
        WHERE C.id_corte IS NULL
          AND P.id_forma_pago = 1) AS total_efectivo,
       (SELECT ISNULL(SUM(P.monto), 0)
        FROM pedidos.pago AS P
             INNER JOIN pedidos.cuenta AS C ON C.id_cuenta = P.id_cuenta
        WHERE C.id_corte IS NULL
          AND P.id_forma_pago = 2) AS total_tarjeta,
       (SELECT ISNULL(SUM(monto_propina), 0)
        FROM pedidos.cuenta
        WHERE id_corte IS NULL) AS total_propinas,
       (SELECT ISNULL(SUM(total), 0)
        FROM pedidos.cuenta
        WHERE id_corte IS NULL) AS total;
GO

-- Cortes ya cerrados
CREATE VIEW pedidos.vw_cortes
AS
SELECT C.id_corte,
       C.fecha,
       G.nombre + ' ' + G.apellido AS gerente,
       C.num_ordenes,
       C.total_efectivo,
       C.total_tarjeta,
       C.total_propinas,
       C.total_efectivo + C.total_tarjeta AS total,
       C.cerrado_en
FROM pedidos.corte_caja AS C
     INNER JOIN personal.gerente AS G ON G.id_gerente = C.id_gerente;
GO

-- ------------------------------------------------------------
-- Quién vendió más y quién menos (todo el historial)
-- vendido = total cobrado sin la propina
-- ------------------------------------------------------------
CREATE VIEW personal.vw_ventas_mesero
AS
SELECT M.id_mesero,
       M.nombre + ' ' + M.apellido AS mesero,
       Z.nombre AS zona,
       (SELECT COUNT(*)
        FROM pedidos.orden AS O
             INNER JOIN pedidos.cuenta AS C ON C.id_orden = O.id_orden
        WHERE O.id_mesero = M.id_mesero) AS ordenes,
       (SELECT ISNULL(SUM(C.total - C.monto_propina), 0)
        FROM pedidos.orden AS O
             INNER JOIN pedidos.cuenta AS C ON C.id_orden = O.id_orden
        WHERE O.id_mesero = M.id_mesero) AS vendido,
       (SELECT ISNULL(SUM(C.monto_propina), 0)
        FROM pedidos.orden AS O
             INNER JOIN pedidos.cuenta AS C ON C.id_orden = O.id_orden
        WHERE O.id_mesero = M.id_mesero) AS propinas
FROM personal.mesero AS M
     INNER JOIN personal.zona AS Z ON Z.id_zona = M.id_zona;
GO

-- Lo mismo, solo con lo cobrado hoy
CREATE VIEW personal.vw_ventas_mesero_hoy
AS
SELECT M.id_mesero,
       M.nombre + ' ' + M.apellido AS mesero,
       Z.nombre AS zona,
       (SELECT COUNT(*)
        FROM pedidos.orden AS O
             INNER JOIN pedidos.cuenta AS C ON C.id_orden = O.id_orden
        WHERE O.id_mesero = M.id_mesero
          AND CAST(C.fecha AS DATE) = CAST(GETDATE() AS DATE)) AS ordenes,
       (SELECT ISNULL(SUM(C.total - C.monto_propina), 0)
        FROM pedidos.orden AS O
             INNER JOIN pedidos.cuenta AS C ON C.id_orden = O.id_orden
        WHERE O.id_mesero = M.id_mesero
          AND CAST(C.fecha AS DATE) = CAST(GETDATE() AS DATE)) AS vendido,
       (SELECT ISNULL(SUM(C.monto_propina), 0)
        FROM pedidos.orden AS O
             INNER JOIN pedidos.cuenta AS C ON C.id_orden = O.id_orden
        WHERE O.id_mesero = M.id_mesero
          AND CAST(C.fecha AS DATE) = CAST(GETDATE() AS DATE)) AS propinas
FROM personal.mesero AS M
     INNER JOIN personal.zona AS Z ON Z.id_zona = M.id_zona;
GO

-- ------------------------------------------------------------
-- Asistencias: detalle y resumen por mesero
-- ------------------------------------------------------------
CREATE VIEW personal.vw_asistencia
AS
SELECT A.id_asistencia,
       A.fecha,
       A.id_mesero,
       M.nombre + ' ' + M.apellido AS mesero,
       A.tipo,
       A.motivo,
       A.estado_permiso
FROM personal.asistencia AS A
     INNER JOIN personal.mesero AS M ON M.id_mesero = A.id_mesero;
GO

CREATE VIEW personal.vw_resumen_asistencia
AS
SELECT M.id_mesero,
       M.nombre + ' ' + M.apellido AS mesero,
       (SELECT COUNT(*) FROM personal.asistencia AS A
        WHERE A.id_mesero = M.id_mesero AND A.tipo = 'asistio') AS asistencias,
       (SELECT COUNT(*) FROM personal.asistencia AS A
        WHERE A.id_mesero = M.id_mesero AND A.tipo = 'retardo') AS retardos,
       (SELECT COUNT(*) FROM personal.asistencia AS A
        WHERE A.id_mesero = M.id_mesero AND A.tipo = 'falta') AS faltas,
       (SELECT COUNT(*) FROM personal.asistencia AS A
        WHERE A.id_mesero = M.id_mesero AND A.tipo = 'permiso'
          AND A.estado_permiso = 'aprobado') AS permisos_aprobados,
       (SELECT COUNT(*) FROM personal.asistencia AS A
        WHERE A.id_mesero = M.id_mesero AND A.tipo = 'permiso'
          AND A.estado_permiso = 'pendiente') AS permisos_pendientes
FROM personal.mesero AS M;
GO

-- ------------------------------------------------------------
-- Platillos más y menos vendidos (solo órdenes pagadas)
-- ------------------------------------------------------------
CREATE VIEW menu.vw_platillos_vendidos
AS
SELECT P.id_platillo,
       P.nombre,
       P.categoria,
       (SELECT ISNULL(SUM(D.cantidad), 0)
        FROM pedidos.detalle_orden AS D
             INNER JOIN pedidos.orden AS O ON O.id_orden = D.id_orden
        WHERE D.id_platillo = P.id_platillo
          AND O.estado = 'pagada') AS vendidos,
       (SELECT ISNULL(SUM(D.cantidad * D.precio_unitario), 0)
        FROM pedidos.detalle_orden AS D
             INNER JOIN pedidos.orden AS O ON O.id_orden = D.id_orden
        WHERE D.id_platillo = P.id_platillo
          AND O.estado = 'pagada') AS importe
FROM menu.platillo AS P;
GO

-- Historial de cambios de precio y quién los hizo
CREATE VIEW menu.vw_cambios_precio
AS
SELECT H.fecha,
       P.nombre AS platillo,
       H.precio_anterior,
       H.precio_nuevo,
       G.nombre + ' ' + G.apellido AS gerente
FROM menu.historial_precio AS H
     INNER JOIN menu.platillo AS P ON P.id_platillo = H.id_platillo
     INNER JOIN personal.gerente AS G ON G.id_gerente = H.id_gerente;
GO

-- Historial de sueldos y quién los cambió
CREATE VIEW personal.vw_cambios_sueldo
AS
SELECT H.fecha,
       M.nombre + ' ' + M.apellido AS mesero,
       H.sueldo_anterior,
       H.sueldo_nuevo,
       G.nombre + ' ' + G.apellido AS gerente
FROM personal.historial_sueldo AS H
     INNER JOIN personal.mesero AS M ON M.id_mesero = H.id_mesero
     INNER JOIN personal.gerente AS G ON G.id_gerente = H.id_gerente;
GO

-- Revisar
SELECT * FROM reservaciones.vw_estado_mesas ORDER BY numero_mesa;
SELECT * FROM menu.vw_menu_aprobado;
SELECT * FROM pedidos.vw_corte_dia;
SELECT * FROM personal.vw_ventas_mesero ORDER BY vendido DESC;
SELECT * FROM personal.vw_resumen_asistencia;
SELECT * FROM menu.vw_platillos_vendidos ORDER BY vendidos DESC;
