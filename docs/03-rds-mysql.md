# Phase 3 — RDS MySQL Database

> **Goal:** Stand up a managed MySQL database in the **private** subnets, reachable **only** from the EC2 web server, then load the SteelTech schema.
> **Covers deliverables:** Cloud databases (MySQL/MariaDB), operational records, backup & recovery readiness.

---

## 3.1 Create a DB subnet group (console)

RDS needs a subnet group spanning **two AZs** (that's why Phase 1 made two private subnets).

**Console → RDS → Subnet groups → Create DB subnet group**
- Name: `steeltech-db-subnet-group`
- VPC: `SteelTech-VPC`
- Add AZs `ap-southeast-2a` and `ap-southeast-2b`
- Add subnets: `SteelTech-Private-Subnet-A` (10.0.2.0/24) and `SteelTech-Private-Subnet-B` (10.0.3.0/24)
- Create.

---

## 3.2 Create the RDS instance

**Console → RDS → Databases → Create database**
- Method: **Standard create**
- Engine: **MySQL** (8.x)
- Template: **Free tier**
- DB instance identifier: `steeltech-db`
- Master username: `admin`
- Master password: set a strong one — **write it down** (e.g. `SteelTech#2026`)
- Instance class: `db.t3.micro` (Free Tier)
- Storage: 20 GB gp3, **disable** storage autoscaling (avoid surprise cost)
- **Connectivity:**
  - VPC: `SteelTech-VPC`
  - DB subnet group: `steeltech-db-subnet-group`
  - Public access: **No**  ← important
  - VPC security group: **Choose existing → `steeltech-db-sg`** (remove `default`)
  - AZ: `ap-southeast-2a`
- Additional config → Initial database name: `steeltech_db`
- Backup: keep automated backups (1–7 days) — this is your **RPO** story.
- Create database. Wait ~5–10 min until **Available**, then copy the **Endpoint** (e.g. `steeltech-db.xxxx.ap-southeast-2.rds.amazonaws.com`).

---

## 3.3 Connect from EC2 (proves private connectivity)

SSH into the EC2 box, then:
```bash
mysql -h <RDS-ENDPOINT> -u admin -p
# enter the master password
```
You should land at the `MySQL>` prompt. (Trying this from your laptop will **fail** — that's correct; the DB is private and only the web SG can reach it.)

```sql
SHOW DATABASES;        -- you should see steeltech_db
USE steeltech_db;
```

---

## 3.4 Load the schema + seed data

I'm generating `db/schema.sql` (tables) and `db/seed.sql` (demo steel-plant data) in the app build step. Once they're on the EC2 box (via git clone / scp in Phase 6), load them:

```bash
mysql -h <RDS-ENDPOINT> -u admin -p steeltech_db < db/schema.sql
mysql -h <RDS-ENDPOINT> -u admin -p steeltech_db < db/seed.sql

# verify
mysql -h <RDS-ENDPOINT> -u admin -p steeltech_db -e "SHOW TABLES; SELECT COUNT(*) FROM production_heats;"
```

> **Local-MySQL fallback (allowed by the brief):** if RDS free tier is unavailable, run `docker run --name steeltech-mysql -e MYSQL_ROOT_PASSWORD=... -e MYSQL_DATABASE=steeltech_db -p 3306:3306 -d mysql:8` on the EC2 box and point the app at `localhost`. RDS scores higher — prefer it.

---

## 3.5 Backup & recovery (DR readiness — required)

- **Automated backups:** already on (set retention 7 days). Note the **backup window**.
- **Manual snapshot:** RDS → Databases → `steeltech-db` → Actions → **Take snapshot** (`steeltech-db-snap-1`). This is your point-in-time recovery demo.
- **Logical backup to S3:** the `scripts/backup.sh` I'm building runs `mysqldump` → gzip → uploads to S3 on a nightly cron (Phase 9). That's the application-level backup story.
- **RPO/RTO for the report:** RPO ≈ 5 min (RDS automated backups + binlog) / 24 h (nightly dump); RTO ≈ time to restore snapshot (~10–20 min). You'll write these numbers in the pricing/DR doc.

---

### ✅ Phase 3 checklist
- [ ] DB subnet group across 2 AZs
- [ ] `steeltech-db` (MySQL, db.t3.micro, **not public**, `steeltech-db-sg`)
- [ ] `mysql -h <endpoint>` connects **from EC2** (and fails from laptop — by design)
- [ ] `steeltech_db` schema + seed loaded
- [ ] One manual snapshot taken

**Screenshots:** RDS instance "Available" with endpoint, connectivity tab showing "Publicly accessible: No" + `steeltech-db-sg`, `SHOW TABLES` output, the manual snapshot.

➡️ Next: I hand you `04-deploy.md`, `05-s3.md`, `06-cloudwatch.md`, `07-iam-roles.md` after the app is built. The app, Dockerfiles, SQL, and shell scripts are being generated now.
