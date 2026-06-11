include { ONT_WORKFLOW }     from './workflows/ont.nf'
include { NOVASEQ_WORKFLOW } from './workflows/novaseq.nf'
include { REVIO_WORKFLOW }   from './workflows/revio.nf'

workflow {

    switch( params.platform ) {

        case 'ont':
            ONT_WORKFLOW()
            break

        case 'novaseq':
            NOVASEQ_WORKFLOW()
            break

        case 'revio':
            REVIO_WORKFLOW()
            break

        default:
            error """
            Unknown platform: ${params.platform}

            Valid values:
              ont
              novaseq
              revio
            """
    }
}