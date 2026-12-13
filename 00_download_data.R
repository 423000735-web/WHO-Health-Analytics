# 00_download_data.R ----------------------------------------------------------
# Downloads D1 (WHO GHO) and D2 (World Bank WDI) into data/raw/ UNEDITED.
# Safe to re-run: files already downloaded are skipped.
# To force a fresh download:  set FORCE_DOWNLOAD=1 in your environment.
source(here::here("scripts", "00_config.R"))
source(here::here("scripts", "helpers.R"))
suppressPackageStartupMessages({ library(httr); library(jsonlite); library(WDI); library(dplyr); library(purrr) })

options(timeout = DOWNLOAD_TIMEOUT)
force_download <- identical(Sys.getenv("FORCE_DOWNLOAD"), "1")
access_date <- Sys.Date()
json_dir <- raw_path("gho_json")
dir.create(json_dir, recursive = TRUE, showWarnings = FALSE)

# ---- D1: WHO GHO OData API --------------------------------------------------------------
# API documentation: https://www.who.int/data/gho/info/gho-odata-api
# If the base URL below stops working, copy the current one from that page.
gho_base <- "https://ghoapi.azureedge.net/api/"

download_gho_indicator <- function(code, name) {
  out <- file.path(json_dir, paste0(code, ".json"))
  if (file.exists(out) && !force_download)
    return(tibble(code = code, name = name, status = "already downloaded",
                  rows = NROW(fromJSON(out)$value), date_accessed = NA))
  resp <- tryCatch(GET(paste0(gho_base, code), timeout(DOWNLOAD_TIMEOUT)), error = function(e) NULL)
  ok <- !is.null(resp) && status_code(resp) == 200
  rows <- NA_integer_
  if (ok) {
    txt <- content(resp, "text", encoding = "UTF-8")
    writeLines(txt, out, useBytes = TRUE)
    rows <- NROW(fromJSON(txt)$value)
    Sys.sleep(0.5)
  }
  tibble(code = code, name = name, status = ifelse(ok, "downloaded", "FAILED - check the code"),
         rows = rows, date_accessed = access_date)
}

download_log <- map2_dfr(gho_indicators$code, gho_indicators$name, download_gho_indicator)
if (file.exists(raw_path("gho_download_log.csv")) && all(is.na(download_log$date_accessed))) {
  message("All GHO files already present: keeping the original access dates in gho_download_log.csv")
} else {
  write.csv(download_log, raw_path("gho_download_log.csv"), row.names = FALSE)
}
print(download_log)
if (any(grepl("FAILED", download_log$status)))
  warning("Some GHO indicators failed. Fix their codes in scripts/00_config.R and re-run.")

# ---- D2: World Bank WDI --------------------------------------------------------------------
wdi_file <- raw_path("d2_worldbank_wdi.csv")

wdi_complete <- function(w) !is.null(w) &&
  all(colSums(!is.na(w[names(wdi_indicators)])) > 0)

download_wdi <- function(max_tries = 3) {
  for (k in seq_len(max_tries)) {
    message("World Bank download, attempt ", k, " of ", max_tries, " ...")
    w <- tryCatch(WDI(country = "all", indicator = wdi_indicators,
                      start = min(D4_YEARS), end = max(D1_YEARS), extra = TRUE),
                  error = function(e) NULL)
    if (wdi_complete(w)) return(w)
    if (k < max_tries) Sys.sleep(10 * k)
  }
  stop("World Bank download incomplete (an indicator came back empty). ",
       "The API is slow or blocked: wait 15 minutes, or try another network.", call. = FALSE)
}

if (file.exists(wdi_file) && !force_download &&
    wdi_complete(read.csv(wdi_file, nrows = 20000))) {
  message("D2 already downloaded and complete: skipping.")
} else {
  wdi_raw <- download_wdi()
  write.csv(wdi_raw, wdi_file, row.names = FALSE)
  message("Saved D2 (", nrow(wdi_raw), " rows). Accessed ", access_date)
}

message("\nNEXT: put your monthly Philippine series in data/raw/d3_timeseries.csv ",
        "(columns `date` and `value`; see scripts/00b_wide_to_long_d3.R if your file is wide). ",
        "Then update data/data_inventory.csv.")
