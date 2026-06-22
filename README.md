# SteelTech Metals Production Cloud — AWS Case Study (#77)

A small **Steel & Metals Production Management Portal** (Flask + MySQL + Docker) deployed on AWS to demonstrate cloud infrastructure, networking, security, monitoring, and automation.

**Domain:** Steel & Metals Manufacturing · **Region:** ap-southeast-2 (Sydney) · **Stack:** Python Flask + Gunicorn + Nginx + MySQL/RDS + Docker

## Repo layout
```
docs/      Step-by-step AWS console + CLI command sheets (one per phase)
app/       Flask application (portal + dashboard + RBAC + S3/CloudWatch)
db/        schema.sql + seed.sql (steel-plant data)
scripts/   deploy.sh, backup.sh, health_check.sh, setup_webserver.sh
diagrams/  architecture diagram + cost estimate
```

## Run the app locally (before any AWS work)
```bash
cd app
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env            # set DB_* to your MySQL/RDS, leave S3_BUCKET blank for now

# load the database (local MySQL or RDS endpoint)
mysql -h <host> -u admin -p < ../db/schema.sql
mysql -h <host> -u admin -p < ../db/seed.sql

python app.py                   # dev server on http://localhost:5000
# prod:  gunicorn -w 3 -b 0.0.0.0:8000 wsgi:app
```
Demo logins: `admin/admin123` · `manager/manager123` · `operator/operator123`.

## Build order (follow docs/ in sequence)
| # | Doc | Phase | Status |
|---|-----|-------|--------|
| 0 | `docs/00-prerequisites-and-iam.md` | Account, billing safety, IAM admin | 📄 ready |
| 1 | `docs/01-vpc-networking.md` | VPC, subnets, IGW, security groups | 📄 ready |
| 2 | `docs/02-ec2-and-linux-admin.md` | EC2, SSH, Linux admin, Docker | 📄 ready |
| 3 | `docs/03-rds-mysql.md` | RDS MySQL, schema, backups | 📄 ready |
| 4 | `docs/04-deploy.md` | Git/SCP deploy, Docker, Nginx, systemctl | 📄 ready |
| 5 | `docs/05-s3.md` | S3 bucket, reports/backups | 📄 ready |
| 6 | `docs/06-cloudwatch.md` | Metrics, logs, alarms, dashboard | 📄 ready |
| 7 | `docs/07-iam-roles-and-automation.md` | EC2 role, cron, scripts | 📄 ready |
| 8 | `docs/08-pricing-and-dr.md` | Cost estimate, RPO/RTO, TCO | 📄 ready |

> App, `db/`, Docker stack, `scripts/`, all 9 docs, and `diagrams/architecture.md` are built. Region: **`ap-southeast-2` (Sydney)**.

## Deliverables coverage map
| Requirement | Where demonstrated |
|-------------|--------------------|
| Cloud Architecture | VPC + EC2 + RDS + S3 across AZs (docs 1–3), diagram |
| Linux Administration | docs/02 (users, perms, packages, logs, cron) |
| EC2/VM Deployment | docs/02, docs/04 (SSH, systemctl, SCP, Git) |
| MySQL/MariaDB | docs/03 + db/ |
| Docker | app/Dockerfile, docker-compose.yml, docs/04 |
| VPC & Networking | docs/01 |
| Monitoring | docs/06 (CloudWatch) |
| Automation | scripts/ + cron (docs/07) |
| Pricing | docs/08 + diagrams/ |
| Reporting Dashboards | app/ (KPI dashboard, RBAC, reports→S3) |
| IAM Security | docs/00 + docs/07 |
```
# SteelTech-Metals-Production-Cloud
