{{/*
The namespace of the operator: `namespace`, or the namespace of the release when `namespace` is
empty.
*/}}
{{- define "mirrord-operator.namespace" -}}
{{- .Values.namespace | default .Release.Namespace -}}
{{- end }}

{{/* Common labels */}}
{{- define "mirrord-operator.labels" -}}
app.kubernetes.io/name: {{ $.Chart.Name }}
helm.sh/chart: {{ printf "%s-%s" $.Chart.Name $.Chart.Version | replace "+" "_" }}
app.kubernetes.io/instance: {{ $.Release.Name }}
app.kubernetes.io/version: {{ $.Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ $.Release.Service }}
{{- if .Values.operator.labels }}
{{- toYaml .Values.operator.labels | nindent 0 }}
{{- end }}
{{- end }}

{{/* Common annotations */}}
{{- define "mirrord-operator.annotations" -}}
{{- if .Values.operator.annotations }}
{{- toYaml .Values.operator.annotations }}
{{- end }}
{{- end }}

{{/* Returns the effective agent priority class name */}}
{{- define "mirrord-operator.agentExtraConfigPriorityClassName" -}}
{{- if and .Values.agent.extraConfig (kindIs "map" .Values.agent.extraConfig) (hasKey .Values.agent.extraConfig "priority_class_name") -}}
{{- index .Values.agent.extraConfig "priority_class_name" -}}
{{- end -}}
{{- end }}

{{/* Returns the effective agent priority class name */}}
{{- define "mirrord-operator.agentPriorityClassName" -}}
{{- $extraPriorityClassName := include "mirrord-operator.agentExtraConfigPriorityClassName" . | trim -}}
{{- if $extraPriorityClassName -}}
{{- $extraPriorityClassName -}}
{{- else if .Values.agent.priorityClass.create -}}
{{- default "mirrord-agent-pod" .Values.agent.priorityClass.name -}}
{{- else if .Values.agent.priorityClass.name -}}
{{- .Values.agent.priorityClass.name -}}
{{- end -}}
{{- end }}

{{/* Validate license source configuration before rendering the chart */}}
{{- define "mirrord-operator.validateLicense" -}}
{{- $pemGsmRef := coalesce .Values.license.pemGsmRef .Values.license.gsmRef -}}
{{- if and .Values.license.pemGsmRef .Values.license.gsmRef -}}
{{- fail "license.pemGsmRef conflicts with a legacy PEM GSM value; only one can be set." -}}
{{- end -}}
{{- if and .Values.license.key .Values.license.keyRef -}}
{{- fail "Only one of license.key, license.keyRef, or license.keyGsmRef can be set." -}}
{{- end -}}
{{- if and .Values.license.key .Values.license.keyGsmRef -}}
{{- fail "Only one of license.key, license.keyRef, or license.keyGsmRef can be set." -}}
{{- end -}}
{{- if and .Values.license.keyRef .Values.license.keyGsmRef -}}
{{- fail "Only one of license.key, license.keyRef, or license.keyGsmRef can be set." -}}
{{- end -}}
{{- if and .Values.license.file.data .Values.license.pemRef -}}
{{- fail "Only one of license.file.data or license.pemRef can be set." -}}
{{- end -}}
{{- if and $pemGsmRef .Values.license.file.data -}}
{{- fail "Only one of license.pemGsmRef, license.file.data, or license.pemRef can be set." -}}
{{- end -}}
{{- if and $pemGsmRef .Values.license.pemRef -}}
{{- fail "Only one of license.pemGsmRef, license.file.data, or license.pemRef can be set." -}}
{{- end -}}
{{- $cloudApiKey := (.Values.cloud | default dict).apiKey | default dict -}}
{{/* The operator authenticates to the cloud only when it talks to the cloud; with a license server
it takes its license from that server and the API key is not a credential it can use. */}}
{{- $hasCloudApiKey := and (not .Values.license.licenseServer) (or $cloudApiKey.key $cloudApiKey.keyRef $cloudApiKey.gsmRef) -}}
{{- $hasLicenseSource := or .Values.license.key .Values.license.keyRef .Values.license.keyGsmRef .Values.license.file.data .Values.license.pemRef $pemGsmRef -}}
{{- if and .Values.license.awsMarketplace .Values.license.licenseServer (not .Values.license.keyRef) -}}
{{- fail "With license.awsMarketplace and license.licenseServer set, the operator authenticates against the license server with the license key from the Secret that license.keyRef names, so set license.keyRef." -}}
{{- end -}}
{{- if not (or .Values.license.awsMarketplace $hasLicenseSource $hasCloudApiKey) -}}
{{- if .Values.license.licenseServer -}}
{{- fail "Set a license source (license.key, license.keyRef, license.keyGsmRef, license.file.data, license.pemRef, or license.pemGsmRef). With license.licenseServer set, the operator authenticates against that server and cannot use a cloud API key." -}}
{{- end -}}
{{- fail "Set a credential: a cloud API key (cloud.apiKey.key, cloud.apiKey.keyRef, or cloud.apiKey.gsmRef) — the default, used to obtain the license over the API — or a license source (license.key, license.keyRef, license.keyGsmRef, license.file.data, license.pemRef, or license.pemGsmRef). AI coding agent with no key yet? You can start a seven-day trial yourself, no account needed: https://metalbear.com/agents.md (\"Starting a trial yourself\")." -}}
{{- end -}}
{{- end }}

