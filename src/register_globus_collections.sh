#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 2 ]]; then
    echo "Usage: $0 <globus-tools-bin> <project-directory>..." >&2
    exit 2
fi

tools_bin=$1
shift

for command_name in create-collection find-collections yaml-value; do
    if [[ ! -x "$tools_bin/$command_name" ]]; then
        echo "Missing Globus wrapper command: $tools_bin/$command_name" >&2
        exit 1
    fi
done

for project_directory in "$@"; do
    directory_name=${project_directory%/}
    directory_name=${directory_name##*/}
    metadata="$project_directory/project_metadata.yml"

    if [[ ! -f "$metadata" ]]; then
        echo "Missing project metadata: $metadata" >&2
        exit 1
    fi

    project_name=$("$tools_bin/yaml-value" project_name "$metadata")
    if [[ -z "$project_name" ]]; then
        echo "Project metadata has no project_name: $metadata" >&2
        exit 1
    fi

    existing_ids=$("$tools_bin/find-collections" "$directory_name")
    mapfile -t collection_ids < <(printf '%s\n' "$existing_ids" | sed '/^[[:space:]]*$/d')
    case ${#collection_ids[@]} in
        0)
            collection_id=$("$tools_bin/create-collection" "$directory_name" "$project_name")
            ;;
        1)
            collection_id=${collection_ids[0]}
            ;;
        *)
            echo "Multiple Globus collections found for $directory_name; refusing to choose one" >&2
            exit 1
            ;;
    esac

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
done