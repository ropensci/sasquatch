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
#' - `input_data` (Default: `NULL`): R data frames to copy into SAS before the
#' chunk runs. Each table keeps the name of the R object (see [sas_from_r()] for
#' how column types are converted). See "Passing data to and from chunks".
#' - `output_data` (Default: `NULL`): SAS tables to copy back into R after the
#' chunk has run, in the same format as `input_data`. Each becomes a
#' `data.frame` with the same name in the document's environment, replacing any
#' existing object (see [sas_to_r()]).
#'
#' @section Passing data to and from chunks:
#' `input_data` and `output_data` take table names, which refer to the `WORK`
#' library by default:
#'
#' ````
#' ```{sas, input_data = c("df1", "df2"), output_data = "results"}
#' ```
#' ````
#'
#' A comma separated string (`"df1, df2"`) works too. To use other libraries,
#' name them: a list maps each library to its tables, and unnamed entries still
#' refer to `WORK`.
#'
#' ````
#' ```{sas, output_data = list(WORK = c("t1", "t2"), MYLIB = "t3")}
#' ```
#' ````
#'
#' Libraries other than `WORK` must already exist in the SAS session (for
#' example, assigned with a `libname` statement in an earlier chunk). Because
#' each table becomes an R object of the same name, a table name can only be
#' used once in `output_data`.
#'
#' Instead of the chunk header, options can be written inside the chunk as
#' YAML, using the SAS comment style `*|`. Every option line must end with a
#' semicolon and be followed by a blank line (or any line that does not end in
#' a semicolon, such as a `/* */` comment) before the SAS code. Without it,
#' knitr treats SAS statements as more options and `sas_engine()` stops with an
#' error. The option names may be written as `input_data`, `input-data` or
#' `input.data`.
#'
#' ````
#' ```{sas}
#' *| input-data: [df1, df2];
#' *| output-data:;
#' *|   WORK: [t1, t2];
#' *|   MYLIB: t3;
#'
#' data work.t1; set work.df1; run;
#' ```
#' ````
#'
#' Neither option has an effect if `eval` is `FALSE`. Note that knitr only
#' recognises `*|` (not `#|`) as the prefix for options in `sas` chunks.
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

  check_chunk_options_parsed(options)

  run_data <- !isFALSE(options$eval)

  # Copy R data frames into the SAS WORK library before the code runs
  if (run_data) {
    stage_input_data(get_data_option(options, "input"))
  }

  out <- sas_engine_run(options)

  # Copy SAS WORK tables back into R once the code has run
  if (run_data) {
    collect_output_data(get_data_option(options, "output"))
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
