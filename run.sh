#!/usr/bin/env bash
#SBATCH --job-name=seqdata
#SBATCH --cpus-per-task=1 
#SBATCH --mem=4G
#SBATCH --time=1-00:00:00
#SBATCH --partition=general
#SBATCH --qos=general
#SBATCH --output %x-%j.out

PROJ_INFO=$1
SAMPLE_SHEET=$2
BCL_DIR=$3
OUTDIR=$4
WORK_DIR=$5

module load apptainer
module load nextflow/25.10.2-ga3f5am

nextflow run ../illumina.nf \
  -resume \
  -work-dir $WORK_DIR \
  -c ../mantis.config \
  --bcl_dir $BCL_DIR \
  --outdir $OUTDIR \
  --proj_info $PROJ_INFO \
  --samplesheet $(readlink -f $SAMPLE_SHEET) 