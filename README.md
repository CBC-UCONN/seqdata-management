# seqdata-management
Pipeline for managing ISG Sequencing Core data


## Usage
Run the wrapper from the repository directory. It submits a Nextflow job to Slurm. The two required positional arguments are the Nextflow work directory (for cached intermediate files) and the output directory.

```bash
sbatch ./run_illumina.sh [options] <work_dir> <outdir>
```

Choose exactly one input mode:

- `-b <bcl_dir>`: process an Illumina BCL run directory. Lanes are inferred by default; use `-l 1,2,3,4` to select lanes explicitly. Add `-s <samplesheet.csv>` to provide a sample sheet.
- `-f <fastqs_dir>`: reuse BCL Convert output with one `lane<N>` directory per lane, such as `lane1/` and `lane2/`. Lanes are inferred unless specified with `-l`.
- `-p <project_dirs>`: process one directory containing a subdirectory per project, with per-lane FASTQ files directly inside each project directory. Lane selection is not used in this mode.

Can also include a project info csv file for merging on previous data
- `-i <path>`: 

Examples:

```bash
# Demultiplex a BCL run using lanes inferred from the run directory
sbatch ./run_illumina.sh \
  -b /seqdata/runs/Run123 \
  -s /seqdata/runs/Run123/SampleSheet.csv \
  /projects/cgidata/work/Run123 \
  /projects/cgidata/out/Run123

# Reuse existing BCL Convert output for lanes 1 and 2
sbatch ./run_illumina.sh \
  -f /seqdata/demux/Run123 \
  -l 1,2 \
  /projects/cgidata/work/Run123 \
  /projects/cgidata/out/Run123

# Process project directories containing per-lane FASTQs
sbatch ./run_illumina.sh \
  -p /seqdata/project_fastqs \
  /projects/cgidata/work/Run123 \
  /projects/cgidata/out/Run123
```

The output directory receives project-level FASTQ files and MultiQC reports. Nextflow's `-resume` option is enabled by the wrapper, so re-running with the same work directory can reuse completed tasks. Run `./run_illumina.sh -h` to print the wrapper's options.

## TODO
- Check undetermined reads for known barcodes, or some way to try and catch barcode mistakes using undetermined reads.
- Also check for over represented barcodes in undetermined reads. 
- Create function for file grouping and create test for it.
- Move instead of copy to outdir
- Set permissions on outir
- Validation test for header mismatch currently failing
- Implement bbmap sendsketch
- Sourmash?
- Kraken
- FastQ Screen


## Ideas
- Customize the thresholds for pass/fail depending on the library type with fastqc. This is apparently possible. Need to create a limits.txt and pass --limits. Same can be done for falco.
  - In the near term. Send disclaimer.
- Have option to use species to check for contamination in scenarios where it isn't too difficult to do.
- Have option to check for evidence of sample mixups.
- Have option to map to reference genome and report mapping rates.
- Create globus collection and share the ID with the data delivery email.