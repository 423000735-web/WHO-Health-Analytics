# 00c_extract_d3_psa_cpi.R ----------------------------------------------------
# Builds D3 from the full PSA OpenSTAT download "Consumer Price Index for All
# Income Households by Commodity Group (2018=100)".
# Keeps ONE series: national (PHILIPPINES) x one commodity group (default: Health),
# drops the annual-average ("Ave") columns, and writes data/raw/d3_timeseries.csv
# with columns `date` and `value`. The original download is not changed.
#
# Usage (from the project root):
#   Rscript scripts/00c_extract_d3_psa_cpi.R
#   Rscript scripts/00c_extract_d3_psa_cpi.R data/raw/other_file.csv "^06 - "
# Base R only: no extra packages needed.

args   <- commandArgs(trailingOnly = TRUE)
input  <- if (length(args) >= 1) args[1] else "data/raw/psa_cpi_all_income_2018.csv"
com_rx <- if (length(args) >= 2) args[2] else "^06 - "      # COICOP division 06 = Health
output <- "data/raw/d3_timeseries.csv"
if (!file.exists(input)) stop("File not found: ", input, ". Run this from the project root (the pc25-m3-group folder).")

# Keep only the header line and the national rows before parsing (the file is large).
# PSA's export can start with a title line, so find the header: the line that holds "2018 Jan".
all_lines <- readLines(input, encoding = "UTF-8", warn = FALSE)
all_lines[1] <- sub("^\ufeff", "", all_lines[1])
h <- grep("[0-9]{4} Jan", head(all_lines, 30))[1]
if (is.na(h)) stop("Could not find the header line (the one containing \"2018 Jan\") in the first 30 lines of ", input)
if (h > 1) message("Skipping ", h - 1, " line(s) before the header, e.g.: ", substr(all_lines[1], 1, 80))
body  <- all_lines[-seq_len(h)]
lines <- c(all_lines[h], body[grepl('^"?PHILIPPINES"?,', body, ignore.case = TRUE)])
rm(all_lines, body)
if (length(lines) < 2) stop("No rows starting with PHILIPPINES were found in ", input)

# The header line can have FEWER fields than the data rows (PSA's export may leave out the
# names of the first two columns), so read everything as plain rows and split header/data here.
nf <- count.fields(textConnection(lines), sep = ",", quote = '"', blank.lines.skip = FALSE)
nh <- nf[1]; nd <- max(nf[-1]); offset <- nd - nh
if (offset < 0) stop("Header has more fields (", nh, ") than the data rows (", nd, "). Send me the first lines of the file.")
message("Header fields: ", nh, " | data fields: ", nd, " | offset: ", offset)
x <- read.csv(text = lines, header = FALSE, colClasses = "character", fill = TRUE,
              col.names = paste0("V", seq_len(max(nf))), stringsAsFactors = FALSE)
rm(lines)
hdr  <- trimws(unlist(x[1, seq_len(nh)], use.names = FALSE))   # header names
dat  <- x[-1, , drop = FALSE]                                  # data rows (columns 1-2 = location, commodity)
geo  <- trimws(dat[[1]]); com <- trimws(dat[[2]])

hit <- which(toupper(geo) == "PHILIPPINES" & grepl(com_rx, com))
if (length(hit) != 1) {
  cand <- unique(com[toupper(geo) == "PHILIPPINES" & grepl("HEALTH", com, ignore.case = TRUE)])
  stop("Expected exactly 1 national row matching '", com_rx, "' but found ", length(hit), ".\n",
       "National commodity labels containing 'HEALTH':\n  ", paste(cand, collapse = "\n  "),
       "\nRe-run with the right pattern, e.g. Rscript scripts/00c_extract_d3_psa_cpi.R ",
       input, ' "^06 - "')
}
message("Using series: ", geo[hit], " | ", com[hit])

# Monthly header names look like "2018 Jan"; "2018 Ave" (annual average) is ignored.
# Header names line up with the data columns from the right-hand side (offset columns to the left).
pos  <- grep(paste0("^[0-9]{4} (", paste(month.abb, collapse = "|"), ")$"), hdr)
yr   <- as.integer(substr(hdr[pos], 1, 4))
mo   <- match(substr(hdr[pos], 6, 8), month.abb)
raw  <- unlist(dat[hit, pos + offset], use.names = FALSE)
val  <- suppressWarnings(as.numeric(gsub(",", "", raw)))      # ".." (not yet published) becomes NA

out <- data.frame(date = as.Date(sprintf("%04d-%02d-01", yr, mo)), value = val)
out <- out[order(out$date), ]
if (all(is.na(out$value))) stop("Every month is NA: the columns are probably misaligned. Send me the first lines of the file.")
last_ok <- max(which(!is.na(out$value)))                      # drop unpublished months at the END
out <- out[seq_len(last_ok), ]
if (anyNA(out$value)) warning(sum(is.na(out$value)), " month(s) inside the series have no value: ",
                              paste(format(out$date[is.na(out$value)]), collapse = ", "))
if (nrow(out) < 48) stop("Only ", nrow(out), " months: D3 needs at least 48.")

write.csv(out, output, row.names = FALSE)
message("Wrote ", output, ": ", nrow(out), " months, ", format(min(out$date)), " to ", format(max(out$date)))
message("First value ", round(out$value[1], 2), " (a 2018=100 index should start near 100); last value ", round(out$value[nrow(out)], 2))