#!/usr/bin/env bash
#SBATCH --job-name=seqdata
#SBATCH --cpus-per-task=1 
#SBATCH --mem=4G
#SBATCH --time=1-00:00:00
#SBATCH --partition=general
#SBATCH --qos=general
#SBATCH --output %x-%j.out

BCL_DIR=$1
WORK_DIR=$2
OUTDIR=$3
SAMPLESHEET=$4
shift 4

ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --lanes)
      ARGS+=(--lanes "$2")
      shift 2
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

mkdir -p "$OUTDIR" "$WORK_DIR"

module load nextflow/25.10.2-ga3f5am

nextflow run illumina2.nf \
  -resume \
  -work-dir $WORK_DIR \
  -c mantis.config \
  --bcl_dir $BCL_DIR \
  --outdir $OUTDIR \
  "${ARGS[@]}" \
  --samplesheet $SAMPLESHEET