# MetalBear Helm Charts

## Overview

This repository contains Helm charts for deploying [mirrord](https://metalbear.co/mirrord) components to Kubernetes:

- [`mirrord-operator`](./mirrord-operator): Manages concurrent usage of mirrord in multi-user environments.
- [`mirrord-license-server`](./mirrord-license-server): Handles license management without external telemetry (Enterprise only).

NOTE: This repository is read-only. If you would like to suggest changes, please open an issue or a discussion.
Feel free to join to our [Slack](https://metalbear.com/slack) for help and guidance.

---

## mirrord Operator

The [mirrord Operator](https://metalbear.co/mirrord/docs/overview/teams/) is a Kubernetes component that facilitates the concurrent use of mirrord by multiple team members.

For full feature details, visit the [mirrord pricing page](https://metalbear.co/mirrord/pricing/).

---

## mirrord License Server

The [mirrord License Server](https://metalbear.co/mirrord/docs/managing-mirrord/license-server/) enables on-prem license seat tracking without any data leaving your infrastructure. It aggregates metrics across clusters and provides centralized license visibility.

> ⚠️ Only available in the **Enterprise** plan.

---

## Quick Start

Add the MetalBear Helm repository:

```bash
helm repo add metalbear https://metalbear-co.github.io/charts
```

Download the default values file:

```bash
curl https://raw.githubusercontent.com/metalbear-co/charts/main/mirrord-operator/values.yaml --output values.yaml
```

Edit `values.yaml` to include your license:

- Team license key: insert your key in the `license` field.
- Enterprise license `.pem`: paste your certificate content.

Configure TLS:

- **Option A**: Use your own cert (`certManager.enabled: false`) and provide `tls.crt` / `tls.key`.
- **Option B**: Enable `certManager.enabled: true` and [install cert-manager](https://cert-manager.io/docs/installation/helm/).

Install the operator:

```bash
helm install -f values.yaml mirrord-operator metalbear/mirrord-operator
```

---

## Advanced Configuration

### Operator License

#### 🧑‍💻 Team License

Set the license key directly:

```yaml
license:
  key: "my-team-license-key"
```

Or use a Kubernetes secret:

```yaml
license:
  keyRef: "license-server-key"
```

Or use Google Secret Manager:

```yaml
license:
  keyGsmRef: "projects/PROJECT_ID/secrets/SECRET_NAME/versions/SECRET_VERSION"
```

`license.key`, `license.keyRef`, and `license.keyGsmRef` are mutually exclusive, but one of them can be combined with another supported license source such as `license.file.data` or `license.pemRef`.

#### 🧑‍💼 Enterprise License

Paste the `.pem` certificate:

```yaml
license:
  file:
    data:
      license.pem: |
        -----BEGIN CERTIFICATE-----
        ...
        -----END CERTIFICATE-----
        -----BEGIN PRIVATE KEY-----
        ...
        -----END PRIVATE KEY-----
```

Or reference a secret:

```yaml
license:
  pemRef: "mirrord-operator-license-pem"
```

Or use Google Secret Manager:

```yaml
license:
  pemGsmRef: "projects/PROJECT_ID/secrets/SECRET_NAME/versions/SECRET_VERSION"
```

`license.file.data`, `license.pemRef`, and `license.pemGsmRef` are mutually exclusive.

> NOTE: When using the license server, you may need to configure the license certificate and keys differently. See [the section below](#mirrord-license-server-chart) for more details.

---

### Namespace & Role Configuration

Specify the namespace and control role-based access:

```yaml
namespace: mirrord
createNamespace: true
roleNamespaces: []
```

Set user privileges using `role` and `clusterRole` labels:

```yaml
role:
  mirrord-operator-user:
    labels:
      team: platform

clusterRole:
  mirrord-operator-user-basic:
    labels:
      team: basic
  mirrord-operator-user:
    labels:
      team: platform
  mirrord-operator-ci:
    labels:
      team: ci
```

Use `roleNamespaces` to limit users or groups to exact operator target names within a namespace:

```yaml
roleNamespaces:
  my-namespace:
    deployment.api:
      - type: User
        subject: developer@example.com
      - type: Group
        subject: api-team@example.com
```

Target names do not support wildcards, and must use `.` as path separators. Add `.container.<name>`
to further restrict access to one container. Restricted subjects must name their target explicitly
and must also have Kubernetes `get` access to the workload.

NOTE: These roles do not grant session deletion.

To limit the operator's own permissions to some namespaces, set `namespaced` and list the
namespaces in `allowedNamespaces`:

```yaml
namespaced: true
allowedNamespaces:
  - team-a
  - team-b
```

The `mirrord-operator` ClusterRole then keeps only the rules for cluster-scoped resources. The chart
puts the rules for namespaced resources in the `mirrord-operator-namespaced` ClusterRole, and binds
it with a RoleBinding in each allowed namespace and in the operator namespace. Set
`namespacedRoleBindings: false` to create the RoleBindings in the allowed namespaces yourself. The
operator refuses sessions in other namespaces. This mode does not support multi-cluster.

The operator also works in the namespaces with the label `mirrord.metalbear.co/enabled=true`, or
with the label that `namespaceSelector` selects. It follows the labels without a restart. In each
of those namespaces, create a RoleBinding of the `mirrord-operator-namespaced` ClusterRole to the
operator's ServiceAccount:

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  # Not `mirrord-operator-namespaced-binding`: the chart uses that name in `allowedNamespaces`, and
  # Helm fails if you add this namespace there later and a RoleBinding with that name exists.
  name: mirrord-operator-team-c
  namespace: team-c
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: mirrord-operator-namespaced
subjects:
  - kind: ServiceAccount
    name: mirrord-operator
    namespace: mirrord
```

When you remove the label, the operator closes the mirrord sessions in the namespace, and deletes
the agents, copy target pods, previews and database branches that it made there. It keeps your
`MirrordSplitConfig`s, but removes its finalizer from them. This cleanup usually takes a few seconds.

Keep the RoleBinding until the cleanup finishes. The operator then logs `Deleted the operator's
objects in a namespace that is no longer allowed`. Also make sure that no
`MirrordClusterWorkloadPatch` names a workload in the namespace, because the operator restores these
workloads separately. If you delete the RoleBinding too early, the operator logs a warning, and you
must delete these resources and remove the operator's finalizers from them yourself.

The operator does not clean up in these cases. Delete the previews and the database branches in the
namespace first. A `MirrordSplitConfig` there keeps the operator's finalizer, so remove it yourself, or
you cannot delete the `MirrordSplitConfig`:

- You remove a namespace from `allowedNamespaces`, or change `namespaceSelector`. Both restart the
  operator.
- The operator restarts before the cleanup finishes, or is not running when you remove the label.

> Learn more about [copy-target namespaces](https://metalbear.co/mirrord/docs/using-mirrord/copy-target/).

---

### Operator Settings

Basic configuration:

```yaml
operator:
  image: ghcr.io/metalbear-co/operator
  podAnnotations:
    prometheus.io/scrape: "true"
  ## Applied only to pods.
  podLabels:
    environment: staging
  ## Applied to ALL resources (Deployment, Service, etc).
  labels:
    team: platform
  limits:
    cpu: 200m
    memory: 384Mi
  metrics: true
  extraEnv:
    OPERATOR_METRICS_ADDR: "0.0.0.0:9000"
  disableTelemetries: false
  port: 443
  imagePullSecrets:
    - name: regcred
  jsonLog: false
```

---

### Feature Toggles

#### 👥 SQS Splitting

Enable SQS message routing for shared queues:

```yaml
operator:
  sqsSplitting: true
```

More info: [SQS Splitting Docs](https://metalbear.co/mirrord/docs/using-mirrord/queue-splitting/#sqs-splitting)

#### 🪶 Kafka Splitting

Enable topic-level session isolation for Kafka:

```yaml
operator:
  kafkaSplitting: true
  idleKafkaSplitTtlMillis: 30000
```

Learn about:
- [Kafka setup](https://metalbear.co/mirrord/docs/using-mirrord/queue-splitting/#kafka-splitting)
- [TTL behavior](https://github.com/metalbear-co/charts/tree/main/mirrord-operator#sqs-queue-splitting)

#### ☁️ GCP Pub/Sub Splitting

Enable subscription-level session isolation for Google Cloud Pub/Sub:

```yaml
operator:
  gcpPubsubSplitting: true
```

Learn about:
- [GCP Pub/Sub setup](https://metalbear.co/mirrord/docs/using-mirrord/queue-splitting/#google-cloud-pubsub-splitting)

#### 📝 Copy Target

Control agent image usage:

```yaml
operator:
  copyTarget:
    useAgentImage: true
```

---

### mirrord-agent Configuration

Customize the mirrord-agent container:

```yaml
agent:
  image: ghcr.io/metalbear-co/agent
  port: 7777
  tls: true
  extraConfig:
    agent:
      metrics: "0.0.0.0:9000"
      annotations:
        prometheus.io/scrape: "true"
      log_level: "mirrord=debug,warn"
```

Refer to the [agent configuration docs](https://metalbear.co/mirrord/docs/reference/configuration/#root-agent) for more details.

---

## mirrord License Server chart

Chart source: [mirrord-license-server](./mirrord-license-server)

Configure this chart if you use a `.pem` license and want full control of your seat usage on-premise. See full instructions in the [license server docs](https://metalbear.co/mirrord/docs/managing-mirrord/license-server/).

---
## Contributing

The workflow for creating pull requests to this repository from forks doesn't work at the moment. When contributing, create a pull request from a fork, and one of our team members will manually ensure it goes through CI and is merged.

Team members contributing to this repository should create a branch instead of a fork.

---

## Useful Links

- 🌐 [mirrord Documentation](https://metalbear.co/mirrord/docs/overview/introduction/)
- 💰 [mirrord Pricing](https://metalbear.co/mirrord/pricing/)
