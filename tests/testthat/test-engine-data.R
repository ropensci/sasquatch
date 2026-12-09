test_that("parse_data_names() handles strings, vectors and NULL", {
  expect_equal(parse_data_names(NULL), character())
  expect_equal(parse_data_names("a"), "a")
  expect_equal(parse_data_names("a, b ,c"), c("a", "b", "c"))
  expect_equal(parse_data_names(c("a", "b,c")), c("a", "b", "c"))
  expect_equal(parse_data_names(c("a", "a")), "a")
  expect_equal(parse_data_names(""), character())
  expect_error(parse_data_names(1), "must be a string or character vector")
})

test_that("stage_input_data() errors on missing and non data frame objects", {
  env <- new.env()
  local_mocked_bindings(knit_global = function() env, .package = "knitr")

  expect_error(stage_input_data("nope"), "was not found")

  env$x <- 1:3
  expect_error(stage_input_data("x"), "must be a data frame")
})

test_that("stage_input_data() sends each data frame to SAS under its name", {
  env <- new.env()
  env$a <- data.frame(x = 1)
  env$b <- data.frame(y = "z")
  local_mocked_bindings(knit_global = function() env, .package = "knitr")

  sent <- list()
  local_mocked_bindings(
    sas_from_r = function(x, table_name, ...) {
      sent[[table_name]] <<- x
      invisible(x)
    }
  )

  stage_input_data("a, b")

  expect_named(sent, c("a", "b"))
  expect_equal(sent$a, env$a)
  expect_equal(sent$b, env$b)
})

test_that("collect_output_data() assigns SAS tables into the knit environment", {
  env <- new.env()
  env$res <- "old"
  local_mocked_bindings(knit_global = function() env, .package = "knitr")
  local_mocked_bindings(
    sas_table_exists = function(...) TRUE,
    sas_to_r = function(table_name, ...) data.frame(name = table_name)
  )

  collect_output_data(c("res", "other"))

  expect_equal(env$res, data.frame(name = "res"))
  expect_equal(env$other, data.frame(name = "other"))
})

test_that("collect_output_data() errors if the table was not created", {
  env <- new.env()
  local_mocked_bindings(knit_global = function() env, .package = "knitr")
  local_mocked_bindings(sas_table_exists = function(...) FALSE)

  expect_error(collect_output_data("missing"), "does not exist")
  expect_false(exists("missing", envir = env, inherits = FALSE))
})

test_that("sas_engine() stages input before and collects output after the run", {
  calls <- character()
  local_mocked_bindings(
    stage_input_data = function(x) calls <<- c(calls, paste("stage", x)),
    collect_output_data = function(x) calls <<- c(calls, paste("collect", x)),
    sas_engine_run = function(options) {
      calls <<- c(calls, "run")
      "out"
    }
  )

  options <- list(code = "run;", input_data = "a", output_data = "b")
  expect_equal(sas_engine(options), "out")
  expect_equal(calls, c("stage a", "run", "collect b"))
})

test_that("sas_engine() skips data transfer when eval = FALSE", {
  calls <- character()
  local_mocked_bindings(
    stage_input_data = function(x) calls <<- c(calls, "stage"),
    collect_output_data = function(x) calls <<- c(calls, "collect"),
    sas_engine_run = function(options) "out"
  )

  sas_engine(list(
    code = "run;",
    eval = FALSE,
    input_data = "a",
    output_data = "b"
  ))
  expect_equal(calls, character())
})

test_that("input_data and output_data round trip through a live session", {
  skip_on_cran()
  skip_if_offline()
  skip_if_no_saspy_install()
  sas_connect_if_no_session("oda")
  withr::defer(sas_get_session()$submit(
    "proc datasets library=WORK nolist;delete chunk_in chunk_out;run;"
  ))

  env <- new.env()
  env$chunk_in <- data.frame(a = c(1, 2, 3))
  local_mocked_bindings(knit_global = function() env, .package = "knitr")
  withr::local_options(list(knitr.in.progress = FALSE))

  sas_engine(list(
    code = "data work.chunk_out; set work.chunk_in; b = a * 2; run;",
    input_data = "chunk_in",
    output_data = "chunk_out"
  ))

  expect_equal(env$chunk_out$b, c(2, 4, 6))
})
