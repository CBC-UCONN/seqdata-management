#!/usr/bin/env bash
#SBATCH --job-name=fastq_input_test
#SBATCH --cpus-per-task=1 
#SBATCH --mem=4G
#SBATCH --time=1-00:00:00
#SBATCH --partition=general
#SBATCH --qos=general
#SBATCH --output %x-%j.out

nextflow run ../../illumina.nf \
  -c ../../mantis.config \
  --fastq_dir data/bclconvert-output \
  --outdir output \
  --proj_info project_info.csv
