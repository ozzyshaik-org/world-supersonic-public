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

if ! command -v java >/dev/null 2>&1; then
  echo "check.sh: java is not on PATH. tla2tools ${VERSION} needs Java 11 or newer." >&2
  exit 1
fi
java_line="$(java -version 2>&1 | head -n 1)"
java_major=""
if [[ "${java_line}" =~ version\ \"1\.([0-9]+) ]]; then
  java_major="${BASH_REMATCH[1]}"
elif [[ "${java_line}" =~ version\ \"([0-9]+) ]]; then
  java_major="${BASH_REMATCH[1]}"
fi
if [[ -z "${java_major}" || "${java_major}" -lt 11 ]]; then
  echo "check.sh: Java 11 or newer is required for tla2tools ${VERSION}. Found: ${java_line}" >&2
  exit 1
fi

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
if [[ "${code}" -ne 0 ]]; then
  # 1.7.4 does not write IngestGapCoverage_TTrace_* on its own. A second run
  # with -generateSpecTE writes SpecTE next to the spec; keep that trace, under
  # the TTrace name, for /statechart and the CI artifact. Do not delete it.
  mkdir -p "${META}/te"
  java -XX:+UseParallelGC -Xmx1g -jar "${JAR}" \
    -workers 1 \
    -generateSpecTE \
    -cleanup \
    -metadir "${META}/te" \
    -config "${ROOT}/IngestGapCoverage.cfg" \
    "${ROOT}/IngestGapCoverage.tla" \
    >"${META}/tlc-te.out" 2>&1 || true
  if [[ -f "${ROOT}/SpecTE.tla" ]]; then
    awk 'BEGIN { keep = 0 } /^------------------------------ MODULE SpecTE ----/ { keep = 1 } keep { print }' \
      "${ROOT}/SpecTE.tla" \
      | sed 's/MODULE SpecTE /MODULE IngestGapCoverage_TTrace_1 /' \
      >"${ROOT}/IngestGapCoverage_TTrace_1.tla"
    cp "${ROOT}/SpecTE.cfg" "${ROOT}/IngestGapCoverage_TTrace_1.cfg"
    rm -f "${ROOT}/SpecTE.tla" "${ROOT}/SpecTE.cfg"
  fi
  exit "${code}"
fi
rm -f "${ROOT}"/IngestGapCoverage_TTrace_* "${ROOT}"/SpecTE.tla "${ROOT}"/SpecTE.cfg
grep -q "No error has been found" "${META}/tlc.out"
