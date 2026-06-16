#!/usr/bin/env bash
#SBATCH --job-name=seqdata
#SBATCH --cpus-per-task 1 
#SBATCH --mem=4G
#SBATCH --time=1-00:00:00
#SBATCH --partition=general
#SBATCH --qos=general
#SBATCH --output %x-%j.out

in=$1
out=$2
script=$3


module load nextflow/25.10.2-ga3f5am

nextflow run \
  -c $script/mantis.config \
  -w /core/cbc/core_projects/seqdata-work-dir \
  -resume \
  $script/process-data.nf \
    --input-dirs $in \
    --output-dir $out 
