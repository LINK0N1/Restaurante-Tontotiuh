-- ============================================================
-- RESTAURANTE TONTOTIUH
-- 02. Datos de prueba
-- ------------------------------------------------------------
-- Las fechas van en formato 'AAAAMMDD hh:mm' para que SQL Server
-- las lea igual sin importar si está en español o en inglés.
-- ============================================================

USE RestauranteTontotiuh;
GO

-- ------------------------------------------------------------
-- personal
-- ------------------------------------------------------------
INSERT INTO personal.zona (nombre) VALUES
('1'), ('2'), ('3'), ('4'), ('Terraza');          -- id_zona 1, 2, 3, 4, 5

INSERT INTO personal.gerente (nombre, apellido, sucursal, sueldo) VALUES
('Rosa', 'Hernández', 'Matriz', 28000.00);

INSERT INTO personal.mesero (nombre, apellido, id_zona, sueldo) VALUES
('Leo',    'Flores',  3, 9500.00),
('Amaury', 'Tristan', 5, 9800.00),
('Gigi',   'Normica', 2, 9500.00),
('Lupita', 'Tiktok',  4, 9200.00),
('Lionel', 'Messi',   1, 9500.00);

-- Asistencias de la semana (para los reportes de faltas y permisos)
INSERT INTO personal.asistencia (id_mesero, fecha, tipo, motivo, estado_permiso, id_gerente) VALUES
(1, '20261201', 'asistio', NULL, NULL, NULL),
(2, '20261201', 'asistio', NULL, NULL, NULL),
(3, '20261201', 'retardo', 'Llegó 25 minutos tarde', NULL, NULL),
(4, '20261201', 'asistio', NULL, NULL, NULL),
(5, '20261201', 'asistio', NULL, NULL, NULL),
(1, '20261202', 'asistio', NULL, NULL, NULL),
(2, '20261202', 'falta',   'No avisó', NULL, NULL),
(3, '20261202', 'asistio', NULL, NULL, NULL),
(4, '20261202', 'permiso', 'Cita médica', 'aprobado', 1),
(5, '20261202', 'asistio', NULL, NULL, NULL),
(1, '20261203', 'falta',   'Enfermedad', NULL, NULL),
(2, '20261203', 'asistio', NULL, NULL, NULL),
(3, '20261203', 'asistio', NULL, NULL, NULL),
(4, '20261203', 'asistio', NULL, NULL, NULL),
(5, '20261203', 'retardo', 'Tráfico', NULL, NULL),
(3, '20261220', 'permiso', 'Graduación de mi hermana', 'pendiente', NULL);

-- ------------------------------------------------------------
-- menu
-- ------------------------------------------------------------
INSERT INTO menu.menu (nombre, estado, vigente_desde, id_gerente) VALUES
('Menú Principal', 'aprobado', '20261101', 1),
('Menú Navideño',  'borrador', NULL, NULL);       -- pendiente de que el gerente lo apruebe

