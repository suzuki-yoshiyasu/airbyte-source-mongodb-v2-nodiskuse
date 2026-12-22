# airbyte-source-mongodb-v2-nodiskuse

This repository builds an image of Airbyte's MongoDB source connector that works with Amazon DocumentDB, for full refresh and for incremental (CDC) sync.

> **Modified software.** The image is a modified copy of the Airbyte connector.
> It is not an official Airbyte image, and Airbyte does not support it.
> See [NOTICE.md](NOTICE.md).

The source changes are commits on top of upstream in a fork of airbytehq/airbyte:
branch [`suzuki-yoshiyasu/source-mongodb-nodiskuse`](https://github.com/suzuki-yoshiyasu/airbyte/tree/suzuki-yoshiyasu/source-mongodb-nodiskuse) of `suzuki-yoshiyasu/airbyte`.
This repository holds no connector source. It checks out the fork commit that [source.env](source.env) pins and builds it.

The name of this repository says `v2` because the first build was made from `source-mongodb-v2` 2.0.7. Upstream has since renamed the connector to `source-mongodb`.

## Why

Amazon DocumentDB rejects `allowDiskUse` on the `find` command:

```text
Command failed with error 303: 'Field 'allowDiskUse' is currently not supported'
```

The official connector sets the option on every full-refresh read, so a sync from DocumentDB fails before it reads a document.
[airbytehq/airbyte#51031](https://github.com/airbytehq/airbyte/issues/51031) reports the same failure.
The [DocumentDB documentation](https://docs.aws.amazon.com/documentdb/latest/developerguide/functional-differences.html) says that `find` does not support the option.

The read sorts by `_id` only, and the `_id` index serves that sort.
The connector's discover aggregation still sets `allowDiskUse`, because DocumentDB accepts it there.

DocumentDB also rejects the `listCollections` filter on `type` that the connector uses to find views:

```text
Command failed with error 303: 'Field 'type' is currently not supported'
```

When the server rejects that filter, the built connector keeps every collection name.

With the source option `schema_enforced` set to `false`, discovery reads one document of each collection with `$sample: {size: 1}`.
DocumentDB fails that query at random with error 17287, `Bad query specified`, and discovery then omits the collection.
The built connector reads the first document with `$limit` instead.

Three more differences stop incremental sync, and the built connector handles them:

- The resume token of a DocumentDB change stream starts with another type byte than MongoDB's, so the official connector cannot read its time.
- DocumentDB rejects `fullDocumentBeforeChange` with error 40415. The built connector then emits a delete with the `_id` only.
- DocumentDB replies carry `operationTime` instead of `$clusterTime`.

DocumentDB records the changes of a collection only after its change stream is [enabled](https://docs.aws.amazon.com/documentdb/latest/developerguide/change_streams.html).
The built connector fails an incremental sync when a selected collection has no enabled change stream. It logs a warning when it is not allowed to list them.

## Image

```text
ghcr.io/suzuki-yoshiyasu/airbyte-source-mongodb-v2-nodiskuse:3.0.6-nodiskuse.5
```

A tag has the form `<upstream version>-nodiskuse.<build number>`. The images are built for `linux/amd64` and `linux/arm64`.

| Tag | Built from |
|---|---|
| `3.0.6-nodiskuse.5` | The fork commit in [source.env](source.env): `.4` plus the check that change streams are enabled. |
| `3.0.6-nodiskuse.4` | `.3` plus incremental sync from DocumentDB change streams. |
| `3.0.6-nodiskuse.3` | Upstream `source-mongodb` 3.0.6 plus the `allowDiskUse`, `listCollections` and `$sample` changes. Full refresh only on DocumentDB. |
| `3.0.6-nodiskuse.2` | Upstream `source-mongodb` 3.0.6 plus the `allowDiskUse` and `listCollections` changes. Schemaless discovery omits collections at random on DocumentDB. |
| `3.0.6-nodiskuse.1` | Upstream `source-mongodb` 3.0.6 plus the `allowDiskUse` change only. Its check fails on DocumentDB. |
| `2.0.7-nodiskuse.1` | Upstream `source-mongodb-v2` 2.0.7, with the class replaced in the official image. |

## Use the image in Airbyte

1. In Airbyte, go to **Settings** > **Sources** > **New connector** > **Add a new Docker connector**.
2. Enter a name, the repository `ghcr.io/suzuki-yoshiyasu/airbyte-source-mongodb-v2-nodiskuse`, and the tag.
3. Create a source that uses the new connector.
4. In the connection, select a **Full refresh** or an **Incremental** sync mode for each stream.

For incremental sync, enable the change streams of the collections first. Sync more often than the change stream log retention of the cluster.

## How the image is built

The [workflow](.github/workflows/build.yml) uses upstream's own build steps on the fork commit.

1. Check out the fork commit that [source.env](source.env) pins.
2. Copy [LICENSE](LICENSE) and [NOTICE.md](NOTICE.md) into the connector's `src/dist/nodiskuse`. Gradle puts that directory into the application, so the image holds it as `/airbyte/nodiskuse`.
3. `./gradlew :airbyte-integrations:connectors:source-mongodb:distTar` builds the connector.
4. [build/build-image.sh](build/build-image.sh) builds the image with upstream's `docker-images/Dockerfile.java-connector` and the base image that the connector's `metadata.yaml` names.

A second job runs the connector's own tests on the same commit.

## Test

[test/wire-test.sh](test/wire-test.sh) starts MongoDB 7 with the profiler on, so the server records every command it receives.
It runs a full-refresh sync with the official image and with the built image, then reads the profiler.

- With the official image, the `find` that reads the documents carries `allowDiskUse`. This shows that the test can see the option.
- With the built image, no `find` carries the option, and every document is still read.

The test also checks that the built image holds the notice, and that its files have the same names, modes and owners as in the official image.

To run it yourself, check out the fork commit, build the connector and the image as the workflow does, then run:

```sh
test/wire-test.sh <airbyte checkout> source-mongodb <image>
```

To use Podman, set `CONTAINER_ENGINE=podman`. The test needs `python3`.

## Move to a newer upstream version

1. In the fork, rebase the branch onto the newer upstream commit and push it.
2. Put the new commit into [source.env](source.env) and push. The workflow builds and tests it.
3. Push a tag of the form `<upstream version>-nodiskuse.<build number>`. The workflow publishes the image and tests the published image.

## License

Elastic License 2.0, the license of the upstream connector. See [LICENSE](LICENSE) and [NOTICE.md](NOTICE.md).
