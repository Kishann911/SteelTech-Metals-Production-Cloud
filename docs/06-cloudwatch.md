# Phase 6 — CloudWatch Monitoring, Alarms & Dashboard

> **Goal:** Prove the "Monitoring & Resource Management" + "Monitoring and alerting dashboards / proactive incident response" deliverables — CPU/memory/disk metrics, log collection, alarms that actually email you, and a single-pane dashboard.
>
> **⚠️ REGION — Sydney only:** The instance, VPC and RDS live in **`ap-southeast-2` (Sydney)** — build the topic, alarms and dashboard **there**. CloudWatch is regional; an alarm must be created in the same region the metric is published. Billing alerts are handled by the **global AWS Budget** from `docs/00` — no second region needed (see §6.7).
>
> Instance under watch: **`i-04afd0ed985051971`** (SteelTech-Web).

---

## 6.0 One-time CLI setup (optional but recommended)

`docs/00` set your CLI default to `ap-south-1`, which is now the wrong region. Fix it so CLI commands hit Sydney:
```bash
aws configure set region ap-southeast-2
aws sts get-caller-identity        # sanity check
```
Every CLI command below also passes `--region` explicitly so it works either way.

---

## 6.1 SNS topic + email subscription (the "alerting" pipeline)

**Console → SNS → Topics → Create topic** (make sure the region selector top-right says **Sydney ap-southeast-2**)
- Type: **Standard**
- Name: `steeltech-alerts`
- Create. Then **Create subscription**:
  - Protocol: **Email**
  - Endpoint: `kishanojha462@gmail.com`
  - Create subscription.

📨 **You must click the "Confirm subscription" link in the email AWS sends.** Until you do, the subscription shows `PendingConfirmation` and no alerts are delivered. (Only you can click it — it lands in your inbox.)

CLI equivalent:
```bash
aws sns create-topic --name steeltech-alerts --region ap-southeast-2
# note the returned TopicArn, then:
aws sns subscribe --region ap-southeast-2 \
  --topic-arn arn:aws:sns:ap-southeast-2:<ACCOUNT_ID>:steeltech-alerts \
  --protocol email --notification-endpoint kishanojha462@gmail.com
```

---

## 6.2 Alarm 1 — CPU utilization

**Console → CloudWatch (Sydney) → Alarms → Create alarm → Select metric → EC2 → Per-Instance Metrics → `CPUUtilization` for `i-04afd0ed985051971`**
- Statistic: **Average**, Period: **5 min**
- Condition: **Greater than `70`**
- Datapoints to alarm: **1 of 1**
- Notification: **In alarm → send to `steeltech-alerts`**
- Name: `SteelTech-Web-HighCPU`

CLI:
```bash
aws cloudwatch put-metric-alarm --region ap-southeast-2 \
  --alarm-name SteelTech-Web-HighCPU \
  --namespace AWS/EC2 --metric-name CPUUtilization \
  --dimensions Name=InstanceId,Value=i-04afd0ed985051971 \
  --statistic Average --period 300 --evaluation-periods 1 \
  --threshold 70 --comparison-operator GreaterThanThreshold \
  --alarm-actions arn:aws:sns:ap-southeast-2:<ACCOUNT_ID>:steeltech-alerts
```
> **Demo tip:** to force it into `ALARM` for a screenshot, SSH in and run `sudo dnf install -y stress-ng && stress-ng --cpu 1 --timeout 360s`, or temporarily set `--threshold 1`.

---

## 6.3 Alarm 2 — Instance status check failed

**Create alarm → EC2 → Per-Instance → `StatusCheckFailed_Instance`**
- Statistic: **Maximum**, Period: **1 min**
- Condition: **Greater than or equal to `1`**
- Datapoints: **2 of 2** (avoid flapping)
- Notification: `steeltech-alerts`
- Name: `SteelTech-Web-StatusCheckFailed`

CLI:
```bash
aws cloudwatch put-metric-alarm --region ap-southeast-2 \
  --alarm-name SteelTech-Web-StatusCheckFailed \
  --namespace AWS/EC2 --metric-name StatusCheckFailed_Instance \
  --dimensions Name=InstanceId,Value=i-04afd0ed985051971 \
  --statistic Maximum --period 60 --evaluation-periods 2 \
  --threshold 1 --comparison-operator GreaterThanOrEqualToThreshold \
  --alarm-actions arn:aws:sns:ap-southeast-2:<ACCOUNT_ID>:steeltech-alerts
```

---

## 6.4 Memory & disk via the CloudWatch agent (custom metrics)

EC2 does **not** publish memory/disk by default — the brief explicitly wants "memory consumption" and "storage usage", so configure the agent your user-data already installed.

**Step 1 — IAM:** attach the managed policy **`CloudWatchAgentServerPolicy`** to role **`SteelTech-EC2-Role`** (IAM → Roles → SteelTech-EC2-Role → Add permissions).