INSERT INTO menu.platillo (id_menu, categoria, nombre, descripcion, precio) VALUES
-- Entradas & Botanas
(1, 'Entradas & Botanas', 'Tequeños de Queso Gouda (6 pzas)', 'Deditos crujientes rellenos de queso gouda fundido, acompañados de salsa artesanal de mermelada de tomate y chile serrano.', 110.00),
(1, 'Entradas & Botanas', 'Nachos Supremos', 'Totopos de maíz bañados en queso cheddar, frijoles refritos, pico de gallo, guacamole, crema y carne asada o pollo a la parrilla.', 165.00),
(1, 'Entradas & Botanas', 'Alitas de Pollo (8 pzas)', 'Crujientes al estilo buffalo, BBQ ahumada o mango habanero. Servidas con bastones de apio, zanahoria y aderezo ranch.', 145.00),
(1, 'Entradas & Botanas', 'Ensalada César con Pollo', 'Mezcla de lechugas frescas, pechuga a la plancha, crutones horneados al ajo, queso parmesano y aderezo César de la casa.', 135.00),
-- Platos Fuertes
(1, 'Platos Fuertes', 'Tacos Gobernador (3 pzas)', 'Tortilla de maíz doradita con queso fundido, camarones sofritos con mantequilla, pimiento morrón, cebolla y un toque de chile poblano.', 165.00),
(1, 'Platos Fuertes', 'Tacos de Costilla en Salsa Verde (4 pzas)', 'Tacos de costilla de res deshebrada cocinada a fuego lento, con salsa verde tatemada, cebolla morada curtida y cilantro fresco.', 150.00),
(1, 'Platos Fuertes', 'Volcanes de Arrachera (3 pzas)', 'Tostadas de maíz crujientes con costra de queso asadero, jugosa arrachera marinada, guacamole y frijoles de la olla.', 180.00),
(1, 'Platos Fuertes', 'Pizza Artesanal Margherita (Mediana)', 'Base crujiente de masa madre, salsa de tomate natural, rodajas de mozzarella fresco, hojas de albahaca y un chorrito de aceite de oliva extra virgen.', 170.00),
(1, 'Platos Fuertes', 'Pizza Pepperoni & Champiñones (Mediana)', 'Generosa capa de queso mozzarella, rodajas de pepperoni americano y champiñones frescos salteados al ajillo.', 195.00),
(1, 'Platos Fuertes', 'Spaghetti a la Bolognese', 'Pasta spaghetti al dente bañada en una clásica salsa de carne de res estofada al vino tinto con tomate y hierbas italianas.', 165.00),
(1, 'Platos Fuertes', 'Lasagna Tradicional de Carne', 'Capas de pasta fresca horneadas con salsa boloñesa, bechamel cremosa y gratinadas con una mezcla de quesos italianos.', 185.00),
(1, 'Platos Fuertes', 'Pollo Kung Pao', 'Trocitos de pollo salteados al wok con cacahuates tostados, verduras mixtas, pimientos, chile de árbol seco y salsa agridulce.', 175.00),
(1, 'Platos Fuertes', 'Arroz frito estilo Yakimeshi (Con Pollo y Res)', 'Arroz frito al wok con zanahoria, calabacita, cebollín, huevo, trocitos de pollo, res y un toque de salsa de soya y ajonjolí.', 155.00),
(1, 'Platos Fuertes', 'Chow Mein de Camarón', 'Fideos fritos salteados con camarones, brócoli, col, zanahoria y brotes de bambú en una deliciosa salsa de soya y jengibre.', 185.00),
(1, 'Platos Fuertes', 'Milanesa de Res a la Napolitana', 'Fino filete de res empanizado y crujiente, cubierto con salsa de tomate pomodoro, jamón y queso mozzarella gratinado al horno.', 180.00),
(1, 'Platos Fuertes', 'Pechuga Cordon Bleu', 'Pechuga de pollo rellena de jamón y queso manchego, empanizada y bañada en una suave salsa cremosa de champiñones.', 175.00),
-- Bebidas
(1, 'Bebidas', 'Refrescos (355 ml)', 'Coca-Cola, Coca-Cola Sin Azúcar, Sprite, Manzanita.', 35.00),
(1, 'Bebidas', 'Aguas Frescas Naturales (500 ml)', 'Horchata, Jamaica o Limón con chía.', 40.00),
(1, 'Bebidas', 'Limonada / Naranjada (Mineral o Natural)', 'Limonada o Naranjada fresca.', 45.00),
(1, 'Bebidas', 'Cerveza Nacional (355 ml)', 'Corona Extra, Victoria, Pacifico, Modelo Especial.', 50.00),
(1, 'Bebidas', 'Café Americano', 'Café americano caliente.', 35.00),
(1, 'Bebidas', 'Espresso / Espresso Doble', 'Café espresso.', 45.00),
(1, 'Bebidas', 'Capuchino / Latte', 'Café capuchino o latte.', 55.00),
-- Menú Navideño (borrador: el cliente todavía no lo ve)
(2, 'Platos Fuertes', 'Bacalao a la Vizcaína', 'Bacalao desalado guisado con jitomate, aceitunas, alcaparras y chiles güeros.', 260.00),
(2, 'Platos Fuertes', 'Romeritos con Mole', 'Romeritos en mole poblano con tortitas de camarón y papas.', 210.00),
(2, 'Bebidas', 'Ponche de Frutas', 'Ponche caliente de tejocote, guayaba, caña y canela.', 45.00);

-- El Café Americano subió de precio el 1 de diciembre
INSERT INTO menu.historial_precio (id_platillo, precio_anterior, precio_nuevo, fecha, id_gerente) VALUES
(21, 30.00, 35.00, '20261201 09:00', 1);

-- ------------------------------------------------------------
-- reservaciones
-- ------------------------------------------------------------
INSERT INTO reservaciones.cliente (nombre, apellido, telefono, email, rfc, razon_social, regimen_fiscal, cp_fiscal) VALUES
('Ana',    'López',    '8112345678', 'ana.lopez@correo.com',    'LOPA900101AB1', 'Ana López Pérez', '612', '64000'),
('Carlos', 'Martínez', '8187654321', 'carlos.mtz@correo.com',   NULL, NULL, NULL, NULL),
('Sofía',  'Garza',    '8111122233', 'sofia.garza@correo.com',  NULL, NULL, NULL, NULL);

