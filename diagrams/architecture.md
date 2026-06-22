# SteelTech Metals Production Cloud — Architecture

**Region:** `ap-southeast-2` (Sydney) · **Account:** `346589946389` · **Stack:** Flask + Gunicorn + Nginx + MySQL/RDS + Docker

```mermaid
flowchart TB
    user([Users<br/>admin / manager / operator])
    budget[AWS Budgets<br/>global billing alerts]

    user -->|HTTP 80| igw

    subgraph AWS["AWS Cloud — ap-southeast-2 (Sydney)"]
      igw["SteelTech-IGW<br/>(Internet Gateway)"]

      subgraph VPC["SteelTech-VPC  10.0.0.0/16"]
        subgraph PUB["Public Subnet 10.0.1.0/24 (2a)"]
          ec2["EC2 t3.micro — i-04afd0ed985051971<br/>32.236.79.101<br/>──────────<br/>nginx (80) → gunicorn/Flask (8000)<br/>Docker · CloudWatch agent · cron"]
        end
        subgraph PRIV["Private Subnets 10.0.2.0/24 (2a) · 10.0.3.0/24 (2b)"]
          rds[("RDS MySQL<br/>steeltech-db<br/>db.t3.micro")]
        end
        ec2 -->|"3306 (db-sg ← web-sg only)"| rds
      end

      s3["S3<br/>steeltech-reports-346589946389<br/>reports/ · backups/"]
      cw["CloudWatch<br/>2 alarms · SteelTech-Monitoring (7 widgets)<br/>mem/disk metrics · nginx logs"]
      sns["SNS steeltech-alerts<br/>→ email (confirmed)"]
      iam["IAM<br/>SteelTech-EC2-Role<br/>(S3 scoped + CWAgent)"]

      ec2 -->|reports + nightly backup| s3
      ec2 -->|metrics + logs| cw
      cw -->|alarm| sns
      iam -.assumed by.- ec2
    end

    sns -->|notify| user
    budget -->|cost alert| user

    classDef pub fill:#fde8d7,stroke:#e07b39;
    classDef priv fill:#dde6ef,stroke:#455563;
    classDef svc fill:#eef7ee,stroke:#3a7d3a;
    class PUB,ec2 pub;
    class PRIV,rds priv;
    class s3,cw,sns,iam svc;
```

## Security boundaries
- **`steeltech-web-sg`** — inbound 22 (your IP only), 80/443 (world).
- **`steeltech-db-sg`** — inbound 3306 **only from `steeltech-web-sg`** (DB unreachable from the internet).
- **IMDSv2 required**; app uses **no access keys** — credentials via `SteelTech-EC2-Role`.

## Request path
`Browser → IGW → nginx container (:80) → gunicorn web container (:8000) → RDS MySQL (private)`

## High availability & scalability
- RDS subnet group spans **2 AZs** (2a/2b) — ready for Multi-AZ failover.
- App is **stateless** (state in RDS + S3) → drops behind an **ALB + Auto Scaling Group** with no code change (documented stretch).
- `region` columns + per-region KPI view → ready for **multi-region** expansion.

## Cost & DR snapshot (see `docs/08`)
| | Value |
|---|---|
| Run cost (Free Tier) | **≈ $0/mo** |
| Run cost (post-Free-Tier) | **≈ $33/mo** |
| RPO | ≈ 5 min (RDS PITR) / 24 h (S3 dump) |
| RTO | ≈ 20 min |
| Warm multi-region standby | +$60–80/mo (design only) |

> Render: GitHub shows the Mermaid diagram inline. For a PNG/PDF, paste the ```mermaid``` block into <https://mermaid.live> and export — drop the image next to this file as `architecture.png` for the report.
