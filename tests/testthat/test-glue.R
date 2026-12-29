test_that("strings cannot break out of their quotes", {
  name <- "O'Brien"
  attack <- "x'; proc delete data=work.a; run; '"
  macro <- "&sysuserid %abort;"

  expect_equal(glued("{name}"), "'O''Brien'")
  expect_equal(glued("{attack}"), "'x''; proc delete data=work.a; run; '''")
  expect_equal(glued("{macro}"), "'&sysuserid %abort;'")
  expect_equal(glued("{''}"), "''")
})

test_that("numbers don't depend on R's print options", {
  withr::local_options(list(scipen = -9, OutDec = ",", digits = 3))

  expect_equal(glued("{100000}"), "100000")
  expect_equal(glued("{1234.5678}"), "1234.5678")
  expect_equal(glued("{-2L}"), "-2")
  expect_equal(glued("{c(TRUE, FALSE)*}"), "1, 0")
})

test_that("factors are written as their labels, not their codes", {
  x <- factor(c("b", "a"))
  expect_equal(glued("{x*}"), "'b', 'a'")
})

test_that("dates and datetimes keep their clock time", {
  date <- as.Date("2026-05-05")
  time <- as.POSIXct("2026-03-01 00:00:09", tz = "Asia/Tokyo")

  expect_equal(glued("{date}"), "'05MAY2026'd")
  expect_equal(glued("{time}"), "'01MAR2026:00:00:09'dt")
})

test_that("missing values match their type", {
  x <- c("a", NA)
  expect_equal(glued("{x*}"), "'a', ' '")
  expect_equal(glued("{factor(NA)}"), "' '")
  expect_equal(glued("{c(1, NA, NaN)*}"), "1, ., .")
  expect_equal(glued("{NA}"), ".")
  expect_equal(glued("{as.Date(NA)}"), ".")
  expect_equal(glued("{as.POSIXct(NA)}"), ".")
})

test_that("a vector without * gives one string per element", {
  x <- c(1, 2)
  expect_equal(glued("x = {x};"), c("x = 1;", "x = 2;"))
  expect_equal(glued("x in ({x*});"), "x in (1, 2);")
  expect_equal(glued("x in ({ x * });"), "x in (1, 2);")
})

test_that("* inside an expression is still multiplication", {
  expect_equal(glued("{2 * 3}"), "6")
})

test_that("backticks write bare names when SAS allows it", {
  valid <- c(
    "age",
    "_n1",
    "sashelp.cars",
    "abcdefgh.x",
    strrep("a", 32)
  )
  for (x in valid) {
    expect_equal(glued("{`x`}"), x)
  }
})

test_that("backticks write name literals otherwise", {
  invalid <- c(
    "my var",
    "1st",
    "abcdefghi.x",
    "a.b.c",
    strrep("a", 33)
  )
  for (x in invalid) {
    expect_equal(glued("{`x`}"), paste0("'", x, "'n"))
  }

  x <- "bob's"
  expect_equal(glued("{`x`}"), "'bob''s'n")
})

test_that("collapsed names are space separated", {
  vars <- c("msrp", "my var")
  expect_equal(glued("var {`vars`*};"), "var msrp 'my var'n;")
})

test_that("invalid names are rejected", {
  for (x in list(1, "", NA_character_)) {
    expect_error(sas_glue("{`x`}"), "non-missing, non-empty")
  }
})

test_that("I() inserts values without quoting", {
  cond <- I("make = 'Audi'")
  vars <- I(c("a", "b"))

  expect_equal(glued("where {cond};"), "where make = 'Audi';")
  expect_equal(glued("{vars*}"), "a, b")
  expect_equal(glued("{`vars`*}"), "a, b")
})

test_that("expressions are evaluated in the right place", {
  x <- "outer"
  env <- rlang::env(x = "custom")
  f <- function() {
    x <- "local"
    glued("{x}")
  }

  expect_equal(f(), "'local'")
  expect_equal(glued("{x}", .envir = env), "'custom'")
  expect_equal(glued("{x}", x = "named"), "'named'")
})

test_that("templates are concatenated and trimmed", {
  template <- "\n    data a;\n      x = 1;\n    "

  expect_equal(glued(template), "data a;\n  x = 1;")
  expect_equal(glued(template, .trim = FALSE), template)
  expect_equal(glued("run", ";"), "run;")
})

test_that("SAS braces and macro references survive", {
  expect_equal(glued("x{{3}} = &y;"), "x{3} = &y;")
  expect_equal(
    glued("x{3} = <<1>>;", .open = "<<", .close = ">>"),
    "x{3} = 1;"
  )
})

test_that("values without a SAS equivalent are rejected", {
  expect_error(sas_glue("{-Inf}"), "infinite")
  expect_error(sas_glue("{NULL*}"), "length 0")
  expect_error(sas_glue("{list(1)}"), "SAS literal")
  expect_error(sas_glue("{1i}"), "SAS literal")
  expect_error(sas_glue("{as.difftime(1, units = 'secs')}"), "SAS literal")
})

test_that("errors are reported from sas_glue()", {
  err <- rlang::catch_cnd(sas_glue("{Inf}"), "error")
  expect_equal(rlang::call_name(err$call), "sas_glue")
})

test_that("arguments are checked", {
  expect_error(sas_glue("a", .trim = "yes"), ".trim")
  expect_error(sas_glue("a", .open = 1), ".open")
  expect_error(sas_glue("a", .envir = "a"), ".envir")
})