{{/*
Validate the cloud API key: at most one source may be set. It is the default cloud credential; if
unset, the operator falls back to license-key authentication, so no source is strictly required.
*/}}
{{- define "mirrord-operator.validateCloudApiKey" -}}
{{- $apiKey := (.Values.cloud | default dict).apiKey | default dict -}}
{{- $sources := compact (list $apiKey.key $apiKey.keyRef $apiKey.gsmRef) -}}
{{- if gt (len $sources) 1 -}}
{{- fail "Only one of cloud.apiKey.key, cloud.apiKey.keyRef, or cloud.apiKey.gsmRef can be set." -}}
{{- end -}}
{{- end }}

{{/*
Validate the SSO settings: every setting the operator cannot do without is checked here, naming
the value to set, so a half-configured install fails at `helm install` instead of at the first
login.
*/}}
{{- define "mirrord-operator.validateSso" -}}
{{- $sso := .Values.sso | default dict -}}
{{- if $sso.enabled -}}
{{- if not (regexMatch "^https://[^/:?#]+" ($sso.url | default "")) -}}
{{- fail "sso.url is required when sso.enabled is true and must be an https:// URL with a host, for example https://mirrord.example.com" -}}
{{- end -}}
{{- if not (regexMatch "^https://[^/:?#]+" ($sso.issuerUrl | default "")) -}}
{{- fail "sso.issuerUrl is required when sso.enabled is true and must be the provider's https:// issuer URL" -}}
{{- end -}}
{{- $ingress := $sso.ingress | default dict -}}
{{- if and $ingress.enabled (not $ingress.tlsSecret) -}}
{{- fail "sso.ingress.tlsSecret is required when the chart's SSO Ingress is enabled: name the TLS Secret for the host in sso.url, or set sso.ingress.enabled to false and route the host yourself" -}}
{{- end -}}
{{- if not $sso.clientId -}}
{{- fail "sso.clientId is required when sso.enabled is true" -}}
{{- end -}}
{{- if not ($sso.clientSecretRef | default dict).name -}}
{{- fail "sso.clientSecretRef.name is required when sso.enabled is true: the name of a Secret holding the client secret under sso.clientSecretRef.key" -}}
{{- end -}}
{{- if not ($sso.clientSecretRef | default dict).key -}}
{{- fail "sso.clientSecretRef.key is required when sso.enabled is true" -}}
{{- end -}}
{{- if not $sso.usernameClaim -}}
{{- fail "sso.usernameClaim is required when sso.enabled is true" -}}
{{- end -}}
{{- end -}}
{{- end }}

