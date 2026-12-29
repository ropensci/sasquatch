#' SAS engines for `knitr`
#'
#' Produces HTML or latex output for rending within quarto or rmarkdown documents.
#' `sas_glue_engine()` first interpolates R values into the chunk with
#' [sas_glue()].
#'
#' @param options Options from `knitr`.
#'
#' @details
#' Will be activated by running `library(sasquatch)`
#'
#' ### `sas_glue` chunks
#' Expressions are evaluated where R chunks are, so earlier R objects are
#' available. The echoed source is the interpolated code. When `eval` is `FALSE`,
#' the template is shown as written. Braces which belong to SAS must be doubled
#' (e.g. `x{{3}}`), and chunk options are written with `#|`, not `*|`.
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
#'
#' @return `knitr` engine output.
#'
#' @rdname sas_engine
#' @export
#'
#' @examples
#' # The below function is run internally within `sasquatch` on startup
#' knitr::knit_engines$set(sas = sas_engine)
#' knitr::knit_engines$set(sas_glue = sas_glue_engine)
sas_engine <- function(options) {
  # Pandoc highlights a code block in the first language it knows. Pandoc
  # 3.12 and later know "sas"; older versions fall back to "txt", which keeps
  # the block styled as code.
  options$engine <- "sas"
  options$class.source <- c("txt", options$class.source)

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


#' @rdname sas_engine
#' @export
sas_glue_engine <- function(options) {
  if (!isFALSE(options$eval)) {
    code <- sas_glue(
      paste(options$code, collapse = "\n"),
      .envir = knitr::knit_global(),
      .trim = FALSE
    )
    options$code <- unlist(strsplit(code, "\n", fixed = TRUE))
  }

  sas_engine(options)
}
