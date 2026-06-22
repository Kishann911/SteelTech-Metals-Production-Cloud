# Phase 8 — Pricing, Disaster Recovery & TCO

> **Goal:** Present the cost story the brief's "Pricing Strategy" section demands — per-service costs, SLA tiers, backup/DR aligned to RPO/RTO, multi-region redundancy costs, and optimization recommendations.
> **Region:** `ap-southeast-2` (Sydney). Figures are **approximate on-demand USD** (730 hr/month) — confirm with the [AWS Pricing Calculator](https://calculator.aws). Free Tier = first 12 months.

---

## 8.1 Monthly infrastructure cost — compute / storage / network

| Service | Spec | Free-Tier (now) | Post-Free-Tier |
|---------|------|-----------------|----------------|
| EC2 | `t3.micro`, 730 h | **$0** (750 h/mo) | ~$9.60 |
| EBS root | 8 GiB gp3 | **$0** (30 GB) | ~$0.80 |
| RDS | `db.t3.micro` MySQL, Single-AZ | **$0** (750 h/mo) | ~$19.00 |
| RDS storage | 20 GiB gp2 | **$0** (20 GB) | ~$2.80 |
| S3 | reports+backups, <5 GB | **$0** (5 GB) | ~$0.25 |
| Data transfer out | <100 GB/mo | **$0** (100 GB free) | $0.114 /GB after |
| CloudWatch | 2 alarms, 1 dashboard, 2 custom metrics | **$0** (10 alarms/3 dash/10 metrics free) | ~$0.60 |
| SNS | email alerts | **$0** (1k free) | ~$0 |
| **Total** | | **≈ $0 / month** | **≈ $33 / month** |

> During the case study you run at **≈ $0** — the Zero-spend budget + billing budget from `docs/00` enforce it.

---

## 8.2 Cost by service tier / usage pattern

| Tier | Pattern | Setup | Indicative cost |
|------|---------|-------|-----------------|
| **Dev / demo (this project)** | Single-AZ, t3.micro, on-demand | EC2 + RDS Single-AZ + S3 | ~$33/mo (or $0 on Free Tier) |
| **Production** | Multi-AZ RDS, ALB + 2× t3.small ASG | HA web + HA db | ~$110–140/mo |
| **Scale-out** | Multi-AZ + read replica + larger types | analytics load | ~$250+/mo |

---

## 8.3 Monitoring & analytics — SLA-based tiers

| Tier | Alarm granularity | Dashboards | Log retention | Add-on cost |
|------|-------------------|-----------|---------------|-------------|
| **Basic** | CPU + status (5-min) | 1 | 7 days | ~$0 (Free Tier) |
| **Standard** | + mem/disk/RDS (1-min) | 3 | 30 days | ~$3–6/mo |
| **Premium** | + custom app metrics, anomaly detection, X-Ray | 5+ | 90 days | ~$15–30/mo |

This project ships the **Basic/Standard** tier (CPU + status + mem/disk custom metrics + 1 dashboard).

---

## 8.4 Backup & DR — aligned to RPO / RTO

| Mechanism | RPO (data loss) | RTO (recovery time) | Cost |
|-----------|-----------------|---------------------|------|
| RDS automated backups (7-day, + binlog PITR) | ≈ 5 min | 10–20 min (restore) | Free up to DB size |
| Manual RDS snapshot | point-in-time | 10–20 min | snapshot GB storage |
| Nightly `mysqldump` → S3 (`backup.sh`) | ≤ 24 h | minutes (re-import) | ~cents (S3 + lifecycle) |
| S3 lifecycle (Glacier @30d, expire @90d) | — | — | reduces backup storage cost |

**Stated objectives:** **RPO ≈ 5 min** (RDS PITR) / **24 h** (logical dump); **RTO ≈ 20 min**.

---

## 8.5 Multi-city / multi-region redundancy (design + cost)

To serve multiple plant regions with failover (the brief's "multi-region" + "future expansion"):

| Component | Approach | Approx added cost |
|-----------|----------|-------------------|
| Second region (warm standby) | duplicate EC2 + ALB in e.g. `ap-southeast-4` (Melbourne) / `us-west-2` | ~$30–40/mo |
| RDS cross-region read replica | promotable on failover | ~$19+/mo + cross-region transfer |
| S3 Cross-Region Replication | backups replicated | storage ×2 + replication transfer |
| Route 53 | latency/failover DNS routing | ~$0.50/zone + $0.40/M queries |
| **Warm-standby total** | | **~$60–80/mo on top of primary** |

> Kept as **design + cost** only — actually deploying a second region would break Free Tier. The architecture (stateless app behind nginx, externalized state in RDS+S3) is already multi-region-ready.

---

## 8.6 TCO optimization recommendations

1. **Commit for steady state** — 1-yr Compute Savings Plan / Reserved Instances cut EC2+RDS ~30–60%.
2. **Graviton** — switch to `t4g.micro`/`db.t4g.micro` for ~20% better price-performance.
3. **gp3 over gp2** — ~20% cheaper EBS with configurable IOPS (already on gp3 for EC2).
4. **S3 lifecycle → Glacier** — already configured for `backups/` (§5.3).
5. **Right-size + scheduled stop** — stop non-prod EC2 nights/weekends (~65% off those hours).
6. **CloudWatch hygiene** — cap log retention (30–90d), avoid high-cardinality custom metrics.
7. **Single-AZ for dev, Multi-AZ only for prod** — pay for HA only where it's needed.

---

### ✅ Phase 8 checklist
- [ ] Cost table (Free-Tier vs post-Free-Tier) in the report
- [ ] SLA monitoring tiers documented
- [ ] RPO/RTO numbers tied to backup mechanisms
- [ ] Multi-region redundancy cost shown
- [ ] ≥5 TCO optimization recommendations

**Screenshots:** the Budgets page (≈$0 actual), RDS automated-backup config, S3 lifecycle rule, the AWS Pricing Calculator estimate.

➡️ Done — see `diagrams/architecture.md` for the architecture + cost diagram.
