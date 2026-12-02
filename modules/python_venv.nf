process PYTHON_VENV {
  executor 'local'
  cache false

  input:
  val venv_dir
  path requirements, stageAs: 'requirements.txt'

  output:
  val venv_dir

  script:
  """
  if [ ! -x "${venv_dir}/bin/python3" ]; then
    python3 -m venv "${venv_dir}"
    if [ -s requirements.txt ]; then
      "${venv_dir}/bin/pip" install -r requirements.txt
    fi
  fi
  """
}
