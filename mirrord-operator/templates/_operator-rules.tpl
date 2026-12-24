{{/*
Rules of the operator's own `mirrord-operator` role, split by the scope of the resources. These
are not the rules for users (`mirrord-operator.rules` and `mirrord-operator.clusterRules` in
`_helpers.tpl`).

A rule for a namespaced resource must go in `operatorNamespacedRules`, and a rule for a
cluster-scoped resource in `operatorClusterRules`, because a Role cannot give access to
cluster-scoped resources.

By default, the `mirrord-operator` ClusterRole has both sets of rules. With `namespaced: true`, it
has only the cluster rules, and the `mirrord-operator-namespaced` ClusterRole, bound in each allowed
namespace, has the namespaced rules (see `operator-namespaced-role.yaml`).
*/}}

{{- define "mirrord-operator.operatorClusterRules" -}}
- apiGroups:
  - ''
  resources:
  - nodes
  verbs:
  - get
  - list
  - watch
- apiGroups:
  - authorization.k8s.io
  resources:
  - subjectaccessreviews
  verbs:
  - create
- apiGroups:
  - policies.mirrord.metalbear.co
  resources:
  - mirrordclusterpolicies
  verbs:
  - list
  - get
  - watch
- apiGroups:
  - policies.mirrord.metalbear.co
  resources:
  - mirrordclusterpolicies/status
  verbs:
  - get
  - update
  - patch
- apiGroups:
  - profiles.mirrord.metalbear.co
  resources:
  - mirrordclusterprofiles
  verbs:
  - list
  - get
  - watch
- apiGroups:
  - profiles.mirrord.metalbear.co
  resources:
  - mirrordclusterprofiles/status
  verbs:
  - get
  - update
  - patch
{{- if .Values.operator.rmqSplitting }}
- apiGroups:
  - queues.mirrord.metalbear.co
  resources:
  - mirrordrmqsessions
  verbs:
  - create
  - watch
  - list
  - get
  - delete
  - deletecollection
  - patch
- apiGroups:
  - queues.mirrord.metalbear.co
  resources:
  - mirrordrmqsessions/status
  verbs:
  - update
{{- end }}
# For reading the `default` namespace UID, used as a stable per-cluster
# identifier attached to telemetry events and written, with the operator's isolation marker,
# into the `UserMetadata` of every Azure Service Bus queue and subscription the operator creates,
# so its leftover sweep can tell its own entities from another operator's. A multi-cluster primary
# tells its copied pods and Kafka branch claims from another primary's by it. Also for listing the
# namespaces a CLI logged in through SSO may list targets in (`mirrord ls`), which the operator
# filters with RBAC. With `namespaced: true`, the operator also watches the namespaces that
# `namespaceSelector` selects, to work in them.
- apiGroups:
    - ''
  resources:
    - namespaces
  verbs:
    - get
    - list
{{- if .Values.namespaced }}
    - watch
{{- end }}
# For fetching the operator cluster role.
# The role is used as an owner reference
# for various native resources created by the operator.
- apiGroups:
    - rbac.authorization.k8s.io
  resources:
    - clusterroles
  resourceNames:
    - mirrord-operator
  verbs:
    - get
