# Phase 2 — EC2 Launch + Linux Administration

> **Goal:** Launch the compute server, connect over SSH, then perform every Linux-admin task the brief asks for (users/groups, permissions, packages, processes, logs, services). Docker install happens here too.
> **Covers deliverables:** Cloud VM deployment, secure SSH, systemctl, Linux administration, package management, process monitoring, system logs.

---

## 2.1 Launch the EC2 instance (console)

**Console → EC2 → Instances → Launch instances**
1. Name: `SteelTech-Web-Server`
2. AMI: **Amazon Linux 2023** (Free Tier eligible)
3. Instance type: **t2.micro** (or t3.micro) — Free Tier
4. Key pair → **Create new key pair**: name `steeltech-key`, type RSA, format `.pem` → download. **Keep it safe.**
5. **Network settings → Edit**:
   - VPC: `SteelTech-VPC`
   - Subnet: `SteelTech-Public-Subnet`
   - Auto-assign public IP: **Enable**
   - Firewall → **Select existing security group** → `steeltech-web-sg`
6. Storage: 8 GB gp3 (default, Free Tier allows up to 30 GB).
7. Launch instance.

### CLI equivalent
```bash
aws ec2 create-key-pair --key-name steeltech-key \
  --query 'KeyMaterial' --output text > steeltech-key.pem
chmod 400 steeltech-key.pem

# Get latest Amazon Linux 2023 AMI id
AMI=$(aws ssm get-parameters --names \
  /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --query 'Parameters[0].Value' --output text)

aws ec2 run-instances --image-id $AMI --instance-type t2.micro \
  --key-name steeltech-key --security-group-ids $WEB_SG --subnet-id $PUB_SUBNET \
  --associate-public-ip-address \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=SteelTech-Web-Server}]'
```

---

## 2.2 Connect over SSH

```bash
chmod 400 steeltech-key.pem
ssh -i steeltech-key.pem ec2-user@<EC2-PUBLIC-IP>
```
(Find the public IP on the instance's detail page.)

---

## 2.3 Linux Administration deliverables (run ON the instance)

### A. Update + package management
```bash
sudo dnf update -y
sudo dnf install -y git htop mariadb105   # mariadb105 gives the `mysql` client
```

### B. Users & groups
```bash
# Create an operators group and two users (mirrors the app's RBAC story)
sudo groupadd operators
sudo useradd -m -s /bin/bash -G operators steelops
sudo useradd -m -s /bin/bash -G operators,wheel steeladmin   # wheel = sudo
sudo passwd steelops      # set passwords
sudo passwd steeladmin

id steelops               # show group membership
getent group operators    # show the group
```

### C. File permissions
```bash
sudo mkdir -p /opt/steeltech
sudo chown steeladmin:operators /opt/steeltech
sudo chmod 2775 /opt/steeltech         # group-writable + setgid (new files inherit group)
ls -ld /opt/steeltech                  # screenshot this
```

### D. Process monitoring
```bash
top -bn1 | head -20        # snapshot of CPU/mem
htop                       # interactive (press q to quit)
ps aux --sort=-%mem | head # top memory consumers
free -h                    # memory
df -h                      # disk
```

### E. System logs
```bash
sudo journalctl -xe | tail -40         # recent system journal
sudo journalctl -u docker --no-pager | tail -20
sudo tail -50 /var/log/messages        # general system log
```

---

## 2.4 Install Docker + enable as a service (systemctl)

```bash
sudo dnf install -y docker
sudo systemctl enable --now docker     # enable = start on boot, now = start immediately
sudo systemctl status docker           # screenshot: active (running)
sudo usermod -aG docker ec2-user       # run docker without sudo
# log out and back in for the group to take effect
docker --version

# Install docker compose v2 plugin
sudo mkdir -p /usr/local/lib/docker/cli-plugins
sudo curl -SL https://github.com/docker/compose/releases/latest/download/docker-compose-linux-x86_64 \
  -o /usr/local/lib/docker/cli-plugins/docker-compose
sudo chmod +x /usr/local/lib/docker/cli-plugins/docker-compose
docker compose version
```

### Demonstrate service management (systemctl) — required
```bash
sudo systemctl stop docker
sudo systemctl start docker
sudo systemctl restart docker
sudo systemctl is-enabled docker       # enabled
```

---

### ✅ Phase 2 checklist
- [ ] EC2 `SteelTech-Web-Server` running in public subnet, web-sg attached
- [ ] SSH works with `steeltech-key.pem`
- [ ] Users/groups created (`steelops`, `steeladmin`, `operators`)
- [ ] `/opt/steeltech` permissions set (setgid)
- [ ] Docker installed, `enable --now`, status active

**Screenshots:** instance running state, `ssh` prompt, `id steelops`, `ls -ld /opt/steeltech`, `systemctl status docker`, `top`/`htop`.

➡️ Next: `03-rds-mysql.md`
