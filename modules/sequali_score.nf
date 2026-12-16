// Read count * mean per-read quality from a Sequali JSON report
process SEQUALI_SCORE {
  tag "${keys[0]}"
  executor "local"

  input:
  tuple val(keys), path(json)

  output:
  tuple val(keys), stdout

  script:
  """
  python3 -c '
import json, sys
counts = json.load(open(sys.argv[1]))["per_sequence_quality_scores"]["average_quality_counts"]
reads = sum(counts)
mean = sum(i * c for i, c in enumerate(counts)) / reads if reads else 0
print(reads * mean)
' '${json}'
  """
}
