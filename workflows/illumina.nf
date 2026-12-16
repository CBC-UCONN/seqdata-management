#!/usr/bin/env nextflow


/*
 * Per-lane BCL Convert workflow
 *
 * Runs bcl-convert independently for each lane, then groups FASTQs by
 * project + sample/read filename.
 *
 * Samples occurring on only one lane are passed through unchanged.
 * Samples occurring on multiple lanes are concatenated with `cat`.
 *
 * Example final structure:
 *
 * results/
 * ├── ProjectA/
 * │   ├── Sample1_S1_R1_001.fastq.gz
 * │   ├── Sample1_S1_R2_001.fastq.gz
 * │   └── Sample2_S2_R1_001.fastq.gz
 * └── ProjectB/
 *     └── Sample3_S3_R1_001.fastq.gz
 *
 * Usage:
 *
 *   nextflow run main.nf \
 *       --bcl_dir /path/to/run_directory \
 *       --samplesheet /path/to/SampleSheet.csv \
 *       --lanes 1,2,3,4 \
 *       --extra_bclconvert_args "--sample-name-column-enabled true"
 *
 * If --lanes is omitted, lane numbers are inferred from:
 *   <bcl_dir>/Data/Intensities/BaseCalls/L00N

 * If --samplesheet is omitted, bcl-convert is run without --sample-sheet
 * (relying on RunInfo.xml / its own defaults, or --bcl-only-lane demux).
 *
 * Instead of --bcl_dir, --fastqs_dir can be used to reuse BCL Convert
 * output that was already generated for one or more lanes, e.g.:
 *
 *   nextflow run main.nf \
 *       --fastqs_dir /path/to/previous_results \
 *       --lanes 1,2
 *
 * --fastqs_dir must contain one subdirectory per lane, named
 * "lane<N>" (matching the BCL_CONVERT process output directory naming),
 * e.g. fastqs_dir/lane1, fastqs_dir/lane2, ...
 */

// include { FASTQC; FASTQC as FASTQC_CONCAT } from './modules/fastqc.nf'
include { SEQUALI; SEQUALI as SEQUALI_FINAL } from '../modules/sequali.nf'
include { MULTIQC; MULTIQC as MULTIQC_FINAL } from '../modules/multiqc.nf'
include { PYTHON_VENV } from '../modules/python_venv.nf'
include { KRAKEN2; KRAKENTOOLS } from '../modules/kraken2.nf'
include { FQ_LINT } from '../modules/fq_lint.nf'

params.bcl_dir               = null
params.fastqs_dir            = null  // reuse pre-existing BCL Convert output instead of running bcl-convert
params.project_dirs          = null  // directory of <project>/*.fastq.gz containing all lanes, no lane<N> level
params.proj_info             = null  // CSV with project names, contacts and optional merge paths
params.samplesheet           = null
params.lanes                 = null  // "<int>[,int]", Infered from bcl_dir/fastqs_dir if null
params.extra_bclconvert_args = ""     // any extra bcl-convert flags, passed through verbatim
params.kraken2_db            = null  // Kraken2 database directory; set in mantis.config
params.help                  = false

def helpMessage() {
    log.info """
    Per-lane BCL Convert workflow
    ==============================
    Required (one of):
      --bcl_dir           Path to the Illumina BCL run directory
      --fastqs_dir        Path to a directory with pre-existing BCL Convert
                          output, containing "lane<N>" subdirectories
      --project_dirs      Path to a directory with one subdirectory per project,
                          each holding per-lane FASTQs (no lane<N> level)
    Also required:
      --proj_info         CSV with Project Name, PI Name, PI Email, Other Email,
                          and HPC Group Name columns; optional merge column
                          contains colon-separated existing FASTQ directories
    Optional:
      --samplesheet       Path to a SampleSheet.csv (default: none, --bcl_dir only)
      --lanes             Comma-separated lane numbers, e.g. "1,2,3,4",
                          or "all" to infer from bcl_dir/Data/Intensities/BaseCalls
                          or from fastqs_dir/lane<N> subdirectories
                          (default: "all")
      --extra_bclconvert_args
                          Extra arguments passed through to bcl-convert as-is
                          (--bcl_dir only)
      -output-dir         Output directory (default: 'results')
      --output_manifest_dir
              Existing directory for the completion manifest
    """.stripIndent()
}