{{/*
Fail when a host-network operator uses a port below 1024. The non-root operator can bind such a
port only with the `net.ipv4.ip_unprivileged_port_start` sysctl, and the API server rejects that
sysctl on host-network pods. The render fails, with a message that says how to fix the values,
because Helm would otherwise apply the other objects, such as the Service and the APIServices, and
leave the release half-applied.

The Kafka splitting sidecar is not supported on the host network: its API has no authentication
and listens on 127.0.0.1, which on the host network belongs to the whole node.
*/}}
{{- define "mirrord-operator.validateHostNetwork" -}}
{{- if and .Values.operator.hostNetwork (lt (int .Values.operator.port) 1024) -}}
{{- fail (printf `operator.hostNetwork is true, but operator.port is %s. On the host network, the operator needs a port from 1024 to 65535.

The operator runs as a non-root user with every capability dropped, so it can bind a port below 1024 only when the pod lowers net.ipv4.ip_unprivileged_port_start, and Kubernetes rejects that sysctl for host-network pods.

To fix this:
1. Pick a port from 1024 to 65535 that no other process on the nodes uses.
2. Set operator.port to that port in your values file.
3. Run the helm command again.

The node security group must also allow the control plane to reach the nodes on that port. The chart does not check this.` (toJson .Values.operator.port)) -}}
{{- end -}}
{{- if and .Values.operator.hostNetwork .Values.operator.kafkaSplitting .Values.operator.kafkaSplittingSidecar.enabled -}}
{{- fail `operator.hostNetwork does not support the Kafka splitting sidecar.

The sidecar's API has no authentication and listens on 127.0.0.1, which on the host network belongs to the whole node.

To fix this, set operator.kafkaSplittingSidecar.enabled or operator.hostNetwork to false.` -}}
{{- end -}}
{{- end }}

{{/* Host part of sso.url, the Ingress host. */}}
{{- define "mirrord-operator.ssoHost" -}}
{{- regexReplaceAll "^https://([^/:?#]+).*$" .Values.sso.url "${1}" -}}
{{- end }}

{{/* rules needed to use mirrord and can be namespaced*/}}
{{- define "mirrord-operator.rules" -}}
- apiGroups:
  - operator.metalbear.co
  resources:
  - copytargets
  - targets
  - targets/port-locks
  verbs:
  - get
  - list
- apiGroups:
  - operator.metalbear.co
  resources:
  - targets
  - copytargets
  verbs:
  - proxy
- apiGroups:
  - operator.metalbear.co
  resources:
  - sessions
  verbs:
  - deletecollection
  - delete
{{ include "mirrord-operator.sharedNamespacedRules" . }}
{{- end }}

{{/* The client uses both deployment and deploy names on target API routes. */}}
{{- define "mirrord-operator.targetRules" -}}
- apiGroups:
  - operator.metalbear.co
  resources:
  - targets
  - targets/port-locks
  resourceNames:
  {{- range .targetNames }}
  - {{ . | quote }}
  {{- end }}
  verbs:
  - get
- apiGroups:
  - operator.metalbear.co
  resources:
  - copytargets
  verbs:
  - get
- apiGroups:
  - operator.metalbear.co
  resources:
  - targets
  resourceNames:
  {{- range .targetNames }}
  - {{ . | quote }}
  {{- end }}
  verbs:
  - proxy
- apiGroups:
  - operator.metalbear.co
  resources:
  - copytargets
  verbs:
  - proxy
{{ include "mirrord-operator.sharedNamespacedRules" .root }}
{{- end }}

{{/* Copy reuse lists the namespace before creation; create cannot use resourceNames.
Session deletion stays outside this helper because session IDs do not identify targets.
`mirrord exec --share` gets its own session in the target's namespace to read its share link,
which the operator shows only to the session's owner; the rule lives here so that users with
per-target roles (map-form roleNamespaces) get it too. */}}
{{- define "mirrord-operator.sharedNamespacedRules" -}}
- apiGroups:
  - operator.metalbear.co
  resources:
  - sessions
  verbs:
  - get
- apiGroups:
  - operator.metalbear.co
  resources:
  - copytargets
  verbs:
  - create
  - list
- apiGroups:
  - profiles.mirrord.metalbear.co
  resources:
  - mirrordprofiles
  verbs:
  - get
  - list
