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
