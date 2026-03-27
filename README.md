# seqdata-management
Pipeline for managing ISG sequence data using Starfish

# TODO
- Questions:
  - Does JAX ever deliver technical reads files with "I1" or "I2" infixes?

- Handle merging a little better. See note in code. Species currently overwritten.

Create additional checks
- Are expected headers present in sample sheets.
- Any unexpected headers in sample sheets. Necessary? Could just propagate them through and otherwise ignore. 
- Add error check ensuring same number of chunks for every read pair for each lane
- Add error check to make sure that the same number of reads are present for every lane for each sample.

# Ideas
- Customize the thresholds for pass/fail depending on the library type with fastqc. This is apparently possible. Need to create a limits.txt and pass --limits. Same can be done for falco.
  - In the near term. Send disclaimer.
- Have option to use species to check for contamination in scenarios where it isn't too difficult to do.
- Have option to check for evidence of sample mixups.
- Have option to map to reference genome and report mapping rates.
- Take data as single lane fastq from JAX and perform demultiplexing
- Create globus collection and share the ID with the data delivery email.