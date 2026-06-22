"""Cross-cutting helpers: RBAC decorator, audit logging, host metrics, reports."""
import csv
import io
import os
import functools
from datetime import datetime

from flask import abort, request, current_app, flash
from flask_login import current_user

import db


# --- RBAC --------------------------------------------------------------------
def role_required(*roles):
    """Restrict a view to the given roles. 'admin' always passes."""
    def decorator(view):
        @functools.wraps(view)
        def wrapped(*args, **kwargs):
            if not current_user.is_authenticated:
                abort(401)
            if current_user.role != "admin" and current_user.role not in roles:
                abort(403)
            return view(*args, **kwargs)
        return wrapped
    return decorator


# --- Audit trail -------------------------------------------------------------
def write_audit(action, entity_type=None, entity_id=None, details=None):
    """Append an immutable audit row for every meaningful write."""
    uid = getattr(current_user, "id", None)
    uname = getattr(current_user, "username", None)
    db.execute(
        """INSERT INTO audit_log (user_id, username, action, entity_type,
               entity_id, details, ip_address)
           VALUES (%s,%s,%s,%s,%s,%s,%s)""",
        (uid, uname, action, entity_type, entity_id, details,
         request.remote_addr if request else None),
    )


# --- Host metrics (in-app monitoring page) -----------------------------------
def system_metrics():
    """Live CPU / memory / disk via psutil — feeds /monitoring and /healthz."""
    try:
        import psutil
        vm = psutil.virtual_memory()
        du = psutil.disk_usage("/")
        return {
            "cpu_percent": psutil.cpu_percent(interval=0.3),
            "mem_percent": vm.percent,
            "mem_used_mb": round(vm.used / 1024 / 1024),
            "mem_total_mb": round(vm.total / 1024 / 1024),
            "disk_percent": du.percent,
            "disk_used_gb": round(du.used / 1024 / 1024 / 1024, 1),
            "disk_total_gb": round(du.total / 1024 / 1024 / 1024, 1),
            "load_avg": [round(x, 2) for x in os.getloadavg()],
            "available": True,
        }
    except Exception as e:
        return {"available": False, "error": str(e)}


# --- Reports -> CSV -> S3 (or local fallback) --------------------------------
def build_csv(headers, rows):
    buf = io.StringIO()
    w = csv.writer(buf)
    w.writerow(headers)
    for r in rows:
        w.writerow(r)
    return buf.getvalue()


def save_report(name, csv_text):
    """Upload report to S3 if configured (docs/05/07), else save locally.
    Returns a human-readable destination string for flashing to the user.
    """
    ts = datetime.utcnow().strftime("%Y%m%d-%H%M%S")
    key = f"reports/{name}-{ts}.csv"
    bucket = current_app.config["S3_BUCKET"]

    if bucket:
        try:
            import boto3
            s3 = boto3.client("s3", region_name=current_app.config["AWS_REGION"])
            s3.put_object(Bucket=bucket, Key=key, Body=csv_text.encode(),
                          ContentType="text/csv")
            return f"s3://{bucket}/{key}"
        except Exception as e:  # fall through to local
            flash(f"S3 upload failed ({e}); saved locally instead.", "warning")

    out_dir = current_app.config["REPORT_DIR"]
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, f"{name}-{ts}.csv")
    with open(path, "w", newline="") as f:
        f.write(csv_text)
    return path
