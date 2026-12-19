#!/usr/bin/env bash
# Builds the connector image the way upstream's CI does: upstream's Dockerfile,
# the base image that metadata.yaml names, and the tar that distTar wrote.
#
#   build/build-image.sh <airbyte checkout> <connector> <docker buildx build options>
#
# Run `./gradlew :airbyte-integrations:connectors:<connector>:distTar` in the checkout first.
set -euo pipefail

USAGE="usage: build-image.sh <airbyte checkout> <connector> <docker buildx build options>"
CHECKOUT=$(cd "${1:?${USAGE}}" && pwd)
CONNECTOR=${2:?${USAGE}}
shift 2
CONNECTOR_DIR=${CHECKOUT}/airbyte-integrations/connectors/${CONNECTOR}

metadata() {
  local value
  value=$(sed -n "s/^ *$1: *//p" "${CONNECTOR_DIR}/metadata.yaml")
  [ -n "${value}" ] || {
    echo "build-image.sh: metadata.yaml has no $1" >&2
    exit 1
  }
  echo "${value}"
}

base_image=$(metadata baseImage)
version=$(metadata dockerImageTag)
revision=$(git -C "${CHECKOUT}" rev-parse --short=8 HEAD)

docker buildx build \
  --file "${CHECKOUT}/docker-images/Dockerfile.java-connector" \
  --build-arg "BASE_IMAGE=${base_image}" \
  --build-arg "CONNECTOR_NAME=${CONNECTOR}" \
  --label "io.airbyte.app=${CONNECTOR}" \
  --label "io.airbyte.version=${version}" \
  --label "io.airbyte.git-revision=${revision}" \
  --label "org.opencontainers.image.source=https://github.com/suzuki-yoshiyasu/airbyte-source-mongodb-v2-nodiskuse" \
  --label "org.opencontainers.image.description=Modified copy of Airbyte ${CONNECTOR}: the full-refresh find does not set allowDiskUse. Not an official Airbyte image." \
  --label "org.opencontainers.image.licenses=Elastic-2.0" \
  "$@" \
  "${CONNECTOR_DIR}"
