#!/usr/bin/env bash
# Drill 1: bad deploy (600 ms extra backend latency) detected by the SLO alert, then recovered with helm rollback.
# Prerequisites: cluster up, `make demo-monitored` done, `make port-forward-prometheus` running in another terminal,
# a load generator sending traffic to the frontend (see docs/drills/drill-1-bad-deploy-latency.md).
# Polls Prometheus every 5 seconds, so every time below is accurate to about 5 seconds.
set -u
PROM="${PROM:-http://localhost:9090}"
LATENCY_MS="${LATENCY_MS:-600}"
HOLD_AFTER_FIRING="${HOLD_AFTER_FIRING:-45}"   # seconds to keep the fault on after the alert fires, so the page is sent
ALERT=BackendLatencyFastBurn

now() { date +%s; }
stamp() { date -u +%T; }
query() { curl -s "$PROM/api/v1/query" --data-urlencode "query=$1"; }
alert_state() {   # prints pending, firing or none
  query "ALERTS{alertname=\"$ALERT\"}" | python -c "
import json,sys
r=json.load(sys.stdin)['data']['result']
print(r[0]['metric']['alertstate'] if r else 'none')"
}
bad_ratio() {
  query 'backend:latency_bad_ratio:rate1m' | python -c "
import json,sys
r=json.load(sys.stdin)['data']['result']
print(r[0]['value'][1] if r else 'nodata')"
}

GOOD_REV=$(helm history demo --max 1 -o json | python -c "import json,sys; print(json.load(sys.stdin)[-1]['revision'])")
echo "$(stamp) good revision: $GOOD_REV, baseline alert=$(alert_state) bad_ratio=$(bad_ratio)"

T_INJECT=$(now)
echo "$(stamp) INJECT: helm upgrade backend.extraLatencyMs=$LATENCY_MS"
helm upgrade demo charts/demo --reuse-values --set backend.extraLatencyMs="$LATENCY_MS" --wait >/dev/null
T_UPGRADED=$(now)
echo "$(stamp) upgrade finished after $((T_UPGRADED - T_INJECT)) s"

T_PENDING=""; T_FIRING=""
while [ -z "$T_FIRING" ]; do
  s=$(alert_state)
  if [ "$s" = "pending" ] && [ -z "$T_PENDING" ]; then T_PENDING=$(now); echo "$(stamp) alert PENDING (+$((T_PENDING - T_INJECT)) s)"; fi
  if [ "$s" = "firing" ]; then T_FIRING=$(now); echo "$(stamp) alert FIRING (+$((T_FIRING - T_INJECT)) s)"; fi
  [ $(( $(now) - T_INJECT )) -gt 600 ] && { echo "gave up after 10 minutes"; exit 1; }
  sleep 5
done

echo "$(stamp) holding the fault for $HOLD_AFTER_FIRING s so the page is delivered"
sleep "$HOLD_AFTER_FIRING"

T_ROLLBACK=$(now)
echo "$(stamp) ROLLBACK: helm rollback demo $GOOD_REV"
helm rollback demo "$GOOD_REV" --wait >/dev/null
T_ROLLED=$(now)
echo "$(stamp) rollback finished after $((T_ROLLED - T_ROLLBACK)) s"

T_CLEAR=""; T_ZERO=""
while [ -z "$T_CLEAR" ] || [ -z "$T_ZERO" ]; do
  s=$(alert_state); r=$(bad_ratio)
  if [ "$s" = "none" ] && [ -z "$T_CLEAR" ]; then T_CLEAR=$(now); echo "$(stamp) alert CLEARED (+$((T_CLEAR - T_ROLLBACK)) s after rollback started)"; fi
  if [ "$r" = "0" ] && [ -z "$T_ZERO" ]; then T_ZERO=$(now); echo "$(stamp) bad ratio back to 0 (+$((T_ZERO - T_ROLLBACK)) s after rollback started)"; fi
  [ $(( $(now) - T_ROLLBACK )) -gt 600 ] && { echo "gave up after 10 minutes"; exit 1; }
  sleep 5
done

echo
echo "SUMMARY (seconds)"
echo "time to detect, pending : $((T_PENDING - T_INJECT))"
echo "time to detect, firing  : $((T_FIRING - T_INJECT))   (measured from the start of helm upgrade)"
echo "fault held after firing : $((T_ROLLBACK - T_FIRING))"
echo "time to recover, alert  : $((T_CLEAR - T_ROLLBACK))   (from the start of helm rollback)"
echo "time to recover, ratio 0: $((T_ZERO - T_ROLLBACK))"
echo "total fault duration    : $((T_ZERO - T_INJECT))"
