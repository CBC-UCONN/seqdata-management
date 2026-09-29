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
Usage: $prog [-b bcl_dir] [-f fastqs_dir] [-l lanes] [-s samplesheet] work_dir outdir

Arguments:
  work_dir        Nextflow work directory
  outdir          output directory

Options:
  -b bcl_dir      BCL input directory
  -f fastqs_dir   FASTQ input directory
  -l lanes        lanes to process
  -s samplesheet  sample sheet path
  -h              show this help
EOF
}

BCL_DIR=
FASTQS_DIR=
LANES=
SAMPLESHEET=

while getopts ':hb:f:l:s:' opt; do
    case $opt in
        h) usage; exit 0 ;;
        b) BCL_DIR=$OPTARG ;;
        f) FASTQS_DIR=$OPTARG ;;
        l) LANES=$OPTARG ;;
        s) SAMPLESHEET=$OPTARG ;;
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
if [ -n "$LANES" ];       then set -- "$@" --lanes "$LANES"; fi
if [ -n "$SAMPLESHEET" ]; then set -- "$@" --samplesheet "$SAMPLESHEET  "; fi

mkdir -p "$OUTDIR" "$WORKDIR" || exit 1

module load nextflow/25.10.2-ga3f5am || exit 1

nextflow run illumina2.nf \
    -resume \
    -c mantis.config \
    -work-dir "$WORKDIR" \
    --outdir "$OUTDIR" \
    "$@"