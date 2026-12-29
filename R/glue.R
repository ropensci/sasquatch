#' Interpolate strings with SQL escaping
#'
#' A SAS analog to [glue::glue_sql()]. Expressions in braces are evaluated as
#' R code and written into the string as SAS literals, so quotes, dates, and
#' missing values don't need to be handled by hand.
#'
#' As in [glue::glue_sql()], if you place a * at the end of a glue expression
#' the values will be collapsed with commas, or if there are no values,
#' produce NULL. This is useful  for (e.g.) the
#' [SAS IN Operator](https://documentation.sas.com/doc/en/lrcon/9.4/p00iah2thp63bmn1lt20esag14lh.htm#p0xgxvo2we2mqrn1kteecpv1opx0).
#'
#' Character results are automatically quoted. If the glue expression is
#' not a valid SAS name surrounded by backticks '`', it is inserted as is.
#' Otherwise, it is inserted as a SAS name literal (`'invalid name'n`),
#' which require `options validvarname=any;` or `validmemname=extend;`
#'
#' Wrap a value in [I()] to insert it as is, without quoting. Only do this
#' with trusted input.
#'
#' @return `glue`; SAS code.
#'
#' @export
#'
#' @examples
#' make <- "Audi"
#' vars <- c("msrp", "horsepower")
#' data <- "sashelp.cars"
#'
#' sas_glue("
#'   PROC MEANS DATA = {`data`};
#'     WHERE make = {make};
#'     VAR {`vars`*};
#'   RUN;
#' ")
#'
#' sas_glue("WHERE cylinders IN ({cyl*});", cyl = c(4, 6))
sas_glue <- function(
  ..,
  .envir = parent.frame(),
  .open = "{",
  .close = "}",
  .trim = TRUE
) {
  check_environment(.envir)
  check_string(.open)
  check_string(.close)
  check_string(.name_sep)
  check_bool(.trim)

  glue::glue(
    ...,
    .envir = .envir,
    .open = .open,
    .close = .close,
    .trim = .trim,
    .transformer = sas_transformer(call = rlang::current_env())
  )
}

sas_transformer <- function(call) {
  function(text, envir) {
    should_collapse <- grepl("[*][[:space:]]*$", text)
    if (should_collapse) {
      text <- sub("[*][[:space:]]*$", "", text)
    }
    text <- trimws(text)
    m <- gregexpr("^`|`$", text)
    is_quoted <- any(m[[1]] != -1)
    if (is_quoted) {
      regmatches(text, m) <- ""
    }

    res <- glue::identity_transformer(text, envir)
    if (length(res) == 0L && should_collapse) {
      cli::cli_abort(
        "Cannot collapse {.code {text}}, which has length 0.",
        call = call
      )
    }

    if (inherits(res, "AsIs")) {
      res <- as.character(unclass(res))
      sep <- ", "
    } else if (is_quoted) {
      res <- sas_name(res, call = call)
      sep <- " "
    } else {
      res <- sas_literal(res, call = call)
      sep <- ", "
    }

    if (should_collapse) {
      res <- glue::glue_collapse(res, sep)
    }
    res
  }
}

sas_name <- function(x, call = rlang::caller_env()) {
  if (is.factor(x)) {
    x <- as.character(x)
  }
  if (!is.character(x) || anyNA(x) || !all(nzchar(x))) {
    cli::cli_abort(
      "SAS names must be non-missing, non-empty strings.",
      call = call
    )
  }

  valid <- grepl(
    "^([A-Za-z_][A-Za-z0-9_]{0,7}\\.)?[A-Za-z_][A-Za-z0-9_]{0,31}$",
    x
  )
  x[!valid] <- paste0(sas_quote(x[!valid]), "n")
  x
}

sas_literal <- function(x, call = rlang::caller_env()) {
  if (is.factor(x)) {
    x <- as.character(x)
  }

  if (inherits(x, "Date")) {
    out <- paste0("'", sas_date(x), "'d")
    missing <- "."
  } else if (inherits(x, "POSIXct")) {
    out <- paste0("'", sas_date(x), ":", format(x, "%H:%M:%S"), "'dt")
    missing <- "."
  } else if (is.character(x) && !is.object(x)) {
    out <- sas_quote(x)
    missing <- "' '"
  } else if ((is.numeric(x) || is.logical(x)) && !is.object(x)) {
    if (any(is.infinite(x))) {
      cli::cli_abort("SAS cannot represent infinite values.", call = call)
    }
    out <- sprintf("%.15g", as.numeric(x))
    missing <- "."
  } else {
    cli::cli_abort(
      "Cannot convert {.obj_type_friendly {x}} to a SAS literal.",
      call = call
    )
  }

  out[is.na(x)] <- missing
  out
}

sas_date <- function(x) {
  sprintf(
    "%s%s%s",
    format(x, "%d"),
    toupper(month.abb[as.integer(format(x, "%m"))]),
    format(x, "%Y")
  )
}

#' A SAS engine for `knitr` with R interpolation
#'
#' Interpolates R values into a chunk with [sas_glue()], then runs it with
#' [sas_engine()].
#'
#' @param options Options from `knitr`.
#'
#' @details
#' Will be activated by running `library(sasquatch)`, and used by `sas_glue`
#' chunks. Expressions are evaluated where R chunks are, so earlier R objects
#' are available. The echoed source is the interpolated code. When `eval` is
#' `FALSE`, the template is shown as written.
#'
#' Braces which belong to SAS must be doubled (e.g. `x{{3}}`). Chunk options are
#' written with `#|`, not `*|`.
#'
#' Supports the same chunk options as [sas_engine()].
#'
#' @return `knitr` engine output.
#'
#' @export
#'
#' @examples
#' # The below function is run internally within `sasquatch` on startup
#' knitr::knit_engines$set(sas_glue = sas_glue_engine)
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