-- 20 mesas (id_mesa = número de mesa)
INSERT INTO reservaciones.mesa (numero_mesa, id_zona, capacidad) VALUES
(1, 1, 4),  (2, 5, 6),  (3, 1, 4),  (4, 5, 2),  (5, 2, 4),
(6, 1, 4),  (7, 2, 10), (8, 2, 4),  (9, 5, 4),  (10, 1, 6),
(11, 3, 4), (12, 5, 2), (13, 3, 6), (14, 3, 4), (15, 5, 2),
(16, 3, 4), (17, 4, 4), (18, 4, 4), (19, 4, 4), (20, 4, 4);

INSERT INTO reservaciones.reservacion (id_cliente, id_mesa, fecha_hora, num_personas, estado, creada) VALUES
(1, 2,  '20261205 15:30', 4, 'cumplida',   '20261201 10:00'),
(3, 9,  '20261206 21:00', 2, 'cancelada',  '20261203 18:20'),
(2, 10, '20261219 20:00', 6, 'confirmada', '20261207 11:00'),
(3, 4,  '20261224 21:00', 2, 'confirmada', '20261207 12:30');

-- ------------------------------------------------------------
-- pedidos
-- ------------------------------------------------------------
INSERT INTO pedidos.forma_pago (descripcion) VALUES ('Efectivo'), ('Tarjeta');   -- id 1 y 2

-- Ventas de días anteriores (todavía sin corte de caja)
SET IDENTITY_INSERT pedidos.orden ON;
INSERT INTO pedidos.orden (id_orden, id_mesa, id_mesero, id_cliente, num_personas, origen, estado, fecha) VALUES (1, 3, 5, NULL, 2, 'mesero', 'pagada', '20261205 14:10');
INSERT INTO pedidos.orden (id_orden, id_mesa, id_mesero, id_cliente, num_personas, origen, estado, fecha) VALUES (2, 2, 2, 1, 4, 'cliente', 'pagada', '20261205 15:30');
INSERT INTO pedidos.orden (id_orden, id_mesa, id_mesero, id_cliente, num_personas, origen, estado, fecha) VALUES (3, 5, 3, NULL, 3, 'mesero', 'pagada', '20261205 20:05');
INSERT INTO pedidos.orden (id_orden, id_mesa, id_mesero, id_cliente, num_personas, origen, estado, fecha) VALUES (4, 13, 1, NULL, 5, 'mesero', 'pagada', '20261206 13:45');
INSERT INTO pedidos.orden (id_orden, id_mesa, id_mesero, id_cliente, num_personas, origen, estado, fecha) VALUES (5, 17, 4, 2, 2, 'mesero', 'pagada', '20261206 14:20');
INSERT INTO pedidos.orden (id_orden, id_mesa, id_mesero, id_cliente, num_personas, origen, estado, fecha) VALUES (6, 6, 5, NULL, 4, 'mesero', 'pagada', '20261206 19:40');
SET IDENTITY_INSERT pedidos.orden OFF;

INSERT INTO pedidos.detalle_orden (id_orden, id_platillo, cantidad, precio_unitario) VALUES
(1, 8, 1, 170.00),
(1, 10, 1, 165.00),
(1, 17, 2, 35.00),
(2, 2, 1, 165.00),
(2, 5, 2, 165.00),
(2, 7, 1, 180.00),
(2, 20, 4, 50.00),
(3, 11, 1, 185.00),
(3, 12, 1, 175.00),
(3, 15, 1, 180.00),
(3, 18, 3, 40.00),
(4, 1, 2, 110.00),
(4, 3, 1, 145.00),
(4, 9, 2, 195.00),
(4, 20, 5, 50.00),
(5, 4, 1, 135.00),
(5, 16, 1, 175.00),
(5, 21, 1, 35.00),
(5, 23, 1, 55.00),
(6, 6, 2, 150.00),
(6, 13, 1, 155.00),
(6, 14, 1, 185.00),
(6, 19, 4, 45.00);

