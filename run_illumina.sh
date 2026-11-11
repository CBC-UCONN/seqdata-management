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
Usage: $prog [-b bcl_dir] [-f fastqs_dir] [-p project_dirs] [-l lanes] [-s samplesheet] work_dir outdir

Arguments:
  work_dir        Nextflow work directory
  outdir          output directory

Options:
  -b bcl_dir      BCL input directory
  -f fastqs_dir   FASTQ input directory (lane<N> subdirectories)
  -p project_dirs directory of project subdirectories with per-lane FASTQs
  -l lanes        lanes to process
  -s samplesheet  sample sheet path
  -i proj_info    project metadata CSV path
  -h              show this help
EOF
}

BCL_DIR=
FASTQS_DIR=
PROJECT_DIRS=
LANES=
SAMPLESHEET=
PROJ_INFO=

while getopts ':hb:f:p:l:s:i:' opt; do
    case $opt in
        h) usage; exit 0 ;;
        b) BCL_DIR=$OPTARG ;;
        f) FASTQS_DIR=$OPTARG ;;
        p) PROJECT_DIRS=$OPTARG ;;
        l) LANES=$OPTARG ;;
        s) SAMPLESHEET=$OPTARG ;;
        i) PROJ_INFO=$OPTARG ;;
        :) printf '%s: option -%s requires an argument\n' "$prog" "$OPTARG" >&2
           usage; exit 2 ;;
        \?) printf '%s: unknown option -%s\n' "$prog" "$OPTARG" >&2
            usage; exit 2 ;;
    esac
done
shift $((OPTIND - 1))

if [ "$#" -ne 2 ]; then
    printf '%s: expected exactly 2 arguments (work_dir outdir), got %d\n' "$prog" "$#" >&2
    usage; exit 2
fi

WORKDIR=$1
OUTDIR=$2

# Build optional Nextflow args in the positional parameters
set --
if [ -n "$BCL_DIR" ];     then set -- "$@" --bcl_dir "$BCL_DIR"; fi
if [ -n "$FASTQS_DIR" ];  then set -- "$@" --fastqs_dir "$FASTQS_DIR"; fi
if [ -n "$PROJECT_DIRS" ]; then set -- "$@" --project_dirs "$PROJECT_DIRS"; fi
if [ -n "$LANES" ];       then set -- "$@" --lanes "$LANES"; fi
if [ -n "$SAMPLESHEET" ]; then set -- "$@" --samplesheet "$SAMPLESHEET"; fi
if [ -n "$PROJ_INFO" ];   then set -- "$@" --proj_info "$PROJ_INFO"; fi

mkdir -p "$OUTDIR" "$WORKDIR" || exit 1

module load nextflow/25.10.2-ga3f5am || exit 1
module load apptainer/1.4.4-gcc-11.4.0-znzbvwm || exit 1

nextflow run illumina.nf \
    -resume \
    -c mantis.config \
    -work-dir "$WORKDIR" \
    -output-dir "$OUTDIR" \
    "$@"