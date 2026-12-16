process BCL_CONVERT {
  tag "lane${lane}"
  
  input:
  val(lane)
  path(bcl_dir)
  path(samplesheet)

  output:
  path("lane${lane}")

  script:
  // Use samplesheet path if provided, otherwise do nothing and rely on default behavior
  def samplesheet_arg = samplesheet ? "--sample-sheet ${samplesheet}" : ""
  """
  bcl-convert \\
    --bcl-input-directory ${bcl_dir} \\
    --output-directory lane${lane} \\
    --bcl-only-lane ${lane} \\
    --bcl-sampleproject-subdirectories true \\
    --num-unknown-barcodes-reported all \\
    ${samplesheet_arg} \\
    ${params.extra_bclconvert_args}
  """
}

process MULTIQC_BCL_CONVERT {

  input:
  path(lane_dirs, arity: '1..*')

  output:
  path("bcl-convert_multiqc_report.html")

  script:
  """
  multiqc --filename bcl-convert_multiqc_report.html .
  """
}

process CONCATENATE {
  tag "${project}/${sample}_${read}"

  input:
  tuple val(project), val(sample), val(read), path(fastqs)

  output:
  tuple val(project), val(sample), val(read), path("${sample}_${read}.fastq.gz")

  script:
  """
  cat ${fastqs.sort { it.name }.join(' ')} > ${sample}_${read}.fastq.gz
  """
}

process RENAME_SINGLE {
  tag "${project}/${sample}_${read}"
  executor "local"

  input:
  tuple val(project), val(sample), val(read), path(fastq, stageAs: 'renamed/*')

  output:
  tuple val(project), val(sample), val(read), path("${sample}_${read}.fastq.gz")

  script:
  """
  ln -s ${fastq} ${sample}_${read}.fastq.gz
  """
}

// Rename an original Sequali report and its embedded FASTQ filename to ${sample}_${read}
process RENAME_SEQUALI {
  tag "${project}/${sample}_${read}"
  executor "local"

  input:
  tuple val(project), val(sample), val(read), path(sequali_json, stageAs: 'original/*')

  output:
  tuple val(project), val(sample), val(read), path("${sample}_${read}.fastq.gz.json")

  script:
  """
  python3 -c 'import json, sys; data = json.load(sys.stdin); data["meta"]["filename"] = sys.argv[1]; json.dump(data, sys.stdout)' \
    "${sample}_${read}.fastq.gz" < "${sequali_json}" > "${sample}_${read}.fastq.gz.json"
  """
}

process PARSE_PROJECT_INFO {
  executor 'local'
  cache false

  input:
  path project_info, stageAs: 'project_info.csv'
  path naming_script, stageAs: 'outdir-name.py'
  env 'OUTPUT_DIR'
  val venv_dir

  output:
  path 'project_mapping.csv'

  script:
  """
  ${venv_dir}/bin/python3 outdir-name.py project_info.csv "\$OUTPUT_DIR" --format csv > project_mapping.csv
  """
}

process PROJECT_METADATA {
  tag "${directory}"
  executor "local"

  input:
  tuple val(directory), val(encoded_metadata)

  output:
  tuple val(directory), path('project_metadata.yml')

  script:
  """
  printf '%s' '${encoded_metadata}' | base64 -d > project_metadata.yml
  """
}
