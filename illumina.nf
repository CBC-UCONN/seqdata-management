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

params.bcl_dir               = null
params.fastqs_dir            = null  // reuse pre-existing BCL Convert output instead of running bcl-convert
params.project_dirs          = null  // directory of <project>/*.fastq.gz containing all lanes, no lane<N> level
params.samplesheet           = null
params.lanes                 = null  // "<int>[,int]", Infered from bcl_dir/fastqs_dir if null
params.extra_bclconvert_args = ""     // any extra bcl-convert flags, passed through verbatim
params.outdir                = "results"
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
    Optional:
      --samplesheet       Path to a SampleSheet.csv (default: none, --bcl_dir only)
      --lanes             Comma-separated lane numbers, e.g. "1,2,3,4",
                          or "all" to infer from bcl_dir/Data/Intensities/BaseCalls
                          or from fastqs_dir/lane<N> subdirectories
                          (default: "all")
      --extra_bclconvert_args
                          Extra arguments passed through to bcl-convert as-is
                          (--bcl_dir only)
      --outdir            Output directory (default: 'results')
    """.stripIndent()
}

if (params.help) {
    helpMessage()
    exit 0
}

if (!params.bcl_dir && !params.fastqs_dir && !params.project_dirs) {
    log.error "Missing required parameter: --bcl_dir, --fastqs_dir, or --project_dirs"
    helpMessage()
    exit 1
}

if ([params.bcl_dir, params.fastqs_dir, params.project_dirs].count { it } > 1) {
    log.error "--bcl_dir, --fastqs_dir and --project_dirs are mutually exclusive"
    helpMessage()
    exit 1
}

// Check if the BCL directory exists and set variable
def bcl_in_dir = params.bcl_dir ? file(params.bcl_dir) : null
if (bcl_in_dir && !bcl_in_dir.exists()) {
  exit 1, "BCL directory not found: ${params.bcl_dir}"
}

// Check if the BCL output directory exists and set variable
def bcl_out_dir = params.fastqs_dir ? file(params.fastqs_dir) : null
if (bcl_out_dir && !bcl_out_dir.exists()) {
    exit 1, "Fastqs directory not found: ${params.fastqs_dir}"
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
        .collect { (it.name =~ /(?i)L0*(\d+)/)[0][1].toInteger() }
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
        .collect { (it.name =~ /(?i)lane(\d+)/)[0][1].toInteger() }
        .sort()
}

def project_dirs_in = params.project_dirs ? file(params.project_dirs) : null
if (project_dirs_in && !project_dirs_in.isDirectory()) {
    exit 1, "Project directories path not found: ${params.project_dirs}"
}

def lanes_list = []
if (project_dirs_in) {
    // Lanes are not used; FASTQ filenames carry the lane
} else if (!params.lanes) {
    lanes_list = bcl_in_dir ? inferLanes(bcl_in_dir) : inferLanesFromFastqsDir(bcl_out_dir)
    log.info "--lanes not set to a specific list; inferred lanes: ${lanes_list.join(', ')}"
} else {
  lanes_list = params.lanes.toString().tokenize(',').collect { it.trim().toInteger() }
}

log.info "BCL directory        : ${params.bcl_dir ?: '(none)'}"
log.info "Fastqs directory     : ${params.fastqs_dir ?: '(none)'}"
log.info "Sample sheet         : ${params.samplesheet ?: '(none)'}"
log.info "Project directories  : ${params.project_dirs ?: '(none)'}"
log.info "Lanes to run         : ${lanes_list ? lanes_list.join(', ') : '(n/a)'}"

process BCL_CONVERT {
  tag "lane${lane}"
  
  input:
  val(lane)
  path(bcl_dir)
  path(samplesheet)

  output:
  path("lane${lane}")

  script:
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

process MULTIQC_FASTQC {

  input:
  tuple val(project), path(fastqc, arity: '1..*')

  output:
  tuple val(project), path("multiqc_report.html")

  script:
  """
  multiqc --filename multiqc_report.html .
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
  tuple val(project), val(sample), val(read), path(fastq)

  output:
  tuple val(project), val(sample), val(read), path("${sample}_${read}.fastq.gz")

  script:
  """
  ln -s ${fastq} ${sample}_${read}.fastq.gz
  """
}

