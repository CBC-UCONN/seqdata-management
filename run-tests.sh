#!/usr/bin/env bash
#SBATCH --job-name=seqdata-tests
#SBATCH --cpus-per-task=1 
#SBATCH --mem=4G
#SBATCH --time=1-00:00:00
#SBATCH --qos=general
#SBATCH --output %x-%j.out

module load nextflow/25.10.2-ga3f5am
module load java

nf-test test