// Infer lane numbers by looking for L00N directories under
// Data/Intensities/BaseCalls in the run directory.
def inferLanes(bclDirFile) {
    def baseCallsDir = new File(bclDirFile.toString(), "Data/Intensities/BaseCalls")
    if (!baseCallsDir.exists() || !baseCallsDir.isDirectory()) {
        exit 1, "Could not find Data/Intensities/BaseCalls under ${bclDirFile}. " +
                 "Please pass --lanes explicitly."
    }

    def laneDirs = baseCallsDir.listFiles({ File f ->
        f.isDirectory() && f.name ==~ /(?i)L0*\d+/
    } as FileFilter)

    if (!laneDirs || laneDirs.size() == 0) {
        exit 1, "No lane directories (L00N) found under ${baseCallsDir}. " +
                 "Please pass --lanes explicitly."
    }

    return laneDirs
        .collect { it -> (it.name =~ /(?i)L0*(\d+)/)[0][1].toInteger() }
        .sort()
}

/*
 * Infer lane numbers by looking for lane<N> directories directly under
 * an existing BCL Convert output directory.
 */
def inferLanesFromFastqsDir(fastqsDirFile) {
    def laneDirs = fastqsDirFile.toFile().listFiles({ File f ->
        f.isDirectory() && f.name ==~ /(?i)lane\d+/
    } as FileFilter)

    if (!laneDirs || laneDirs.size() == 0) {
        exit 1, "No lane directories (lane<N>) found under ${fastqsDirFile}. " +
                 "Please pass --lanes explicitly."
    }

    return laneDirs
        .collect { it -> (it.name =~ /(?i)lane(\d+)/)[0][1].toInteger() }
        .sort()
}

// Parse a BCL Convert FASTQ filename into (project, sample, read, fastq_path)
def parseFastq(f, pattern) {
  def m = (f.name =~ pattern)
  if (!m) error "Cannot parse FASTQ filename: ${f.name}"
  tuple(m[0][1], m[0][2], f)
}

process BCL_CONVERT {
  tag "lane${lane}"
  
  input:
  val(lane)
  path(bcl_dir)
  path(samplesheet)

  output:
  path("lane${lane}")

  script:
  // Use samplesheet path if provided, otherwise do nothing and rely on default behavior
  def samplesheet_arg = samplesheet ? "--sample-sheet ${samplesheet}" : ""
  """
  bcl-convert \\
    --bcl-input-directory ${bcl_dir} \\
    --output-directory lane${lane} \\
    --bcl-only-lane ${lane} \\
    --bcl-sampleproject-subdirectories true \\
    --num-unknown-barcodes-reported all \\
    ${samplesheet_arg} \\
    ${params.extra_bclconvert_args}
  """
}

process MULTIQC_BCL_CONVERT {

  input:
  path(lane_dirs, arity: '1..*')

  output:
  path("bcl-convert_multiqc_report.html")

  script:
  """
  multiqc --filename bcl-convert_multiqc_report.html .
  """
}

process CONCATENATE {
  tag "${project}/${sample}_${read}"

  input:
  tuple val(project), val(sample), val(read), path(fastqs)

  output:
  tuple val(project), val(sample), val(read), path("${sample}_${read}.fastq.gz")

  script:
  """
  cat ${fastqs.sort { it.name }.join(' ')} > ${sample}_${read}.fastq.gz
  """
}

process RENAME_SINGLE {
  tag "${project}/${sample}_${read}"
  executor "local"

  input:
  tuple val(project), val(sample), val(read), path(fastq, stageAs: 'renamed/*')

  output:
  tuple val(project), val(sample), val(read), path("${sample}_${read}.fastq.gz")

  script:
  """
  ln -s ${fastq} ${sample}_${read}.fastq.gz
  """
}

