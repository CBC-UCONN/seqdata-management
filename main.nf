include { ILLUMINA_WORKFLOW } from './workflows/illumina.nf'

workflow {
  if (!params.outdir)    error "Missing argument: --outdir"
  if (!params.proj_info) error "Missing argument: --proj_info"

  main:
    switch( params.workflow ) {
      case "illumina":
        ILLUMINA_WORKFLOW()
      break

      // case "ont":
      //   ONT_WORKFLOW()
      // break

      default:
        error """
        Unknown workflow: ${params.workflow}

        Valid values:
          illumina
          ont
        """
    }

  publish:
    concatenated_fastqs = ILLUMINA_WORKFLOW.out.concatenated_fastqs
    multiqc_report = ILLUMINA_WORKFLOW.out.multiqc_report
}

output {
  concatenated_fastqs {
    path { project_id, sample, fastq -> "${params.outdir}/${project_id}/reads" }
  }
  multiqc_report {
    path { project_id, report, report_data -> "${params.outdir}/${project_id}/qc" }
  }
}