**Step 2 — write the agent config** on the instance at `/opt/aws/amazon-cloudwatch-agent/etc/config.json`:
```json
{
  "agent": { "metrics_collection_interval": 60, "run_as_user": "root" },
  "metrics": {
    "namespace": "SteelTech",
    "append_dimensions": { "InstanceId": "${aws:InstanceId}" },
    "metrics_collected": {
      "mem":  { "measurement": [ { "name": "mem_used_percent", "rename": "MemUsedPercent" } ] },
      "disk": { "measurement": [ { "name": "used_percent", "rename": "DiskUsedPercent" } ],
                "resources": [ "/" ] }
    }
  },
  "logs": {
    "logs_collected": {
      "files": { "collect_list": [
        { "file_path": "/var/log/nginx/access.log",
          "log_group_name": "steeltech/nginx/access", "log_stream_name": "{instance_id}" },
        { "file_path": "/var/log/nginx/error.log",
          "log_group_name": "steeltech/nginx/error",  "log_stream_name": "{instance_id}" }
      ] }
    }
  }
}
```

**Step 3 — start the agent:**
```bash
sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a fetch-config -m ec2 -s -c file:/opt/aws/amazon-cloudwatch-agent/etc/config.json
sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl -a status
```
After a minute, metrics `MemUsedPercent` / `DiskUsedPercent` appear under the **`SteelTech`** custom namespace, and Log groups `steeltech/nginx/*` show in **CloudWatch → Logs**.

> Once the app is deployed (docs/04), add the gunicorn/app log file to the same `collect_list` to satisfy "application logs".

**Optional alarm 3 — high memory:**
```bash
aws cloudwatch put-metric-alarm --region ap-southeast-2 \
  --alarm-name SteelTech-Web-HighMemory \
  --namespace SteelTech --metric-name MemUsedPercent \
  --dimensions Name=InstanceId,Value=i-04afd0ed985051971 \
  --statistic Average --period 300 --evaluation-periods 1 \
  --threshold 80 --comparison-operator GreaterThanThreshold \
  --alarm-actions arn:aws:sns:ap-southeast-2:<ACCOUNT_ID>:steeltech-alerts
```

---

## 6.5 (Optional) RDS alarms

**Create alarm → RDS → Per-Instance → `steeltech-db`:**
- `FreeStorageSpace` **< 2 GB** (low disk) → `steeltech-alerts`
- `CPUUtilization` **> 75%** → `steeltech-alerts`

---

## 6.6 Dashboard — single pane of glass

**Console → CloudWatch (Sydney) → Dashboards → Create dashboard → `SteelTech-Monitoring`.** Add widgets:
- Line — EC2 `CPUUtilization` (i-04afd0ed985051971)
- Line — `SteelTech / MemUsedPercent` + `DiskUsedPercent`
- Number — `StatusCheckFailed_Instance`
- Line — EC2 `NetworkIn` / `NetworkOut`
- Line — RDS `CPUUtilization` + `FreeStorageSpace`
- Alarm status widget — all `SteelTech-*` alarms

CLI (one-shot, minimal body):
```bash
aws cloudwatch put-dashboard --region ap-southeast-2 \
  --dashboard-name SteelTech-Monitoring \
  --dashboard-body '{
    "widgets": [
      {"type":"metric","x":0,"y":0,"width":12,"height":6,"properties":{
        "title":"EC2 CPU","region":"ap-southeast-2","metrics":[
          ["AWS/EC2","CPUUtilization","InstanceId","i-04afd0ed985051971"]]}},
      {"type":"metric","x":12,"y":0,"width":12,"height":6,"properties":{
        "title":"Memory & Disk","region":"ap-southeast-2","metrics":[
          ["SteelTech","MemUsedPercent","InstanceId","i-04afd0ed985051971"],
          ["SteelTech","DiskUsedPercent","InstanceId","i-04afd0ed985051971"]]}}
    ]}'
```

---

## 6.7 Billing alerts — stay in Sydney (no second region)

You already created a **Budget** in `docs/00` (Billing → Budgets). AWS Budgets is a **global** service, so it covers cost alerting without leaving Sydney — that satisfies the billing-alert requirement. Just confirm the budget's email alert is active and you're done here.

> **Why no CloudWatch billing alarm?** The `EstimatedCharges` metric is published **only** in `us-east-1`, so a CloudWatch billing alarm would force a second region. The global Budget already does the job, so we skip it to keep the project **Sydney-only**. (If you ever specifically need the CloudWatch-native version, note it — and its SNS topic — must be created in `us-east-1`.)

---

### ✅ Phase 6 checklist
- [ ] SNS `steeltech-alerts` (ap-southeast-2) — subscription **Confirmed**
- [ ] Alarm `SteelTech-Web-HighCPU` (OK/ALARM transitions)
- [ ] Alarm `SteelTech-Web-StatusCheckFailed`
- [ ] CloudWatch agent running → `MemUsedPercent` / `DiskUsedPercent` + nginx log groups
- [ ] Dashboard `SteelTech-Monitoring` with CPU/mem/disk/status/RDS widgets
- [ ] Billing alerts active via the global **Budget** (docs/00) — Sydney-only, no us-east-1

**Screenshots to grab:** confirmed SNS subscription, an alarm in **ALARM** state, the alert **email** in your inbox, the dashboard, the `SteelTech` custom namespace metrics, the nginx log group.

➡️ Next: `docs/04-deploy.md` (app onto EC2 via Git/Docker/Nginx) — and the app/scripts that feed the app-log line above.
