{{- define "runtime.pod" -}}
automountServiceAccountToken: false
securityContext:
  runAsNonRoot: true
  runAsUser: 10001
  runAsGroup: 10001
  fsGroup: 10001
  seccompProfile: {type: RuntimeDefault}
{{- end }}

{{- define "runtime.container" -}}
imagePullPolicy: IfNotPresent
securityContext:
  readOnlyRootFilesystem: true
  allowPrivilegeEscalation: false
  capabilities: {drop: ["ALL"]}
resources:
  requests: {cpu: 20m, memory: 32Mi}
  limits: {cpu: 500m, memory: 192Mi}
{{- end }}
