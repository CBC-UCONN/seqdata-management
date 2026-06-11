workflow {

    Channel
      .fromPath("${params.input_dir}/*.fastq.gz")
      .map { file ->
          def name = file.getName()
          def m = (name =~ /^(?:(.+)_GT\d{2}-\d+(?:_[ATGC]+-[ATGC]+)?|(Undetermined))_S\d+_L\d+_([RI]\d+)_\d+\.fastq\.gz$/)
          if (!m) error "Cannot parse FASTQ filename: ${name}"
          def match = m[0]
          def sample = match[1] ?: match[2]
          def read   = match[3]
          tuple(sample, read, file)
      }
      .set { fastq_ch }


    println "${params.input_dir}"
    println "wtf"

    fastq_ch.view{ sample, read, file -> 
        println "Sample: ${sample}, Read: ${read}, File: ${file}"
    }
}