#!/usr/bin/env bash
# Runs inside the upstream image at build time.
# Removes allowDiskUse from the full-refresh find, recompiles the class,
# and replaces it in the connector jar. Every step is checked.
set -euo pipefail

SRC=MongoDbInitialLoadRecordIterator.java
JAR=/airbyte/lib/io.airbyte.airbyte-integrations.connectors-source-mongodb-v2.jar
CLASS=io.airbyte.integrations.source.mongodb.MongoDbInitialLoadRecordIterator
CLASS_DIR=io/airbyte/integrations/source/mongodb

fail() {
  echo "patch.sh: $*" >&2
  exit 1
}

echo "${SOURCE_SHA256}  ${SRC}" | sha256sum --check --quiet - ||
  fail "${SRC} is not the pinned upstream file"

calls=$(grep -c '^[[:space:]]*\.allowDiskUse(true)[[:space:]]*$' "${SRC}" || true)
[ "${calls}" -eq "${EXPECTED_CALLS}" ] ||
  fail "expected ${EXPECTED_CALLS} allowDiskUse calls in ${SRC}, found ${calls}"

sed -i '/^[[:space:]]*\.allowDiskUse(true)[[:space:]]*$/d' "${SRC}"
if grep -q 'allowDiskUse' "${SRC}"; then
  fail "allowDiskUse is still in ${SRC}"
fi

mkdir classes
javac --release 21 -g -proc:none -cp '/airbyte/lib/*' -d classes "${SRC}"

# The jar must already hold every class this build writes, and nothing else may change.
before=$(jar tf "${JAR}" | sort)
while read -r class_file; do
  grep -qxF "${class_file}" <<<"${before}" ||
    fail "${class_file} is not in the upstream jar"
done < <(cd classes && find . -name '*.class' | sed 's|^\./||')

jar uf "${JAR}" -C classes "${CLASS_DIR}"
chmod 644 "${JAR}"

[ "$(jar tf "${JAR}" | sort)" = "${before}" ] ||
  fail "the list of files in the jar changed"
bytecode=$(javap -c -p -cp "${JAR}" "${CLASS}")
if grep -q 'allowDiskUse' <<<"${bytecode}"; then
  fail "the class in the jar still calls allowDiskUse"
fi

echo "patch.sh: removed ${calls} allowDiskUse calls from ${CLASS}"
