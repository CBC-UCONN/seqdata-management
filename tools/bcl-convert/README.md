# Build instructions
1. Download `.rpm` file from Illumina. Requires account and instrument ID.

2. Update bcl-convert `.rpm` file name with correct version number in the `bcl-conver.def` file.

3. Then run:

```bash
apptainer build bcl-convert.sif bcl-convert.def
```

# Running
```bash 
apptainer exec bcl-convert.sif bcl-convert <args>
```