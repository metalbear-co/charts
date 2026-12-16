#!/bin/sh

# Packages the mirrord-operator and mirrord-operator-license-server charts for AWS Marketplace, which
# only accepts charts whose images all live in the Marketplace registry. The chart sources in
# the repository are left untouched: the script edits copies in a temporary directory.
#
# The operator and the license server run the same image, and the agent image is passed to the
# operator as configuration instead of an `image:` line, so it is set and checked separately.
# The Kafka splitting sidecar is copied to the Marketplace registry with the operator's tag, which
# the chart gives it. The SAML proxy and the Cloud SQL proxy have no image in the Marketplace
# registry; their features are unavailable in the packaged charts.
#
# Usage: package_aws_marketplace.sh <registry> <agent-version> <output-dir>
#
# Writes mirrord-operator-<version>.tgz and mirrord-operator-license-server-<version>.tgz
# to <output-dir>.

set -e

registry=${1:?usage: $0 <registry> <agent-version> <output-dir>}
agent_version=${2:?usage: $0 <registry> <agent-version> <output-dir>}
output_dir=${3:?usage: $0 <registry> <agent-version> <output-dir>}

for tool in yq helm; do
  if ! command -v "$tool" > /dev/null 2>&1; then
    echo "$tool is required but was not found in PATH" >&2
    exit 1
  fi
done

charts_dir=$(cd "$(dirname "$0")" && pwd)

work_dir=$(mktemp -d)
# The work directory is removed also when the script fails halfway.
trap 'rm -rf "$work_dir"' EXIT

mkdir -p "$output_dir"
output_dir=$(cd "$output_dir" && pwd)

cp -R "$charts_dir/mirrord-operator" "$charts_dir/mirrord-license-server" "$work_dir"

# Values reach yq through `strenv` instead of being interpolated into the expression, so they
# are never parsed as yq syntax. yq reads stdin and writes stdout instead of editing in place,
# because a snap-packaged yq cannot access the temporary directory.
edit_values() {
  values=$1
  shift
  yq "$@" < "$values" > "$values.edited"
  mv "$values.edited" "$values"
}

# AWS Marketplace rejects a chart whose values take passwords, keys or certificates instead of
# the names of Secrets that hold them (INVALID_HELM_SENSITIVE_CONFIG). The packaged charts drop
# the values that take a license key, a cloud API key or a TLS key inline. A Marketplace build
# ignores the first two. Without the third, the operator generates a self-signed certificate,
# and the license server serves HTTP unless `tls.certManager` is enabled. `tls.data` stays as
# an empty map, because the templates index it.
#
# The packaged charts install into the namespace of the release, as AWS Marketplace expects of a
# Helm chart, so they create no namespace. The buyer passes `--namespace` and `--create-namespace`.
#
# The image tags default to the chart's appVersion in the templates. They are written out so that
# every image reference in the packaged `values.yaml` is complete.
operator_version=$(yq '.appVersion' < "$work_dir/mirrord-operator/Chart.yaml")
license_server_version=$(yq '.appVersion' < "$work_dir/mirrord-license-server/Chart.yaml")

REGISTRY="$registry" AGENT_VERSION="$agent_version" APP_VERSION="$operator_version" edit_values "$work_dir/mirrord-operator/values.yaml" '
  .operator.image = strenv(REGISTRY) + "/operator" |
  .operator.imageTag = strenv(APP_VERSION) |
  .agent.image.registry = strenv(REGISTRY) + "/mirrord" |
  .agent.image.tag = strenv(AGENT_VERSION) |
  .operator.kafkaSplittingSidecar.image = strenv(REGISTRY) + "/operator-kafka-proxy" |
  .license.awsMarketplace = true |
  del(.license.key) |
  del(.cloud.apiKey.key) |
  .tls.data = {} |
  .namespace = "" |
  .createNamespace = false
'

REGISTRY="$registry" APP_VERSION="$license_server_version" edit_values "$work_dir/mirrord-license-server/values.yaml" '
  .server.image = strenv(REGISTRY) + "/operator" |
  .server.tag = strenv(APP_VERSION) |
  .saml.proxy.image = "" |
  .database.cloudSqlProxy.image = "" |
  .license.awsMarketplace = true |
  del(.license.key) |
  .tls.data = {} |
  .namespace = "" |
  .createNamespace = false
'

for chart in mirrord-operator mirrord-license-server; do
  helm lint "$work_dir/$chart" --set license.keyRef=lint-license
  helm package "$work_dir/$chart" --destination "$output_dir"
done

# The edited charts are checked before the script succeeds: they may render images from the
# Marketplace registry only, and the operator chart must configure the agent image from it.

# The license server chart requires a license key even in Marketplace mode, which is supplied
# by Secret name so that no key value is involved.
check_images() {
  chart=$1
  shift
  # Lines of the form `image:` without a value are CRD schema keys, not images.
  rendered=$(helm template check "$work_dir/$chart" "$@")
  outside=$(printf '%s\n' "$rendered" | grep -E 'image: *[^ ]' | grep -v "image: *[\"']\{0,1\}$registry/" || true)
  if [ -n "$outside" ]; then
    echo "$chart renders images outside $registry:" >&2
    echo "$outside" >&2
    exit 1
  fi
}

check_images mirrord-operator --set operator.kafkaSplitting=true --set operator.kafkaSplittingSidecar.enabled=true
check_images mirrord-license-server --set license.keyRef=check-license

agent_config=$(helm template check "$work_dir/mirrord-operator" --show-only templates/config-map.yaml)
for expected in "registry: \"$registry/mirrord\"" "tag: \"$agent_version\""; do
  if ! printf '%s\n' "$agent_config" | grep -qF "$expected"; then
    echo "the operator chart's agent configuration lacks $expected" >&2
    exit 1
  fi
done

# Every namespaced object must land in the namespace of the release. The Role that reads the API
# server's client CA has to be in `kube-system`.
check_namespace() {
  chart=$1
  shift
  rendered=$(helm template check "$work_dir/$chart" --namespace marketplace-check --set tls.certManager.enabled=true "$@")
  outside=$(printf '%s\n' "$rendered" | grep -E '^  namespace: ' | grep -vE '^  namespace: (marketplace-check|kube-system)$' || true)
  if [ -n "$outside" ]; then
    echo "$chart renders objects outside the namespace of the release:" >&2
    echo "$outside" >&2
    exit 1
  fi
}

check_namespace mirrord-operator
check_namespace mirrord-license-server --set license.keyRef=check-license
