"""Central configuration — everything comes from environment variables so the
same image runs locally, in Docker, and on EC2 (12-factor style)."""
import os
from dotenv import load_dotenv

load_dotenv()  # loads .env if present; no-op when real env vars are set


class Config:
    SECRET_KEY = os.environ.get("SECRET_KEY", "dev-insecure-key-change-me")

    # Database (RDS MySQL)
    DB_HOST = os.environ.get("DB_HOST", "localhost")
    DB_PORT = int(os.environ.get("DB_PORT", "3306"))
    DB_USER = os.environ.get("DB_USER", "admin")
    DB_PASSWORD = os.environ.get("DB_PASSWORD", "")
    DB_NAME = os.environ.get("DB_NAME", "steeltech_db")

    # AWS / S3
    AWS_REGION = os.environ.get("AWS_REGION", "ap-southeast-2")
    S3_BUCKET = os.environ.get("S3_BUCKET", "").strip()
    REPORT_DIR = os.environ.get("REPORT_DIR", "/tmp/steeltech-reports")

    # Deployment label (which plant/region this node serves)
    APP_REGION = os.environ.get("APP_REGION", "MUM")
