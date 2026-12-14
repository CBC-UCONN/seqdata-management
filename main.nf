include { ILLUMINA_WORKFLOW } from './workflows/illumina.nf'

params.workflow = 'illumina'
params.output_manifest_dir = null

workflow {
  main:
    def publishedDirectories = java.util.Collections.synchronizedSet(new java.util.TreeSet())
    def manifest = null
    if (params.output_manifest_dir && !params.help) {
      def inputs = [params.bcl_dir, params.fastqs_dir, params.project_dirs].findAll { input -> input }
      if (inputs.size() != 1) {
        error 'Exactly one input directory is required to name the completion manifest'
      }
      def inputDirectory = file(inputs[0]).toAbsolutePath().normalize()
      if (!inputDirectory.fileName) {
        error "Input directory must have a basename: ${inputDirectory}"
      }
      def manifestDirectory = file(params.output_manifest_dir).toAbsolutePath().normalize()
      manifest = manifestDirectory.resolve("${inputDirectory.fileName}.done")
      if (java.nio.file.Files.exists(manifest)) {
        error "Output manifest already exists: ${manifest}"
      }
      if (!java.nio.file.Files.isDirectory(manifest.parent)) {
        error "Output manifest parent directory does not exist: ${manifest.parent}"
      }
    }
    if (params.workflow != 'illumina') {
      error "Unknown workflow: ${params.workflow}. Valid values: illumina"
    }
    ILLUMINA_WORKFLOW()

    manifest_metadata = ILLUMINA_WORKFLOW.out.project_metadata.map { directory, metadata ->
      publishedDirectories.add(file(workflow.outputDir).toAbsolutePath().normalize().resolve(directory).toString())
      tuple(directory, metadata)
    }

    workflow.onComplete = {
      if (workflow.success && !publishedDirectories.isEmpty()) {
        def registrationCommand = [
          'bash',
          "${projectDir}/src/register_globus_collections.sh",
          params.globus_tools_bin.toString()
        ] + publishedDirectories.toList()
        def registration = new ProcessBuilder(registrationCommand).inheritIO().start()
        if (registration.waitFor() != 0) {
          throw new RuntimeException('Globus collection registration failed; completion manifest was not written')
        }
      }

      if (manifest && workflow.success) {
        def temporary = java.nio.file.Files.createTempFile(manifest.parent, '.output-manifest-', '.tmp')
        java.nio.file.Files.write(temporary, publishedDirectories.collect { directory -> directory.toString() }, java.nio.charset.StandardCharsets.UTF_8)
        java.nio.file.Files.move(temporary, manifest, java.nio.file.StandardCopyOption.ATOMIC_MOVE)
      }
    }

  publish:
    concatenated_fastqs = ILLUMINA_WORKFLOW.out.concatenated_fastqs
    multiqc_report_lane = ILLUMINA_WORKFLOW.out.multiqc_report_lane
    multiqc_report_final = ILLUMINA_WORKFLOW.out.multiqc_report_final
    project_metadata = manifest_metadata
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