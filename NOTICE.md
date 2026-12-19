# Notice of modification

This software is a modified copy of the Airbyte connector `source-mongodb-v2`.
It is not an official Airbyte image, and Airbyte does not support it.

- Original software: `docker.io/airbyte/source-mongodb-v2`, built from
  <https://github.com/airbytehq/airbyte>. Copyright (c) Airbyte, Inc.
- License: Elastic License 2.0. See `LICENSE`.
- Modification: in `MongoDbInitialLoadRecordIterator.buildNewQueryIterator`,
  the two `.allowDiskUse(true)` calls on the `find` query are removed.
  No other code is changed.
- Source of the modification: <https://github.com/suzuki-yoshiyasu/airbyte-source-mongodb-v2-nodiskuse>
