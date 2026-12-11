#' Find the `input_data` / `output_data` chunk option
#'
#' knitr does not normalise option names, so `input_data`, `input-data` (the
#' Quarto/YAML spelling) and `input.data` are all accepted.
#'
#' @keywords internal
#' @noRd
get_data_option <- function(options, which = c("input", "output")) {
  which <- match.arg(which)
  for (name in paste0(which, c("_data", "-data", ".data"))) {
    if (!is.null(options[[name]])) {
      return(options[[name]])
    }
  }
  NULL
}

#' Normalise the `input_data` / `output_data` chunk options
#'
#' Accepts
#' * a comma separated string (`"df1, df2"`) or character vector, which refer
#'   to tables in `WORK`,
#' * a named list or character vector mapping librefs to tables
#'   (`list(WORK = c("df1", "df2"), SASHELP = "cars")`), or
#' * a list mixing both (unnamed entries refer to `WORK`).
#'
#' Returns a named list: libref -> character vector of table names.
#'
#' @keywords internal
#' @noRd
parse_data_spec <- function(
  x,
  arg = "input_data",
  call = rlang::caller_env()
) {
  if (is.null(x)) {
    return(list())
  }

  abort_spec <- function() {
    cli::cli_abort(
      c(
        "Chunk option {.arg {arg}} must be a string, a character vector, or a named list of tables per library.",
        "i" = "For example {.code \"df1, df2\"} or {.code list(WORK = c(\"df1\", \"df2\"))}."
      ),
      call = call
    )
  }

  collected <- list()
  add <- function(libref, tables) {
    if (!is.character(tables)) {
      abort_spec()
    }
    tables <- trimws(unlist(strsplit(tables, ",", fixed = TRUE)))
    tables <- tables[nzchar(tables)]
    collected[[libref]] <<- c(collected[[libref]], tables)
  }

  # `explicit` is TRUE once we are inside a named libref, where a further
  # level of naming (a mapping inside a mapping) makes no sense.
  walk <- function(x, libref = "WORK", explicit = FALSE) {
    if (!(is.character(x) || is.list(x))) {
      abort_spec()
    }

    nms <- names(x)
    if (is.null(nms)) {
      if (is.character(x)) {
        add(libref, x)
      } else {
        for (el in x) {
          walk(el, libref, explicit)
        }
      }
      return(invisible())
    }

    if (explicit) {
      abort_spec()
    }
    for (i in seq_along(x)) {
      if (nzchar(nms[[i]])) {
        walk(x[[i]], nms[[i]], explicit = TRUE)
      } else {
        walk(x[[i]], libref, explicit)
      }
    }
  }

  walk(x)

  collected <- lapply(collected, unique)
  collected <- collected[lengths(collected) > 0]
  if (length(collected) == 0) list() else collected
}

#' Copy R data frames to SAS before a chunk runs
#'
#' @keywords internal
#' @noRd
stage_input_data <- function(input_data, call = rlang::caller_env()) {
  spec <- parse_data_spec(input_data, "input_data", call = call)
  env <- knitr::knit_global()

  for (libref in names(spec)) {
    for (data_name in spec[[libref]]) {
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

      sas_from_r(x, data_name, libref = libref)
    }
  }

  invisible(spec)
}

#' Copy SAS tables to R after a chunk has run
#'
#' @keywords internal
#' @noRd
collect_output_data <- function(output_data, call = rlang::caller_env()) {
  spec <- parse_data_spec(output_data, "output_data", call = call)

  # Every table becomes an R object named after it, so names must be unique
  # across librefs.
  data_names <- unlist(spec, use.names = FALSE)
  dups <- unique(data_names[duplicated(data_names)])
  if (length(dups) > 0) {
    cli::cli_abort(
      c(
        "Table name{?s} {.val {dups}} in chunk option {.arg output_data} {?is/are} listed for more than one library.",
        "i" = "Each table becomes an R object with the same name, so they would overwrite each other."
      ),
      call = call
    )
  }

  doc_env <- knitr::knit_global()
  for (libref in names(spec)) {
    for (data_name in spec[[libref]]) {
      if (!sas_table_exists(data_name, libref)) {
        cli::cli_abort(
          c(
            "Table {.val {data_name}} in chunk option {.arg output_data} does not exist in the SAS {.field {libref}} library.",
            "i" = "Check that the chunk creates {.code {libref}.{data_name}} and see the SAS log for errors."
          ),
          call = call
        )
      }

      assign(data_name, sas_to_r(data_name, libref = libref), envir = doc_env)
    }
  }

  invisible(spec)
}

sas_table_exists <- function(table_name, libref = "WORK") {
  check_session()
  isTRUE(.pkgenv$session$exist(table_name, libref = libref))
}

# knitr reads `*|` option lines up to the first line that does not end in `;`.
# SAS code nearly always does, so unless a blank line (or a line such as a
# `/* */` comment) separates the options from the code, knitr stops after the
# first option line and the others are left at the top of the code. The
# options on them would be silently ignored, so fail instead.
check_chunk_options_parsed <- function(options, call = rlang::caller_env()) {
  leaked <- grepl("^\\*\\| ", options$code)
  if (!isTRUE(leaked[1])) {
    return(invisible())
  }

  n <- which.min(leaked) - 1
  if (all(leaked)) {
    n <- length(leaked)
  }

  cli::cli_abort(
    c(
      "knitr did not read all the {.code *|} option lines of this chunk.",
      "x" = "{cli::qty(n)}{?This line was/These lines were} left in the SAS code: {.code {options$code[seq_len(n)]}}",
      "i" = "Every option line must end in {.code ;}. Check that none is missing one.",
      "i" = "End the options with a blank line, or a line that does not end in {.code ;}, such as {.code /* */}."
    ),
    call = call
  )
}
