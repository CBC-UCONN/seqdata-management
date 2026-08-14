#!/usr/bin/env nextflow


// Parse a FASTQ file into (project_id, sample, read, fastq)
def parseFastq = { f, id, pat ->
  def m = (f.name =~ pat)
  if (!m) error "Cannot parse FASTQ filename: ${f.name}"
  tuple(id, m[0][1], m[0][2], f)
}


process validate_samplesheet {
  tag "${bcl_dir} - ${proj_info}"

  input:
  path(bcl_dir)
  path(proj_info)

  // output:
  // TODO: What to put here?

  script:
  // TODO: More robust way to pass python script path?
  """
  python3 ${projectDir}/src/validate_samplesheet/validate_samplesheet.py \
    --sample-sheet ${bcl_dir}/SampleSheet.csv \
    --proj-info ${proj_info}
  """
}


// BCL Convert
process bcl_convert {
  input:
  path(bcl_dir)

  output:
  path("fastqs")

  script:
  """
  bcl-convert \
    --bcl-input-directory ${bcl_dir} \
    --bcl-sampleproject-subdirectories true \
    --output-directory fastqs \
    --bcl-num-conversion-threads ${task.cpus}
  """
}


// FastQC
process fastqc {
  tag "${project_id} - ${sample} - ${fastq.name}"
  
  input:
  tuple val(project_id), val(sample), path(fastq)

  output:
  tuple val(project_id), path("*_fastqc.zip")

  script:
  """
  fastqc --threads ${task.cpus} ${fastq}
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
  if (fastqs.size() == 1)
    """
    ln -s ${fastqs[0]} ${sample}_${read}.fastq.gz
    """
  else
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
      ${task.ext.jar} \
      -i ${fastqs[0]} \
      > ${sample}_validation_report.txt 2>&1 || EXIT_CODE=\$?
    EXIT_CODE=\${EXIT_CODE:-0}
    FASTQ_NAMES="${fastqs[0]}"
    """
  else if (fastqs.size() == 2)
    """
    java -jar \
      ${task.ext.jar} \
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


workflow ILLUMINA_WORKFLOW {

  proj_info_file = file(params.proj_info)

  //TODO: Copy QC when using merge directories

  // Parse project info CSV into a channel of project IDs
  projects_ch = Channel
    .fromPath(proj_info_file)
    .splitCsv(header: true)
    .map { row ->
        tuple(row.Sample_Project, row.PI, row.Emails, row.Merge_Paths, row.Index_Set)
    }

  // If using BCL input
  if (!params.fastq_dir) {
    if (!params.bcl_dir)     error "Missing argument --bcl_dir"
    bcl_dir_file = file(params.bcl_dir)

    // Validate samplesheet
    validate_samplesheet(bcl_dir_file, proj_info_file)

    // Run BCL Convert
    bcl_out = bcl_convert(bcl_dir_file)

  }


  // Get fastq paths from either the fastq_dir or the bcl_out directory 
  def bcl_out_pattern = ~/^(.+)_S\d+_L\d+_([RI]\d+)_\d+\.fastq\.gz$/

  if (params.fastq_dir) { 
    // Fastq input
    reads_ch = Channel.fromPath("${params.fastq_dir}/**/*.fastq.gz").map { f -> parseFastq(f, f.parent.name, bcl_out_pattern) }
  } else if (params.bcl_dir) { 
    // BCL input
    reads_ch = bcl_out.flatMap { fastqs_dir -> file("${fastqs_dir}/**/*.fastq.gz").collect { f -> parseFastq(f, f.parent.name, bcl_out_pattern) } }
  } else {
    error "Must provide either: --fastq_dir or --bcl_dir"
  }

  // Run FastQC on each FASTQ file
  fastqc_ch = reads_ch
    .map { project_id, sample, read, f -> tuple(project_id, sample, f) }
    .view()
    // | fastqc

  // // Group FastQC results by project and run MultiQC per project
  // multiqc_reports = fastqc_ch
  //   .groupTuple()
  //   .map { project_id, qc_files -> tuple(project_id, qc_files.flatten()) }
  //   | multiqc

  // // Get fastq paths from merge directories if any
  // def merge_pattern = ~/^(.+)_([RI]\d+)\.fastq\.gz$/

  // merge_reads_ch = projects_ch
  //   .flatMap { project_id, pi, emails, merge_paths, index_set ->
  //     merge_paths.split(":").collect { dir ->
  //       tuple(project_id, dir.trim())
  //     }
  //   }
  //   .flatMap { project_id, dir ->
  //     file("${dir}/reads/*.fastq.gz").collect { fq ->
  //       tuple(project_id, fq)
  //     }
  //   }
  //   .map { project_id, f -> parseFastq(f, project_id, merge_pattern) }

  // // Concatenate new reads with any reads from merge directories
  // all_reads_ch = reads_ch.concat(merge_reads_ch)

  // // Group by project, sample, and read — then concatenate
  // concatenated = all_reads_ch
  //   .groupTuple(by: [0, 1, 2])
  //   .map { project_id, sample, read, files -> tuple(project_id, sample, read, files.sort { it.name }) }
  //   | concatenate

  // // Group concatenated reads by (project_id, sample) and validate
  // concatenated
  //   .groupTuple(by: [0, 1])
  //   .map { project_id, sample, files -> tuple(project_id, sample, files.sort { it.name }) }
  //   | validate

  // // Summarize validation results per project
  // validate.out
  //   .groupTuple()
  //   .map { project_id, samples, exit_codes, fastq_names ->
  //     def items = [samples, exit_codes, fastq_names]
  //       .transpose()
  //       .sort { a, b -> a[0] <=> b[0] }
  //     tuple(project_id, items)
  //   }
  //   | validation_summary

  // emit:
  // concatenated_fastqs = concatenated
  // multiqc_report = multiqc_reports
}

