# airbyte-source-mongodb-v2-nodiskuse

Airbyte's `source-mongodb-v2` connector with one change: the full-refresh `find` does not set `allowDiskUse`.

> **Modified software.** This is a modified copy of the Airbyte connector.
> It is not an official Airbyte image, and Airbyte does not support it.
> See [NOTICE.md](NOTICE.md).

## Why

Amazon DocumentDB rejects `allowDiskUse` on the `find` command:

```text
Command failed with error 303: 'Field 'allowDiskUse' is currently not supported'
```

The official connector sets the option on every full-refresh read, so a sync from DocumentDB fails before it reads a document.
[airbytehq/airbyte#51031](https://github.com/airbytehq/airbyte/issues/51031) reports the same failure.
The [DocumentDB documentation](https://docs.aws.amazon.com/documentdb/latest/developerguide/functional-differences.html) says that `find` does not support the option.

The read sorts by `_id` only, and the `_id` index serves that sort.
The connector's aggregation queries still set `allowDiskUse`, because DocumentDB accepts it there.

## Image

```text
ghcr.io/suzuki-yoshiyasu/airbyte-source-mongodb-v2-nodiskuse:2.0.7-nodiskuse.1
```

The image is built on `airbyte/source-mongodb-v2:2.0.7` for `linux/amd64` and `linux/arm64`.
A tag has the form `<upstream version>-nodiskuse.<build number>`.

## Use the image in Airbyte

1. In Airbyte, go to **Settings** > **Sources** > **New connector** > **Add a new Docker connector**.
2. Enter a name, the repository `ghcr.io/suzuki-yoshiyasu/airbyte-source-mongodb-v2-nodiskuse`, and the tag.
3. Create a source that uses the new connector.
4. In the connection, select a **Full refresh** sync mode for every stream.

## Status

| Sync mode | Status |
|---|---|
| Full refresh | The `find` no longer carries `allowDiskUse`. Tested against MongoDB 7. Not yet confirmed against DocumentDB. |
| Incremental (CDC) | Unchanged from upstream. Against DocumentDB, upstream 2.0.7 failed while it parsed the resume token (`Expected canonical type equal to 130, but found 1`). |

## How the image is built

The [Dockerfile](Dockerfile) uses the JDK and the jars that the upstream image already holds.

1. Download `MongoDbInitialLoadRecordIterator.java` from the commit the upstream image was built from, and check its SHA-256.
2. Delete the two `.allowDiskUse(true)` lines.
3. Compile the file against the jars in the image.
4. Replace the class in the connector jar.

[build/patch.sh](build/patch.sh) stops the build in these cases:

- The downloaded file is not the pinned file.
- The file does not hold exactly two `allowDiskUse` calls.
- The compiled class is not already in the jar, or the list of files in the jar changes.
- The class in the jar still calls `allowDiskUse`.

## Test

```sh
docker build -t nodiskuse:test .
test/wire-test.sh nodiskuse:test
```

To use Podman, set `CONTAINER_ENGINE=podman`. The test needs `python3`.

The test starts MongoDB 7 with the profiler on, so the server records every command it receives.
It runs a full-refresh sync with the upstream image and with the patched image, then reads the profiler.

```text
upstream: 250 records, 2 finds, 2 with allowDiskUse
patched, schema enforced: 250 records, 2 finds, 0 with allowDiskUse
patched, schemaless: 250 records, 2 finds, 0 with allowDiskUse
PASS
```

The upstream run shows that the test can see the option. The patched runs show that the option is gone and that every document is still read.

## Move to another upstream version

1. In the Dockerfile, change these values together:
   - `UPSTREAM_IMAGE`: the tag and the digest of the upstream image.
   - `UPSTREAM_COMMIT`: the commit that the image's `io.airbyte.git-revision` label names.
   - `SOURCE_SHA256`: the SHA-256 of the source file at that commit.
   - `EXPECTED_CALLS`: the number of `.allowDiskUse(true)` lines in that file.
2. Run the test.
3. Push a tag such as `2.1.1-nodiskuse.1`. The [workflow](.github/workflows/build.yml) tests the build, pushes the image, and tests the pushed image.

## License

Elastic License 2.0, the license of the upstream connector. See [LICENSE](LICENSE) and [NOTICE.md](NOTICE.md).