// Rename an original Sequali report and its embedded FASTQ filename to ${sample}_${read}
process RENAME_SEQUALI {
  tag "${project}/${sample}_${read}"
  executor "local"

  input:
  tuple val(project), val(sample), val(read), path(sequali_json, stageAs: 'original/*')

  output:
  tuple val(project), val(sample), val(read), path("${sample}_${read}.fastq.gz.json")

  script:
  """
  python3 -c 'import json, sys; data = json.load(sys.stdin); data["meta"]["filename"] = sys.argv[1]; json.dump(data, sys.stdout)' \
    "${sample}_${read}.fastq.gz" < "${sequali_json}" > "${sample}_${read}.fastq.gz.json"
  """
}

process PARSE_PROJECT_INFO {
  executor 'local'
  cache false

  input:
  path project_info, stageAs: 'project_info.csv'
  path naming_script, stageAs: 'outdir-name.py'
  env 'OUTPUT_DIR'
  val venv_dir

  output:
  path 'project_mapping.csv'

  script:
  """
  ${venv_dir}/bin/python3 outdir-name.py project_info.csv "\$OUTPUT_DIR" --format csv > project_mapping.csv
  """
}

process PROJECT_METADATA {
  tag "${directory}"
  executor "local"

  input:
  tuple val(directory), val(encoded_metadata)

  output:
  tuple val(directory), path('project_metadata.yml')

  script:
  """
  printf '%s' '${encoded_metadata}' | base64 -d > project_metadata.yml
  """
}