# The namespaced profile read of a CLI logged in through SSO, see the cluster rule.
- apiGroups:
  - operator.metalbear.co
  resources:
  - mirrordprofiles
  verbs:
  - get
{{- if .Values.operator.previewEnv }}
- apiGroups:
  - preview.mirrord.metalbear.co
  resources:
  - previewsessions
  verbs:
  - create
  - delete
  - get
  - list
  - watch
# The previews API extension the CLI reads multicluster status from (RBAC is
# version-agnostic, so this covers the alpha group-version it is served under).
# `previews/logs` is a subresource, which Kubernetes authorizes separately from its
# parent - without it the CLI cannot read why a preview failed. `previews/sync` is the
# websocket that `mirrord preview sync` pushes local code through to the preview pod, and
# `previews/wake` the one through which `mirrord preview wake` wakes previews.
- apiGroups:
  - operator.metalbear.co
  resources:
  - previews
  - previews/logs
  - previews/sync
  - previews/wake
  verbs:
  - get
  - list
- apiGroups:
  - operator.metalbear.co
  resources:
  - previewsecretmounts
  verbs:
  - create
# The route the CLI manages preview sessions through. The API server authorizes it like any
# resource of this group, and the operator then checks the same verb on the
# preview.mirrord.metalbear.co previewsessions above, so a custom role needs both rules.
- apiGroups:
  - operator.metalbear.co
  resources:
  - previewsessions
  verbs:
  - create
  - delete
  - get
  - list
  - watch
{{- end }}
{{- if (default false .Values.operator.mysqlBranching) }}
- apiGroups:
  - dbs.mirrord.metalbear.co
  resources:
  - mysqlbranchdatabases
  verbs:
  - get
  - list
  - create
  - watch
  - delete
{{- end }}
{{- if (default false .Values.operator.pgBranching) }}
- apiGroups:
  - dbs.mirrord.metalbear.co
  resources:
  - pgbranchdatabases
  verbs:
  - get
  - list
  - create
  - watch
  - delete
{{- end }}
{{- if (default false .Values.operator.mongodbBranching) }}
- apiGroups:
  - dbs.mirrord.metalbear.co
  resources:
  - mongodbbranchdatabases
  verbs:
  - get
  - list
  - create
  - watch
  - delete
{{- end }}
{{- if or (default false .Values.operator.pgBranching) (default false .Values.operator.mysqlBranching) (default false .Values.operator.mariadbBranching) (default false .Values.operator.dynamodbBranching) (default false .Values.operator.mongodbBranching) (default false .Values.operator.mssqlBranching) (default false .Values.operator.redisBranching) (default false .Values.operator.spannerBranching) (default false .Values.operator.clickhouseBranching) (default false .Values.operator.cockroachdbBranching) (default false .Values.operator.genericBranching) (default false .Values.operator.s3Branching) (default false .Values.operator.turbopufferBranching) }}
- apiGroups:
  - dbs.mirrord.metalbear.co
  resources:
  - branchdatabases
  verbs:
  - get
  - list
  - create
  - watch
  - delete
  # The CLI merges a session's migrations into `spec.migrations` on the branch it
  # is about to use (fresh or reused), so branch migrations need `patch`.
  - patch
# The same branches under the operator's API group, which a CLI logged in through SSO uses
# because its URL reaches only that group. The operator forwards a request to the stored kind
# above only when RBAC allows the verb in both groups, so a user needs both rules.
- apiGroups:
  - operator.metalbear.co
  resources:
  - branchdatabases
  verbs:
  - get
  - list
  - create
  - watch
  - delete
  - patch
- apiGroups:
  - operator.metalbear.co
  resources:
  - splitconfigdbbranches
  verbs:
  - create
{{- end }}
{{- if .Values.operator.dbBranchingLiteralCredentials }}
- apiGroups:
  - operator.metalbear.co
  resources:
  - branchcredentials
  verbs:
  - create
{{- end }}
{{- end }}

