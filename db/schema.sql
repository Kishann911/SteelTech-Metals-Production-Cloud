-- ============================================================================
-- SteelTech Metals Production Cloud  --  Database Schema (MySQL 8.x / RDS)
-- Load with:  mysql -h <RDS-ENDPOINT> -u admin -p steeltech_db < db/schema.sql
-- ----------------------------------------------------------------------------
-- Demonstrates: operational records, referential integrity (FKs), auditability,
-- multi-region/expansion readiness (region_id on core tables), RBAC (users.role),
-- and an approval-chain workflow (approvals table).
-- ============================================================================

-- Run against the database created in docs/03 (Initial database name: steeltech_db)
CREATE DATABASE IF NOT EXISTS steeltech_db
  CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE steeltech_db;

-- Idempotent re-load: drop children before parents (FK order)
SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS audit_log;
DROP TABLE IF EXISTS approvals;
DROP TABLE IF EXISTS quality_control;
DROP TABLE IF EXISTS finished_goods;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS production_heats;
DROP TABLE IF EXISTS raw_materials;
DROP TABLE IF EXISTS furnaces;
DROP TABLE IF EXISTS users;
DROP TABLE IF EXISTS regions;
SET FOREIGN_KEY_CHECKS = 1;

-- ----------------------------------------------------------------------------
-- regions  --  supports the "scalability & expansion management" deliverable
-- ----------------------------------------------------------------------------
CREATE TABLE regions (
  id          INT AUTO_INCREMENT PRIMARY KEY,
  code        VARCHAR(10)  NOT NULL UNIQUE,      -- e.g. MUM, PUN, CHE
  name        VARCHAR(100) NOT NULL,
  created_at  TIMESTAMP    DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- users  --  RBAC: admin / manager / operator  (passwords are werkzeug hashes)
-- ----------------------------------------------------------------------------
CREATE TABLE users (
  id             INT AUTO_INCREMENT PRIMARY KEY,
  username       VARCHAR(50)  NOT NULL UNIQUE,
  password_hash  VARCHAR(255) NOT NULL,
  full_name      VARCHAR(120) NOT NULL,
  role           ENUM('admin','manager','operator') NOT NULL DEFAULT 'operator',
  region_id      INT NULL,
  is_active      TINYINT(1) NOT NULL DEFAULT 1,
  created_at     TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_users_region FOREIGN KEY (region_id) REFERENCES regions(id)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- furnaces  --  production assets per region
-- ----------------------------------------------------------------------------
CREATE TABLE furnaces (
  id              INT AUTO_INCREMENT PRIMARY KEY,
  name            VARCHAR(60) NOT NULL,
  region_id       INT NOT NULL,
  capacity_tonnes DECIMAL(8,2) NOT NULL,
  status          ENUM('online','maintenance','offline') NOT NULL DEFAULT 'online',
  CONSTRAINT fk_furnace_region FOREIGN KEY (region_id) REFERENCES regions(id)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- production_heats  --  core operational record (one melt/heat per furnace)
-- ----------------------------------------------------------------------------
CREATE TABLE production_heats (
  id               INT AUTO_INCREMENT PRIMARY KEY,
  heat_no          VARCHAR(30) NOT NULL UNIQUE,
  furnace_id       INT NOT NULL,
  grade            VARCHAR(30) NOT NULL,           -- steel grade e.g. EN8, SS304
  planned_tonnage  DECIMAL(8,2) NOT NULL,
  actual_tonnage   DECIMAL(8,2) NULL,
  temperature_c    INT NULL,                       -- tapping temperature
  status           ENUM('planned','in_progress','completed','rejected')
                     NOT NULL DEFAULT 'planned',
  operator_id      INT NULL,
  region_id        INT NOT NULL,
  started_at       DATETIME NULL,
  completed_at     DATETIME NULL,
  created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_heat_furnace  FOREIGN KEY (furnace_id)  REFERENCES furnaces(id),
  CONSTRAINT fk_heat_operator FOREIGN KEY (operator_id) REFERENCES users(id),
  CONSTRAINT fk_heat_region   FOREIGN KEY (region_id)   REFERENCES regions(id),
  INDEX idx_heat_status (status),
  INDEX idx_heat_region (region_id)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- raw_materials  --  inventory with reorder thresholds
-- ----------------------------------------------------------------------------
CREATE TABLE raw_materials (
  id            INT AUTO_INCREMENT PRIMARY KEY,
  name          VARCHAR(80) NOT NULL,              -- Iron Ore, Coke, Limestone...
  category      VARCHAR(40) NOT NULL,
  quantity      DECIMAL(12,2) NOT NULL DEFAULT 0,
  unit          VARCHAR(15) NOT NULL DEFAULT 'tonnes',
  reorder_level DECIMAL(12,2) NOT NULL DEFAULT 0,
  region_id     INT NOT NULL,
  updated_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_material_region FOREIGN KEY (region_id) REFERENCES regions(id)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- finished_goods  --  coils / billets / plates / rods produced from a heat
-- ----------------------------------------------------------------------------
CREATE TABLE finished_goods (
  id            INT AUTO_INCREMENT PRIMARY KEY,
  product_type  ENUM('coil','billet','plate','rod') NOT NULL,
  grade         VARCHAR(30) NOT NULL,
  weight_tonnes DECIMAL(8,2) NOT NULL,
  heat_id       INT NULL,
  status        ENUM('in_stock','reserved','shipped') NOT NULL DEFAULT 'in_stock',
  location      VARCHAR(60) NULL,
  region_id     INT NOT NULL,
  created_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_fg_heat   FOREIGN KEY (heat_id)   REFERENCES production_heats(id),
  CONSTRAINT fk_fg_region FOREIGN KEY (region_id) REFERENCES regions(id),
  INDEX idx_fg_status (status)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- orders  --  customer orders, drive the approval workflow
-- ----------------------------------------------------------------------------
CREATE TABLE orders (
  id              INT AUTO_INCREMENT PRIMARY KEY,
  order_no        VARCHAR(30) NOT NULL UNIQUE,
  customer        VARCHAR(120) NOT NULL,
  product_type    ENUM('coil','billet','plate','rod') NOT NULL,
  grade           VARCHAR(30) NOT NULL,
  quantity_tonnes DECIMAL(10,2) NOT NULL,
  status          ENUM('draft','submitted','approved','rejected','fulfilled')
                    NOT NULL DEFAULT 'draft',
  created_by      INT NOT NULL,
  approved_by     INT NULL,
  region_id       INT NOT NULL,
  created_at      TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  decided_at      DATETIME NULL,
  CONSTRAINT fk_order_creator  FOREIGN KEY (created_by)  REFERENCES users(id),
  CONSTRAINT fk_order_approver FOREIGN KEY (approved_by) REFERENCES users(id),
  CONSTRAINT fk_order_region   FOREIGN KEY (region_id)   REFERENCES regions(id),
  INDEX idx_order_status (status)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- quality_control  --  QC tests tied to a heat (pass/fail vs spec)
-- ----------------------------------------------------------------------------
CREATE TABLE quality_control (
  id           INT AUTO_INCREMENT PRIMARY KEY,
  heat_id      INT NOT NULL,
  test_type    VARCHAR(60) NOT NULL,               -- Tensile, Carbon %, Hardness...
  result_value DECIMAL(10,3) NOT NULL,
  spec_min     DECIMAL(10,3) NULL,
  spec_max     DECIMAL(10,3) NULL,
  status       ENUM('pass','fail','pending') NOT NULL DEFAULT 'pending',
  inspector_id INT NULL,
  tested_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_qc_heat      FOREIGN KEY (heat_id)      REFERENCES production_heats(id),
  CONSTRAINT fk_qc_inspector FOREIGN KEY (inspector_id) REFERENCES users(id)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- approvals  --  generic approval-chain workflow log (orders today, extensible)
-- ----------------------------------------------------------------------------
CREATE TABLE approvals (
  id           INT AUTO_INCREMENT PRIMARY KEY,
  entity_type  VARCHAR(30) NOT NULL,               -- 'order'
  entity_id    INT NOT NULL,
  requested_by INT NOT NULL,
  decided_by   INT NULL,
  status       ENUM('pending','approved','rejected') NOT NULL DEFAULT 'pending',
  comment      VARCHAR(255) NULL,
  created_at   TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  decided_at   DATETIME NULL,
  CONSTRAINT fk_appr_requester FOREIGN KEY (requested_by) REFERENCES users(id),
  CONSTRAINT fk_appr_decider   FOREIGN KEY (decided_by)   REFERENCES users(id),
  INDEX idx_appr_status (status)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- audit_log  --  immutable trail for every write (auditability / compliance)
-- ----------------------------------------------------------------------------
CREATE TABLE audit_log (
  id          INT AUTO_INCREMENT PRIMARY KEY,
  user_id     INT NULL,
  username    VARCHAR(50) NULL,
  action      VARCHAR(60) NOT NULL,                -- CREATE_HEAT, APPROVE_ORDER...
  entity_type VARCHAR(30) NULL,
  entity_id   INT NULL,
  details     VARCHAR(255) NULL,
  ip_address  VARCHAR(45) NULL,
  created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  INDEX idx_audit_user (user_id),
  INDEX idx_audit_created (created_at)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- v_kpi_by_region  --  view powering the executive rollup portal
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_kpi_by_region AS
SELECT r.id AS region_id, r.code, r.name,
  (SELECT COALESCE(SUM(actual_tonnage),0) FROM production_heats h
     WHERE h.region_id = r.id AND h.status='completed')          AS tonnes_produced,
  (SELECT COUNT(*) FROM production_heats h
     WHERE h.region_id = r.id)                                   AS total_heats,
  (SELECT COUNT(*) FROM orders o
     WHERE o.region_id = r.id AND o.status='submitted')          AS orders_pending,
  (SELECT COALESCE(SUM(weight_tonnes),0) FROM finished_goods f
     WHERE f.region_id = r.id AND f.status='in_stock')           AS stock_tonnes
FROM regions r;

SELECT 'schema loaded' AS status;