workflow ILLUMINA_WORKFLOW {

  main:

  if (params.help) {
      helpMessage()
      exit 0
  }
  
  if (!params.bcl_dir && !params.fastqs_dir && !params.project_dirs) {
      log.error "Missing required parameter: --bcl_dir, --fastqs_dir, or --project_dirs"
      helpMessage()
      exit 1
  }
  
  if ([params.bcl_dir, params.fastqs_dir, params.project_dirs].count { it -> it } > 1) {
      log.error "--bcl_dir, --fastqs_dir and --project_dirs are mutually exclusive"
      helpMessage()
      exit 1
  }

  if (!params.proj_info) {
    error "Missing required parameter: --proj_info"
  }

  PYTHON_VENV(
    "${projectDir}/.venv".toString(),
    file("${projectDir}/requirements.txt", checkIfExists: true)
  )

  PARSE_PROJECT_INFO(
    file(params.proj_info, checkIfExists: true),
    file("${projectDir}/src/outdir-name.py", checkIfExists: true),
    workflow.outputDir.toString(),
    PYTHON_VENV.out
  )
  project_rows_ch = PARSE_PROJECT_INFO.out.splitCsv(header: true)
  project_mapping_ch = project_rows_ch
    .map { row -> tuple(row.project, row.directory, row.metadata) }
    .collect(flat: false)
    .map { rows -> rows.collectEntries { row -> [(row[0]): [directory: row[1], metadata: row[2]]] } }
  
  def lanes_list = []
  if (params.project_dirs) {
    // Lanes are not used; FASTQ filenames carry the lane
  } else if (!params.lanes) {
      lanes_list = params.bcl_dir 
        ? inferLanes(file(params.bcl_dir, checkIfExists: true)) 
        : inferLanesFromFastqsDir(file(params.fastqs_dir, checkIfExists: true))
      log.info "--lanes not set to a specific list; inferred lanes: ${lanes_list.join(', ')}"
  } else {
    lanes_list = params.lanes.toString().tokenize(',').collect { it -> it.trim().toInteger() }
  }

  log.info "BCL directory        : ${params.bcl_dir ?: '(none)'}"
  log.info "Fastqs directory     : ${params.fastqs_dir ?: '(none)'}"
  log.info "Project metadata     : ${params.proj_info}"
  log.info "Sample sheet         : ${params.samplesheet ?: '(none)'}"
  log.info "Project directories  : ${params.project_dirs ?: '(none)'}"
  log.info "Lanes to run         : ${lanes_list ? lanes_list.join(', ') : '(n/a)'}"

  projects_ch = project_rows_ch.map { row -> tuple(row.project, row.merge) }

  // Type of sequence data input
  if (params.project_dirs) {
    // Single directory of project directories; all lanes already side by side
    bcl_out_dir_ch = channel.of(file(params.project_dirs, checkIfExists: true))
  } else if (params.fastqs_dir) {
    // Reuse pre-existing BCL Convert output instead of running bcl-convert
    bcl_out_dir_ch = channel.fromList(lanes_list)
      .map { lane -> file("${params.fastqs_dir}/lane${lane}", checkIfExists: true) }
  } else if (params.bcl_dir) {
    // Run BCL Convert for each lane
    lane_ch = channel.fromList(lanes_list)
    bcl_in_dir_ch = channel.value(file(params.bcl_dir, checkIfExists: true))
    samplesheet_ch = params.samplesheet ? channel.value(file(params.samplesheet)) : channel.value([])
    BCL_CONVERT(lane_ch, bcl_in_dir_ch, samplesheet_ch)
    bcl_out_dir_ch = BCL_CONVERT.out
  }

  // TODO: Modify this to run only when BCL Convert has been executed and output is available
  // MULTIQC_BCL_CONVERT(bcl_out_dir_ch.collect())

  // Get project, sample, read, and fastq path from each FASTQ file in the BCL output directories
  reads_ch = bcl_out_dir_ch
    .flatMap { dir -> files("${dir}/*", type: "dir")
      .collectMany { proj_dir -> files("${proj_dir}/*.fastq.gz") 
        .collect { fastq -> [proj_dir.name] + 
          parseFastq(fastq, ~/^(.+)_S\d+_L\d+_([RI]\d+)_\d+\.fastq\.gz$/) }
      }
    }
    .combine(project_mapping_ch)
    .map { project, sample, read, fastq, project_mapping ->
      if (!project_mapping.containsKey(project)) {
        error "Project '${project}' is missing from --proj_info"
      }
      tuple(project, sample, read, fastq)
    }

  // Group reads into pairs for Sequali analysis
  pairs_ch = reads_ch
    .map { project, sample, read, fq ->
      def pair_id = fq.name.replaceFirst(/_[RI]\d+_(\d+)\.fastq\.gz$/, '_$1.fastq.gz')
      tuple(project, sample, pair_id, read, fq)
    }
    .groupTuple(by: [0, 1, 2])
    .map { project, sample, pair_id, reads, fqs ->
      def sorted = [reads, fqs].transpose().sort { pair -> pair[0] }
      tuple(project, sample, pair_id, sorted.collect { pair -> pair[1] })
    }

  // Run Sequali on the original per-lane FASTQ pairs
  SEQUALI(pairs_ch)

  // Get preexisting FASTQs from project metadata paths, if provided for a project ID.
  preexisting_reads_ch = projects_ch
    .filter { _project_id, preexisting_paths -> preexisting_paths }
    .flatMap { project_id, preexisting_paths ->
      preexisting_paths
        .split(':')
        .collect { it -> it.trim() }
        .findAll { it -> it }
        .collect { dir -> tuple(project_id, dir) }
    }
    .flatMap { proj_id, dir -> files("${dir}/*.fastq.gz")
      .collect { fq -> [proj_id] +
        parseFastq(fq, ~/^(.+)_([RI]\d+)\.fastq\.gz$/)
      }
    }

  // Merge newly generated per-lane reads with any preexisting reads for matching projects.
  // Group by project, sample and read for concatenation.
  grouped_ch = reads_ch.map { it -> ["new"] + it }
    .mix(preexisting_reads_ch.map { it -> ["old"] + it } )
    .groupTuple(by: [1, 2, 3])
    .branch { kind, project, sample, read, fqs ->
      single_new: fqs.size() == 1 && kind[0] == "new"
        return tuple(project, sample, read, fqs[0])
      single_old: fqs.size() == 1 && kind[0] == "old"
        return tuple(project, sample, read, fqs[0])
      multi: fqs.size() > 1
        return tuple(project, sample, read, fqs)
    }

  // Run Kraken2 on the per-lane read pairs
  KRAKEN2(pairs_ch, channel.value(file(params.kraken2_db, checkIfExists: true)))

  // Run multiqc with per lane QC outputs
  MULTIQC(SEQUALI.out
    .map { project, _sample, _pair_id, json -> tuple(project, json) }
    .mix(KRAKEN2.out.map { project, _sample, report -> tuple(project, report) })
    .groupTuple(by: [0])
    .join(concatenated_projects_ch)
    .map { project, json, _concatenated -> tuple(project, json) }
  )

  // Stage singleton files locally for publishing.
  // TODO: Implement different staging of old singletons to avoid renaming when not necessary
  // Can maybe just mix with output of rename_single 
  RENAME_SINGLE(grouped_ch.single_new.mix(grouped_ch.single_old))

  // Concatenate reads spanning multiple lanes or existing inputs.
  CONCATENATE(grouped_ch.multi)
  concatenated_projects_ch = CONCATENATE.out
    .map { project, _sample, _read, _fastq -> project }
    .unique()
    .map { project -> tuple(project, true) }

  // Merge single and concatendated multi fastq channels back together 
  final_reads_ch = RENAME_SINGLE.out.mix(CONCATENATE.out)

  // Parse project metadata for downstream use
  PROJECT_METADATA(final_reads_ch
    .map { project, _sample, _read, _fastq -> project }
    .unique()
    .combine(project_mapping_ch)
    .map { project, project_mapping ->
      def info = project_mapping[project]
      tuple(info.directory, info.metadata)
    }
  )

  // Group pairs of reads together to run through Sequali
  final_pairs_ch = final_reads_ch
    .groupTuple(by: [1])
    .map { projects, sample, reads, fqs ->
      def unique_projects = projects.unique()
      if (unique_projects.size() != 1) {
        error "Sample ${sample} belongs to multiple projects: ${unique_projects.join(', ')}"
      }
      def sorted = [reads, fqs].transpose().sort { pair -> pair[0] }
      tuple(unique_projects[0], sample, sorted.collect { pair -> pair[0] }, sorted.collect { pair -> pair[1] })
    }

  // Sequali on the merged FASTQ files containing all of the final output reads
  // TODO: Come up with way to avoid reanalyzing samples that haven't changed
  // Use RENAME_SEQUALI 
  SEQUALI_FINAL(final_pairs_ch)

  // Validate final FASTQs and print one summary once every sample has been linted
  FQ_LINT(final_pairs_ch.map { project, sample, _reads, fqs -> tuple(project, sample, fqs) })
  FQ_LINT.out
    .toSortedList { a, b -> a[0] <=> b[0] ?: a[1] <=> b[1] }
    .view { results ->
      "fq lint summary:\n" + results.collect { project, sample, report ->
        "  ${project}/${sample}: ${report.text.trim() ?: 'OK'}"
      }.join('\n')
    }

  // Kraken2 reports for the same sample are merged across lanes
  kraken_grouped_ch = KRAKEN2.out
    .groupTuple(by: [0, 1])
    .branch { _project, _sample, reports ->
      multi: reports.size() > 1
      single: true
    }
  
  // Run KrakenTools on multi-lane reports to merge them into a single report per project
  // TODO: Determine how to rename samples to remove lane-specific identifiers
  KRAKENTOOLS(kraken_grouped_ch.multi)

  // Combine single and multi reports into a single channel for downstream processing
  kraken_reports_ch = kraken_grouped_ch.single
    .map { project, sample, reports -> tuple(project, sample, reports[0]) }
    .mix(KRAKENTOOLS.out)

  // Final MultiQC report over all concatenated sequali and kraken2 outputs
  MULTIQC_FINAL(SEQUALI_FINAL.out
    .map { project, _sample, _pair_id, json -> tuple(project, json) }
    .mix(kraken_reports_ch.map { project, _sample, report -> tuple(project, report) })
    .groupTuple(by: [0])
  )

  emit:
  concatenated_fastqs = final_reads_ch.combine(project_mapping_ch).map { project, sample, read, fastq, project_mapping ->
    tuple(project_mapping[project].directory, sample, read, fastq)
  }
  multiqc_report_lane = MULTIQC.out.combine(project_mapping_ch).map { project, report, project_mapping ->
    tuple(project_mapping[project].directory, report)
  }
  multiqc_report_final = MULTIQC_FINAL.out.combine(project_mapping_ch).map { project, report, project_mapping ->
    tuple(project_mapping[project].directory, report)
  }
  project_metadata = PROJECT_METADATA.out
}



