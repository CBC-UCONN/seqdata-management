#!/usr/bin/env bash
#SBATCH --job-name=seqdata
#SBATCH --cpus-per-task=1 
#SBATCH --mem=4G
#SBATCH --time=1-00:00:00
#SBATCH --partition=general
#SBATCH --qos=general
#SBATCH --output %x-%j.out

WORKFLOW=$1
PROJ_INFO=$2
BCL_DIR=$3
WORK_DIR=$4
OUTDIR=$5

PROJ_INFO=$(realpath "$PROJ_INFO")
BCL_DIR=$(realpath "$BCL_DIR")
OUTDIR=$(realpath -m "$OUTDIR")
WORK_DIR=$(realpath -m "$WORK_DIR")

mkdir -p "$OUTDIR" "$WORK_DIR"

module load nextflow/25.10.2-ga3f5am

nextflow run main.nf \
  -resume \
  -work-dir $WORK_DIR \
  -c mantis.config \
  --workflow $WORKFLOW \
  --bcl_dir $BCL_DIR \
  --outdir $OUTDIR \
  --proj_info $PROJ_INFO