# An older image still lists and deletes these in do_initial_cleanup on startup. A 403
# there retries forever and wedges the process, so these two verbs stay even when this
# chart registers no webhooks. They are not limited to one name: that cleanup lists every
# configuration and deletes the ones left by older operators.
- apiGroups:
    - admissionregistration.k8s.io
  resources:
    - mutatingwebhookconfigurations
  verbs:
    - list
    - delete
{{- if include "mirrord-operator.mutatingWebhooksEnabled" . }}
# For registering the pod mutating webhooks queue splitting uses to change env vars, ConfigMap
# volumes and files in the target's pods, and the KEDA ScaledObject webhooks of its splits, and
# for removing the webhook that records who created each PreviewSession, which operators from
# 3.245.0 registered here, as this one does when its own configuration is missing. Scoped to
# the configuration the chart installs (mutating-webhook-configuration.yaml): this image only
# edits its `webhooks` list.
- apiGroups:
    - admissionregistration.k8s.io
  resources:
    - mutatingwebhookconfigurations
  resourceNames:
    - mirrord-operator-pod-mutator
  verbs:
    - get
    - patch
{{- end }}
{{- if .Values.operator.previewEnv }}
# For registering the webhook that records who created each PreviewSession. Scoped to the
# configuration the chart installs for it (preview-owner-webhook-configuration.yaml): this image
# only edits its `webhooks` list.
- apiGroups:
    - admissionregistration.k8s.io
  resources:
    - mutatingwebhookconfigurations
  resourceNames:
    - mirrord-operator-preview-owner
  verbs:
    - get
    - patch
{{- end }}
{{- if or .Values.operator.gcpPubsubSplitting .Values.operator.azureServiceBusSplitting .Values.operator.temporalSplitting .Values.operator.bullmqSplitting .Values.operator.natsSplitting .Values.operator.natsPubsubSplitting .Values.operator.redisPubsubSplitting .Values.operator.sqsSplitting .Values.operator.kafkaSplitting .Values.operator.rmqSplitting}}
- apiGroups:
  - queues.mirrord.metalbear.co
  resources:
  - mirrordclustersplitsessions
  verbs:
  - create
  - watch
  - list
  - get
  - delete
  - deletecollection
  - patch
- apiGroups:
  - queues.mirrord.metalbear.co
  resources:
  - mirrordclustersplitsessions/status
  verbs:
  - update
  - patch
{{- end }}
{{- if and .Values.operator.kafkaSplitting .Values.operator.kafkaBranching }}
- apiGroups:
  - queues.mirrord.metalbear.co
  resources:
  - mirrordclusterkafkabranches
  verbs:
  - create
  - watch
  - list
  - get
  - patch
  # The Default cluster drops claims of a Primary that is gone, and a Primary that is the Default
  # cluster withdraws its own.
  - delete
- apiGroups:
  - queues.mirrord.metalbear.co
  resources:
  - mirrordclusterkafkabranches/status
  verbs:
  - patch
{{- end }}
- apiGroups:
  - mirrord.metalbear.co
  resources:
  - mirrordclustertlsstealconfigs
  verbs:
  - list
  - get
  - watch
- apiGroups:
  - mirrord.metalbear.co
  resources:
  - mirrordclustertlsstealconfigs/status
  verbs:
  - get
  - update
  - patch
{{- if or .Values.operator.pgBranching .Values.operator.mysqlBranching .Values.operator.mariadbBranching .Values.operator.dynamodbBranching .Values.operator.mongodbBranching .Values.operator.mssqlBranching .Values.operator.redisBranching .Values.operator.spannerBranching .Values.operator.clickhouseBranching .Values.operator.cockroachdbBranching .Values.operator.genericBranching .Values.operator.s3Branching .Values.operator.turbopufferBranching }}
# Choosing between a PVC and the emptyDir fallback requires knowing whether the
# cluster has a default StorageClass (and whether an explicitly configured one exists).
- apiGroups:
  - storage.k8s.io
  resources:
  - storageclasses
  verbs:
  - get
  - list
{{- if (.Values.cowDbBranching | default dict).enabled }}
# Copy-on-write branching: the operator makes the StorageClass of each snapshot's clones, which
# the snapshot owns, and replaces one an earlier snapshot of the same name left.
- apiGroups:
  - storage.k8s.io
  resources:
  - storageclasses
  verbs:
  - create
  - delete
# The operator keeps one snapshot object per branch configuration, and watches them to move
# each build on and to wake the branches waiting for it.
- apiGroups:
  - dbs.mirrord.metalbear.co
  resources:
  - branchdatabasesnapshots
  - branchdatabasesnapshots/status
  verbs:
  - get
  - list
  - watch
  - create
  - update
  - patch
  - delete
