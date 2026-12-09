#' A SAS engine for `knitr`
#'
#' Produces HTML or latex output for rending within quarto or rmarkdown documents.
#'
#' @param options Options from `knitr`.
#'
#' @details
#' Will be activated by running `library(sasquatch)`
#'
#' ### Supported `knitr` chunk options
#' `sasquatch`'s engine implements may of the same options as the R engine in
#' `knitr`, but not all.
#'
#' - `eval` (Default: `TRUE`): Evaluate the code chunk (if false, just echos the
#' code into the output)
#' - `echo` (Default: `TRUE`): Include the source code in output
#' - `output` (Default: `TRUE`): Include the results of executing the code in
#' the output (`TRUE` or `FALSE`).
#' - `include` (Default: `TRUE`): Include any output (code or results).
#' - `capture` (Only within HTML; Default: `"both"`): If `"both"`, tabpanel with output and log
#' included. If `"listing"`, only output is included. If `"log"` only log is included.
#' - `out.width` (Only within HTML; Default: `"auto"`): Width of output.
#' - `out.height` (Only within HTML; Default: `"auto"`): Height of output.
#' - `input_data` (Default: `NULL`): Names of R data frames to copy into the SAS
#' `WORK` library before the chunk runs, as a comma separated string
#' (`"df1, df2"`) or character vector. Each table keeps the name of the R object
#' (see [sas_from_r()] for how column types are converted).
#' - `output_data` (Default: `NULL`): Names of tables in the SAS `WORK` library
#' to copy back into R after the chunk has run, in the same format as
#' `input_data`. Each becomes a `data.frame` with the same name in the
#' document's environment, replacing any existing object (see [sas_to_r()]).
#' Neither option has an effect if `eval` is `FALSE`. Set them in the chunk
#' header, e.g. `{sas input_data="my_df", output_data="results"}`, or inside the
#' chunk as `*| input_data: "my_df";`. In the latter form each option line must
#' end with a semicolon and be followed by a blank line before the SAS code
#' (`#|` is not recognised in `sas` chunks).
#'
#' @return `knitr` engine output.
#'
#' @export
#'
#' @examples
#' # The below function is run internally within `sasquatch` on startup
#' knitr::knit_engines$set(sas = sas_engine)
sas_engine <- function(options) {
  # Pandoc highlights a code block in the first language it knows. Pandoc
  # 3.12 and later know "sas"; older versions fall back to "txt", which keeps
  # the block styled as code.
  options$engine <- "sas"
  options$class.source <- c("txt", options$class.source)

  run_data <- !isFALSE(options$eval)

  # Copy R data frames into the SAS WORK library before the code runs
  if (run_data) {
    stage_input_data(options$input_data)
  }

  out <- sas_engine_run(options)

  # Copy SAS WORK tables back into R once the code has run
  if (run_data) {
    collect_output_data(options$output_data)
  }

  out
}

sas_engine_run <- function(options) {
  # allows html widgets to be returned within the rstudio rmd/quarto interface
  if (!isTRUE(getOption('knitr.in.progress'))) {
    return(sas_run_string(paste(options$code, collapse = "\n")))
  }

  if (is_html_output()) {
    sas_html_engine(options)
  } else if (is_latex_output()) {
    sas_latex_engine(options)
  } else {
    cli::cli_abort(
      "{.fun sasquatch::sas_engine} can only produce HTML and latex output."
    )
  }
}
