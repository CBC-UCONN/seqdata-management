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
jax=$3
cgi=$4

module load nextflow/25.10.2-ga3f5am

nextflow run \
  -c mantis.config \
  -w /core/cbc/core_projects/seqdata-work-dir \
  -resume \
  process-data.nf \
    --input_directory $in \
    --output_directory $out \
    --jax_meta $jax \
    --cgi_meta $cgi