# The operator reads a clone's PersistentVolume for the snapshot it was made from, whose report
# the branch takes on, and for the node it is pinned to: a branch whose clone's node is gone
# fails. It lists the volumes to find those of deleted clones on nodes that are gone, deletes
# them, and patches the provisioner's finalizer off them: their node's driver, which would,
# never runs again. Which nodes exist it reads from its watch of the nodes, and whether a
# clone's node is gone or going from a get of that node; the rule at the top of these rules
# allows both.
- apiGroups:
  - ""
  resources:
  - persistentvolumes
  verbs:
  - get
  - list
  - patch
  - delete
# The events of a clone's PersistentVolumeClaim say why the driver refused to provision it, a
# node out of room say, which the operator relays in the branch's status.
- apiGroups:
  - ""
  resources:
  - events
  verbs:
  - list
{{- end }}
{{- if and .Values.operator.dbBranchNamespaces (not .Values.namespaced) }}
# `feature.db_branches[].namespace` runs a branch's pods in a namespace per session key
# (`mirrord-<key>`). The operator creates those namespaces, lists them to find the ones no
# branch runs in anymore, and deletes those. It only uses and deletes namespaces it labelled
# `operator.metalbear.co/db-branch-namespace: "true"`. `patch` stamps when a branch last
# started using a namespace, which keeps the cleanup from deleting it under a new branch.
- apiGroups:
  - ""
  resources:
  - namespaces
  verbs:
  - get
  - list
  - create
  - patch
  - delete
{{- end }}
{{- end }}
{{- if .Values.operator.previewEnv }}
# The operator gets the StorageClass named in
# `operator.preview.codeSync.storage.storageClassName` to check that it exists before a preview
# that syncs code creates its claim.
- apiGroups:
  - storage.k8s.io
  resources:
  - storageclasses
  verbs:
  - get
{{- end }}
{{- if .Values.operator.multiCluster.enabled }}
# For multi-cluster sessions (Envoy)
- apiGroups:
  - operator.metalbear.co
  resources:
  - mirrordmulticlustersessions
  verbs:
  - create
  - get
  - list
  - watch
  - update
  - patch
  - delete
- apiGroups:
  - operator.metalbear.co
  resources:
  - mirrordmulticlustersessions/status
  verbs:
  - get
  - update
  - patch
{{- end }}
- apiGroups:
  - mirrord.metalbear.co
  resources:
  - mirrordclusterworkloadpatches
  - mirrordclusterworkloadpatches/status
  - mirrordclusterworkloadpatchrequests
  - mirrordclusterworkloadpatchrequests/status
  - mirrordclustersessions
  - mirrordclustersessions/status
  - mirrordclusterexternalresources
  - mirrordclusterexternalresources/status
  verbs:
  - list
  - get
  - watch
  - delete
  - deletecollection
  - update
  - patch
  - create
{{- end }}

{{- define "mirrord-operator.operatorNamespacedRules" -}}
- apiGroups:
  - ''
  resources:
  - pods
  - pods/log
  - pods/ephemeralcontainers
  - services
  - pods/proxy
  verbs:
  - get
  - list
  - watch
{{- if .Values.operator.topology }}
- apiGroups:
  - discovery.k8s.io
  resources:
  - endpointslices
  verbs:
  - get
  - list
  - watch
{{- end }}
- apiGroups:
  - apps
  resources:
  - deployments
  - deployments/scale
  - statefulsets
  - statefulsets/scale
  - replicasets
  verbs:
  - get
  - list
  - watch
- apiGroups:
  - batch
  resources:
  - jobs
  - cronjobs
  verbs:
  - get
  - list
  - watch
- apiGroups:
  - argoproj.io
  resources:
  - rollouts
  - rollouts/scale
  verbs:
  - get
  - list
  - watch
# For patching and unpatching target workloads: scale down for copy target and env injection for queue splitting.
- apiGroups:
  - apps
  resources:
  - deployments
  - statefulsets
  - replicasets
  verbs:
  - patch
- apiGroups:
  - argoproj.io
  resources:
  - rollouts
  verbs:
  - patch
- apiGroups:
  - ""
  resources:
  - pods
  verbs:
  - create
  - delete
- apiGroups:
  - batch
  resources:
  - jobs
  verbs:
  - create
  - delete
