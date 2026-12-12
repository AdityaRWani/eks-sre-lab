{{- define "demo.appenv" -}}
- { name: FAIL_RATE, value: {{ .failRate | quote }} }
- { name: EXTRA_LATENCY_MS, value: {{ .extraLatencyMs | quote }} }
- { name: CRASH_ON_START, value: {{ .crashOnStart | quote }} }
{{- end -}}
