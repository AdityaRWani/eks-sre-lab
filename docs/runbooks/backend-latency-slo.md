# Runbook: BackendLatencyFastBurn

Alert: `BackendLatencyFastBurn`, severity `page`. Defined in `charts/demo/templates/prometheusrule.yaml`. Delivered by Alertmanager to the SNS topic, which emails the on-call address.

## What it means

More than 14.4 times the allowed share of backend requests are slower than 250 ms, on both the 1 minute and the 5 minute window, for at least 30 seconds. At that rate a 30 day error budget would be gone in about 50 hours (720 hours divided by 14.4). Users are seeing slow responses now.

The two windows are deliberate: the 5 minute window shows it is a real trend, the 1 minute window shows it is still happening, so the alert clears soon after a fix.

## First 5 minutes

1. Confirm you are on the right cluster: `kubectl config current-context`.
2. Look at the dashboard `latency-slo` in Grafana (`make port-forward-grafana`, then `make grafana-password`). Is the slowdown in the backend only, or in the frontend as well?
3. What changed recently? `helm history demo`. A new revision just before the alert is the most likely cause.
4. Are the pods healthy? `kubectl get pods` (restarts, not Ready) and `kubectl top pods` if metrics-server is installed. A readiness probe passing does not mean the service is fast.
5. Check the injected or configured latency: `helm get values demo`. In this lab `backend.extraLatencyMs` above 0 is a deliberate fault switch.

## Mitigation

- Bad release: roll back first, investigate second. `helm rollback demo <last good revision> --wait`. In drill runs this has returned latency to normal within about a minute.
- Fault switch left on: `helm upgrade demo charts/demo --reuse-values --set backend.extraLatencyMs=0`.
- Not caused by a release and not fixed by a rollback: scale the backend (`kubectl scale deploy/backend --replicas=3`) and check node pressure (`kubectl describe nodes`). This lab has two small spot nodes, so capacity is the next suspect.

## Verify recovery

- The bad-request ratio query `backend:latency_bad_ratio:rate1m` returns to 0 within a minute or two.
- The alert leaves the firing state in Prometheus (Status, Alerts) or Alertmanager.
- No new page arrives for 10 minutes.

## What this alert does not catch

- Errors (HTTP 500s) without slowness: there is no error-rate SLO yet.
- A slow burn (for example 3 times too fast for hours): there is no second, longer-window alert yet.
- A frontend-only slowdown: the rule measures the backend service only.

## After the incident

Write a short post-incident review: timeline (inject or change, detect, mitigate, recover), what the alert and this runbook were missing, one follow-up. Drill 1's review is in `docs/drills/`.
