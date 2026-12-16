"""Renders the operator's chart with its default values into one manifest of many YAML documents,
and checks it. `mirrord operator install` applies the manifest without Helm.

The chart repository's release runs this program through `render_default_manifest.sh`, and publishes
the manifest next to the packaged chart. `//public/charts:default_manifest_test` runs it on every
change, with the Helm and the chart package that Bazel builds, so that a chart change that breaks
the checks fails before the release.
"""

import argparse
import subprocess
import sys
from pathlib import Path

# `mirrord operator install` replaces this with the user's API key.
API_KEY_PLACEHOLDER = "__MIRRORD_OPERATOR_API_KEY__"

parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
parser.add_argument("--helm", default="helm", help="the Helm program, `helm` on `PATH` by default")
parser.add_argument(
    "--chart",
    default=Path(__file__).parent / "mirrord-operator",
    help="the chart's directory or package, the `mirrord-operator` next to this program by default",
)
parser.add_argument("output", nargs="?", help="the file to write the manifest to, or none to only check it")
arguments = parser.parse_args()

# Without Helm, nothing runs the hooks at the right time, so the manifest leaves them out.
manifest = subprocess.run(
    [
        arguments.helm,
        "template",
        "mirrord-operator",
        arguments.chart,
        "--no-hooks",
        "--set",
        "operator.previewCopyAdmissionPolicy=false",
        "--set",
        f"cloud.apiKey.key={API_KEY_PLACEHOLDER}",
    ],
    stdout=subprocess.PIPE,
    text=True,
    check=True,
).stdout

# `kubectl apply` would run a hook as soon as it applies the manifest.
if "helm.sh/hook" in manifest:
    sys.exit("The default manifest has Helm hooks, which would run as soon as it's applied.")

# The CLI also installs on Kubernetes versions that lack ValidatingAdmissionPolicy.
if any(line == "kind: ValidatingAdmissionPolicy" for line in manifest.splitlines()):
    sys.exit("The default manifest contains a ValidatingAdmissionPolicy.")

# `mirrord operator install` refuses a manifest that doesn't have the placeholder exactly once.
placeholder_count = manifest.count(API_KEY_PLACEHOLDER)
if placeholder_count != 1:
    sys.exit(f"The default manifest has the API key's placeholder {placeholder_count} times, rather than once.")

if arguments.output is not None:
    Path(arguments.output).write_text(manifest)
