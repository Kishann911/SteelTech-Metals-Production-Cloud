-- ============================================================================
-- SteelTech Metals Production Cloud  --  Seed / demo data
-- Load AFTER schema.sql:
--   mysql -h <RDS-ENDPOINT> -u admin -p steeltech_db < db/seed.sql
-- ----------------------------------------------------------------------------
-- Login credentials (demo):
--   admin    / admin123      (role: admin)
--   manager  / manager123    (role: manager)
--   operator / operator123   (role: operator)
-- Password hashes are werkzeug pbkdf2:sha256 — verified by the Flask app.
-- ============================================================================
USE steeltech_db;

SET FOREIGN_KEY_CHECKS = 0;
TRUNCATE TABLE audit_log;
TRUNCATE TABLE approvals;
TRUNCATE TABLE quality_control;
TRUNCATE TABLE finished_goods;
TRUNCATE TABLE orders;
TRUNCATE TABLE production_heats;
TRUNCATE TABLE raw_materials;
TRUNCATE TABLE furnaces;
TRUNCATE TABLE users;
TRUNCATE TABLE regions;
SET FOREIGN_KEY_CHECKS = 1;

-- regions ---------------------------------------------------------------------
INSERT INTO regions (id, code, name) VALUES
  (1, 'MUM', 'Mumbai Plant (West)'),
  (2, 'PUN', 'Pune Plant (West)'),
  (3, 'CHE', 'Chennai Plant (South)');

-- users (RBAC) ----------------------------------------------------------------
INSERT INTO users (id, username, password_hash, full_name, role, region_id) VALUES
  (1, 'admin',    'pbkdf2:sha256:600000$eb2613b07d764b8b$c544cc698e89e45cc4ed717b08ff250c30e0f45c2bdc024b62ae0e5b722c20c3', 'System Administrator', 'admin',    1),
  (2, 'manager',  'pbkdf2:sha256:600000$b011998835aeb125$dc35b5b0a7746da43de54cdc3c77135eea819abcce1cef732f3e0e518147ab1d', 'Plant Manager',        'manager',  1),
  (3, 'operator', 'pbkdf2:sha256:600000$9156e72977a4e407$5a862d6b62647e29cee543a5470d78ab3e755ff78756b9b1c52c9ae11afb6318', 'Furnace Operator',     'operator', 1);

-- furnaces --------------------------------------------------------------------
INSERT INTO furnaces (id, name, region_id, capacity_tonnes, status) VALUES
  (1, 'EAF-1 (Electric Arc)',  1, 120.00, 'online'),
  (2, 'EAF-2 (Electric Arc)',  1, 120.00, 'maintenance'),
  (3, 'BOF-1 (Basic Oxygen)',  2, 150.00, 'online'),
  (4, 'IF-1 (Induction)',      3,  60.00, 'online');

-- production_heats ------------------------------------------------------------
INSERT INTO production_heats
  (heat_no, furnace_id, grade, planned_tonnage, actual_tonnage, temperature_c, status, operator_id, region_id, started_at, completed_at) VALUES
  ('HEAT-2026-0001', 1, 'EN8',   100.00, 98.50,  1620, 'completed',   3, 1, '2026-06-18 06:00:00', '2026-06-18 07:10:00'),
  ('HEAT-2026-0002', 1, 'SS304', 110.00, 109.20, 1650, 'completed',   3, 1, '2026-06-18 08:00:00', '2026-06-18 09:15:00'),
  ('HEAT-2026-0003', 3, 'EN19',  140.00, NULL,   NULL, 'in_progress', 3, 2, '2026-06-21 05:30:00', NULL),
  ('HEAT-2026-0004', 4, 'IS2062',55.00,  NULL,   NULL, 'planned',     3, 3, NULL,                  NULL),
  ('HEAT-2026-0005', 1, 'EN8',   100.00, 0.00,   1480, 'rejected',    3, 1, '2026-06-19 10:00:00', '2026-06-19 10:25:00');

