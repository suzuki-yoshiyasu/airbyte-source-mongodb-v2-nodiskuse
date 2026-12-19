# Notice of modification

This software is a modified copy of the Airbyte connector `source-mongodb`.
It is not an official Airbyte image, and Airbyte does not support it.

- Original software: `docker.io/airbyte/source-mongodb`, built from
  <https://github.com/airbytehq/airbyte>. Copyright (c) Airbyte, Inc.
- License: Elastic License 2.0. See `LICENSE` in this directory.
- Modification: the snapshot `find` query in `MongoDbSnapshotPartitionReader`
  does not set `allowDiskUse`.
- Source of the modification: branch `suzuki-yoshiyasu/source-mongodb-nodiskuse`
  of <https://github.com/suzuki-yoshiyasu/airbyte>.
- Build of the image: <https://github.com/suzuki-yoshiyasu/airbyte-source-mongodb-v2-nodiskuse>.
