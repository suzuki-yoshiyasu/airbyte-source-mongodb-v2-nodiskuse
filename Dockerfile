# Airbyte source-mongodb-v2 with allowDiskUse removed from the full-refresh find.
#
# The upstream image already holds a JDK, so the build recompiles one class
# against the jars in the image and puts it back into the connector jar.
# To move to another upstream version, change the four ARGs below together.

ARG UPSTREAM_IMAGE=docker.io/airbyte/source-mongodb-v2:2.0.7@sha256:bc568fb75240a158f88b4fc151c5e7eff1f79dd8d4db1169b9754cc341139745

# Class files do not depend on the CPU, so compile on the build machine.
FROM --platform=$BUILDPLATFORM ${UPSTREAM_IMAGE} AS patch

# The commit the upstream image was built from (its io.airbyte.git-revision label).
ARG UPSTREAM_COMMIT=d0910bdedf9cb8f7ef120e0d3060f0f439b92242
ARG SOURCE_SHA256=cac9ebb2cdb866733a6539c33c4a92375215f31452f6bd56df2b7361e3b8936e
# How many allowDiskUse calls the upstream file has. The build fails on any other count.
ARG EXPECTED_CALLS=2

USER root
WORKDIR /patch
ADD https://raw.githubusercontent.com/airbytehq/airbyte/${UPSTREAM_COMMIT}/airbyte-integrations/connectors/source-mongodb-v2/src/main/java/io/airbyte/integrations/source/mongodb/MongoDbInitialLoadRecordIterator.java MongoDbInitialLoadRecordIterator.java
COPY build/patch.sh patch.sh
RUN bash patch.sh

FROM ${UPSTREAM_IMAGE}

COPY --from=patch --chown=airbyte:airbyte /airbyte/lib/io.airbyte.airbyte-integrations.connectors-source-mongodb-v2.jar /airbyte/lib/io.airbyte.airbyte-integrations.connectors-source-mongodb-v2.jar
COPY --chown=airbyte:airbyte LICENSE NOTICE.md /airbyte/nodiskuse/

LABEL org.opencontainers.image.source="https://github.com/suzuki-yoshiyasu/airbyte-source-mongodb-v2-nodiskuse" \
      org.opencontainers.image.description="Modified copy of Airbyte source-mongodb-v2: the full-refresh find does not set allowDiskUse. Not an official Airbyte image." \
      org.opencontainers.image.licenses="Elastic-2.0"
