#!/bin/sh
# Tao data source, noi nhan va luat canh bao cho Grafana cua lab qua API (chay 1 lan).
# Header X-Disable-Provenance giu luat o trang thai SUA DUOC tren giao dien.
# Luat dang chay nam trong database cua Grafana, sua tren giao dien thi file nay KHONG doi theo.
set -eu
URL=${GRAFANA_URL:-http://localhost:13001}

call() {
  curl -sS --fail-with-body -o /dev/null -u admin:admin -X "$1" "$URL$2" \
    -H 'Content-Type: application/json' -H 'X-Disable-Provenance: true' --data-binary @-
  echo "OK $1 $2"
}

call POST /api/datasources <<'JSON'
{"name":"Prometheus","uid":"prom","type":"prometheus","access":"proxy","url":"http://prometheus-1:9090","isDefault":true}
JSON

call POST /api/folders <<'JSON'
{"uid":"bai5","title":"Bai 5"}
JSON

call POST /api/v1/provisioning/contact-points <<'JSON'
{"uid":"webhook","name":"team-webhook","type":"webhook","settings":{"url":"http://receiver:8080/grafana"}}
JSON

call PUT /api/v1/provisioning/policies <<'JSON'
{"receiver":"team-webhook","group_by":["alertname","instance"],"group_wait":"5s","group_interval":"30s","repeat_interval":"4h"}
JSON

# interval = 10 giay, la muc toi thieu mac dinh cua Grafana
call PUT /api/v1/provisioning/folder/bai5/rule-groups/availability <<'JSON'
{
  "title": "availability",
  "folderUid": "bai5",
  "interval": 10,
  "rules": [{
    "uid": "serverdown", "title": "ServerDown", "folderUID": "bai5", "ruleGroup": "availability",
    "orgID": 1, "condition": "B", "for": "10s", "noDataState": "NoData", "execErrState": "Error",
    "labels": {"severity": "critical"},
    "data": [
      {"refId": "A", "datasourceUid": "prom", "relativeTimeRange": {"from": 60, "to": 0},
       "model": {"refId": "A", "expr": "up{job=\"servers\"}", "instant": true}},
      {"refId": "B", "datasourceUid": "__expr__", "relativeTimeRange": {"from": 0, "to": 0},
       "model": {"refId": "B", "type": "threshold", "expression": "A",
                 "conditions": [{"evaluator": {"type": "lt", "params": [1]}}]}}
    ]
  }]
}
JSON