- apiGroups:
  - ''
  resources:
  - pods/ephemeralcontainers
  verbs:
  - update
- apiGroups:
  - apps
  resources:
  - deployments/scale
  - statefulsets/scale
  verbs:
  - patch
- apiGroups:
  - argoproj.io
  resources:
  - rollouts/scale
  verbs:
  - patch
- apiGroups:
  - policies.mirrord.metalbear.co
  resources:
  - mirrordpolicies
  verbs:
  - list
  - get
  - watch
- apiGroups:
  - policies.mirrord.metalbear.co
  resources:
  - mirrordpolicies/status
  verbs:
  - get
  - update
  - patch
- apiGroups:
  - profiles.mirrord.metalbear.co
  resources:
  - mirrordprofiles
  verbs:
  - list
  - get
  - watch
- apiGroups:
  - profiles.mirrord.metalbear.co
  resources:
  - mirrordprofiles/status
  verbs:
  - get
  - update
  - patch
- apiGroups:
  - mirrord.metalbear.co
  resources:
  - mirrordpropertylists
  - mirrordpropertylists/status
  verbs:
  - get
  - list
  - watch
  - update
  - patch
{{- if or .Values.operator.sqsSplitting .Values.operator.rmqSplitting }}
- apiGroups:
  - queues.mirrord.metalbear.co
  resources:
  - mirrordworkloadqueueregistries
  verbs:
  - list
  - watch
  - get
  - patch
- apiGroups:
  - queues.mirrord.metalbear.co
  resources:
  - mirrordworkloadqueueregistries/status
  verbs:
  - get
  - update
  - patch
{{- end }}
{{- if .Values.operator.sqsSplitting }}
- apiGroups:
  - queues.mirrord.metalbear.co
  resources:
  - mirrordsqssessions
  verbs:
  - create
  - watch
  - list
  - get
  - delete
  - deletecollection
  - patch
- apiGroups:
  - queues.mirrord.metalbear.co
  resources:
  - mirrordsqssessions/status
  verbs:
  - get
  - update
  - patch
{{- end }}
{{- if .Values.operator.rmqSplitting }}
- apiGroups:
  - mirrord.metalbear.co
  resources:
  - mirrordpropertylists
  verbs:
  - get
  - list
  - watch
  - update
  - patch
{{- end }}
# For deleting previously mutated pods
- apiGroups:
  - ""
  resources:
  - pods
  verbs:
  - delete
  - deletecollection
{{- if .Values.operator.kafkaSplitting }}
- apiGroups:
  - queues.mirrord.metalbear.co
  resources:
  - mirrordkafkaephemeraltopics
  verbs:
  - get
  - list
  - watch
  - create
  - patch
  - delete
- apiGroups:
  - queues.mirrord.metalbear.co
  resources:
  - mirrordkafkaclientconfigs
  verbs:
  - get
  - list
  - watch
- apiGroups:
  - queues.mirrord.metalbear.co
  resources:
  - mirrordkafkaclientconfigs/status
  verbs:
  - get
  - update
  - patch
- apiGroups:
  - queues.mirrord.metalbear.co
  resources:
  - mirrordkafkatopicsconsumers
  verbs:
  - get
  - list
  - watch
- apiGroups:
  - queues.mirrord.metalbear.co
  resources:
  - mirrordkafkatopicsconsumers/status
  verbs:
  - get
  - update
  - patch
{{- end }}
{{- if or .Values.operator.gcpPubsubSplitting .Values.operator.azureServiceBusSplitting .Values.operator.temporalSplitting .Values.operator.bullmqSplitting .Values.operator.natsSplitting .Values.operator.natsPubsubSplitting .Values.operator.redisPubsubSplitting .Values.operator.sqsSplitting .Values.operator.kafkaSplitting .Values.operator.rmqSplitting .Values.operator.pgBranching .Values.operator.mysqlBranching .Values.operator.mariadbBranching .Values.operator.dynamodbBranching .Values.operator.mongodbBranching .Values.operator.mssqlBranching .Values.operator.redisBranching .Values.operator.spannerBranching .Values.operator.clickhouseBranching .Values.operator.cockroachdbBranching .Values.operator.genericBranching .Values.operator.s3Branching .Values.operator.turbopufferBranching }}
# Database branching reads `dbBranches` from split configs, so it needs them
# without any queue splitting enabled.
- apiGroups:
  - queues.mirrord.metalbear.co
  resources:
  - mirrordsplitconfigs
  verbs:
  - create
  - get
  - list
  - watch
  - update
  - patch
  - delete
