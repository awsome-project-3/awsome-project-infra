{{- define "app.destination" -}}
server: https://kubernetes.default.svc
namespace: {{ . }}
{{- end }}

{{- define "app.syncPolicy" -}}
automated:
  prune: true
  selfHeal: true
syncOptions:
  - CreateNamespace=true
  - ServerSideApply=true
  - RespectIgnoreDifferences=true
retry:
  limit: 5
  backoff:
    duration: 10s
    factor: 2
    maxDuration: 2m
{{- end }}
