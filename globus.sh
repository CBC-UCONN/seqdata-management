#!/usr/bin/env bash
#
# globus_share.sh - create a Globus guest collection for a path and set permissions.
#
# Usage:
#   globus_share.sh <path> <access_manager_email> [reader1@x.org,reader2@y.edu,...]
#
# <path> is a directory path as seen on the mapped collection (not a local path
# unless the two coincide). Globus guest collections must be rooted at a directory.
#
# Config file (default: ~/.globus_share.conf, override with GLOBUS_SHARE_CONF):
#   CLIENT_ID="..."              # application (confidential client) ID
#   CLIENT_SECRET="..."          # application secret
#   MAPPED_COLLECTION_ID="..."   # mapped collection the guest collection is created on
#   USER_CREDENTIAL_ID=""        # optional; needed if the storage gateway requires credentials
#
# Only the share link goes to stdout; progress and errors go to stderr.

set -euo pipefail

CONF="${GLOBUS_SHARE_CONF:-globus-secrets}"

log() { echo "[globus_share] $*" >&2; }
die() { echo "[globus_share] ERROR: $*" >&2; exit 1; }
trim() { local s="$1"; s="${s#"${s%%[![:space:]]*}"}"; echo "${s%"${s##*[![:space:]]}"}"; }

usage() {
  sed -n '3,9p' "$0" | sed 's/^# \{0,1\}//' >&2
  exit 1
}

# ---- args ------------------------------------------------------------------
[[ $# -ge 2 && $# -le 3 ]] || usage
SHARE_PATH="$1"
MANAGER_EMAIL="$(trim "$2")"
READERS_CSV="${3:-}"

[[ "$SHARE_PATH" == /* ]] || die "path must be absolute (start with /)"
[[ "$MANAGER_EMAIL" == *@* ]] || die "invalid access manager email: $MANAGER_EMAIL"

# ---- dependencies ----------------------------------------------------------
command -v globus >/dev/null || die "globus-cli not found (pip install globus-cli)"
command -v jq     >/dev/null || die "jq not found"

# ---- config ----------------------------------------------------------------
[[ -f "$CONF" ]] || die "config file not found: $CONF"
perms="$(stat -c '%a' "$CONF" 2>/dev/null || stat -f '%Lp' "$CONF")"
[[ "$perms" == "600" || "$perms" == "400" ]] || log "warning: $CONF has mode $perms; consider chmod 600"

# shellcheck disable=SC1090
source "$CONF"
: "${CLIENT_ID:?CLIENT_ID missing in $CONF}"
: "${CLIENT_SECRET:?CLIENT_SECRET missing in $CONF}"
: "${MAPPED_COLLECTION_ID:?MAPPED_COLLECTION_ID missing in $CONF}"
USER_CREDENTIAL_ID="${USER_CREDENTIAL_ID:-}"

# globus-cli picks these up and authenticates as the application
export GLOBUS_CLI_CLIENT_ID="$CLIENT_ID"
export GLOBUS_CLI_CLIENT_SECRET="$CLIENT_SECRET"

# ---- create guest collection ----------------------------------------------
DISPLAY_NAME="$(basename "$SHARE_PATH")-share-$(date +%Y%m%d-%H%M%S)"
log "Creating guest collection '$DISPLAY_NAME' for $SHARE_PATH"

create_args=(gcs collection create guest
  "$MAPPED_COLLECTION_ID" "$SHARE_PATH" "$DISPLAY_NAME" -F json)
[[ -n "$USER_CREDENTIAL_ID" ]] && create_args+=(--user-credential-id "$USER_CREDENTIAL_ID")

create_out="$(globus "${create_args[@]}")" || die "collection creation failed"
COLLECTION_ID="$(jq -r '.id // .data[0].id // empty' <<<"$create_out")"
[[ -n "$COLLECTION_ID" ]] || die "could not parse collection ID from: $create_out"
log "Collection ID: $COLLECTION_ID"

# ---- access manager role ---------------------------------------------------
log "Granting access_manager role to $MANAGER_EMAIL"
globus endpoint role create "$COLLECTION_ID" \
  --role access_manager \
  --identity "$MANAGER_EMAIL" >&2 \
  || die "failed to add access manager $MANAGER_EMAIL (collection $COLLECTION_ID was created)"

# ---- read permissions ------------------------------------------------------
if [[ -n "$READERS_CSV" ]]; then
  IFS=',' read -r -a READERS <<<"$READERS_CSV"
  for raw in "${READERS[@]}"; do
    email="$(trim "$raw")"
    [[ -z "$email" ]] && continue
    if [[ "$email" != *@* ]]; then
      log "skipping invalid email: $email"
      continue
    fi
    log "Granting read access to $email"
    globus endpoint permission create "$COLLECTION_ID:/" \
      --permissions r \
      --provision-identity "$email" >&2 \
      || log "WARNING: failed to grant read access to $email"
  done
fi

# ---- share link ------------------------------------------------------------
echo "https://app.globus.org/file-manager?origin_id=${COLLECTION_ID}&origin_path=%2F"
