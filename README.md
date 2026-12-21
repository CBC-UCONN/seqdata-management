# seqdata-management
Pipeline for managing ISG Sequencing Core data

## Illumina project metadata

The Illumina workflow requires `--proj_info` (or a positional CSV argument
after the options with `run_illumina.sh`), a CSV with the columns `Project Name`, `PI Name`,
`PI Email`, `Other Email`, `HPC Group Name`, and `Internal`, as shown in
[example_project_metadata.csv](example_project_metadata.csv).
Each `Project Name` must match the project directory name in the FASTQ input
for new reads. An optional `Preexisting Paths` column contains colon-separated directories
of existing FASTQs to merge for that project, including existing-only projects.
The `Internal` column is included as an `internal` string in each project's metadata YAML.
The former `Sample_Project,Preexisting_Paths` CSV must be updated to this
format, with paths moved to `Preexisting Paths` and contact columns added. Rename
the former `merge` column to `Preexisting Paths` when updating a metadata CSV.

Each project is published under a directory named `YYYY-MM-DD_NN_pi-last-name`
in the Nextflow output directory. The sequence starts at `01` each day and
grows beyond two digits if necessary. Its `project_metadata.yml` contains the five
contact fields and `internal`. Each run assigns new directories, including for previously processed
projects. Run only one workflow at a time against the same output
directory, since concurrent runs can assign the same sequence number.
Project information is parsed by a local Nextflow process on each run, including
resumed runs, so that directory assignments reflect the current output directory.

```bash
nextflow run main.nf --project_dirs /path/to/projects \
  --proj_info /path/to/project_contacts.csv -output-dir results

sbatch run_illumina.sh -p /path/to/projects /path/to/project_contacts.csv
```

## Completion markers

To signal successful completion, specify `--output_manifest_dir /path/to/processed`
when invoking Nextflow. The directory must already exist. The launcher writes
to `/seqdata/processing/processed`. After all outputs are published and
the workflow succeeds, the pipeline creates one marker per output project
directory, named `<project-directory>.processed`. Each marker contains the
absolute path to its output project directory, followed by a newline. Existing
markers cause completion signaling to fail; remove them before reprocessing
those projects. No markers are created for a failed workflow.


# TODO
- Move instead of copy to outdir
- Set permissions on outir
- Validation test for header mismatch currently failing
- Implement bbmap sendsketch
- Sourmash?
- Kraken
- Fastp QC
- FastQ Screen


# Ideas
- Customize the thresholds for pass/fail depending on the library type with fastqc. This is apparently possible. Need to create a limits.txt and pass --limits. Same can be done for falco.
  - In the near term. Send disclaimer.
- Have option to use species to check for contamination in scenarios where it isn't too difficult to do.
- Have option to check for evidence of sample mixups.
- Have option to map to reference genome and report mapping rates.
- Create globus collection and share the ID with the data delivery email.