process FASTQC {
  tag "${project}/${sample}_${read}"

  input:
  tuple val(project), val(sample), val(read), path(fastqs)

  output:
  tuple val(project), path("*_fastqc.zip")

  script:
  """
  fastqc --threads ${task.cpus} ${fastqs}
  """
}

// process UNDETERMINED_MATCHES {
//   tag "lane${lane}"

//   input:
//   path(directory)

//   script:
//   """
//   ${directory}/Reports/Top_Unknown_Barcodes.csv 

//   """
// }

// Parse a BCL Convert FASTQ filename into (project, sample, read, fastq_path)
def parseFastq(f, project, pattern) {
  def m = (f.name =~ pattern)
  if (!m) error "Cannot parse FASTQ filename: ${f.name}"
  tuple(project, m[0][1], m[0][2], f)
}

workflow {
  main:

  if (project_dirs_in) {
    // Single directory of project directories; all lanes already side by side
    bcl_out_dir_ch = Channel.of(project_dirs_in)
  } else if (bcl_out_dir) {
    // Reuse pre-existing BCL Convert output instead of running bcl-convert
    bcl_out_dir_ch = Channel.fromList(lanes_list)
      .map { lane -> file("${bcl_out_dir}/lane${lane}") }
  } else if (bcl_in_dir) {
    // Run BCL Convert for each lane
    lane_ch = Channel.fromList(lanes_list)
    bcl_in_dir_ch = Channel.value(bcl_in_dir)
    samplesheet_ch = params.samplesheet ? Channel.value(file(params.samplesheet)) : Channel.value([])
    BCL_CONVERT(lane_ch, bcl_in_dir_ch, samplesheet_ch)
    bcl_out_dir_ch = BCL_CONVERT.out
  }

  // MULTIQC_BCL_CONVERT(bcl_out_dir_ch.collect())

  // Get project, sample, read, and fastq path from each FASTQ file
  def bcl_out_pattern = ~/^(.+)_S\d+_L\d+_([RI]\d+)_\d+\.fastq\.gz$/
  reads_ch = bcl_out_dir_ch
    .flatMap { lane_dir ->
      lane_dir.toFile().listFiles().findAll { it.isDirectory() }.collectMany { project_dir ->
        project_dir.listFiles()
          .findAll { it.name.endsWith(".fastq.gz") }
          .collect { f -> parseFastq(file(f.toString()), project_dir.name, bcl_out_pattern) }
      }
    }

  // Group by project + sample + read
  grouped_ch = reads_ch
    .groupTuple(by: [0, 1, 2])
    .map { project, sample, read, files -> tuple(project, sample, read, files.sort { it.name }) }
    .branch { project, sample, read, files ->
      single: files.size() == 1
        return tuple(project, sample, read, files[0])
      multi: true
        return tuple(project, sample, read, files)
    }

  // Rename singleton files locally; concatenate samples spanning multiple lanes
  RENAME_SINGLE(grouped_ch.single)
  CONCATENATE(grouped_ch.multi)
  
  concatenated_ch = RENAME_SINGLE.out.mix(CONCATENATE.out)

  fastqc_reports_ch = FASTQC(concatenated_ch)

  project_fastqc_reports_ch = fastqc_reports_ch.groupTuple(by: [0])

  multiqc_fastqc_report_ch = MULTIQC_FASTQC(project_fastqc_reports_ch)

  publish:
  concatenated_fastqs = concatenated_ch
  // multiqc_report_bcl_convert      = MULTIQC_BCL_CONVERT.out
  multiqc_report_fastqc           = MULTIQC_FASTQC.out  

}


output {
  concatenated_fastqs {
    path { project, sample, read, fastq -> "${params.outdir}/${project}/fastq" }
  }

  // TODO: Also output concatenated BCL Convert reports
  // multiqc_report_bcl_convert {
  //   // path { report -> "${params.outdir}/bcl_convert" }
  //   path { "bcl_convert"}
  // }

  multiqc_report_fastqc {
    path { project, report -> "${params.outdir}/${project}" }
  }
}



