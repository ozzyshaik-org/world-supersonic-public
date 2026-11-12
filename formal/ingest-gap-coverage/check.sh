#!/usr/bin/env bash
# Re-check IngestGapCoverage. One command. Tool pin: TLA+ 1.7.4 (The Xenophanes
# release, not a prerelease). TLC reports itself as version 2.19 of 08 August
# 2024. The jar sha256 is below.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
VERSION="1.7.4"
SHA256="936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88"
URL="https://github.com/tlaplus/tlaplus/releases/download/v${VERSION}/tla2tools.jar"
CACHE="${XDG_CACHE_HOME:-${HOME}/.cache}/ingest-gap-coverage"
JAR="${CACHE}/tla2tools-${VERSION}.jar"

mkdir -p "${CACHE}"
if [[ ! -f "${JAR}" ]] || ! echo "${SHA256}  ${JAR}" | sha256sum -c - >/dev/null 2>&1; then
  tmp="${JAR}.partial"
  curl -fsSL -o "${tmp}" "${URL}"
  echo "${SHA256}  ${tmp}" | sha256sum -c -
  mv "${tmp}" "${JAR}"
fi

META="$(mktemp -d)"
trap 'rm -rf "${META}"' EXIT

echo "tla2tools ${VERSION} sha256 ${SHA256}"
set +e
java -XX:+UseParallelGC -Xmx1g -jar "${JAR}" \
  -workers 1 \
  -cleanup \
  -metadir "${META}" \
  -config "${ROOT}/IngestGapCoverage.cfg" \
  "${ROOT}/IngestGapCoverage.tla" \
  >"${META}/tlc.out" 2>&1
code=$?
set -e
cat "${META}/tlc.out"
rm -f "${ROOT}"/IngestGapCoverage_TTrace_*
if [[ "${code}" -ne 0 ]]; then
  exit "${code}"
fi
grep -q "No error has been found" "${META}/tlc.out"