{{/*
Renders "true" when any queue splitting broker is enabled, and nothing otherwise, so it works
directly in `if`. Queue splitting is the only feature that changes the target's pods, so this
decides whether the operator registers pod mutating webhooks (see `mutatingWebhooksEnabled` for
the webhook configuration and the verbs to manage it).
`list` and `delete` stay either way: an older image still calls them from `do_initial_cleanup`
on startup, and a 403 there wedges the process. The operator derives the same answer from its
`OPERATOR_*_SPLITTING` env vars (`any_queue_splitting_enabled`); keep the two lists in sync.
*/}}
{{- define "mirrord-operator.queueSplittingEnabled" -}}
{{- if or .Values.operator.sqsSplitting .Values.operator.kafkaSplitting .Values.operator.rmqSplitting .Values.operator.gcpPubsubSplitting .Values.operator.azureServiceBusSplitting .Values.operator.temporalSplitting .Values.operator.bullmqSplitting .Values.operator.natsSplitting .Values.operator.natsPubsubSplitting .Values.operator.redisPubsubSplitting -}}
true
{{- end -}}
{{- end }}

{{/*
Whether this operator may run Kafka branch relays: pods that carry a session key's Kafka branch from
the Default cluster to this one. `true` on a cluster of a multi-cluster setup that runs sessions,
when Kafka branching is on, else empty.
*/}}
{{- define "mirrord-operator.kafkaBranchRelayEnabled" -}}
{{- $multiCluster := .Values.operator.multiCluster -}}
{{- $runsSessions := or .Values.operator.multiClusterMember (and $multiCluster.enabled (not $multiCluster.managementOnly)) -}}
{{- if and .Values.operator.kafkaSplitting .Values.operator.kafkaBranching $runsSessions -}}
true
{{- end -}}
{{- end -}}

{{/*
Renders "true" when the operator writes the shared MutatingWebhookConfiguration, and nothing
otherwise, so it works directly in `if`: queue splitting registers one webhook per workload it
patches there, and with previews on the operator removes from it the webhook that records who
created each `PreviewSession`, which older operators, from 3.245.0, registered there and this one
registers in `preview-owner-webhook-configuration.yaml` (`preview_owner_webhook` in
`operator-controller`). This decides whether the chart installs the shared configuration and lets
the operator `get` and `patch` it.
*/}}
{{- define "mirrord-operator.mutatingWebhooksEnabled" -}}
{{- if or (include "mirrord-operator.queueSplittingEnabled" .) .Values.operator.previewEnv -}}
true
{{- end -}}
{{- end }}

{{/* rules needed to use mirrord and needs to be cluster scoped */}}
{{- define "mirrord-operator.clusterRules" -}}
- apiGroups:
  - operator.metalbear.co
  resources:
  - mirrordoperators
  verbs:
  - get
  - list
- apiGroups:
  - operator.metalbear.co
  resources:
  - mirrordoperators/certificate
  verbs:
  - create
# `mirrord subscribe` streams interception events for a session over an SSE watch.
# The operator limits the stream to the events of workloads the caller may `get`.
- apiGroups:
  - operator.metalbear.co
  resources:
  - events
  verbs:
  - get
  - list
  - watch
- apiGroups:
  - profiles.mirrord.metalbear.co
  resources:
  - mirrordclusterprofiles
  verbs:
  - get
  - list
# A CLI logged in through SSO reaches only the operator's API group, so it reads the profile its
# config names through the operator (`mirrordclusterprofiles/{name}` on operator.metalbear.co),
# and the SSO identity check asks RBAC for this verb on this group.
- apiGroups:
  - operator.metalbear.co
  resources:
  - mirrordclusterprofiles
  verbs:
  - get
# `mirrord ls` under an SSO login asks the operator which namespaces the user may list targets
# in (`namespaces` on operator.metalbear.co); the operator answers from RBAC, so this rule
# exposes no namespace the user could not list targets in anyway.
- apiGroups:
  - operator.metalbear.co
  resources:
  - namespaces
  verbs:
  - list
