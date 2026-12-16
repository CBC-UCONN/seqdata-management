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
