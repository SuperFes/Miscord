#!/usr/bin/env bash
# Prints the version for a CI build as GitHub step outputs:
#   version     goes in file names: 0.2.0 for tag v0.2.0, dev-<commit> otherwise
#   build_name  the app's version string: 0.2.0, or 0.0.0-dev.<commit>
# A run from the Actions tab given a version (RELEASE_VERSION) builds as that
# release, to add a platform to a draft without moving its tag.
set -euo pipefail
if [[ -n ${RELEASE_VERSION:-} ]]; then
  version=${RELEASE_VERSION#v}
  build_name=$version
elif [[ ${GITHUB_REF_TYPE:-} == tag && ${GITHUB_REF_NAME:-} == v* ]]; then
  version=${GITHUB_REF_NAME#v}
  build_name=$version
else
  commit=$(git rev-parse --short=7 HEAD)
  version=dev-$commit
  build_name=0.0.0-dev.$commit
fi
echo "version=$version"
echo "build_name=$build_name"
