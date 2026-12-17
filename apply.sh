#!/usr/bin/env bash
# Triển khai demo OTel cho stack alert. Chạy từng bước, đọc kỹ trước khi chạy.
set -euo pipefail
cd "$(dirname "$0")"
IMG=alert-otel:0.0.15-demo-log   # build: Dockerfile.alert-otel rồi Dockerfile.alert-otel-log (context ~/alert_app)

# 1. Stack otel (Tempo, Loki, Alloy) + network otel_net
docker stack deploy -c otel-stack.yml otel

# 2. Image alert có OTel
docker build -f Dockerfile.alert-otel -t $IMG .

# 3. Grafana: datasource Tempo + Loki, nối vào otel_net
sudo cp grafana-otel-datasources.yml /mnt/shared/grafana/datasources/otel.yml
docker service update --network-add otel_net monitor_grafana

# 4. Biến OTEL dùng chung
COMMON=(
  --env-add OTEL_EXPORTER_OTLP_ENDPOINT=http://alloy:4318
  --env-add OTEL_EXPORTER_OTLP_PROTOCOL=http/protobuf
  --env-add OTEL_TRACES_EXPORTER=otlp
  --env-add OTEL_METRICS_EXPORTER=none
  --env-add OTEL_LOGS_EXPORTER=otlp
  --env-add OTEL_PYTHON_LOG_CORRELATION=true
  --env-add DJANGO_SETTINGS_MODULE=demo_app.settings
  --env-add OTEL_RESOURCE_ATTRIBUTES=deployment.environment=demo
  --network-add otel_net
  --image $IMG --no-resolve-image
)

# 5. Web (uvicorn/Django) -> producer Celery
docker service update "${COMMON[@]}" \
  --env-add OTEL_SERVICE_NAME=alert-backends \
  --args "opentelemetry-instrument uvicorn demo_app.asgi:application --host 0.0.0.0 --port 80" \
  alert_backends

# 6. Worker Celery (consumer RabbitMQ). --pool=threads: tránh lỗi exporter sau khi fork (prefork)
docker service update "${COMMON[@]}" \
  --env-add OTEL_SERVICE_NAME=alert-worker \
  --args "opentelemetry-instrument celery -A demo_app worker -l INFO --pool=threads --concurrency=8" \
  alert_worker

# 7. Service Graph: Prometheus nhận remote-write từ Tempo metrics-generator (alias prometheus trên otel_net)
docker service update \
  --args "--config.file=/etc/prometheus/prometheus.yml --storage.tsdb.path=/prometheus --web.console.libraries=/usr/share/prometheus/console_libraries --web.console.templates=/usr/share/prometheus/consoles --web.external-url=https://prometheus.hocdevops.me --web.enable-remote-write-receiver --enable-feature=exemplar-storage" \
  --network-add name=otel_net,alias=prometheus \
  monitor_prometheus