SET IDENTITY_INSERT pedidos.cuenta ON;
INSERT INTO pedidos.cuenta (id_cuenta, id_orden, subtotal, descuento_pct, monto_descuento, propina_pct, monto_propina, total, fecha) VALUES (1, 1, 405.00, 0, 0.00, 10, 40.50, 445.50, '20261205 14:10');
INSERT INTO pedidos.cuenta (id_cuenta, id_orden, subtotal, descuento_pct, monto_descuento, propina_pct, monto_propina, total, fecha) VALUES (2, 2, 875.00, 0, 0.00, 15, 131.25, 1006.25, '20261205 15:30');
INSERT INTO pedidos.cuenta (id_cuenta, id_orden, subtotal, descuento_pct, monto_descuento, propina_pct, monto_propina, total, fecha) VALUES (3, 3, 660.00, 5, 33.00, 10, 66.00, 693.00, '20261205 20:05');
INSERT INTO pedidos.cuenta (id_cuenta, id_orden, subtotal, descuento_pct, monto_descuento, propina_pct, monto_propina, total, fecha) VALUES (4, 4, 1005.00, 0, 0.00, 10, 100.50, 1105.50, '20261206 13:45');
INSERT INTO pedidos.cuenta (id_cuenta, id_orden, subtotal, descuento_pct, monto_descuento, propina_pct, monto_propina, total, fecha) VALUES (5, 5, 400.00, 10, 40.00, 15, 60.00, 420.00, '20261206 14:20');
INSERT INTO pedidos.cuenta (id_cuenta, id_orden, subtotal, descuento_pct, monto_descuento, propina_pct, monto_propina, total, fecha) VALUES (6, 6, 820.00, 0, 0.00, 20, 164.00, 984.00, '20261206 19:40');
SET IDENTITY_INSERT pedidos.cuenta OFF;

INSERT INTO pedidos.pago (id_cuenta, id_forma_pago, monto, recibido, ultimos4, fecha) VALUES
(1, 1, 445.50, 500.00, NULL, '20261205 14:10'),
(2, 2, 1006.25, NULL, '5512', '20261205 15:30'),
(3, 1, 693.00, 700.00, NULL, '20261205 20:05'),
(4, 2, 1105.50, NULL, '0937', '20261206 13:45'),
(5, 2, 420.00, NULL, '5512', '20261206 14:20'),
(6, 1, 984.00, 1000.00, NULL, '20261206 19:40');

INSERT INTO pedidos.comprobante (id_cuenta, tipo, folio, rfc, razon_social, uso_cfdi, fecha) VALUES
(1, 'recibo', 'R-1', NULL, NULL, NULL, '20261205 14:10'),
(2, 'recibo', 'R-2', NULL, NULL, NULL, '20261205 15:30'),
(3, 'recibo', 'R-3', NULL, NULL, NULL, '20261205 20:05'),
(4, 'recibo', 'R-4', NULL, NULL, NULL, '20261206 13:45'),
(5, 'recibo', 'R-5', NULL, NULL, NULL, '20261206 14:20'),
(6, 'recibo', 'R-6', NULL, NULL, NULL, '20261206 19:40');


-- Ana pidió factura de su consumo del 5 de diciembre
INSERT INTO pedidos.comprobante (id_cuenta, tipo, folio, rfc, razon_social, uso_cfdi, fecha) VALUES
(2, 'factura', 'F-2', 'LOPA900101AB1', 'Ana López Pérez', 'G03', '20261205 15:40');

-- Dos mesas ocupadas ahorita (órdenes abiertas de hoy)
SET IDENTITY_INSERT pedidos.orden ON;
INSERT INTO pedidos.orden (id_orden, id_mesa, id_mesero, id_cliente, num_personas, origen, estado, fecha) VALUES (7, 1, 5, NULL, 3, 'mesero', 'abierta', GETDATE());
INSERT INTO pedidos.orden (id_orden, id_mesa, id_mesero, id_cliente, num_personas, origen, estado, fecha) VALUES (8, 11, 1, NULL, 2, 'mesero', 'abierta', GETDATE());
SET IDENTITY_INSERT pedidos.orden OFF;

INSERT INTO pedidos.detalle_orden (id_orden, id_platillo, cantidad, precio_unitario) VALUES
(7, 2, 1, 165.00),
(7, 20, 3, 50.00),
(8, 12, 1, 175.00),
(8, 23, 2, 55.00);

-- ------------------------------------------------------------
-- seguridad: liga cada login (script 05) con su persona
-- ------------------------------------------------------------
INSERT INTO seguridad.usuario (login_sql, rol, id_gerente, id_mesero, id_cliente) VALUES
('admin',   'admin',   NULL, NULL, NULL),
('gerente', 'gerente', 1,    NULL, NULL),
('leo',     'mesero',  NULL, 1,    NULL),
('amaury',  'mesero',  NULL, 2,    NULL),
('gigi',    'mesero',  NULL, 3,    NULL),
('lupita',  'mesero',  NULL, 4,    NULL),
('lionel',  'mesero',  NULL, 5,    NULL),
('ana',     'cliente', NULL, NULL, 1),
('carlos',  'cliente', NULL, NULL, 2),
('sofia',   'cliente', NULL, NULL, 3);
GO

-- Revisar
SELECT * FROM personal.zona;
SELECT * FROM personal.mesero;
SELECT * FROM menu.platillo;
SELECT * FROM reservaciones.mesa;
SELECT * FROM pedidos.cuenta;
SELECT * FROM seguridad.usuario;
