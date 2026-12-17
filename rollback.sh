#!/usr/bin/env bash
# Trả alert về như cũ (image, lệnh, env, network trước đó)
set -euo pipefail
docker service rollback alert_backends
docker service rollback alert_worker
docker service rollback monitor_grafana
docker service rollback monitor_prometheus   # tắt remote-write, rời otel_net
# Gỡ hẳn: rm /mnt/shared/grafana/datasources/otel.yml && docker stack rm otel
