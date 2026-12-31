FROM python:3.15-slim@sha256:0f67aa500f18586fe4e9bb124c4431661e28e5254fddab76027fc8b8fc751b8a AS build
COPY python/requirements.txt /tmp/requirements.txt
RUN python -m venv /opt/venv && /opt/venv/bin/pip install --no-cache-dir -r /tmp/requirements.txt

FROM python:3.15-slim@sha256:0f67aa500f18586fe4e9bb124c4431661e28e5254fddab76027fc8b8fc751b8a
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 VISITS_DB=/data/visits.sqlite3
COPY --from=build /opt/venv /opt/venv
RUN mkdir /data && chown 10001:10001 /data
WORKDIR /app/python
COPY web/ /app/web/
COPY python/templates/ templates/
COPY python/app.py python/comparison.py ./
USER 10001:10001
EXPOSE 5000
HEALTHCHECK --interval=10s --timeout=3s --start-period=5s CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:5000/healthz',timeout=2)"]
CMD ["/opt/venv/bin/gunicorn", "--bind=0.0.0.0:5000", "--threads=4", "--no-control-socket", "--access-logfile=-", "--access-logformat=%(m)s %(U)s %(s)s", "app:create_app()"]
