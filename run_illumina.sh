#!/usr/bin/env bash
#SBATCH --job-name=seqdata
#SBATCH --cpus-per-task=1 
#SBATCH --mem=4G
#SBATCH --time=1-00:00:00
#SBATCH --partition=general
#SBATCH --qos=general
#SBATCH --output %x-%j.out

prog=${0##*/}

usage() {
    cat >&2 <<EOF
Usage: $prog {-b bcl_dir | -f fastqs_dir | -p project_dirs} [-l lanes] [-s samplesheet] proj_info.csv

Options (exactly one input option is required):
  -b bcl_dir      BCL input directory
  -f fastqs_dir   FASTQ input directory (lane<N> subdirectories)
  -p project_dirs directory of project subdirectories with per-lane FASTQs
  -l lanes        lanes to process
  -s samplesheet  sample sheet path
  -h              show this help
EOF
}

BCL_DIR=
FASTQS_DIR=
PROJECT_DIRS=
LANES=
SAMPLESHEET=
PROJ_INFO=

while getopts ':hb:f:p:l:s:' opt; do
    case $opt in
        h) usage; exit 0 ;;
        b) BCL_DIR=$OPTARG ;;
        f) FASTQS_DIR=$OPTARG ;;
        p) PROJECT_DIRS=$OPTARG ;;
        l) LANES=$OPTARG ;;
        s) SAMPLESHEET=$OPTARG ;;
        :) printf '%s: option -%s requires an argument\n' "$prog" "$OPTARG" >&2
           usage; exit 2 ;;
        \?) printf '%s: unknown option -%s\n' "$prog" "$OPTARG" >&2
            usage; exit 2 ;;
    esac
done
shift $((OPTIND - 1))

if [ "$#" -ne 1 ] || [ -z "$1" ]; then
    printf '%s: exactly one project metadata CSV argument is required\n' "$prog" >&2
    usage; exit 2
fi
PROJ_INFO=$1

input_count=0
[ -n "$BCL_DIR" ] && input_count=$((input_count + 1))
[ -n "$FASTQS_DIR" ] && input_count=$((input_count + 1))
[ -n "$PROJECT_DIRS" ] && input_count=$((input_count + 1))

if [ "$input_count" -ne 1 ]; then
    printf '%s: exactly one of -b, -f, or -p is required\n' "$prog" >&2
    usage; exit 2
fi

# Build Nextflow arguments in the positional parameters
set --
if [ -n "$BCL_DIR" ];     then set -- "$@" --bcl_dir "$BCL_DIR"; fi
if [ -n "$FASTQS_DIR" ];  then set -- "$@" --fastqs_dir "$FASTQS_DIR"; fi
if [ -n "$PROJECT_DIRS" ]; then set -- "$@" --project_dirs "$PROJECT_DIRS"; fi
if [ -n "$LANES" ];       then set -- "$@" --lanes "$LANES"; fi
if [ -n "$SAMPLESHEET" ]; then set -- "$@" --samplesheet "$SAMPLESHEET"; fi
set -- "$@" --proj_info "$PROJ_INFO"

umask 0027
# mkdir -p "$WORKDIR" || exit 1

module load nextflow/25.10.2-ga3f5am || exit 1
module load apptainer/1.4.4-gcc-11.4.0-znzbvwm || exit 1

# nextflow run main.nf \
#     -resume \
#     -c mantis.config \
#     -work-dir /seqdata/processing/work \
#     -output-dir /seqdata/shared \
#     --output_manifest_dir /seqdata/processing/processed \
#     "$@"
nextflow run main.nf \
    -resume \
    -c mantis.config \
    -work-dir /seqdata/processing/work \
    -output-dir /seqdata/processing/processed \
    --output_manifest_dir /seqdata/processing/processed \
    "$@"