- apiGroups:
  - queues.mirrord.metalbear.co
  resources:
  - mirrordsplitconfigs/status
  verbs:
  - get
  - update
  - patch
{{- end }}
{{- if or .Values.operator.gcpPubsubSplitting .Values.operator.azureServiceBusSplitting .Values.operator.temporalSplitting .Values.operator.bullmqSplitting .Values.operator.natsSplitting .Values.operator.natsPubsubSplitting .Values.operator.redisPubsubSplitting .Values.operator.sqsSplitting .Values.operator.kafkaSplitting .Values.operator.rmqSplitting}}
- apiGroups:
  - mirrord.metalbear.co
  resources:
  - mirrordpropertylists
  verbs:
  - get
  - list
  - watch
  - update
  - patch
{{- end }}
{{- if or .Values.operator.sqsSplitting .Values.operator.kafkaSplitting .Values.operator.rmqSplitting .Values.operator.gcpPubsubSplitting .Values.operator.azureServiceBusSplitting .Values.operator.temporalSplitting .Values.operator.bullmqSplitting .Values.operator.natsSplitting .Values.operator.natsPubsubSplitting .Values.operator.redisPubsubSplitting }}
# create/update/delete cover the operator-owned ConfigMap copies queue
# splitting mounts in place of a user ConfigMap when queue names are resolved
# from mounted files (`volume` sources). User ConfigMaps are only ever read.
- apiGroups:
  - ''
  resources:
  - configmaps
  verbs:
  - get
  - list
  - watch
  - create
  - update
  - delete
# Property lists and Kafka client configs resolve through Secrets, so their accepted verdict has to
# be recomputed when one changes. The watch is metadata-only; contents are read per resolution. The
# reads also cover any Secret that a split config's `volume` source names through the target's
# `secret` volume, since that is where the queue names are, and the Secret a split session keeps
# its rendered files in, which every `mirrord exec` and preview session on it reads.
- apiGroups:
  - ''
  resources:
  - secrets
  verbs:
  - get
  - list
  - watch
# create/update/delete cover the operator-owned Secret copies with the fallback
# names swapped in: the ones queue splitting shadow-mounts over `podFile` sources,
# and the full copies of any Secret that a split config's `volume` source names.
# They also cover the Secret each split session keeps its rendered files in, for files
# from those two sources. The session owns it, so Kubernetes deletes it with the session,
# and the operator deletes it itself once the session has no such file left.
# A Kafka branch relay keeps its tunnel certificate in one too, in the operator's namespace, next
# to the gateway's CA.
# User Secrets are never modified.
- apiGroups:
  - ''
  resources:
  - secrets
  verbs:
  - create
  - update
  - delete
{{- end }}
{{- if .Values.operator.applicationPauseAutoSync }}
- apiGroups:
  - argoproj.io
  resources:
  - applications
  verbs:
  - list
  - get
  - patch
{{- end }}
{{- if .Values.operator.suspendFluxControllers }}
- apiGroups:
  - kustomize.toolkit.fluxcd.io
  resources:
  - kustomizations
  verbs:
  - get
  - patch
- apiGroups:
  - helm.toolkit.fluxcd.io
  resources:
  - helmreleases
  verbs:
  - get
  - patch
{{- end }}
{{- if or .Values.operator.manageKedaScaledObjects .Values.operator.pauseKedaScaleIn }}
- apiGroups:
  - keda.sh
  resources:
  - scaledobjects
  verbs:
  - get
  - list
  - watch
  - patch
{{- end }}
- apiGroups:
  - mirrord.metalbear.co
  resources:
  - mirrordtlsstealconfigs
  verbs:
  - list
  - get
  - watch
