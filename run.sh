#!/usr/bin/env bash
#SBATCH --job-name=seqdata
#SBATCH --cpus-per-task 1 
#SBATCH --mem=4G
#SBATCH --time=1-00:00:00
#SBATCH --partition=general
#SBATCH --qos=general
#SBATCH --output %x-%j.out

samplesheet=$1
in=$2
out=$3

module load nextflow/25.10.2-ga3f5am

nextflow run \
  illumina.nf \
  -c mantis.config \
  -resume \
  --samplesheet $samplesheet \
  --indir $in \
  --outdir $out
