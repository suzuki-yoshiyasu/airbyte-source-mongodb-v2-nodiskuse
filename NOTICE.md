# Notice of modification

This software is a modified copy of the Airbyte connector `source-mongodb`.
It is not an official Airbyte image, and Airbyte does not support it.

- Original software: `docker.io/airbyte/source-mongodb`, built from
  <https://github.com/airbytehq/airbyte>. Copyright (c) Airbyte, Inc.
- License: Elastic License 2.0. See `LICENSE` in this directory.
- Modifications, so that the connector can read from Amazon DocumentDB:
  - The snapshot `find` query in `MongoDbSnapshotPartitionReader` does not set
    `allowDiskUse`.
  - `MongoDbSourceMetadataQuerier` keeps every collection name when the server
    rejects the `listCollections` filter on `type`.
  - `MongoDbSourceMetadataQuerier` discovers a schemaless stream from the first
    document (`$limit`) instead of a random one (`$sample`).
- Source of the modification: branch `suzuki-yoshiyasu/source-mongodb-nodiskuse`
  of <https://github.com/suzuki-yoshiyasu/airbyte>.
- Build of the image: <https://github.com/suzuki-yoshiyasu/airbyte-source-mongodb-v2-nodiskuse>.
