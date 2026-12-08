{{/* Create the name of the secret S3 to use */}}
{{- define "library-chart.secretNameS3" -}}
{{- if (.Values.s3).enabled }}
{{- $name := printf "%s-secrets3" (include "library-chart.fullname" .) }}
{{- default $name .Values.s3.secretName }}
{{- else }}
{{- default "default" .Values.s3.secretName }}
{{- end }}
{{- end }}

{{/* Template to generate a secret for S3.
      In "profiles" mode the secret holds two files, mounted read-only:
        - config      -> ~/.aws/config
        - credentials -> ~/.aws/credentials
      In flat mode it holds AWS_* environment variables instead. */}}
{{- define "library-chart.secretS3" -}}
{{- if (.Values.s3).enabled -}}
apiVersion: v1
kind: Secret
metadata:
  name: {{ include "library-chart.secretNameS3" . }}
  labels:
    {{- include "library-chart.labels" . | nindent 4 }}
type: Opaque
stringData:
{{- if empty (.Values.s3).profiles }}
  AWS_ACCESS_KEY_ID: {{ .Values.s3.accessKeyId | quote }}
  AWS_S3_ENDPOINT: {{ .Values.s3.endpoint | quote }}
  AWS_ENDPOINT_URL: {{ printf "https://%s/" .Values.s3.endpoint | quote }}
  S3_ENDPOINT: {{ printf "https://%s/" .Values.s3.endpoint | quote }}
  AWS_DEFAULT_REGION: {{ .Values.s3.defaultRegion | quote }}
  AWS_SECRET_ACCESS_KEY: {{ .Values.s3.secretAccessKey | quote }}
  AWS_SESSION_TOKEN: {{ .Values.s3.sessionToken | quote }}
  AWS_PATH_STYLE_ACCESS: "{{ .Values.s3.pathStyleAccess }}"
  AWS_WORKING_DIRECTORY_PATH: "{{ .Values.s3.workingDirectoryPath }}"
{{- else }}
  config: |
    {{- range $name, $profile := .Values.s3.profiles }}
    {{- if eq $profile.profileName "default" }}
    [default]
    {{- else }}
    [profile {{ $profile.profileName }}]
    {{- end }}
    {{- if  $profile.defaultRegion }}
    region = {{ $profile.defaultRegion }}
    {{- end }}
    {{- if $profile.endpoint }}
    endpoint_url = {{ printf "https://%s" $profile.endpoint }}
    {{- end }}
    {{- if $profile.scopes }}
    scope = [{{ join "," $profile.scopes }}]
    {{- end }}
    {{- if $profile.pathStyleAccess }}
    s3 = 
      addressing_style = path
    {{- else }}
    s3 = 
      addressing_style = virtual
    {{- end }}
    {{- end }}
  credentials: | 
    {{- range $name, $profile := .Values.s3.profiles }}
    [{{ $profile.profileName }}]
    {{- if $profile.accessKeyId }}
    aws_access_key_id = {{ $profile.accessKeyId }}
    {{- end }}
    {{- if  $profile.secretAccessKey }}
    aws_secret_access_key = {{ $profile.secretAccessKey }}
    {{- end }}
    {{- if $profile.sessionToken }}
    aws_session_token = {{ $profile.sessionToken }}
    {{- end }}
    {{- end }}
{{- end }}
{{- end }}
{{- end }}

{{/* Override library-chart.sparkConf.
      In S3 "profiles" mode Spark reads/writes s3a:// WITHOUT a core-site.xml,
      driven by the AWS profile files (mounted read-only at ~/.aws):
        - endpoint : from the profile endpoint_url in ~/.aws/config (the AWS SDK
                     v2 reads it; Hadoop only overrides the endpoint when
                     fs.s3a.endpoint is set, which we deliberately leave unset)
        - region   : from the profile region in ~/.aws/config (we set
                     fs.s3a.endpoint.region to EMPTY so Hadoop falls back to the
                     SDK region chain instead of forcing us-east-2)
        - creds    : from ~/.aws/credentials (auto-updated, no pod restart on
                     key rotation)
      Only the minimal Hadoop-specific switches remain in the spark conf:
        - fs.s3a.endpoint.region (empty) : trigger for the SDK region chain
        - fs.s3a.path.style.access       : Hadoop concept (not in the AWS
                                            profile), emitted only when the
                                            default profile requests path style */}}
{{- define "library-chart.sparkConf" -}}
{{- $context := . }}
{{- range $key, $value := (.Values.spark).config | default dict }}
{{- printf "%s %s\n" $key (tpl $value $context) }}
{{- end }}
{{- range $key, $value := (.Values.spark).userConfig | default dict }}
{{- printf "%s %s\n" $key (tpl $value $context) }}
{{- end }}
{{- if and (.Values.s3).enabled (not (empty .Values.s3.profiles)) }}
{{- printf "spark.hadoop.fs.s3a.endpoint.region \n" }}
{{- range .Values.s3.profiles }}
{{- if and (eq .profileName "default") .pathStyleAccess }}
{{- printf "spark.hadoop.fs.s3a.path.style.access true\n" }}
{{- end }}
{{- end }}
{{- end }}
{{- end }}
