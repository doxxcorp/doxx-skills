#!/usr/bin/env bash
set -euo pipefail

# Compare the endpoints in the live manifests with the endpoints documented in
# api/reference.md (one `### <endpoint>` heading each). Two APIs: the Config
# API and, since 2026-12-15, the mail system's own API (the mail_* verbs).
#
#   scripts/api-drift.sh                   fetch both manifests (network, GET, no token)
#   scripts/api-drift.sh --manifest FILE [--mail-manifest FILE]
#                                          read saved manifests instead (offline)
#
# Endpoints documented on purpose without a manifest entry (curl-only and
# handler-only ones) are listed in api/drift-allowlist.txt.
# Exit 0: no drift. Exit 1: drift. Exit 2: usage or fetch error.
# Not part of `make validate`, which stays offline: run `make api-drift`.

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REFERENCE="$REPO_ROOT/api/reference.md"
ALLOWLIST="$REPO_ROOT/api/drift-allowlist.txt"
URL="https://config.doxx.net/"
MAIL_URL="https://setup.dx.email/v1/"
MANIFEST=""
MAIL_MANIFEST=""

usage() { sed -n '4,16p' "$0" | sed 's/^# \{0,1\}//'; }
die() { echo "api-drift: $*" >&2; exit 2; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --manifest) [[ $# -ge 2 ]] || die "--manifest needs a FILE"; MANIFEST="$2"; shift 2 ;;
    --mail-manifest) [[ $# -ge 2 ]] || die "--mail-manifest needs a FILE"; MAIL_MANIFEST="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done

for cmd in jq curl; do
  command -v "$cmd" >/dev/null 2>&1 || die "$cmd is required"
done
[[ -f "$REFERENCE" ]] || die "missing $REFERENCE"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# load FILE URL OUT: a saved file, or a GET (no token is sent).
load() {
  local file="$1" url="$2" out="$3"
  if [[ -n "$file" ]]; then
    [[ -f "$file" ]] || die "no such manifest file: $file"
    cp "$file" "$out"
  else
    curl -sS --fail --max-time 30 "$url" -o "$out" || die "could not fetch $url"
  fi
}
# endpoints FILE LABEL: the sorted endpoint names of one manifest.
endpoints() {
  local names
  names="$(jq -r '.endpoints | to_entries[] | .value[] | .endpoint' "$1" 2>/dev/null)" \
    || die "$2: no .endpoints groups (not a manifest?)"
  [[ -n "$names" ]] || die "$2: no endpoints found"
  printf '%s\n' "$names" | sort -u
}

if [[ -n "$MANIFEST" && -z "$MAIL_MANIFEST" ]]; then
  # Offline run with only the Config API manifest: compare the mail verbs too
  # only if they are in it (a manifest saved before 2026-12-15).
  source_label="$MANIFEST"
  load "$MANIFEST" "" "$WORK/manifest.json"
  endpoints "$WORK/manifest.json" "$source_label" > "$WORK/config.txt"
  if grep -q '^mail_' "$WORK/config.txt"; then
    mail_label="(in $MANIFEST)"
    : > "$WORK/mail.txt"
  else
    die "$MANIFEST has no mail_* verbs: pass the mail system's manifest too (--mail-manifest FILE)"
  fi
else
  source_label="${MANIFEST:-$URL}"
  mail_label="${MAIL_MANIFEST:-$MAIL_URL}"
  load "$MANIFEST" "$URL" "$WORK/manifest.json"
  load "$MAIL_MANIFEST" "$MAIL_URL" "$WORK/mail.json"
  endpoints "$WORK/manifest.json" "$source_label" > "$WORK/config.txt"
  endpoints "$WORK/mail.json" "$mail_label" > "$WORK/mail.txt"
fi
sort -u "$WORK/config.txt" "$WORK/mail.txt" > "$WORK/manifest.txt"

grep -E '^### [a-z0-9_]+$' "$REFERENCE" | sed 's/^### //' | sort -u > "$WORK/reference.txt"

if [[ -f "$ALLOWLIST" ]]; then
  sed 's/#.*//' "$ALLOWLIST" | tr -s ' \t' '\n' | grep -E '^[a-z0-9_]+$' | sort -u > "$WORK/allow.txt" || true
else
  : > "$WORK/allow.txt"
fi

missing="$(comm -23 "$WORK/manifest.txt" "$WORK/reference.txt")"
extra="$(comm -13 "$WORK/manifest.txt" "$WORK/reference.txt" | comm -23 - "$WORK/allow.txt")"
stale_allow="$(comm -12 "$WORK/manifest.txt" "$WORK/allow.txt")"

version="$(jq -r '.version // "unknown"' "$WORK/manifest.json")"
echo "manifest: $source_label (version $version, $(wc -l < "$WORK/config.txt" | tr -d ' ') endpoints)"
if [[ -s "$WORK/mail.txt" ]]; then
  mail_version="$(jq -r '.version // "unknown"' "$WORK/mail.json")"
  echo "mail manifest: $mail_label (version $mail_version, $(wc -l < "$WORK/mail.txt" | tr -d ' ') endpoints)"
fi
echo "reference: api/reference.md ($(wc -l < "$WORK/reference.txt" | tr -d ' ') endpoint headings, $(wc -l < "$WORK/allow.txt" | tr -d ' ') allowlisted)"

drift=0
if [[ -n "$missing" ]]; then
  drift=1
  echo ""
  echo "Missing in reference (in the manifest, no '### <endpoint>' entry in api/reference.md):"
  printf '%s\n' "$missing" | sed 's/^/  /'
fi
if [[ -n "$extra" ]]; then
  drift=1
  echo ""
  echo "Extra in reference (documented, not in the manifest, not in api/drift-allowlist.txt):"
  printf '%s\n' "$extra" | sed 's/^/  /'
fi
if [[ -n "$stale_allow" ]]; then
  echo ""
  echo "Note: allowlisted but now in the manifest (remove from api/drift-allowlist.txt):"
  printf '%s\n' "$stale_allow" | sed 's/^/  /'
fi

if [[ $drift -eq 0 ]]; then
  echo "no drift"
else
  echo ""
  echo "drift found: update api/reference.md (and the skills that use these endpoints)"
fi
exit "$drift"
