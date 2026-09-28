#!/usr/bin/env nextflow

// TODO: Better way to handle empty samplesheet parameter from command line wrapper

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

if (!params.bcl_dir && !params.fastqs_dir) {
    log.error "Missing required parameter: --bcl_dir or --fastqs_dir"
    helpMessage()
    exit 1
}

if (params.bcl_dir && params.fastqs_dir) {
    log.error "--bcl_dir and --fastqs_dir are mutually exclusive"
    helpMessage()
    exit 1
}

def bcl_dir_file = params.bcl_dir ? file(params.bcl_dir) : null
if (bcl_dir_file && !bcl_dir_file.exists()) {
    exit 1, "BCL directory not found: ${params.bcl_dir}"
}

def fastqs_dir_file = params.fastqs_dir ? file(params.fastqs_dir) : null
if (fastqs_dir_file && !fastqs_dir_file.exists()) {
    exit 1, "Fastqs directory not found: ${params.fastqs_dir}"
}

/*
 * Infer lane numbers by looking for L00N directories under
 * Data/Intensities/BaseCalls in the run directory.
 */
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
    def laneDirs = fastqsDirFile.listFiles({ File f ->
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

def lanes_list
if (!params.lanes) {
    lanes_list = bcl_dir_file ? inferLanes(bcl_dir_file) : inferLanesFromFastqsDir(fastqs_dir_file)
    log.info "--lanes not set to a specific list; inferred lanes: ${lanes_list.join(', ')}"
} else {
    lanes_list = params.lanes.tokenize(',').collect { it.trim().toInteger() }
}

log.info "BCL directory        : ${params.bcl_dir ?: '(none)'}"
log.info "Fastqs directory     : ${params.fastqs_dir ?: '(none)'}"
log.info "Sample sheet         : ${params.samplesheet ?: '(none)'}"
log.info "Lanes to run         : ${lanes_list.join(', ')}"

process BCL_CONVERT {
  tag "lane${lane}"

  input:
  val(lane)
  path(bcl_dir)
  path(samplesheet)

  output:
  path("lane${lane}"), emit: lane_output

  script:
  def samplesheet_arg = samplesheet ? "--sample-sheet ${samplesheet}" : ""
  """
  bcl-convert \\
    --bcl-input-directory ${bcl_dir} \\
    --output-directory lane${lane} \\
    --bcl-only-lane ${lane} \\
    --bcl-sampleproject-subdirectories true \\
    ${samplesheet_arg} \\
    ${params.extra_bclconvert_args}
  """
}

process MULTIQC {

  input:
  path("lane_outputs/*")

  output:
  path("multiqc_report.html"), emit: report

  script:
  """
  multiqc lane_outputs
  """
}

workflow {
  main:

  if (fastqs_dir_file) {
    // Reuse pre-existing BCL Convert output instead of running bcl-convert
    lane_output_ch = Channel.fromList(lanes_list)
      .map { lane -> def lane_dir = file("${fastqs_dir_file}/lane${lane}")}
  } else if (bcl_dir_file) {
    // Run BCL Convert for each lane
    lane_ch = Channel.fromList(lanes_list)
    bcl_dir_ch = Channel.value(bcl_dir_file)
    samplesheet_ch = params.samplesheet ? Channel.value(file(params.samplesheet)) : Channel.value([])
    BCL_CONVERT(lane_ch, bcl_dir_ch, samplesheet_ch)
    lane_output_ch = BCL_CONVERT.out.lane_output
  }

  MULTIQC(lane_output_ch.collect())

  publish:
  lane_fastqs    = lane_output_ch
  multiqc_report = MULTIQC.out.report

}


output {
  lane_fastqs {}
  multiqc_report {}
}



