include { ILLUMINA_WORKFLOW } from './workflows/illumina.nf'

params.workflow = 'illumina'
params.output_manifest_dir = null

workflow {
  main:
    def publishedDirectories = java.util.Collections.synchronizedSet(new java.util.TreeSet())
    def processedMarkerDirectory = null
    if (params.workflow != 'illumina') {
      error "Unknown workflow: ${params.workflow}. Valid values: illumina"
    }
    if (!params.help) {
      ['kraken2_db', 'globus_tools_bin'].each { name ->
        if (!params[name]) {
          error "Missing required parameter: ${name} (set params.${name} in mantis.config)"
        }
      }
      if (params.output_manifest_dir) {
        processedMarkerDirectory = file(params.output_manifest_dir).toAbsolutePath().normalize()
        if (!java.nio.file.Files.isDirectory(processedMarkerDirectory)) {
          error "Processed-marker directory does not exist: ${processedMarkerDirectory}"
        }
      }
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

      if (processedMarkerDirectory && workflow.success && !publishedDirectories.isEmpty()) {
        def markerPaths = publishedDirectories.collect { directory ->
          def projectDirectory = java.nio.file.Paths.get(directory)
          processedMarkerDirectory.resolve("${projectDirectory.fileName}.processed")
        }
        def existingMarkers = markerPaths.findAll { marker -> java.nio.file.Files.exists(marker) }
        if (!existingMarkers.isEmpty()) {
          throw new RuntimeException("Processed markers already exist: ${existingMarkers.join(', ')}")
        }

        def temporaryMarkers = []
        publishedDirectories.each { directory ->
          def temporary = java.nio.file.Files.createTempFile(processedMarkerDirectory, '.processed-', '.tmp')
          java.nio.file.Files.write(temporary, "${directory}\n".getBytes(java.nio.charset.StandardCharsets.UTF_8))
          temporaryMarkers << temporary
        }
        [temporaryMarkers, markerPaths].transpose().each { temporary, marker ->
          java.nio.file.Files.move(temporary, marker, java.nio.file.StandardCopyOption.ATOMIC_MOVE)
        }
        temporaryMarkers.each { temporary -> java.nio.file.Files.deleteIfExists(temporary) }
      }
    }

  publish:
    concatenated_fastqs = ILLUMINA_WORKFLOW.out.concatenated_fastqs
    multiqc_report_lane = ILLUMINA_WORKFLOW.out.multiqc_report_lane
    multiqc_report_final = ILLUMINA_WORKFLOW.out.multiqc_report_final
    project_metadata = manifest_metadata
    sequali_reports = ILLUMINA_WORKFLOW.out.sequali_reports
    pisad_reports = ILLUMINA_WORKFLOW.out.pisad_reports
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

  sequali_reports {
    mode 'copy'
    path { directory, _json -> "${directory}/qc" }
  }

  pisad_reports {
    mode 'copy'
    path { directory, _report -> "${directory}/qc" }
  }
}