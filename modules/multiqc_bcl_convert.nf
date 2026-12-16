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
