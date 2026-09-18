# seqdata-management
Pipeline for managing ISG Sequencing Core data


# TODO
- Check undetermined reads for known barcodes, or some way to try and catch barcode mistakes using undetermined reads.
- Also check for over represented barcodes in undetermined reads. 
- Create function for file grouping and create test for it.
- Move instead of copy to outdir
- Set permissions on outir
- Validation test for header mismatch currently failing
- Implement bbmap sendsketch
- Sourmash?
- Kraken
- FastQ Screen


# Ideas
- Customize the thresholds for pass/fail depending on the library type with fastqc. This is apparently possible. Need to create a limits.txt and pass --limits. Same can be done for falco.
  - In the near term. Send disclaimer.
- Have option to use species to check for contamination in scenarios where it isn't too difficult to do.
- Have option to check for evidence of sample mixups.
- Have option to map to reference genome and report mapping rates.
- Create globus collection and share the ID with the data delivery email.