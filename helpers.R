# helpers.R -------------------------------------------------------------------
# Small shared functions used by the scripts, report.Rmd and dashboard.Rmd.
# Source AFTER 00_config.R:  source(here::here("scripts", "helpers.R"))
suppressPackageStartupMessages({ library(dplyr); library(tibble); library(here) })

# Paths ------------------------------------------------------------------------
raw_path  <- function(...) here("data", "raw", ...)
proc_path <- function(...) here("data", "processed", ...)

# Cleaning log: log$add(step, before, after, reason); log$get() -------------------
new_logger <- function() {
  rows <- list()
  list(
    add = function(step, before, after, reason) {
      rows[[length(rows) + 1]] <<- tibble(
        step = step, rows_before = as.integer(before),
        rows_after = as.integer(after), reason = reason)
      invisible(NULL)
    },
    get = function() bind_rows(rows))
}

# Stop early, with a clear message, if the model variables are not in the data -----
require_vars <- function(d, vars, where = "analysis_data.csv") {
  missing_vars <- setdiff(unique(vars), names(d))
  if (length(missing_vars))
    stop("Not in ", where, ": ", paste(missing_vars, collapse = ", "),
         ". Check Part A (the variable may have been dropped for missing values).", call. = FALSE)
  invisible(TRUE)
}

# Convert income / region columns to factors with fixed levels -----------------------
as_factors <- function(d, region_levels = NULL) {
  d$income <- factor(d$income, levels = INCOME_LEVELS)
  d$who_region <- if (is.null(region_levels)) factor(d$who_region)
                  else factor(d$who_region, levels = region_levels)
  d
}

# Regression error metrics ------------------------------------------------------------
rmse <- function(actual, predicted) sqrt(mean((actual - predicted)^2))
mae  <- function(actual, predicted) mean(abs(actual - predicted))

# Classification metrics from a caret::confusionMatrix object --------------------------
get_metrics <- function(cm) tibble(
  Accuracy    = as.numeric(cm$overall["Accuracy"]),
  Sensitivity = as.numeric(cm$byClass["Sensitivity"]),
  Specificity = as.numeric(cm$byClass["Specificity"]),
  Precision   = as.numeric(cm$byClass["Precision"]))
