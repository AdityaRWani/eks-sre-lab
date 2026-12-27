# Drill 1: bad deploy adds latency, alert fires, rollback recovers

Date: 2026-12-27. Environment: the lab cluster (EKS 1.35, 2 spot nodes), demo chart revision 1 (healthy), kube-prometheus-stack 96.11.0. Run by `scripts/drill1.sh`, which polls Prometheus every 5 seconds, so every time below is accurate to about 5 seconds.

## Scenario

A release goes out that makes the backend slow: `helm upgrade --reuse-values --set backend.extraLatencyMs=600`. Pods stay Ready and nothing crashes, so Kubernetes reports a healthy service. Only the SLO alert can notice.

SLO: 99% of backend requests under 250 ms. Page: burn rate above 14.4x on both the 1 minute and 5 minute windows for 30 seconds (lab windows; production would use 1 hour and 5 minutes).

Load: one in-cluster pod looping `curl` against the frontend, about 4.6 backend requests per second at baseline. The loop is sequential, so when the backend slows down the request rate falls (about 1 to 2 requests per second at 600 ms), which is visible on the dashboard.

## Timeline (UTC; EST is 5 hours earlier)

| Clock | Seconds | Event |
|---|---|---|
| 12:36:41 | | Baseline: alert none, bad ratio 0 (3 minutes of healthy traffic first) |
| 12:36:42 | 0 | `helm upgrade` starts (fault injected) |
| 12:36:54 | 12 | `helm upgrade --wait` returns: new backend pods Ready |
| 12:39:04 | 142 | Alert `BackendLatencyFastBurn` pending |
| 12:39:36 | 174 | Alert firing; Alertmanager publishes to SNS; email received at 7:39 AM EST |
| 12:40:26 | 224 | `helm rollback demo 1` starts (fault held 50 s after firing, on purpose, so the page is sent) |
| 12:40:35 | 233 | Rollback finished: old pods back |
| 12:41:33 | 291 | Alert cleared and 1 minute bad ratio back to 0 |

## Results

| Measure | Value |
|---|---|
| Time to detect (firing, from the start of the upgrade) | 174 s |
| Time to pending | 142 s |
| Time to recover (alert cleared, from the start of the rollback) | 67 s |
| Total fault duration, upgrade to ratio 0 | 291 s |
| Page delivered | yes: Alertmanager counter `alertmanager_notifications_total{integration="sns"}` = 1, failed = 0, email received |
| SLO impact (share of the budget consumed) | not computed |

What the dashboard showed (screenshot below, 30 minute range, local time 7:35 to 7:45 AM EST):
- The 1 minute burn rate went to 100, the maximum for a 1% budget (every request slow), and stayed there until the rollback.
- The 5 minute burn rate climbed more slowly and peaked near 50, then decayed over about 5 minutes after the rollback. It crossed the 14.4 line well before the alert fired, which is why the alert waits for both windows and for `for: 30s`.
- p95 latency rose to about 950 ms against the 250 ms line.
- Request throughput fell from about 4.7 to about 1.2 requests per second while the backend was slow, because the load generator waits for each response.

![Latency SLO dashboard during drill 1](../img/drill1-grafana-dashboard.png)

The page email (subject, labels and summary; the footer with my account details is cropped out):

![SNS page email](../img/drill1-page-email.png)

For comparison, the first monitoring check on 2026-12-26 (timed by hand, polling every 30 s) fired in about 125 s and cleared in about 65 s. The detection times differ by about 50 s between two runs of the same fault, so I would quote "2 to 3 minutes" for this alert with these lab windows, not a precise figure.

## Why it takes minutes to fire

I did not instrument each delay, so this is the reasoning, not a measurement:
- Prometheus evaluates the rule group every 30 seconds, and the demo targets are scraped every 15 seconds.
- The 5 minute window averages the slow requests with the healthy ones before them, so the ratio needs time to climb above 14.4% bad.
- The rule adds `for: 30s` on top (pending to firing was 32 s here).
- Recovery is faster because the alert needs both windows above the threshold. As soon as the 1 minute window is clean the alert clears, even though the 5 minute window is still elevated for a few minutes.

## What worked

- The alert caught a failure that Kubernetes did not report: all pods Ready, no restarts, no 5xx.
- The page reached a human through SNS the first time, and it carried the right labels (`severity = page`).
- Rollback to the known good revision was one command and took 9 seconds to complete.

## What was missing

1. **The page has no runbook link.** The email shows the alert name, summary and labels only. At 3 a.m. the reader has to know where the runbook is. Follow-up: add a `runbook_url` annotation to the PrometheusRule.
2. **The "Source" link in the email cannot be opened.** It points at the in-cluster address `kps-prometheus.monitoring:9090`. Follow-up: set an external URL for Prometheus or drop the link from the template.
3. **No error-rate alert and no slow-burn alert.** This drill only proves the fast-burn latency path. A 30% error rate or a steady 3x burn would not page. The runbook says so.
4. **No measurement of user impact.** The load generator is a single sequential client, so it understates how many users a real outage would touch. SLO budget consumed was not computed.

## Follow-ups

- Add `runbook_url` to the alert annotations and point it at `docs/runbooks/backend-latency-slo.md`.
- Fix or remove the unreachable Source link.
- Add an error-rate SLO and a slow-burn window pair.
- Try the production windows (1 hour and 5 minutes) once on a longer session and compare detection time.
- Make `scripts/drill1.sh` also record the 5 minute ratio, so the decay after rollback is in the output.
