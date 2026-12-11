test_that("parse_data_spec() puts plain names in WORK", {
  expect_equal(parse_data_spec(NULL), list())
  expect_equal(parse_data_spec("a"), list(WORK = "a"))
  expect_equal(parse_data_spec("a, b ,c"), list(WORK = c("a", "b", "c")))
  expect_equal(parse_data_spec(c("a", "b,c")), list(WORK = c("a", "b", "c")))
  expect_equal(parse_data_spec(c("a", "a")), list(WORK = "a"))
  expect_equal(parse_data_spec(""), list())
  expect_equal(parse_data_spec(list("a", "b")), list(WORK = c("a", "b")))
})

test_that("parse_data_spec() maps librefs to tables", {
  expect_equal(
    parse_data_spec(list(WORK = c("a", "b"), mylib = "c, d")),
    list(WORK = c("a", "b"), mylib = c("c", "d"))
  )
  expect_equal(
    parse_data_spec(c(WORK = "a", mylib = "b")),
    list(WORK = "a", mylib = "b")
  )
  # repeated librefs are merged and de-duplicated
  expect_equal(
    parse_data_spec(list(WORK = "a", WORK = c("a", "b"))),
    list(WORK = c("a", "b"))
  )
  expect_equal(parse_data_spec(list(WORK = character())), list())
})

test_that("parse_data_spec() mixes unnamed entries (WORK) and named librefs", {
  # what YAML gives for `- t1` followed by `mylib: [t2]`
  expect_equal(
    parse_data_spec(list("t1", list(mylib = c("t2", "t3")))),
    list(WORK = "t1", mylib = c("t2", "t3"))
  )
  # a YAML sequence under a libref
  expect_equal(
    parse_data_spec(list(WORK = list("a", "b"))),
    list(WORK = c("a", "b"))
  )
})

test_that("parse_data_spec() rejects unsupported input", {
  expect_error(parse_data_spec(1), "must be a string")
  expect_error(parse_data_spec(list(WORK = 1)), "must be a string")
  expect_error(parse_data_spec(list(WORK = list(a = "x"))), "must be a string")
  expect_error(parse_data_spec(TRUE, "output_data"), "output_data")
})

test_that("get_data_option() accepts all spellings", {
  expect_equal(get_data_option(list(input_data = "a"), "input"), "a")
  expect_equal(get_data_option(list(`input-data` = "a"), "input"), "a")
  expect_equal(get_data_option(list(input.data = "a"), "input"), "a")
  expect_equal(get_data_option(list(`output-data` = "b"), "output"), "b")
  expect_null(get_data_option(list(input_data = "a"), "output"))
  expect_null(get_data_option(list(), "input"))
})

test_that("in-chunk `*|` YAML options parse to the supported shapes", {
  parse <- function(code) xfun::divide_chunk("sas", code)$options
  opts <- parse(c(
    "*| input-data: [a, b];",
    "*| output-data:;",
    "*|   WORK: [t1, t2];",
    "*|   mylib: t3;",
    "",
    "data work.t1; run;"
  ))
  expect_equal(
    parse_data_spec(opts[["input-data"]]),
    list(WORK = c("a", "b"))
  )
  expect_equal(
    parse_data_spec(opts[["output-data"]]),
    list(WORK = c("t1", "t2"), mylib = "t3")
  )

  opts <- parse(c(
    "*| output-data:;",
    "*|   - t1;",
    "*|   - mylib: [t2];",
    "",
    "run;"
  ))
  expect_equal(
    parse_data_spec(opts[["output-data"]]),
    list(WORK = "t1", mylib = "t2")
  )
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
  env$c <- data.frame(z = 1L)
  local_mocked_bindings(knit_global = function() env, .package = "knitr")

  sent <- list()
  local_mocked_bindings(
    sas_from_r = function(x, table_name, libref = "WORK", ...) {
      sent[[paste(libref, table_name, sep = ".")]] <<- x
      invisible(x)
    }
  )

  stage_input_data("a, b")
  expect_named(sent, c("WORK.a", "WORK.b"))
  expect_equal(sent$WORK.a, env$a)
  expect_equal(sent$WORK.b, env$b)

  sent <- list()
  stage_input_data(list(WORK = "a", mylib = c("b", "c")))
  expect_named(sent, c("WORK.a", "mylib.b", "mylib.c"))
  expect_equal(sent$mylib.c, env$c)
})

