# Phase 1 — VPC & Networking

> **Goal:** Build the network the whole platform lives in: a VPC, one public subnet (for EC2) and two private subnets (for RDS), an Internet Gateway, routing, and two security groups.
> **This covers deliverables:** VPC concepts, subnets, IP addressing, public/private access, firewall rules, security groups.

```
SteelTech-VPC  10.0.0.0/16
├── Public  Subnet   10.0.1.0/24  (ap-southeast-2a)  → EC2 web server
├── Private Subnet A 10.0.2.0/24  (ap-southeast-2a)  → RDS
└── Private Subnet B 10.0.3.0/24  (ap-southeast-2b)  → RDS (subnet group needs 2 AZs)
        Internet ── IGW ── Public route table (0.0.0.0/0 → IGW)
```

You can do this two ways. **Option A (console, recommended for screenshots)** or **Option B (one CLI script)**. Do one, not both.

---

## OPTION A — Console (step by step)

### 1.1 Create the VPC
**Console → VPC → Your VPCs → Create VPC**
- Resources to create: **VPC only**
- Name tag: `SteelTech-VPC`
- IPv4 CIDR: `10.0.0.0/16`
- Create VPC.

### 1.2 Create subnets
**VPC → Subnets → Create subnet** → select `SteelTech-VPC`, then add three:

| Name | AZ | CIDR |
|------|----|------|
| `SteelTech-Public-Subnet` | ap-southeast-2a | `10.0.1.0/24` |
| `SteelTech-Private-Subnet-A` | ap-southeast-2a | `10.0.2.0/24` |
| `SteelTech-Private-Subnet-B` | ap-southeast-2b | `10.0.3.0/24` |

Then select **SteelTech-Public-Subnet → Actions → Edit subnet settings → Enable auto-assign public IPv4** → Save.

### 1.3 Internet Gateway
**VPC → Internet gateways → Create** → name `SteelTech-IGW` → Create.
Select it → **Actions → Attach to VPC** → `SteelTech-VPC`.

### 1.4 Public route table
**VPC → Route tables → Create route table** → name `SteelTech-Public-RT`, VPC `SteelTech-VPC` → Create.
- Select it → **Routes tab → Edit routes → Add route**: Destination `0.0.0.0/0`, Target **Internet Gateway → SteelTech-IGW** → Save.
- **Subnet associations tab → Edit → tick `SteelTech-Public-Subnet`** → Save.

> The private subnets stay on the default (main) route table with no internet route — that's what makes them private. RDS doesn't need outbound internet.

### 1.5 Security groups
**VPC → Security groups → Create security group** (do this twice):

**`steeltech-web-sg`** (VPC: SteelTech-VPC) — inbound rules:
| Type | Port | Source | Why |
|------|------|--------|-----|
| SSH | 22 | **My IP** | Admin SSH (your IP only) |
| HTTP | 80 | `0.0.0.0/0` | Web app |
| HTTPS | 443 | `0.0.0.0/0` | Web app (TLS, optional) |

**`steeltech-db-sg`** (VPC: SteelTech-VPC) — inbound rules:
| Type | Port | Source | Why |
|------|------|--------|-----|
| MYSQL/Aurora | 3306 | **Custom → `steeltech-web-sg`** | Only the web server may reach the DB |

> Setting the DB source to the *web SG* (not an IP) is the key security concept the graders look for: the database is only reachable from the app tier.

---

## OPTION B — CLI (one shot, faster)

