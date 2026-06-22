# Phase 4 — Deploy the App to EC2 (Git · Docker · Nginx · systemctl)

> **Goal:** Get the containerized SteelTech portal running on the live instance **`i-04afd0ed985051971`** (`32.236.79.101`), served by nginx on port 80, talking to RDS.
> **Covers deliverables:** Cloud VM deployment, SCP/Git file deployment, Docker + Docker Hub, multi-container orchestration, `systemctl` service management.

Prereqs: Phases 1–3 done (VPC, EC2 running, RDS **Available**). SSH in:
```bash
ssh -i ~/.ssh/steeltech-key.pem ec2-user@32.236.79.101
```

---

## 4.1 Get the code onto the box

**Option A — Git (recommended):**
```bash
sudo dnf install -y git
sudo git clone <YOUR_REPO_URL> /opt/steeltech     # or your fork/zip
sudo chown -R ec2-user:ec2-user /opt/steeltech
```

**Option B — SCP from your laptop** (run locally, not on the box):
```bash
cd /Users/kishann/Documents/SEM-4/AWS
scp -i ~/.ssh/steeltech-key.pem -r ./* ec2-user@32.236.79.101:/tmp/steeltech
ssh -i ~/.ssh/steeltech-key.pem ec2-user@32.236.79.101 'sudo mv /tmp/steeltech /opt/steeltech'
```

---

## 4.2 Configure `app/.env`

```bash
cd /opt/steeltech
cp app/.env.example app/.env
nano app/.env
```
Fill in (real values for this project):
```ini
SECRET_KEY=<paste output of: python3 -c "import secrets;print(secrets.token_hex(32))">
DB_HOST=<your RDS endpoint, e.g. steeltech-db.xxxxxx.ap-southeast-2.rds.amazonaws.com>
DB_PORT=3306
DB_USER=admin
DB_PASSWORD=<your RDS master password>
DB_NAME=steeltech_db
AWS_REGION=ap-southeast-2
S3_BUCKET=steeltech-reports-346589946389
APP_REGION=SYD
REPORT_DIR=/tmp/steeltech-reports
```
> `.env` is git-ignored and excluded from the Docker image — it never leaves the box.

---

## 4.3 Load schema + seed into RDS (once)

```bash
sudo dnf install -y mariadb105      # provides the mysql client
mysql -h $DB_HOST -u admin -p < db/schema.sql
mysql -h $DB_HOST -u admin -p < db/seed.sql
mysql -h $DB_HOST -u admin -p steeltech_db -e "SHOW TABLES; SELECT COUNT(*) FROM production_heats;"
```

---

## 4.4 Provision the host + bring up the stack

```bash
sudo bash scripts/setup_webserver.sh        # docker+compose+git, disables host nginx, installs systemd unit
sudo systemctl start steeltech              # brings up nginx + web containers
systemctl status steeltech                  # <- screenshot: active (running)
docker compose -f /opt/steeltech/docker-compose.yml ps
curl -s localhost/healthz                   # {"db":true,"region":"SYD","status":"ok"}
```
`setup_webserver.sh` disables the user-data landing-page nginx so the **nginx container** owns port 80.

---

## 4.5 Push the image to Docker Hub (covers "pull images from Docker Hub")

```bash
docker login                                # your Docker Hub creds
DOCKERHUB_USER=<you> docker compose build
DOCKERHUB_USER=<you> docker compose push    # pushes <you>/steeltech-web:latest
```
On any fresh host you can then **pull instead of build**:
```bash
DOCKERHUB_USER=<you> docker compose pull && docker compose up -d
```
(The `nginx` and `mysql` images are already pulled from Docker Hub — that alone satisfies the pull-from-Hub line.)

---

## 4.6 Verify + demonstrate Docker lifecycle

Browse to **http://32.236.79.101** → log in as `admin / admin123`. Click through Dashboard, Approvals, Reports, Monitoring.

```bash
docker compose ps                 # both containers Up
docker compose logs --tail 20 web # app logs
docker exec -it steeltech-web-1 sh -c 'echo inside the container; ls'
docker compose restart web        # lifecycle
docker stats --no-stream          # live CPU/mem per container
```

## 4.7 systemctl demonstration (required)
```bash
sudo systemctl stop steeltech
sudo systemctl start steeltech
sudo systemctl restart steeltech
systemctl is-enabled steeltech    # enabled (starts on boot)
```

---

### ✅ Phase 4 checklist
- [ ] Code in `/opt/steeltech`, `app/.env` filled (S3 bucket + RDS endpoint)
- [ ] Schema + seed loaded into RDS
- [ ] `systemctl start steeltech` → `docker compose ps` shows web + nginx Up
- [ ] `http://32.236.79.101` serves the portal; all 3 logins work
- [ ] Image pushed to Docker Hub
- [ ] systemctl stop/start/restart demonstrated

**Screenshots:** `docker compose ps`, the portal dashboard in a browser, `systemctl status steeltech`, Docker Hub repo page, `curl localhost/healthz`.

➡️ Next: `05-s3.md`
