include { ILLUMINA_WORKFLOW } from './workflows/illumina.nf'

params.workflow = 'illumina'

workflow {
  main:
    if (params.workflow != 'illumina') {
      error "Unknown workflow: ${params.workflow}. Valid values: illumina"
    }
    ILLUMINA_WORKFLOW()

  publish:
    concatenated_fastqs = ILLUMINA_WORKFLOW.out.concatenated_fastqs
    multiqc_report_lane = ILLUMINA_WORKFLOW.out.multiqc_report_lane
    multiqc_report_final = ILLUMINA_WORKFLOW.out.multiqc_report_final
    project_metadata = ILLUMINA_WORKFLOW.out.project_metadata
}

output {
  concatenated_fastqs {
    mode 'copy'
    path { directory, _sample, _reads, _fqs -> "${directory}/fastq" }
  }

  multiqc_report_lane {
    mode 'copy'
    path { directory, report ->
      report >> "${directory}/lane_multiqc_report.html"
    }
  }

  multiqc_report_final {
    mode 'copy'
    path { directory, _report -> "${directory}" }
  }

  project_metadata {
    mode 'copy'
    path { directory, _metadata -> "${directory}" }
  }
}