```bash
# 1. VPC
VPC_ID=$(aws ec2 create-vpc --cidr-block 10.0.0.0/16 \
  --tag-specifications 'ResourceType=vpc,Tags=[{Key=Name,Value=SteelTech-VPC}]' \
  --query 'Vpc.VpcId' --output text)
aws ec2 modify-vpc-attribute --vpc-id $VPC_ID --enable-dns-hostnames

# 2. Subnets
PUB_SUBNET=$(aws ec2 create-subnet --vpc-id $VPC_ID --cidr-block 10.0.1.0/24 \
  --availability-zone ap-southeast-2a \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=SteelTech-Public-Subnet}]' \
  --query 'Subnet.SubnetId' --output text)
PRIV_A=$(aws ec2 create-subnet --vpc-id $VPC_ID --cidr-block 10.0.2.0/24 \
  --availability-zone ap-southeast-2a \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=SteelTech-Private-Subnet-A}]' \
  --query 'Subnet.SubnetId' --output text)
PRIV_B=$(aws ec2 create-subnet --vpc-id $VPC_ID --cidr-block 10.0.3.0/24 \
  --availability-zone ap-southeast-2b \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=SteelTech-Private-Subnet-B}]' \
  --query 'Subnet.SubnetId' --output text)
aws ec2 modify-subnet-attribute --subnet-id $PUB_SUBNET --map-public-ip-on-launch

# 3. Internet Gateway + attach
IGW_ID=$(aws ec2 create-internet-gateway \
  --tag-specifications 'ResourceType=internet-gateway,Tags=[{Key=Name,Value=SteelTech-IGW}]' \
  --query 'InternetGateway.InternetGatewayId' --output text)
aws ec2 attach-internet-gateway --vpc-id $VPC_ID --internet-gateway-id $IGW_ID

# 4. Public route table
RT_ID=$(aws ec2 create-route-table --vpc-id $VPC_ID \
  --tag-specifications 'ResourceType=route-table,Tags=[{Key=Name,Value=SteelTech-Public-RT}]' \
  --query 'RouteTable.RouteTableId' --output text)
aws ec2 create-route --route-table-id $RT_ID --destination-cidr-block 0.0.0.0/0 --gateway-id $IGW_ID
aws ec2 associate-route-table --route-table-id $RT_ID --subnet-id $PUB_SUBNET

# 5. Security groups
WEB_SG=$(aws ec2 create-security-group --group-name steeltech-web-sg \
  --description "SteelTech web tier" --vpc-id $VPC_ID --query 'GroupId' --output text)
DB_SG=$(aws ec2 create-security-group --group-name steeltech-db-sg \
  --description "SteelTech db tier" --vpc-id $VPC_ID --query 'GroupId' --output text)

MY_IP=$(curl -s https://checkip.amazonaws.com)
aws ec2 authorize-security-group-ingress --group-id $WEB_SG --protocol tcp --port 22 --cidr ${MY_IP}/32
aws ec2 authorize-security-group-ingress --group-id $WEB_SG --protocol tcp --port 80 --cidr 0.0.0.0/0
aws ec2 authorize-security-group-ingress --group-id $WEB_SG --protocol tcp --port 443 --cidr 0.0.0.0/0
aws ec2 authorize-security-group-ingress --group-id $DB_SG --protocol tcp --port 3306 --source-group $WEB_SG

# Print everything for the next phases — SAVE THIS OUTPUT
cat <<EOF
VPC_ID=$VPC_ID
PUB_SUBNET=$PUB_SUBNET
PRIV_A=$PRIV_A
PRIV_B=$PRIV_B
WEB_SG=$WEB_SG
DB_SG=$DB_SG
EOF
```

> **Save those IDs** — Phases 2 (EC2) and 3 (RDS) need them.

---

### ✅ Phase 1 checklist
- [ ] VPC `10.0.0.0/16` created
- [ ] 1 public + 2 private subnets
- [ ] IGW attached, public route `0.0.0.0/0 → IGW`
- [ ] Public subnet auto-assigns public IP
- [ ] `steeltech-web-sg` (22/My IP, 80, 443) and `steeltech-db-sg` (3306 from web-sg)

**Screenshots:** VPC resource map (VPC → "Resource map"), subnets list, route table routes, both security groups' inbound rules.

➡️ Next: `02-ec2-and-linux-admin.md`
