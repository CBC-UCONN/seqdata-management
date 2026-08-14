expected="ValueError: Index collisions found:
  Lane 1, i7 index collision: Sample1 <-> Sample2
  Lane 1, i5 index collision: Sample1 <-> Sample2"

actual=$(python3 ../../validate_samplesheet.py \
  --proj-info project_info.csv \
  --sample-sheet SampleSheet.csv 2>&1)

if echo "$actual" | tail -3 | grep -qF "$expected"; then
  echo "PASS: script failed with expected error"
else
  echo "FAIL: unexpected output:"
  echo "$actual"
  exit 1
fi