- apiGroups:
  - mirrord.metalbear.co
  resources:
  - mirrordtlsstealconfigs/status
  verbs:
  - get
  - update
  - patch
- apiGroups:
  - ''
  resources:
  - podtemplates
  verbs:
  - list
  - get
  - watch
{{- if .Values.operator.isolatePodsRestart }}
- apiGroups:
  - ''
  resources:
  - pods
  verbs:
  - patch
{{- end }}
{{- if .Values.operator.mysqlBranching }}
- apiGroups:
  - dbs.mirrord.metalbear.co
  resources:
  - mysqlbranchdatabases
  verbs:
  - list
  - get
  - watch
  - delete
  - update
  - patch
- apiGroups:
  - dbs.mirrord.metalbear.co
  resources:
  - mysqlbranchdatabases/status
  verbs:
  - get
  - update
  - patch
{{- end }}
{{- if .Values.operator.pgBranching }}
- apiGroups:
  - dbs.mirrord.metalbear.co
  resources:
  - pgbranchdatabases
  verbs:
  - list
  - get
  - watch
  - delete
  - update
  - patch
- apiGroups:
  - dbs.mirrord.metalbear.co
  resources:
  - pgbranchdatabases/status
  verbs:
  - get
  - update
  - patch
{{- end }}
{{- if .Values.operator.mongodbBranching }}
- apiGroups:
  - dbs.mirrord.metalbear.co
  resources:
  - mongodbbranchdatabases
  verbs:
  - list
  - get
  - watch
  - delete
  - update
  - patch
- apiGroups:
  - dbs.mirrord.metalbear.co
  resources:
  - mongodbbranchdatabases/status
  verbs:
  - get
  - update
  - patch
{{- end }}
{{- if or .Values.operator.pgBranching .Values.operator.mysqlBranching .Values.operator.mariadbBranching .Values.operator.dynamodbBranching .Values.operator.mongodbBranching .Values.operator.mssqlBranching .Values.operator.redisBranching .Values.operator.spannerBranching .Values.operator.clickhouseBranching .Values.operator.cockroachdbBranching .Values.operator.genericBranching .Values.operator.s3Branching .Values.operator.turbopufferBranching }}
# Unified BranchDatabase CRD used by the unified controller and legacy adapter
- apiGroups:
  - dbs.mirrord.metalbear.co
  resources:
  - branchdatabases
  verbs:
  - list
  - get
  - watch
  - create
  - delete
  - update
  - patch
- apiGroups:
  - dbs.mirrord.metalbear.co
  resources:
  - branchdatabases/status
  verbs:
  - get
  - update
  - patch
# The operator creates ConfigMaps holding branch migration files mounted into the migration Job.
- apiGroups:
  - ""
  resources:
  - configmaps
  verbs:
  - create
# Source TLS settings for branch copies are read from a conventionally named
# MirrordPropertyList in each branch's namespace (e.g. `cockroachdb-source-tls`).
# Resolving it follows secretKeyRef/configMapKeyRef references, and the resolved
# certificate files are written into a Secret owned by the branch CR.
- apiGroups:
  - mirrord.metalbear.co
  resources:
  - mirrordpropertylists
  verbs:
  - get
- apiGroups:
  - ""
  resources:
  - configmaps
  - secrets
  verbs:
  - get
- apiGroups:
  - ""
  resources:
  - secrets
  verbs:
  - create
  - patch
# The operator watches temporary database credential Secrets and deletes those
# that are not adopted by a BranchDatabase before their cleanup deadline.
- apiGroups:
  - ""
  resources:
  - secrets
  verbs:
  - list
  - watch
  - delete
# Branch DB pods store their data on per-branch PersistentVolumeClaims by default.
# `get` lets the operator adopt an existing claim idempotently across restarts;
# `delete` removes a stale claim left by a deleted branch that had the same name, and the
# unprovisioned clone claim of a copy-on-write branch that failed while it waited;
# `patch` marks a claim whose first load completed, which is what a pod replaced after
# an eviction may be rebuilt on. Owner references handle regular cleanup.
- apiGroups:
  - ""
  resources:
  - persistentvolumeclaims
  verbs:
  - create
  - get
  - patch
  - delete
