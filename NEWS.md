# sasquatch (development version)

- Errors raised by SAS operations while the SAS session is still active are now re-signaled instead of returned silently.
- The source code of `{sas}` chunks is now labelled as SAS, with plain text as the fallback, so Pandoc 3.12 and later (Quarto 1.12 and later) highlight it. Older versions show it as before (#27).
- Added `sas_glue()` to interpolate R values into SAS code. `sas_glue()` mirrors
  the functionality of `glue::glue_sql()` (#32).
- Added a `sas_glue` `knitr` engine, `sas_glue_engine()`, to interpolate R
  values within chunks before running them in SAS (#32).
- The source code of `{sas}` chunks is now labelled as SAS, with plain text as
  the fallback, so Pandoc 3.12 and later (Quarto 1.12 and later) highlight it.
  Older versions show it as before (#27).

# sasquatch 0.1.3

- Tabsets no longer alter each other's states.
- Tabsets properly render in the ropensci docs.

# sasquatch 0.1.1

# sasquatch 0.1.0

## Features

- Added `out.height` and `out.width` arguments to HTML engine. HTML engine now
  returns an htmlwidget (#13)
- Added `capture`, `height`, `width` to `sas_run_string()`. (#13)

## rOpenSci Review Changes

- `configure_saspy()` no longer asks that users type in their SAS ODA username
  and password within the terminal. See `vignette("secrets", "httr")`.
- Dataset used to show `sas_to_r()` in `README.md` changed to `warpbreaks` and
  the variable name of the version of `"sashelp.cars"` was renamed to
  `sas_cars`.
- Fixed typo in `configure_saspy()`. Changed Europe 2 to Europe 1.
- Specified `rlang` imports.
- Added a Code of Conduct.
- A more informative error is now shown when a `reticulate::use_*` function is
  used for an environment without `SASPy` installed. (#11)
- `install_saspy()` now supports conda environments. (#11)
