#!/usr/bin/env bash
#SBATCH --job-name=seqdata
#SBATCH --cpus-per-task 1 
#SBATCH --mem=4G
#SBATCH --time=1-00:00:00
#SBATCH --partition=general
#SBATCH --qos=general
#SBATCH --output %x-%j.out

samplesheet=$(readlink -f "$1")
in=$(readlink -f "$2")

basedir=$(basename "$in")

mkdir -p "$basedir"
cd "$basedir"

module load apptainer
module load nextflow/25.10.2-ga3f5am

nextflow run \
  ../illumina.nf \
  -c ../mantis.config \
  -work-dir /sandbox/kcobb/${basedir}/work \
  -resume \
  --samplesheet $samplesheet \
  --indir $in \
  --outdir /sandbox/kcobb/${basedir}/output \