# Each branch pod sits behind a Service, so a pod replaced on the same volumes after an
# eviction keeps the address sessions already hold. Owner references clean it up with the
# branch; `delete` covers a stale one left by a branch of the same name.
- apiGroups:
  - ""
  resources:
  - services
  verbs:
  - create
  - delete
{{- if .Values.operator.dbBranchNamespaces }}
# A branch in the namespace of its session key reads the Secrets, ConfigMaps and service
# account of its target's namespace, which a pod elsewhere cannot see: the operator copies them
# into the key's namespace (`patch` keeps an existing copy up to date). Everything the branch
# creates there is owned by a placeholder ConfigMap, which the operator lists and deletes once
# its branch is gone.
- apiGroups:
  - ""
  resources:
  - configmaps
  verbs:
  - list
  - patch
  - delete
- apiGroups:
  - ""
  resources:
  - serviceaccounts
  verbs:
  - get
  - create
  - patch
{{- end }}
{{- end }}
{{- if .Values.operator.multiCluster.enabled }}
{{- if and (not .Values.operator.multiCluster.managementOnly) (or .Values.operator.previewEnv (and .Values.operator.kafkaSplitting .Values.operator.kafkaBranching) .Values.operator.pgBranching .Values.operator.mysqlBranching .Values.operator.mariadbBranching .Values.operator.dynamodbBranching .Values.operator.mongodbBranching .Values.operator.mssqlBranching .Values.operator.redisBranching .Values.operator.spannerBranching .Values.operator.clickhouseBranching .Values.operator.cockroachdbBranching .Values.operator.genericBranching .Values.operator.s3Branching .Values.operator.turbopufferBranching) }}
# When the primary is itself the default (workload) cluster, its envoy serves branch
# tunnels by port-forwarding to branch DB pods, and the synced code of previews by
# port-forwarding to the preview pod's sync sidecar, and Kafka branch relays by
# port-forwarding to the branch's broker, with the operator's OWN
# ServiceAccount (ConfigFileClusterProvider::get_cluster_client's local path) - the
# member-side mirrord-operator-envoy-remote grant never applies here. Pod names are
# generated, so the grant cannot be pinned with resourceNames. kube-rs port-forwards
# over WebSocket, which the apiserver authorizes as `get`; `create` covers SPDY.
- apiGroups:
  - ""
  resources:
  - pods/portforward
  verbs:
  - get
  - create
# When it is not the default cluster, its own pods reach branches through the tunnel like those of
# any other workload cluster. Its envoy then opens the tunnel to its own cluster, with the
# operator's own ServiceAccount too. The upgrade is a GET on the collection path, which the
# apiserver authorizes as `list`.
- apiGroups:
  - operator.metalbear.co
  resources:
  - branchtunnels
  verbs:
  - get
  - list
{{- end }}
{{- end }}
{{- if .Values.operator.previewEnv }}
- apiGroups:
  - ""
  resources:
  - services
  verbs:
  - create
  - delete
# A preview with `spec.autoscale` copies its target's HorizontalPodAutoscaler onto its own
# Deployment (`operator-preview-env`'s `autoscale` module): `list` finds the target's, and every
# preview reads it to tell the user when the target autoscales while the preview doesn't;
# `get`, `create` and `update` write the copy, which a respawned task rewrites in place; `delete`
# removes a copy the session no longer needs, and the owner reference deletes it with the session.
- apiGroups:
  - autoscaling
  resources:
  - horizontalpodautoscalers
  verbs:
  - get
  - list
  - create
  - update
  - delete
- apiGroups:
  - apps
  resources:
  - deployments
  verbs:
  - create
  - delete
  - update
# A preview of a `cronjob/<name>` target is an isolated CronJob the operator creates
# (`create`), suspends/resumes on failure or pause (`patch`), and deletes with the
# session (`delete`, owner references). The operator also creates one Job right after
# the CronJob to run it once regardless of its schedule; `get` on both is granted above
# and is what `entry()` needs to create them idempotently across task respawns.
- apiGroups:
  - batch
  resources:
  - cronjobs
  verbs:
  - create
  - delete
  - patch
