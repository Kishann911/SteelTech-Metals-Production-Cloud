# SteelTech web tier — Flask served by Gunicorn
FROM python:3.12-slim

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PIP_NO_CACHE_DIR=1

WORKDIR /app

# Install deps first for better layer caching
COPY requirements.txt .
RUN pip install -r requirements.txt

# App code (templates, static, modules). .env is excluded via .dockerignore.
COPY . .

# Run as a non-root user
RUN useradd --create-home --uid 10001 appuser
USER appuser

EXPOSE 8000

# Liveness: the login page renders without a DB, so a 200 proves the app is up.
HEALTHCHECK --interval=30s --timeout=4s --start-period=15s --retries=3 \
  CMD python -c "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8000/login',timeout=3).status==200 else 1)" || exit 1

# 3 workers is plenty for t3.micro; logs to stdout/stderr for the CW agent.
CMD ["gunicorn", "-w", "3", "-b", "0.0.0.0:8000", \
     "--access-logfile", "-", "--error-logfile", "-", "wsgi:app"]