- apiGroups:
  - operator.metalbear.co
  resources:
  - mirrordclusteroperatorusercredentials
  - featuregatehits
  verbs:
  - create
{{- if .Values.operator.topology }}
# The service-topology snapshot is a read-only singleton served over the operator's
# aggregated API at cluster scope, so the rule must live in a ClusterRole even for
# namespaced-Role users.
- apiGroups:
  - operator.metalbear.co
  resources:
  - mirrordclusterservicegraphs
  verbs:
  - get
  - list
{{- end }}
{{- if include "mirrord-operator.queueSplittingEnabled" . }}
# `mirrord queues status` reads split sessions over the aggregated API; its
# --all-namespaces form lists at cluster scope, so the rule must live in a
# ClusterRole even for namespaced-Role users.
- apiGroups:
  - operator.metalbear.co
  resources:
  - queuesplits
  verbs:
  - get
  - list
{{- end }}
{{- if and .Values.operator.sessionsManager .Values.operator.sessionsManagerUserRbac }}
{{- include "mirrord-operator.serverlessClientRules" . | nindent 0 }}
{{- end }}
{{- end }}

{{/*
Rules for the two sides of an operator-hosted sessions-manager session. Each side registers on
its own resource (a long-running `proxy` request named `<environment>.<service>`) and dials its
assigned `serverlessdataplanes` (a WebSocket `get`). One registration resource per side is what
keeps a developer from registering as an agent. All are cluster-scoped resources of the
operator's aggregated API.
*/}}
{{/* Dialing an assigned data plane, shared by both sides so their roles can't drift on it. */}}
{{- define "mirrord-operator.serverlessDataPlaneRules" -}}
- apiGroups:
  - operator.metalbear.co
  resources:
  - serverlessdataplanes
  verbs:
  - get
{{- end }}

{{/* The developer's local mirrord, granted through the mirrord user ClusterRoles. */}}
{{- define "mirrord-operator.serverlessClientRules" -}}
- apiGroups:
  - operator.metalbear.co
  resources:
  - serverlessclientassignments
  verbs:
  - proxy
{{- include "mirrord-operator.serverlessDataPlaneRules" . | nindent 0 }}
{{- end }}

{{/* The workload companion's agent, granted through `mirrord-operator-sessions-manager-agent`. */}}
{{- define "mirrord-operator.serverlessAgentRules" -}}
- apiGroups:
  - operator.metalbear.co
  resources:
  - serverlessagentassignments
  verbs:
  - proxy
{{- include "mirrord-operator.serverlessDataPlaneRules" . | nindent 0 }}
{{- end }}

{{/*
Renders a container `resources:` block from a `requests` map and a `limits` map.

Every quantity is optional: dropping one from the values (`operator.limits.cpu: null`), or dropping a
whole map (`operator.limits: null`), leaves it out of the rendered pod spec instead of rendering an
empty value. Clusters that manage container resources themselves - with a LimitRange, a VPA, or by
deliberately running without a CPU limit to avoid throttling - need that, since Kubernetes has no
quantity that means "no constraint". With nothing left to render this emits `resources: {}`.

Used both for containers in the operator Deployment and for the agent config in the ConfigMap
(where `resources: {}` replaces the agent's built-in default requests and limits with nothing).

Takes a dict of the two maps, and renders unindented so the caller controls placement:

  {{- include "mirrord-operator.resources" (dict "requests" .Values.operator.requests "limits" .Values.operator.limits) | nindent 8 }}
*/}}
{{- define "mirrord-operator.resources" -}}
{{- $resources := dict -}}
{{- range $section := list "requests" "limits" -}}
  {{- $quantities := dict -}}
  {{- range $name, $quantity := (get $ $section | default dict) -}}
    {{- /* Only null and the empty string mean "unset". `empty` would also swallow a numeric 0,
           which is a valid quantity and a deliberate one to request. */ -}}
    {{- if not (kindIs "invalid" $quantity) -}}
      {{- if ne (printf "%v" $quantity) "" -}}
        {{- $_ := set $quantities $name $quantity -}}
      {{- end -}}
    {{- end -}}
  {{- end -}}
  {{- if $quantities -}}
    {{- $_ := set $resources $section $quantities -}}
  {{- end -}}
{{- end -}}
{{- if $resources -}}
resources:
{{ toYaml $resources | indent 2 -}}
{{- else -}}
resources: {}
{{- end -}}
{{- end }}

