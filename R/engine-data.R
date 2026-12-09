#' Parse the `input_data` / `output_data` chunk options
#'
#' Accepts either a comma separated string (`"df1, df2"`) or a character vector
#' (`c("df1", "df2")`) and returns a character vector of names.
#'
#' @keywords internal
#' @noRd
parse_data_names <- function(
  x,
  arg = "input_data",
  call = rlang::caller_env()
) {
  if (is.null(x)) {
    return(character())
  }
  if (!is.character(x)) {
    cli::cli_abort(
      "Chunk option {.arg {arg}} must be a string or character vector, not {.obj_type_friendly {x}}.",
      call = call
    )
  }

  names <- trimws(unlist(strsplit(x, ",", fixed = TRUE)))
  unique(names[nzchar(names)])
}

#' Copy R data frames to SAS `WORK` before a chunk runs
#'
#' @keywords internal
#' @noRd
stage_input_data <- function(input_data, call = rlang::caller_env()) {
  data_names <- parse_data_names(input_data, "input_data", call = call)

  for (data_name in data_names) {
    env <- knitr::knit_global()
    if (!exists(data_name, envir = env, inherits = TRUE)) {
      cli::cli_abort(
        "Object {.val {data_name}} in chunk option {.arg input_data} was not found.",
        call = call
      )
    }

    x <- get(data_name, envir = env, inherits = TRUE)
    if (!is.data.frame(x)) {
      cli::cli_abort(
        c(
          "Object {.val {data_name}} in chunk option {.arg input_data} must be a data frame.",
          "x" = "It is {.obj_type_friendly {x}}."
        ),
        call = call
      )
    }

    sas_from_r(x, data_name)
  }

  invisible(data_names)
}

#' Copy SAS `WORK` tables to R after a chunk has run
#'
#' @keywords internal
#' @noRd
collect_output_data <- function(output_data, call = rlang::caller_env()) {
  data_names <- parse_data_names(output_data, "output_data", call = call)

  for (data_name in data_names) {
    if (!sas_table_exists(data_name)) {
      cli::cli_abort(
        c(
          "Table {.val {data_name}} in chunk option {.arg output_data} does not exist in the SAS {.field WORK} library.",
          "i" = "Check that the chunk creates {.code work.{data_name}} and see the SAS log for errors."
        ),
        call = call
      )
    }

    doc_env <- knitr::knit_global()
    assign(data_name, sas_to_r(data_name), envir = doc_env)
  }

  invisible(data_names)
}

sas_table_exists <- function(table_name, libref = "WORK") {
  check_session()
  isTRUE(.pkgenv$session$exist(table_name, libref = libref))
}
