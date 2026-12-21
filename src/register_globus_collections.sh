#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "Usage: $0 <project-directory>" >&2
    exit 2
fi

project_directory=$1

directory_name=${project_directory%/}
directory_name=${directory_name##*/}
metadata="$project_directory/project_metadata.yml"

if [[ ! -f "$metadata" ]]; then
    echo "Missing project metadata: $metadata" >&2
    exit 1
fi

project_name=$(yaml-value project_name "$metadata")
if [[ -z "$project_name" ]]; then
    echo "Project metadata has no project_name: $metadata" >&2
    exit 1
fi

existing_ids=$(find-collections "$directory_name")
mapfile -t collection_ids < <(printf '%s\n' "$existing_ids" | sed '/^[[:space:]]*$/d')
if [[ ${#collection_ids[@]} -ne 0 ]]; then
    echo "Globus collection already exists for $directory_name" >&2
    exit 1
fi
collection_id=$(create-collection "$directory_name" "$project_name")

if [[ ! "$collection_id" =~ ^[[:xdigit:]-]{36}$ ]]; then
    echo "Invalid Globus collection ID returned for $directory_name: $collection_id" >&2
    exit 1
fi

temporary_metadata=$(mktemp "${metadata}.tmp.XXXXXX")
awk -v id="$collection_id" '
    /^globus_collection_id[[:space:]]*:/ {
        print "globus_collection_id: \"" id "\""
        found = 1
        next
    }
    { print }
    END {
        if (!found) print "globus_collection_id: \"" id "\""
    }
' "$metadata" > "$temporary_metadata"
chmod --reference="$metadata" "$temporary_metadata"
mv -- "$temporary_metadata" "$metadata"
printf 'Registered Globus collection %s for %s\n' "$collection_id" "$directory_name" >&2