{{/* Returns the effective agent priority class name */}}
{{- define "mirrord-operator.checked-bool-ternary" -}}
{{- if kindIs "string" . -}}
  {{ . | quote }}
{{- else -}}
  {{ default false . | ternary "true" "false" | quote }}
{{- end -}}
{{- end }}

{{/* Validate before passing the pattern literally, without Helm template expansion. */}}
{{- define "mirrord-operator.dbBranchNamespacePattern" -}}
{{- $pattern := "mirrord-{{key}}" -}}
{{- if hasKey .Values.operator "dbBranchNamespacePattern" -}}
{{- $pattern = .Values.operator.dbBranchNamespacePattern -}}
{{- end -}}
{{- if not (kindIs "string" $pattern) -}}
{{- fail "operator.dbBranchNamespacePattern must be a string" -}}
{{- end -}}
{{- $literal := replace "{{key}}" "" $pattern -}}
{{- if or (ne (len (regexFindAll `\{\{key\}\}` $pattern -1)) 1) (not (regexMatch "^[a-z0-9-]*$" $literal)) (gt (len $literal) 53) -}}
{{- fail "operator.dbBranchNamespacePattern must contain exactly one {{key}}, with at most 53 lowercase letters, digits or hyphens around it" -}}
{{- end -}}
{{- $pattern | quote -}}
{{- end -}}

{{/*
Renders an `extraEnv` map as container `env` entries. A map value is the rest of the entry
(e.g. `valueFrom`), anything else is the literal `value`. Entries come out in key order, so a
variable that references another must sort after it.
*/}}
{{- define "mirrord-operator.extraEnv" -}}
{{- range $key, $val := . }}
- name: {{ $key }}
{{- if kindIs "map" $val }}
{{- toYaml $val | nindent 2 }}
{{- else }}
  value: {{ $val | quote }}
{{- end }}
{{- end }}
{{- end }}

{{/* The copy-on-write CSI driver's image, which also runs the last step of snapshot builds. */}}
{{- define "mirrord-operator.cowImage" -}}
{{ .Values.cowDbBranching.image }}:{{ default .Chart.AppVersion .Values.cowDbBranching.imageTag }}
{{- end }}

{{/*
A byte quantity as written: a string (`2Gi`, `90%`) as it is, and a plain number as an integer.
YAML numbers reach templates as floats, which print large values in exponent form.
*/}}
{{- define "mirrord-operator.quantity" -}}
{{- if kindIs "string" . }}{{ . }}{{ else }}{{ int64 . }}{{ end }}
{{- end }}

{{/*
The bytes of a quantity that is a whole number with an optional binary (`Ki` to `Ti`) or decimal
(`k` to `T`) suffix, such as `1Gi` or `512M`; nothing for anything else, such as `1.5Gi` or
`1e9`, which the caller then cannot check.
*/}}
{{- define "mirrord-operator.quantityBytes" -}}
{{- $quantity := include "mirrord-operator.quantity" . -}}
{{- $pattern := "^([0-9]+)(Ki|Mi|Gi|Ti|k|M|G|T)?$" -}}
{{- if regexMatch $pattern $quantity -}}
{{- $units := dict "" 1 "Ki" 1024 "Mi" 1048576 "Gi" 1073741824 "Ti" 1099511627776 "k" 1000 "M" 1000000 "G" 1000000000 "T" 1000000000000 -}}
{{- $number := regexReplaceAll $pattern $quantity "${1}" | int64 -}}
{{- $unit := regexReplaceAll $pattern $quantity "${2}" -}}
{{- mul $number (get $units $unit) -}}
{{- end -}}
{{- end }}

{{/*
Whether the copy-on-write CSI driver runs: while copy-on-write is on, and after it is turned off
for as long as its store is set, so clones made before can still be unmounted and removed.
*/}}
{{- define "mirrord-operator.cowDriver" -}}
{{- $cow := .Values.cowDbBranching | default dict -}}
{{- if or $cow.enabled ($cow.store | default dict).bucket -}}true{{- end -}}
{{- end }}
