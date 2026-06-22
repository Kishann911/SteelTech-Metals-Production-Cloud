# Phase 7 — IAM Roles, Least-Privilege & Automation (cron)

> **Goal:** Give the EC2 instance exactly the AWS permissions it needs (S3 bucket + CloudWatch), add IAM users that mirror the app's RBAC, and install the cron automation.
> **Covers deliverables:** IAM roles/users, secure access control, least privilege, automation/cron.

---

## 7.1 Scope the EC2 instance role (`SteelTech-EC2-Role`)

The role is already attached to the instance. Replace any broad policy with a **least-privilege** inline policy limited to *this* bucket.

**Console → IAM → Roles → `SteelTech-EC2-Role` → Add permissions → Create inline policy → JSON:**
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "SteelTechReportsBucket",
      "Effect": "Allow",
      "Action": ["s3:PutObject", "s3:GetObject", "s3:ListBucket"],
      "Resource": [
        "arn:aws:s3:::steeltech-reports-346589946389",
        "arn:aws:s3:::steeltech-reports-346589946389/*"
      ]
    }
  ]
}
```
Name it `SteelTech-S3-Reports`. Then also attach the managed policy **`CloudWatchAgentServerPolicy`** (for the metrics/logs agent from `docs/06`).

> Why this matters for grading: the app uses **no access keys** — credentials come from the instance role via IMDSv2. That's the AWS security best practice the brief's "secure access control" asks for.

---

## 7.2 IAM users mirroring app RBAC (the "IAM Users" deliverable)

Create scoped console users so the cloud-level access matches the app roles:

| IAM user | Policy | Mirrors app role |
|----------|--------|------------------|
| `steeltech-admin` | `AdministratorAccess` (made in `docs/00`) | admin |
| `steeltech-manager` | `ReadOnlyAccess` + `AWSBillingReadOnlyAccess` | manager (sees everything, changes nothing in AWS) |
| `steeltech-operator` | `AmazonEC2ReadOnlyAccess` + `CloudWatchReadOnlyAccess` | operator (ops visibility only) |

**IAM → Users → Create user** for each → Attach policies directly → assign the above. (Console access optional; this is mainly to show least-privilege identity design.)

---

## 7.3 Install the cron automation

```bash
sudo crontab /opt/steeltech/scripts/crontab.example
sudo crontab -l          # <- screenshot: the 3 scheduled jobs
```
This schedules:
- **02:15 nightly** — `backup.sh` (RDS → S3)
- **every 5 min** — `health_check.sh` (auto-heal)
- **Sun 03:30** — `docker system prune` (disk hygiene)

Verify they actually run:
```bash
sudo bash /opt/steeltech/scripts/backup.sh        # run once now
tail -5 /var/log/steeltech-backup.log
tail -5 /var/log/steeltech-health.log
aws s3 ls s3://steeltech-reports-346589946389/backups/ --region ap-southeast-2
```

### Demonstrate auto-heal (good screenshot)
```bash
docker compose -f /opt/steeltech/docker-compose.yml stop web   # simulate a crash
sudo bash /opt/steeltech/scripts/health_check.sh               # detects + restarts
tail -3 /var/log/steeltech-health.log                          # "UNHEALTHY ... RECOVERED"
```

---

### ✅ Phase 7 checklist
- [ ] `SteelTech-EC2-Role` has bucket-scoped S3 policy + `CloudWatchAgentServerPolicy`
- [ ] App S3 export + `backup.sh` work **without any access keys** (role-based)
- [ ] `steeltech-manager` / `steeltech-operator` IAM users created (scoped)
- [ ] `crontab -l` shows the 3 jobs; logs show a real run
- [ ] Auto-heal demonstrated (stop web → health_check restores it)

**Screenshots:** the inline S3 policy JSON, role's attached policies, `crontab -l`, backup log + S3 `backups/` object, the auto-heal log lines.

➡️ Next: `08-pricing-and-dr.md`
