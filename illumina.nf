#!/usr/bin/env nextflow

// BCL Convert
process bcl_convert {
  input:
  tuple path(run_dir), path(samplesheet)

  output:
  path("fastqs")

  script:
  """
  bcl-convert \
    --bcl-input-directory ${run_dir} \
    --bcl-sampleproject-subdirectories true \
    --output-directory fastqs \
    --bcl-num-conversion-threads ${task.cpus} \
    --sample-sheet ${samplesheet}
  """
}


// FastQC
process fastqc {
  tag "${basename} - ${sample} - ${fastq.name}"

  input:
  tuple val(basename), val(sample), path(fastq)

  output:
  tuple val(basename), path("${basename}_${fastq.simpleName}_fastqc_output")

  script:
  """
  outdir="${basename}_${fastq.simpleName}_fastqc_output"
  mkdir -p \$outdir
  fastqc --outdir \$outdir ${fastq}
  """
}


// MultiQC
process multiqc {
  tag "${project_id}"

  input:
  tuple val(project_id), path(qc_files)

  output:
  tuple val(project_id), path("${project_id}_multiqc_report.html"), path("${project_id}_multiqc_report_data")

  script:
  """
  multiqc --filename ${project_id}_multiqc_report.html .
  """
}


// Concatenate
process concatenate {
  tag "${project_id} - ${sample}_${read}"

  input:
  tuple val(project_id), val(sample), val(read), path(fastqs)

  output:
  tuple val(project_id), val(sample), path("${sample}_${read}.fastq.gz")

  script:
  """
  cat ${fastqs.sort { it.name }.join(' ')} > ${sample}_${read}.fastq.gz
  """
}


// Validate Fastqs
process validate {
  tag "${project_id} - ${sample}"

  input:
  tuple val(project_id), val(sample), path(fastqs, arity: "1..*") // arity needed to prevent Nextflow from flattening the list of fastqs when only one is present

  output:
  tuple val(project_id), val(sample), env(EXIT_CODE), env(FASTQ_NAMES)

  script:
  if (fastqs.size() == 1)
    """
    java -jar \
      ${workflow.projectDir}/src/validatefastq-assembly-0.1.1.jar \
      -i ${fastqs[0]} \
      > ${sample}_validation_report.txt 2>&1 || EXIT_CODE=\$?
    EXIT_CODE=\${EXIT_CODE:-0}
    FASTQ_NAMES="${fastqs[0]}"
    """
  else if (fastqs.size() == 2)
    """
    java -jar \
      ${workflow.projectDir}/tools/validatefastq-assembly-0.1.1.jar \
      -i ${fastqs[0]} \
      -j ${fastqs[1]} \
      > ${sample}_validation_report.txt 2>&1 || EXIT_CODE=\$?
    EXIT_CODE=\${EXIT_CODE:-0}
    FASTQ_NAMES="${fastqs[0]}, ${fastqs[1]}"
    """
  else
    error "Sample ${sample} has ${fastqs.size()} reads — expected 1 or 2"
}


// Summarize validation results per project
process validation_summary {
  tag "${project_id}"
  executor "local"
  debug true

  input:
  tuple val(project_id), val(items)  // items: sorted list of [sample, exit_code, fastq_names] tuples

  script:
  def failures = items.findAll { sample, exit_code, fastq_names -> exit_code != '0' }
  if (failures.isEmpty())
    """
    echo '[${project_id}] All fastq files passed validation'
    """
  else
    """
    echo '[${project_id}] The following samples failed validation:'
    echo ''
    ${failures.collect { sample, exit_code, fastq_names ->
      "echo 'Sample: ${sample}'\n" +
      "echo 'Files:  ${fastq_names}'\n" +
      "echo ''"
    }.join('\n')}
    exit 1
    """
}


workflow {
  if (!params.indir)       error "Please provide --indir"
  if (!params.samplesheet) error "Please provide --samplesheet"
  if (!params.outdir)      error "Please provide --outdir"

  // Validate samplesheet columns
  def sheet = file(params.samplesheet)
  def required_cols = ['Lane', 'Sample_ID', 'index', 'index2', 'Sample_Project']
  def lines = sheet.readLines()
  def data_idx = lines.findIndexOf { it.startsWith('[Data]') }
  if (data_idx == -1) error "Samplesheet has no [Data] section"
  def header = lines[data_idx + 1].tokenize(',')*.trim()
  def missing = required_cols.findAll { !(it in header) }
  if (missing) error "Samplesheet is missing required columns: ${missing.join(', ')}"

  // Build a channel of unique Sample_Project values from the samplesheet
  def proj_id = header.indexOf('Sample_Project')
  projects_ch = Channel.of(
    lines[(data_idx + 2)..-1]
      .findAll { it.trim() }
      .collect { it.tokenize(',')[proj_id]?.trim() }
      .unique()
  ).flatten()

  // Build channel for BCL Convert input
  bcl_in = Channel.value(tuple(file(params.indir), sheet))

  // Run BCL Convert
  bcl_out = bcl_in | bcl_convert

  // Emit one tuple per FASTQ file: (project_id, sample, read, fastq)
  reads_ch = bcl_out
    .flatMap { fastqs_dir ->
      file("${fastqs_dir}/**/*.fastq.gz").collect { f ->
        def project_id = f.parent.name
        def m = (f.name =~ /^(.+)_S\d+_L\d+_([RI]\d+)_\d+\.fastq\.gz$/)
        if (!m) error "Cannot parse FASTQ filename: ${f.name}"
        tuple(project_id, m[0][1], m[0][2], f)
      }
    }

  // Run FastQC on each FASTQ file
  fastqc_ch = reads_ch
    .map { project_id, sample, read, f -> tuple(project_id, sample, f) }
    | fastqc

  // Group FastQC results by project and run MultiQC per project
  multiqc_reports = fastqc_ch
    .groupTuple()
    .map { project_id, qc_dirs -> tuple(project_id, qc_dirs.flatten()) }
    | multiqc

  // Group by project, sample, and read — then concatenate across lanes
  concatenated = reads_ch
    .groupTuple(by: [0, 1, 2])
    .map { project_id, sample, read, files -> tuple(project_id, sample, read, files.sort { it.name }) }
    | concatenate

  // Group concatenated reads by (project_id, sample) and validate
  concatenated
    .groupTuple(by: [0, 1])
    .map { project_id, sample, files -> tuple(project_id, sample, files.sort { it.name }) }
    | validate

  // Summarize validation results per project
  validate.out
    .groupTuple()
    .map { project_id, samples, exit_codes, fastq_names ->
      def items = [samples, exit_codes, fastq_names]
        .transpose()
        .sort { a, b -> a[0] <=> b[0] }
      tuple(project_id, items)
    }
    | validation_summary

  publish:
  concatenated_fastqs = concatenated
  multiqc_report = multiqc_reports

}

output {
  concatenated_fastqs {
    path { project_id, sample, fastq -> "${params.outdir}/${project_id}/reads" }
  }
  multiqc_report {
    path { project_id, report, report_data -> "${params.outdir}/${project_id}/qc" }
  }
}