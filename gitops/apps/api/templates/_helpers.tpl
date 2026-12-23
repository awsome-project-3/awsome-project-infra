{{- define "api.image" -}}
{{ required "image.registry 필요" .Values.image.registry }}/{{ .Values.image.repository }}:{{ required "image.tag 필요" .Values.image.tag }}
{{- end }}

{{- define "api.podSecurity" -}}
runAsNonRoot: true
runAsUser: 10001
seccompProfile:
  type: RuntimeDefault
{{- end }}

{{- define "api.containerSecurity" -}}
allowPrivilegeEscalation: false
capabilities:
  drop: [ALL]
{{- end }}