- apiGroups:
  - batch
  resources:
  - jobs
  verbs:
  - create
- apiGroups:
  - preview.mirrord.metalbear.co
  resources:
  - previewsessions
  - previewsessions/status
  verbs:
  - create
  - delete
  - edit
  - get
  - list
  - patch
  - update
  - watch
- apiGroups: [""]
  resources: [configmaps]
  verbs: [create, get]
# A preview that syncs code keeps the code that `mirrord preview sync` pushes on a claim of
# its own. `get` is what `entry()` needs to create it idempotently across task respawns;
# owner references delete it with the session.
- apiGroups: [""]
  resources: [persistentvolumeclaims]
  verbs: [create, get]
# Preview `secret_mounts` file contents live in a per-session Secret the operator
# creates on the CLI's behalf (the `previewsecretmounts` endpoint), so the
# developer needs no Secret permissions. The endpoint only creates (a retried
# request tolerates the 409). `get` is for the preview task reading the TLS
# client certificate the CLI stores in that same Secret
# (`tls_delivery.client_cert`), so it can present it to preview pods that
# require one, and for the Secret values of `--resource` manifests, which the
# CLI stores there too. `create` also covers the preview's own copies of those
# Secrets, owned by the session. `get` and `create` also cover the session's copy
# of any Secret that a split config's `volume` source names, with the session's
# queue names swapped in and owned by the session the same way.
- apiGroups: [""]
  resources: [secrets]
  verbs: [create, get]
# A deleted preview of the same name can leave the TLS Secret of its sidecar behind
# while its garbage collection is pending, and the preview task refreshes that Secret
# with a merge patch. The task patches only a Secret that a preview session owns, and
# fails the preview rather than change a user's Secret of the same name.
- apiGroups: [""]
  resources: [secrets]
  verbs: [patch]
{{- if or .Values.operator.pgBranching .Values.operator.mysqlBranching .Values.operator.mariadbBranching .Values.operator.dynamodbBranching .Values.operator.mongodbBranching .Values.operator.mssqlBranching .Values.operator.redisBranching .Values.operator.spannerBranching .Values.operator.clickhouseBranching .Values.operator.cockroachdbBranching .Values.operator.genericBranching .Values.operator.s3Branching .Values.operator.turbopufferBranching }}
# The operator creates a per-PreviewSession Secret holding operator-computed env values
# (DB branch connection values and pattern-based overrides built from the target's runtime
# env, which can embed credentials). Injected via secretKeyRef; owner references handle
# cleanup. In this flow the operator does not read user-owned Secrets - `get` is what
# `entry()` needs to create or refresh its own Secret idempotently across task respawns;
# the refresh itself uses the `patch` verb granted in the branching block above.
- apiGroups:
  - ""
  resources:
  - secrets
  verbs:
  - create
  - get
{{- end }}
{{- end }}
{{- if (.Values.cowDbBranching | default dict).enabled }}
# Copy-on-write branching: the operator builds a snapshot with a Job in its own namespace,
# reading the Secrets and ConfigMaps the branch's pod would read (the branching rules above
# grant that) to copy them there; its Role in that namespace lets it write the copies. It
# creates each build's Job suspended, watches the Jobs and their pods, and patches a Job to
# resume it once a build slot is free. It watches the clone claims in the branches'
# namespaces, which say when a node found a snapshot damaged, and lists them to find the
# snapshots nobody uses anymore.
- apiGroups:
  - batch
  resources:
  - jobs
  verbs:
  - get
  - list
  - watch
  - create
  - patch
- apiGroups:
  - ""
  resources:
  - persistentvolumeclaims
  verbs:
  - list
  - watch
- apiGroups:
  - ""
  resources:
  - pods
  verbs:
  - list
  - watch
- apiGroups:
  - ""
  resources:
  - pods/log
  verbs:
  - get
{{- end }}
{{- end }}
