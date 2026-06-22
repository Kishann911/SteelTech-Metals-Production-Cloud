#!/usr/bin/env bash
# =============================================================================
# SteelTech Metals Production Cloud — Phase 2 Linux Administration deliverables
# Run this INSIDE the EC2 instance after SSH:
#   ssh -i ~/.ssh/steeltech/steeltech-key.pem ec2-user@<EC2-PUBLIC-IP>
#   curl/scp this file over, then:  bash linux-admin-setup.sh
#
# Demonstrates: package mgmt, users/groups, file permissions, process
# monitoring, system logs, Docker install + service management (systemctl).
# Designed for Amazon Linux 2023. Safe to re-run (idempotent where practical).
# =============================================================================
set -uo pipefail

line() { echo; echo "==================== $1 ===================="; echo; }

# -----------------------------------------------------------------------------
line "A. PACKAGE MANAGEMENT — update + install tools"
sudo dnf update -y
sudo dnf install -y git htop mariadb105   # mariadb105 provides the `mysql` client

# -----------------------------------------------------------------------------
line "B. USERS & GROUPS — operators group + two users (mirrors app RBAC)"
sudo groupadd -f operators
id steelops   &>/dev/null || sudo useradd -m -s /bin/bash -G operators steelops
id steeladmin &>/dev/null || sudo useradd -m -s /bin/bash -G operators,wheel steeladmin
echo "--- group membership ---"
id steelops
id steeladmin
getent group operators
echo "NOTE: set passwords interactively when you want login:"
echo "  sudo passwd steelops ; sudo passwd steeladmin"

# -----------------------------------------------------------------------------
line "C. FILE PERMISSIONS — shared app dir, setgid so group is inherited"
sudo mkdir -p /opt/steeltech
sudo chown steeladmin:operators /opt/steeltech
sudo chmod 2775 /opt/steeltech     # rwxrwsr-x : group-writable + setgid
ls -ld /opt/steeltech              # <-- screenshot this

# -----------------------------------------------------------------------------
line "D. PROCESS MONITORING — CPU / memory / disk snapshots"
echo "--- top (snapshot) ---";        top -bn1 | head -15
echo "--- top memory consumers ---";  ps aux --sort=-%mem | head -6
echo "--- memory ---";                free -h
echo "--- disk ---";                  df -h /
# (htop is installed for interactive demo: run `htop`, press q to quit)

# -----------------------------------------------------------------------------
line "E. SYSTEM LOGS — journalctl + /var/log"
sudo journalctl --no-pager -p err -b | tail -15 || true
echo "--- recent system messages ---"
sudo tail -15 /var/log/messages 2>/dev/null || sudo journalctl --no-pager | tail -15

# -----------------------------------------------------------------------------
line "F. DOCKER — install + enable as a service (systemctl)"
sudo dnf install -y docker
sudo systemctl enable --now docker
sudo usermod -aG docker ec2-user   # run docker without sudo (re-login to apply)

# docker compose v2 plugin
sudo mkdir -p /usr/local/lib/docker/cli-plugins
sudo curl -SL https://github.com/docker/compose/releases/latest/download/docker-compose-linux-x86_64 \
  -o /usr/local/lib/docker/cli-plugins/docker-compose
sudo chmod +x /usr/local/lib/docker/cli-plugins/docker-compose

echo "--- docker version ---";  sudo docker --version
echo "--- compose version ---"; docker compose version 2>/dev/null || sudo docker compose version

# -----------------------------------------------------------------------------
line "G. SERVICE MANAGEMENT DEMO (systemctl) — required deliverable"
sudo systemctl status docker --no-pager | head -8   # <-- screenshot: active (running)
sudo systemctl is-enabled docker                    # -> enabled (starts on boot)

line "DONE — Phase 2 Linux administration complete"
echo "Screenshots to capture:"
echo "  * id steelops / getent group operators"
echo "  * ls -ld /opt/steeltech"
echo "  * top / free -h / df -h"
echo "  * systemctl status docker"
echo "Re-login (exit + ssh back in) so the 'docker' group applies, then: docker ps"
