
expected="ValueError: Sample Sample1 has invalid I7_Index_ID UDP0001 for index set IDT_for_Illumina_UD_Set_B."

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