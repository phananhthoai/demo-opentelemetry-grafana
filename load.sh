#!/usr/bin/env bash
# Tạo traffic cho demo: mỗi giây 1 webhook rỗng (qua RabbitMQ -> worker) + 1 GET trang chủ (MySQL)
# ./load.sh [số giây, mặc định 300]
DUR=${1:-300}
B=$(docker ps -q -f name=alert_backends.1)
docker exec -i "$B" python - "$DUR" <<'PY'
import sys, time, urllib.request
end = time.time() + int(sys.argv[1]); n = 0
while time.time() < end:
    try:
        r = urllib.request.Request("http://localhost/webhook/", data=b'{"alerts": []}',
                                   headers={"Content-Type": "application/json"}, method="POST")
        urllib.request.urlopen(r, timeout=5).read()
        urllib.request.urlopen("http://localhost/", timeout=5).read()
        n += 1
    except Exception as e:
        print("lỗi:", e)
    time.sleep(1)
print("đã gửi", n, "lượt")
PY
