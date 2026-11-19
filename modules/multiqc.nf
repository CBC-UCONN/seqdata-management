process MULTIQC {

  input:
  tuple val(project), path(qc, arity: '1..*')

  output:
  tuple val(project), path("multiqc_report.html")

  script:
  """
  multiqc --filename multiqc_report.html .
  """
}
