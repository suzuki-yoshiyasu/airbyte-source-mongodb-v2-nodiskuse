#!/usr/bin/env bash
# Checks, against a real MongoDB, which find commands a connector image sends.
#
#   test/wire-test.sh <airbyte checkout> <connector> <patched image>
#
# The MongoDB profiler records every command the server receives. The test runs
# a full-refresh sync with the upstream image and with the patched image, then
# reads the profiler:
#   - upstream: the find that reads the documents carries allowDiskUse (shows that
#               the test can see it; the connector's other finds do not set it)
#   - patched:  no find carries allowDiskUse, and all documents are still read
# It also checks that the patched image holds the notice of modification, and
# that its files have the same names, modes and owners as in the upstream image.
#
# Set CONTAINER_ENGINE=podman to run with Podman. Needs python3 on the host.
set -euo pipefail

USAGE="usage: wire-test.sh <airbyte checkout> <connector> <patched image>"
METADATA=${1:?${USAGE}}/airbyte-integrations/connectors/${2:?${USAGE}}/metadata.yaml
PATCHED=${3:?${USAGE}}
ENGINE=${CONTAINER_ENGINE:-docker}
metadata() {
  sed -n "s/^ *$1: *//p" "${METADATA}"
}
# The official image of the version that the checkout holds.
UPSTREAM=docker.io/$(metadata dockerRepository):$(metadata dockerImageTag)
MONGO_IMAGE=docker.io/library/mongo:7
DOCS=250

ID="nodiskuse-test-$$"
WORK=$(mktemp -d)
chmod 755 "${WORK}"

cleanup() {
  "${ENGINE}" rm -f "${ID}" >/dev/null 2>&1 || true
  "${ENGINE}" network rm "${ID}" >/dev/null 2>&1 || true
  rm -rf "${WORK}"
}
trap cleanup EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

mongo() {
  "${ENGINE}" exec "${ID}" mongosh --quiet --eval "$1"
}

connector() {
  local image=$1
  shift
  "${ENGINE}" run --rm --network "${ID}" -v "${WORK}:/work:ro" "${image}" "$@"
}

# Runs one full-refresh sync and prints "<records> <finds> <finds with allowDiskUse>".
sync() {
  local image=$1 schema_enforced=$2

  cat >"${WORK}/config.json" <<EOF
{"database_config": {"cluster_type": "SELF_MANAGED_REPLICA_SET",
                     "connection_string": "mongodb://mongo:27017/?directConnection=true",
                     "databases": ["testdb"],
                     "auth_source": "admin",
                     "schema_enforced": ${schema_enforced}}}
EOF

  mongo 'const d = db.getSiblingDB("testdb");
         d.setProfilingLevel(0); d.system.profile.drop(); d.setProfilingLevel(2);' >/dev/null

  connector "${image}" discover --config /work/config.json >"${WORK}/discover.jsonl"
  python3 - "${WORK}/discover.jsonl" >"${WORK}/catalog.json" <<'EOF'
import json, sys

for line in open(sys.argv[1]):
    if not line.startswith("{"):
        continue
    message = json.loads(line)
    if message.get("type") == "CATALOG":
        streams = [s for s in message["catalog"]["streams"] if s["name"] == "customers"]
        assert len(streams) == 1, "the customers stream was not discovered"
        print(json.dumps({"streams": [{"stream": streams[0],
                                       "sync_mode": "full_refresh",
                                       "destination_sync_mode": "overwrite"}]}))
        break
else:
    sys.exit("discover returned no catalog")
EOF

  connector "${image}" read --config /work/config.json --catalog /work/catalog.json >"${WORK}/read.jsonl"
  local records
  records=$(python3 - "${WORK}/read.jsonl" <<'EOF'
import json, sys

count = 0
for line in open(sys.argv[1]):
    if line.startswith("{") and json.loads(line).get("type") == "RECORD":
        count += 1
print(count)
EOF
  )

  local finds
  finds=$(mongo 'const p = db.getSiblingDB("testdb").system.profile;
                 const q = {ns: "testdb.customers", op: "query", "command.sort._id": 1};
                 print(p.countDocuments(q), p.countDocuments({...q, "command.allowDiskUse": true}));')
  echo "${records} ${finds}"
}

# with_flag is "some" or "none": how many of the finds must carry allowDiskUse.
expect() {
  local name=$1 with_flag=$2 records finds flagged
  read -r records finds flagged <<<"$3"
  echo "${name}: ${records} records, ${finds} finds, ${flagged} with allowDiskUse"
  [ "${records}" -eq "${DOCS}" ] || fail "${name}: expected ${DOCS} records"
  [ "${finds}" -ge 1 ] || fail "${name}: the profiler saw no find"
  case "${with_flag}" in
    some) [ "${flagged}" -ge 1 ] || fail "${name}: expected allowDiskUse on a find" ;;
    none) [ "${flagged}" -eq 0 ] || fail "${name}: expected no allowDiskUse" ;;
  esac
}

for file in NOTICE.md LICENSE; do
  "${ENGINE}" run --rm --entrypoint cat "${PATCHED}" "/airbyte/nodiskuse/${file}" >/dev/null ||
    fail "the image does not hold /airbyte/nodiskuse/${file}"
done
echo "the image holds the notice of modification and the license"

# Mode, owner and name of every file of the application, without the notice directory.
layout() {
  "${ENGINE}" run --rm --entrypoint sh "$1" -c \
    "cd /airbyte && stat -c '%A %U:%G %n' * bin/* lib/* | grep -v ' nodiskuse\$'"
}
layout "${UPSTREAM}" >"${WORK}/layout-upstream.txt"
layout "${PATCHED}" >"${WORK}/layout-patched.txt"
diff "${WORK}/layout-upstream.txt" "${WORK}/layout-patched.txt" ||
  fail "the files of the image differ from ${UPSTREAM} (lines with < are upstream)"
echo "the image holds the same $(wc -l <"${WORK}/layout-patched.txt" | tr -d ' ') files as ${UPSTREAM}, with the same modes and owners"

"${ENGINE}" network create "${ID}" >/dev/null
"${ENGINE}" run -d --name "${ID}" --network "${ID}" --network-alias mongo \
  "${MONGO_IMAGE}" --replSet rs0 --bind_ip_all >/dev/null

for _ in $(seq 60); do
  mongo 'db.adminCommand("ping").ok' >/dev/null 2>&1 && break
  sleep 1
done
mongo 'rs.initiate({_id: "rs0", members: [{_id: 0, host: "mongo:27017"}]})' >/dev/null
for _ in $(seq 60); do
  [ "$(mongo 'db.hello().isWritablePrimary')" = "true" ] && break
  sleep 1
done
mongo "db.getSiblingDB('testdb').customers.insertMany(
         Array.from({length: ${DOCS}}, (_, i) => ({name: 'name-' + i, n: i})))" >/dev/null

expect "upstream" some "$(sync "${UPSTREAM}" true)"
expect "patched, schema enforced" none "$(sync "${PATCHED}" true)"
expect "patched, schemaless" none "$(sync "${PATCHED}" false)"

echo "PASS"
