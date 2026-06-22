# Phase 0 — Prerequisites, Billing Safety & IAM

> **Goal:** Get a safe, Free-Tier-protected AWS account and a non-root admin identity before touching any resource.
> **Region for the whole project:** `ap-southeast-2` (Sydney). Pick it once in the top-right of the console and **never switch** — resources are region-scoped and mixing regions breaks Free Tier and connectivity.

---

## 0.1 Install local tools (on your laptop)

```bash
# AWS CLI v2 (macOS)
brew install awscli        # or download the .pkg from aws.amazon.com/cli
aws --version              # expect aws-cli/2.x

# Other tools you'll need locally
brew install git docker mysql-client
```

---

## 0.2 Protect against surprise charges (DO THIS FIRST)

**Console → Billing and Cost Management → Budgets → Create budget**
1. Template: **Zero spend budget** (alerts the moment any non-free usage appears) — OR a **Monthly cost budget** of `$1`.
2. Email: `kishanojha462@gmail.com`.
3. Create.

Also: **Billing → Billing preferences → turn ON** "Receive Free Tier alerts" and "Receive AWS Free Tier usage email".

---

## 0.3 Secure the root account

**Console → IAM → (top banner) → Add MFA for root user**
- Use an authenticator app (Google Authenticator / Authy).
- After this, **stop using root** for daily work.

---

## 0.4 Create an IAM admin user (your everyday identity)

**Console → IAM → Users → Create user**
1. User name: `steeltech-admin`
2. Tick **Provide user access to the AWS Management Console** → "I want to create an IAM user".
3. Set a custom password; untick "must reset" if you like.
4. Permissions → **Attach policies directly** → `AdministratorAccess`.
5. Create user. **Save the console sign-in URL** (`https://<account-id>.signin.aws.amazon.com/console`).

> For the report, this `steeltech-admin` user plus the scoped `manager`/`operator` users you'll make in Phase 10 covers the **IAM Users/Roles** deliverable.

---

## 0.5 Create programmatic access keys for the CLI

**IAM → Users → steeltech-admin → Security credentials → Create access key**
- Use case: **Command Line Interface (CLI)** → acknowledge → Create.
- Copy the **Access key ID** and **Secret access key** (shown once).

Configure the CLI:
```bash
aws configure
# AWS Access Key ID     : <paste>
# AWS Secret Access Key : <paste>
# Default region name   : ap-southeast-2
# Default output format  : json

aws sts get-caller-identity     # verify — should print your account + user ARN
```

---

## 0.6 Naming convention (use these everywhere for clean screenshots)

| Resource | Name |
|----------|------|
| VPC | `SteelTech-VPC` |
| Public subnet | `SteelTech-Public-Subnet` |
| Private subnet | `SteelTech-Private-Subnet-A/B` |
| Internet Gateway | `SteelTech-IGW` |
| Web security group | `steeltech-web-sg` |
| DB security group | `steeltech-db-sg` |
| EC2 instance | `SteelTech-Web-Server` |
| RDS instance | `steeltech-db` |
| S3 bucket | `steeltech-prod-cloud-<your-initials>-<random>` |
| EC2 IAM role | `SteelTech-EC2-Role` |

---

### ✅ Phase 0 checklist
- [ ] Region set to `ap-southeast-2`
- [ ] Budget + Free Tier alerts on
- [ ] Root MFA enabled
- [ ] `steeltech-admin` IAM user created (AdministratorAccess)
- [ ] CLI configured (`aws sts get-caller-identity` works)

**Screenshots to grab:** Budget page, IAM users list, `aws sts get-caller-identity` output.

➡️ Next: `01-vpc-networking.md`
