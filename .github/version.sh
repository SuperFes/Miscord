#!/usr/bin/env bash
# Prints the version for a CI build as GitHub step outputs:
#   version     goes in file names: 0.2.0 for tag v0.2.0, dev-<commit> otherwise
#   build_name  the app's version string: 0.2.0, or 0.0.0-dev.<commit>
set -euo pipefail
if [[ ${GITHUB_REF_TYPE:-} == tag && ${GITHUB_REF_NAME:-} == v* ]]; then
  version=${GITHUB_REF_NAME#v}
  build_name=$version
else
  commit=$(git rev-parse --short=7 HEAD)
  version=dev-$commit
  build_name=0.0.0-dev.$commit
fi
echo "version=$version"
echo "build_name=$build_name"
