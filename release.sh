#!/usr/bin/env bash
set -euo pipefail

DEST=/seqdata/shared
OWNER=svc_cgidata

if [[ $# -eq 0 ]]; then
    echo "Usage: $0 DIR [DIR...]" >&2
    exit 1
fi

for dir in "$@"; do
    dir=${dir%/}
    name=$(basename "$dir")

    if [[ ! -d "$dir" ]]; then
        echo "SKIP $dir: not a directory" >&2
        continue
    fi

    meta=$(find "$dir" -maxdepth 2 -name project_metadata.yml -print -quit)
    if [[ -z "$meta" ]]; then
        echo "SKIP $name: no project_metadata.yml" >&2
        continue
    fi

    group=$(sed -n 's/^hpc_group_name:[[:space:]]*"\(.*\)"[[:space:]]*$/\1/p' "$meta")
    if [[ -z "$group" ]]; then
        echo "SKIP $name: no hpc_group_name in $meta" >&2
        continue
    fi

    if ! getent group "$group" > /dev/null; then
        echo "SKIP $name: group '$group' does not exist" >&2
        continue
    fi

    if [[ -e "$DEST/$name" ]]; then
        echo "SKIP $name: $DEST/$name already exists" >&2
        continue
    fi

    # Ownership must be changed before permissions are removed
    chown -R "$OWNER:$group" "$dir"
    # Owner and group: read-only (X = traverse dirs); others: nothing
    chmod -R u=rX,g=rX,o= "$dir"
    mv "$dir" "$DEST/"
    echo "Released $name (group: $group)"
done