-- raw_materials ---------------------------------------------------------------
INSERT INTO raw_materials (name, category, quantity, unit, reorder_level, region_id) VALUES
  ('Iron Ore Lumps',   'Ore',        4200.00, 'tonnes', 1500.00, 1),
  ('Coking Coal',      'Fuel',        180.00, 'tonnes',  500.00, 1),   -- below reorder
  ('Limestone',        'Flux',        950.00, 'tonnes',  400.00, 1),
  ('Steel Scrap',      'Scrap',      2600.00, 'tonnes', 1000.00, 2),
  ('Ferro Manganese',  'Alloy',        45.00, 'tonnes',   60.00, 1),   -- below reorder
  ('Dolomite',         'Flux',        320.00, 'tonnes',  150.00, 3);

-- finished_goods --------------------------------------------------------------
INSERT INTO finished_goods (product_type, grade, weight_tonnes, heat_id, status, location, region_id) VALUES
  ('coil',   'EN8',   45.00, 1, 'in_stock', 'Yard A-1', 1),
  ('billet', 'EN8',   30.00, 1, 'shipped',  'Yard A-2', 1),
  ('plate',  'SS304', 60.00, 2, 'in_stock', 'Yard B-1', 1),
  ('coil',   'SS304', 40.00, 2, 'reserved', 'Yard B-2', 1),
  ('rod',    'IS2062',25.00, NULL, 'in_stock','Yard C-1', 3);

-- orders (workflow: 'submitted' rows await manager approval) -------------------
INSERT INTO orders (order_no, customer, product_type, grade, quantity_tonnes, status, created_by, region_id) VALUES
  ('ORD-2026-1001', 'Tata Motors',        'coil',   'EN8',   200.00, 'submitted', 3, 1),
  ('ORD-2026-1002', 'L&T Construction',   'plate',  'IS2062',350.00, 'submitted', 3, 2),
  ('ORD-2026-1003', 'Mahindra Auto',      'billet', 'EN19',  120.00, 'draft',     3, 1);
INSERT INTO orders (order_no, customer, product_type, grade, quantity_tonnes, status, created_by, approved_by, region_id, decided_at) VALUES
  ('ORD-2026-1000', 'Bajaj Auto',         'coil',   'SS304', 150.00, 'approved',  3, 2, 1, '2026-06-20 11:00:00');

-- approvals (mirror the submitted/approved orders) ----------------------------
INSERT INTO approvals (entity_type, entity_id, requested_by, decided_by, status, comment, decided_at) VALUES
  ('order', 4, 3, 2, 'approved', 'Stock available, approved.', '2026-06-20 11:00:00'),
  ('order', 1, 3, NULL, 'pending', NULL, NULL),
  ('order', 2, 3, NULL, 'pending', NULL, NULL);

-- quality_control -------------------------------------------------------------
INSERT INTO quality_control (heat_id, test_type, result_value, spec_min, spec_max, status, inspector_id) VALUES
  (1, 'Carbon %',         0.420, 0.350, 0.450, 'pass', 2),
  (1, 'Tensile (MPa)',  560.000, 540.000, 700.000,'pass', 2),
  (2, 'Chromium %',      18.200, 18.000, 20.000, 'pass', 2),
  (5, 'Carbon %',         0.620, 0.350, 0.450, 'fail', 2),   -- caused heat rejection
  (3, 'Tensile (MPa)',    0.000, 540.000, 700.000,'pending', 2);

-- audit_log (seed examples; app appends live) ---------------------------------
INSERT INTO audit_log (user_id, username, action, entity_type, entity_id, details, ip_address) VALUES
  (3, 'operator', 'CREATE_HEAT',   'heat',  1, 'HEAT-2026-0001 created', '10.0.1.50'),
  (2, 'manager',  'APPROVE_ORDER', 'order', 4, 'ORD-2026-1000 approved',  '10.0.1.51');

SELECT 'seed loaded' AS status,
  (SELECT COUNT(*) FROM users)            AS users,
  (SELECT COUNT(*) FROM production_heats) AS heats,
  (SELECT COUNT(*) FROM orders)           AS orders;
