process FASTQC {
  tag "${project}/${sample}_${read}"

  input:
  tuple val(project), val(sample), val(read), path(fastqs)

  output:
  tuple val(project), val(sample), val(read), path("*_fastqc.zip")

  script:
  """
  fastqc --threads ${task.cpus} ${fastqs}
  """
}
