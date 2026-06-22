"""SteelTech Metals Production Cloud — Flask portal.

Single-module app (factory pattern) covering the Product-Building deliverables:
operational dashboards, RBAC, reporting/analytics, approval workflow,
monitoring dashboard, DB-backed audit trail, and an executive rollup.
"""
from datetime import datetime

from flask import (Flask, render_template, request, redirect, url_for, flash,
                   jsonify, abort)
from flask_login import (LoginManager, UserMixin, login_user, logout_user,
                         login_required, current_user)
from werkzeug.security import check_password_hash
from werkzeug.middleware.proxy_fix import ProxyFix

import db
from config import Config
from helpers import role_required, write_audit, system_metrics, build_csv, save_report


# --- User model (backed by the users table) ----------------------------------
class User(UserMixin):
    def __init__(self, row):
        self.id = row["id"]
        self.username = row["username"]
        self.full_name = row["full_name"]
        self.role = row["role"]
        self.region_id = row["region_id"]
        self.password_hash = row["password_hash"]


def create_app():
    app = Flask(__name__)
    app.config.from_object(Config)

    # Behind nginx/ALB: trust one proxy hop so request.remote_addr (used in the
    # audit log) is the real client IP, not the proxy's.
    app.wsgi_app = ProxyFix(app.wsgi_app, x_for=1, x_proto=1, x_host=1)

    app.teardown_appcontext(db.close_conn)

    login_manager = LoginManager(app)
    login_manager.login_view = "login"

    @login_manager.user_loader
    def load_user(user_id):
        row = db.query_one("SELECT * FROM users WHERE id=%s AND is_active=1",
                           (user_id,))
        return User(row) if row else None

    # Make a few things available to every template
    @app.context_processor
    def inject_globals():
        return {"app_region": app.config["APP_REGION"], "now": datetime.utcnow()}

    # ----------------------------------------------------------------- auth ---
    @app.route("/login", methods=["GET", "POST"])
    def login():
        if current_user.is_authenticated:
            return redirect(url_for("dashboard"))
        if request.method == "POST":
            u = request.form.get("username", "")
            p = request.form.get("password", "")
            row = db.query_one("SELECT * FROM users WHERE username=%s AND is_active=1",
                               (u,))
            if row and check_password_hash(row["password_hash"], p):
                login_user(User(row))
                write_audit("LOGIN", "user", row["id"], f"{u} logged in")
                return redirect(url_for("dashboard"))
            flash("Invalid username or password.", "danger")
        return render_template("login.html")

    @app.route("/logout")
    @login_required
    def logout():
        write_audit("LOGOUT", "user", current_user.id, f"{current_user.username} logged out")
        logout_user()
        return redirect(url_for("login"))

    # ------------------------------------------------------------ dashboard ---
    @app.route("/")
    @login_required
    def dashboard():
        kpis = {
            "tonnes_today": db.query_one(
                """SELECT COALESCE(SUM(actual_tonnage),0) AS v FROM production_heats
                   WHERE status='completed' AND DATE(completed_at)=CURDATE()""")["v"],
            "tonnes_total": db.query_one(
                """SELECT COALESCE(SUM(actual_tonnage),0) AS v FROM production_heats
                   WHERE status='completed'""")["v"],
            "heats_active": db.query_one(
                "SELECT COUNT(*) AS v FROM production_heats WHERE status IN ('planned','in_progress')")["v"],
            "orders_pending": db.query_one(
                "SELECT COUNT(*) AS v FROM orders WHERE status='submitted'")["v"],
            "stock_tonnes": db.query_one(
                "SELECT COALESCE(SUM(weight_tonnes),0) AS v FROM finished_goods WHERE status='in_stock'")["v"],
            "low_stock": db.query_one(
                "SELECT COUNT(*) AS v FROM raw_materials WHERE quantity < reorder_level")["v"],
        }
        qc = db.query_one(
            """SELECT
                 SUM(status='pass') AS passed, SUM(status='fail') AS failed,
                 COUNT(*) AS total FROM quality_control WHERE status<>'pending'""")
        kpis["qc_pass_rate"] = round(100 * (qc["passed"] or 0) / qc["total"]) if qc["total"] else 0

        recent_heats = db.query_all(
            """SELECT h.heat_no, h.grade, h.status, h.actual_tonnage, f.name AS furnace,
                      r.code AS region
               FROM production_heats h
               JOIN furnaces f ON f.id=h.furnace_id
               JOIN regions  r ON r.id=h.region_id
               ORDER BY h.created_at DESC LIMIT 8""")
        low_stock = db.query_all(
            "SELECT name, quantity, reorder_level, unit FROM raw_materials WHERE quantity < reorder_level")
        return render_template("dashboard.html", kpis=kpis,
                               recent_heats=recent_heats, low_stock=low_stock)

    # ---------------------------------------------------------------- heats ---
    @app.route("/heats")
    @login_required
    def heats():
        rows = db.query_all(
            """SELECT h.*, f.name AS furnace, r.code AS region
               FROM production_heats h
               JOIN furnaces f ON f.id=h.furnace_id
               JOIN regions  r ON r.id=h.region_id
               ORDER BY h.created_at DESC""")
        furnaces = db.query_all("SELECT id, name, region_id FROM furnaces WHERE status='online'")
        return render_template("heats.html", heats=rows, furnaces=furnaces)

    @app.route("/heats/new", methods=["POST"])
    @role_required("operator", "manager")
    def heat_new():
        f = request.form
        furnace = db.query_one("SELECT region_id FROM furnaces WHERE id=%s", (f["furnace_id"],))
        if not furnace:
            abort(400)
        heat_no = f"HEAT-{datetime.utcnow().strftime('%Y%m%d%H%M%S')}"
        new_id = db.execute(
            """INSERT INTO production_heats
                 (heat_no, furnace_id, grade, planned_tonnage, operator_id, region_id, status)
               VALUES (%s,%s,%s,%s,%s,%s,'planned')""",
            (heat_no, f["furnace_id"], f["grade"], f["planned_tonnage"],
             current_user.id, furnace["region_id"]))
        write_audit("CREATE_HEAT", "heat", new_id, f"{heat_no} created")
        flash(f"Heat {heat_no} created.", "success")
        return redirect(url_for("heats"))

    @app.route("/heats/<int:hid>/status", methods=["POST"])
    @role_required("operator", "manager")
    def heat_status(hid):
        new_status = request.form["status"]
        if new_status not in ("planned", "in_progress", "completed", "rejected"):
            abort(400)
        sets, params = ["status=%s"], [new_status]
        if new_status == "in_progress":
            sets.append("started_at=NOW()")
        if new_status in ("completed", "rejected"):
            sets.append("completed_at=NOW()")
            if request.form.get("actual_tonnage"):
                sets.append("actual_tonnage=%s")
                params.append(request.form["actual_tonnage"])
        params.append(hid)
        db.execute(f"UPDATE production_heats SET {','.join(sets)} WHERE id=%s", params)
        write_audit("UPDATE_HEAT_STATUS", "heat", hid, f"-> {new_status}")
        flash("Heat updated.", "success")
        return redirect(url_for("heats"))

    # ------------------------------------------------------------ inventory ---
    @app.route("/inventory")
    @login_required
    def inventory():
        rows = db.query_all(
            """SELECT m.*, r.code AS region,
                      (m.quantity < m.reorder_level) AS low
               FROM raw_materials m JOIN regions r ON r.id=m.region_id
               ORDER BY low DESC, m.name""")
        return render_template("inventory.html", materials=rows)

    @app.route("/inventory/<int:mid>/adjust", methods=["POST"])
    @role_required("operator", "manager")
    def inventory_adjust(mid):
        delta = float(request.form["delta"])
        db.execute("UPDATE raw_materials SET quantity = GREATEST(0, quantity + %s) WHERE id=%s",
                   (delta, mid))
        write_audit("ADJUST_INVENTORY", "material", mid, f"delta {delta:+}")
        flash("Inventory adjusted.", "success")
        return redirect(url_for("inventory"))

    # -------------------------------------------------------- finished goods --
    @app.route("/finished-goods")
    @login_required
    def finished_goods():
        rows = db.query_all(
            """SELECT g.*, r.code AS region, h.heat_no
               FROM finished_goods g
               JOIN regions r ON r.id=g.region_id
               LEFT JOIN production_heats h ON h.id=g.heat_id
               ORDER BY g.created_at DESC""")
        return render_template("finished_goods.html", goods=rows)

    # --------------------------------------------------------------- orders ---
    @app.route("/orders")
    @login_required
    def orders():
        rows = db.query_all(
            """SELECT o.*, r.code AS region, c.username AS creator, a.username AS approver
               FROM orders o
               JOIN regions r ON r.id=o.region_id
               JOIN users c ON c.id=o.created_by
               LEFT JOIN users a ON a.id=o.approved_by
               ORDER BY o.created_at DESC""")
        return render_template("orders.html", orders=rows)

    @app.route("/orders/new", methods=["POST"])
    @role_required("operator", "manager")
    def order_new():
        f = request.form
        order_no = f"ORD-{datetime.utcnow().strftime('%Y%m%d%H%M%S')}"
        # operators submit straight into the approval queue
        status = "submitted"
        oid = db.execute(
            """INSERT INTO orders (order_no, customer, product_type, grade,
                   quantity_tonnes, status, created_by, region_id)
               VALUES (%s,%s,%s,%s,%s,%s,%s,%s)""",
            (order_no, f["customer"], f["product_type"], f["grade"],
             f["quantity_tonnes"], status, current_user.id, current_user.region_id or 1))
        db.execute(
            """INSERT INTO approvals (entity_type, entity_id, requested_by, status)
               VALUES ('order',%s,%s,'pending')""", (oid, current_user.id))
        write_audit("CREATE_ORDER", "order", oid, f"{order_no} submitted")
        flash(f"Order {order_no} submitted for approval.", "success")
        return redirect(url_for("orders"))

    # ------------------------------------------------ approval workflow -------
    @app.route("/approvals")
    @role_required("manager")
    def approvals():
        pending = db.query_all(
            """SELECT a.id AS approval_id, o.id AS order_id, o.order_no, o.customer,
                      o.product_type, o.grade, o.quantity_tonnes, u.username AS requested_by,
                      a.created_at
               FROM approvals a
               JOIN orders o ON o.id=a.entity_id AND a.entity_type='order'
               JOIN users u ON u.id=a.requested_by
               WHERE a.status='pending'
               ORDER BY a.created_at""")
        return render_template("approvals.html", pending=pending)

    @app.route("/approvals/<int:aid>/decide", methods=["POST"])
    @role_required("manager")
    def approval_decide(aid):
        decision = request.form["decision"]          # 'approved' | 'rejected'
        comment = request.form.get("comment", "")
        if decision not in ("approved", "rejected"):
            abort(400)
        appr = db.query_one("SELECT * FROM approvals WHERE id=%s AND status='pending'", (aid,))
        if not appr:
            flash("Already decided.", "warning")
            return redirect(url_for("approvals"))
        db.execute(
            """UPDATE approvals SET status=%s, decided_by=%s, comment=%s, decided_at=NOW()
               WHERE id=%s""", (decision, current_user.id, comment, aid))
        db.execute(
            """UPDATE orders SET status=%s, approved_by=%s, decided_at=NOW() WHERE id=%s""",
            (decision, current_user.id, appr["entity_id"]))
        write_audit(f"{decision.upper()}_ORDER", "order", appr["entity_id"], comment)
        flash(f"Order {decision}.", "success")
        return redirect(url_for("approvals"))

    # -------------------------------------------------------------- quality ---
    @app.route("/quality")
    @login_required
    def quality():
        rows = db.query_all(
            """SELECT q.*, h.heat_no, u.username AS inspector
               FROM quality_control q
               JOIN production_heats h ON h.id=q.heat_id
               LEFT JOIN users u ON u.id=q.inspector_id
               ORDER BY q.tested_at DESC""")
        heat_opts = db.query_all("SELECT id, heat_no FROM production_heats ORDER BY created_at DESC")
        return render_template("quality.html", tests=rows, heats=heat_opts)

    @app.route("/quality/new", methods=["POST"])
    @role_required("operator", "manager")
    def quality_new():
        f = request.form
        val = float(f["result_value"])
        smin = float(f["spec_min"]) if f.get("spec_min") else None
        smax = float(f["spec_max"]) if f.get("spec_max") else None
        status = "pass"
        if (smin is not None and val < smin) or (smax is not None and val > smax):
            status = "fail"
        qid = db.execute(
            """INSERT INTO quality_control (heat_id, test_type, result_value,
                   spec_min, spec_max, status, inspector_id)
               VALUES (%s,%s,%s,%s,%s,%s,%s)""",
            (f["heat_id"], f["test_type"], val, smin, smax, status, current_user.id))
        write_audit("CREATE_QC", "qc", qid, f"{f['test_type']} -> {status}")
        flash(f"QC test recorded ({status}).", "success" if status == "pass" else "warning")
        return redirect(url_for("quality"))

    # ------------------------------------------------- reports & analytics ----
    @app.route("/reports")
    @role_required("manager")
    def reports():
        prod = db.query_all(
            """SELECT r.code AS region, COUNT(*) AS heats,
                      COALESCE(SUM(h.actual_tonnage),0) AS tonnes
               FROM production_heats h JOIN regions r ON r.id=h.region_id
               WHERE h.status='completed' GROUP BY r.code""")
        order_summary = db.query_all(
            "SELECT status, COUNT(*) AS n, COALESCE(SUM(quantity_tonnes),0) AS tonnes "
            "FROM orders GROUP BY status")
        return render_template("reports.html", prod=prod, order_summary=order_summary)

    @app.route("/reports/export", methods=["POST"])
    @role_required("manager")
    def reports_export():
        kind = request.form.get("kind", "production")
        if kind == "production":
            rows = db.query_all(
                """SELECT h.heat_no, r.code, f.name, h.grade, h.actual_tonnage, h.status
                   FROM production_heats h JOIN furnaces f ON f.id=h.furnace_id
                   JOIN regions r ON r.id=h.region_id ORDER BY h.created_at""")
            csv_text = build_csv(
                ["heat_no", "region", "furnace", "grade", "tonnage", "status"],
                [[r["heat_no"], r["code"], r["name"], r["grade"],
                  r["actual_tonnage"], r["status"]] for r in rows])
        else:  # orders
            rows = db.query_all("SELECT order_no, customer, product_type, grade, "
                                "quantity_tonnes, status FROM orders ORDER BY created_at")
            csv_text = build_csv(
                ["order_no", "customer", "product", "grade", "tonnes", "status"],
                [[r["order_no"], r["customer"], r["product_type"], r["grade"],
                  r["quantity_tonnes"], r["status"]] for r in rows])
        dest = save_report(f"{kind}-report", csv_text)
        write_audit("EXPORT_REPORT", "report", None, f"{kind} -> {dest}")
        flash(f"Report exported to: {dest}", "success")
        return redirect(url_for("reports"))

    # ----------------------------------------------- executive rollup ---------
    @app.route("/exec")
    @role_required("manager")
    def exec_portal():
        rollup = db.query_all("SELECT * FROM v_kpi_by_region ORDER BY code")
        totals = {
            "tonnes": sum(r["tonnes_produced"] for r in rollup),
            "heats": sum(r["total_heats"] for r in rollup),
            "pending": sum(r["orders_pending"] for r in rollup),
            "stock": sum(r["stock_tonnes"] for r in rollup),
        }
        return render_template("exec.html", rollup=rollup, totals=totals)

    # ------------------------------------------------ monitoring & health -----
    @app.route("/monitoring")
    @login_required
    def monitoring():
        m = system_metrics()
        recent = db.query_all(
            "SELECT username, action, entity_type, entity_id, created_at "
            "FROM audit_log ORDER BY created_at DESC LIMIT 15")
        return render_template("monitoring.html", m=m, audit=recent,
                               db_ok=db.ping())

    @app.route("/api/metrics")
    @login_required
    def api_metrics():
        return jsonify(system_metrics())

    @app.route("/healthz")
    def healthz():
        """Liveness probe for health_check.sh / ALB target group / CloudWatch."""
        ok = db.ping()
        return (jsonify(status="ok", db=ok, region=app.config["APP_REGION"]),
                200 if ok else 503)

    # ---------------------------------------------------- user management -----
    @app.route("/users")
    @role_required("admin")
    def users():
        rows = db.query_all(
            "SELECT u.id, u.username, u.full_name, u.role, u.is_active, r.code AS region "
            "FROM users u LEFT JOIN regions r ON r.id=u.region_id ORDER BY u.id")
        regions = db.query_all("SELECT id, code, name FROM regions ORDER BY code")
        return render_template("users.html", users=rows, regions=regions)

    @app.route("/users/new", methods=["POST"])
    @role_required("admin")
    def user_new():
        from werkzeug.security import generate_password_hash
        f = request.form
        if f["role"] not in ("admin", "manager", "operator"):
            abort(400)
        uid = db.execute(
            """INSERT INTO users (username, password_hash, full_name, role, region_id)
               VALUES (%s,%s,%s,%s,%s)""",
            (f["username"], generate_password_hash(f["password"]), f["full_name"],
             f["role"], f["region_id"] or None))
        write_audit("CREATE_USER", "user", uid, f"{f['username']} ({f['role']})")
        flash(f"User {f['username']} created.", "success")
        return redirect(url_for("users"))

    # ------------------------------------------------------- error pages ------
    @app.errorhandler(403)
    def forbidden(e):
        return render_template("error.html", code=403,
                               msg="You don't have permission for that action."), 403

    @app.errorhandler(404)
    def not_found(e):
        return render_template("error.html", code=404, msg="Page not found."), 404

    return app


app = create_app()

if __name__ == "__main__":
    # Dev server only — production uses gunicorn (see wsgi.py / Dockerfile).
    app.run(host="0.0.0.0", port=5001, debug=False)
