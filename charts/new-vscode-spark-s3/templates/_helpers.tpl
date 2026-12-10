{{/* Create the name of the secret S3 to use */}}
{{- define "library-chart.secretNameS3" -}}
{{- if (.Values.s3).enabled }}
{{- $name := printf "%s-secrets3" (include "library-chart.fullname" .) }}
{{- default $name .Values.s3.secretName }}
{{- else }}
{{- default "default" .Values.s3.secretName }}
{{- end }}
{{- end }}

{{/* Override of the library-chart sparkConf routine.
      Identical to the library version, plus: in "profiles" mode (s3.profiles not empty)
      the S3 credentials secret must also be mounted inside the Spark driver and
      executor pods, and S3A must read the credentials from the mounted AWS profile
      files (read-only) instead of AWS_* environment variables.
      The secret name is resolved dynamically via library-chart.secretNameS3, so the
      generated spark.kubernetes.{driver,executor}.secrets.<name> keys always point
      to the secret actually created by this chart (or the one set in s3.secretName). */}}
{{- define "library-chart.sparkConf" -}}
{{- $context := . }}
{{- if and ($context.Values.s3).enabled (not (empty $context.Values.s3.profiles)) }}
{{- $s3SecretName := include "library-chart.secretNameS3" $context }}
{{- printf "spark.kubernetes.driver.secrets.%s /home/onyxia/.aws\n" $s3SecretName }}
{{- printf "spark.kubernetes.executor.secrets.%s /home/onyxia/.aws\n" $s3SecretName }}
{{- printf "spark.hadoop.fs.s3a.aws.credentials.provider org.apache.hadoop.fs.s3a.auth.ProfileAWSCredentialsProvider\n" }}
{{- end }}
{{- range $key, $value := (.Values.spark).config | default dict }}
{{- printf "%s %s\n" $key (tpl $value $context) }}
{{- end }}
{{- range $key, $value := (.Values.spark).userConfig | default dict }}
{{- printf "%s %s\n" $key (tpl $value $context) }}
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