test_that("collect_output_data() assigns SAS tables into the knit environment", {
  env <- new.env()
  env$res <- "old"
  local_mocked_bindings(knit_global = function() env, .package = "knitr")
  local_mocked_bindings(
    sas_table_exists = function(...) TRUE,
    sas_to_r = function(table_name, libref = "WORK") {
      data.frame(name = table_name, libref = libref)
    }
  )

  collect_output_data(c("res", "other"))

  expect_equal(env$res, data.frame(name = "res", libref = "WORK"))
  expect_equal(env$other, data.frame(name = "other", libref = "WORK"))
})

test_that("collect_output_data() reads from the requested library", {
  env <- new.env()
  local_mocked_bindings(knit_global = function() env, .package = "knitr")
  checked <- character()
  local_mocked_bindings(
    sas_table_exists = function(table_name, libref = "WORK") {
      checked <<- c(checked, paste(libref, table_name, sep = "."))
      TRUE
    },
    sas_to_r = function(table_name, libref = "WORK") {
      data.frame(libref = libref)
    }
  )

  collect_output_data(list(WORK = "a", sashelp = "cars"))

  expect_equal(checked, c("WORK.a", "sashelp.cars"))
  expect_equal(env$a$libref, "WORK")
  expect_equal(env$cars$libref, "sashelp")
})

test_that("collect_output_data() errors if the table was not created", {
  env <- new.env()
  local_mocked_bindings(knit_global = function() env, .package = "knitr")
  local_mocked_bindings(sas_table_exists = function(...) FALSE)

  expect_error(collect_output_data("missing"), "does not exist")
  expect_error(
    collect_output_data(list(mylib = "missing")),
    "mylib"
  )
  expect_false(exists("missing", envir = env, inherits = FALSE))
})

test_that("collect_output_data() rejects a table name used in two libraries", {
  env <- new.env()
  local_mocked_bindings(knit_global = function() env, .package = "knitr")
  local_mocked_bindings(sas_table_exists = function(...) TRUE)

  expect_error(
    collect_output_data(list(WORK = "a", mylib = "a")),
    "more than one library"
  )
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

  # Quarto-style option names from `*|` YAML comments
  calls <- character()
  options <- list(code = "run;", `input-data` = "a", `output-data` = "b")
  sas_engine(options)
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

test_that("check_chunk_options_parsed() catches option lines left in the code", {
  parse <- function(code) {
    xfun::divide_chunk("sas", code)
  }
  code <- c("%let a = 1;", "run;")

  # a blank line, or a line that does not end in `;`, ends the options
  for (sep in list("", "/* setup */")) {
    parts <- parse(c("*| output-data:;", "*|   WORK: t1;", sep, code))
    expect_no_error(check_chunk_options_parsed(list(code = parts$code)))
  }
  expect_no_error(check_chunk_options_parsed(list(code = code)))
  expect_no_error(check_chunk_options_parsed(list(code = character())))

  # without one, knitr stops after the first option line
  skip_if(
    identical(
      parse(c("*| output-data:;", "*|   WORK: t1;", code))$options[["output-data"]],
      list(WORK = "t1")
    ),
    "xfun already reads all the option lines"
  )
  parts <- parse(c("*| output-data:;", "*|   WORK: t1;", code))
  expect_error(
    check_chunk_options_parsed(list(code = parts$code)),
    "did not read all"
  )
})

test_that("check_chunk_options_parsed() catches an option line missing its `;`", {
  # knitr then ends the options at the next line that has one
  parts <- xfun::divide_chunk(
    "sas",
    c(
      "*| echo: true",
      "*| output-data:;",
      "*|   WORK: t1;",
      "%let a = 1;",
      "run;"
    )
  )
  expect_error(
    check_chunk_options_parsed(list(code = parts$code)),
    "did not read all"
  )
})

test_that("sas_engine() refuses a chunk whose option lines leaked into the code", {
  local_mocked_bindings(sas_engine_run = function(options) "ran")
  leaked <- list(code = c("*|   WORK: t1;", "run;"), eval = FALSE)
  expect_error(sas_engine(leaked), "did not read all")
  expect_equal(sas_engine(list(code = "run;", eval = FALSE)), "ran")
})
