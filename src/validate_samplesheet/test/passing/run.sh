python3 ../../validate_samplesheet.py \
  --proj-info project_info.csv \
  --sample-sheet SampleSheet.csv

if [ $? -eq 0 ]; then
  echo "PASS: test passing"
else
  echo "FAIL: script exited with non-zero exit code"
  exit 1
fi