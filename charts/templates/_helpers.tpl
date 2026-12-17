{{- define "sonarqube-wrapper.activeProfile" -}}
{{- dig "activeProfile" "" (.Values.global | default dict) | default .Values.activeProfile -}}
{{- end -}}
