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
