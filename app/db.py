"""Thin PyMySQL data-access layer.

One connection per request, stored on Flask's `g` and closed on teardown.
Helpers return dict rows. All queries are parameterised (%s) to avoid SQL
injection — never f-string user input into SQL.
"""
import pymysql
from flask import g, current_app


def get_conn():
    if "db_conn" not in g:
        cfg = current_app.config
        g.db_conn = pymysql.connect(
            host=cfg["DB_HOST"],
            port=cfg["DB_PORT"],
            user=cfg["DB_USER"],
            password=cfg["DB_PASSWORD"],
            database=cfg["DB_NAME"],
            charset="utf8mb4",
            cursorclass=pymysql.cursors.DictCursor,
            autocommit=False,
            connect_timeout=5,
        )
    return g.db_conn


def close_conn(exc=None):
    conn = g.pop("db_conn", None)
    if conn is not None:
        conn.close()


def query_all(sql, params=None):
    with get_conn().cursor() as cur:
        cur.execute(sql, params or ())
        return cur.fetchall()


def query_one(sql, params=None):
    with get_conn().cursor() as cur:
        cur.execute(sql, params or ())
        return cur.fetchone()


def execute(sql, params=None):
    """INSERT/UPDATE/DELETE — commits and returns lastrowid."""
    conn = get_conn()
    with conn.cursor() as cur:
        cur.execute(sql, params or ())
        conn.commit()
        return cur.lastrowid


def ping():
    """Used by /healthz to prove DB connectivity."""
    try:
        query_one("SELECT 1 AS ok")
        return True
    except Exception:
        return False
