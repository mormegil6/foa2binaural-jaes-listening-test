# Paths of the repository and the label of the data in data/. Sourced first by every other script and by the report.
#   data/                 the public dataset (tools/anonymise_sheet_export.py)
#   results/screening/    screening and tests with the rule added to the analysis plan (analysis/analyze_with_added_rule.py,
#                         read only here): the kept sessions of the main analysis
#   results/screening_as_planned/  the same with the plan's rules alone (analysis/analyze_results.py), for the
#                         comparison in the report's section on the deviation from the plan
#   results/R/            R tables and the model cache
#   results/stimuli/      acoustic measures of the stimuli (analysis/stimulus_spectra.py)
#   plots/                figures: vector PDF (cairo_pdf) for the paper, PNG for viewing
# The Python screening output is the single source of truth for which listeners are kept; R does the modelling,
# figures and tables.

# Rscript from a shell without LANG runs in the C locale, where the tables print the minus and degree signs of the
# clip names as <U+2212>; switch the character set to UTF-8 (RStudio already uses it, so this only acts outside it)
if (!isTRUE(l10n_info()[["UTF-8"]]))
  for (loc in c("en_US.UTF-8", "C.UTF-8", "en_GB.UTF-8"))
    if (nzchar(suppressWarnings(Sys.setlocale("LC_CTYPE", loc)))) break

# The repository root: the first folder, going up from this script (when sourced or run with Rscript) or from the
# working directory, that holds rscripts/00_paths.R.
proj_dir <- local({
  marker <- file.path("rscripts", "00_paths.R")
  sourced <- unlist(lapply(sys.frames(), function(f) get0("ofile", envir = f, inherits = FALSE)))
  file_arg <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE))
  starts <- c(if (length(sourced)) dirname(sourced), if (length(file_arg)) dirname(file_arg), getwd())
  found <- NULL
  for (s in starts) {
    d <- normalizePath(s, mustWork = FALSE)
    repeat {
      if (file.exists(file.path(d, marker))) { found <- d; break }
      up <- dirname(d)
      if (up == d) break
      d <- up
    }
    if (!is.null(found)) break
  }
  if (is.null(found)) stop("cannot find the repository root (the folder that holds rscripts/00_paths.R); ",
                           "run from inside the repository", call. = FALSE)
  found
})
stopifnot(file.exists(file.path(proj_dir, "rscripts", "00_paths.R")))

data_dir   <- file.path(proj_dir, "data")
res_dir    <- file.path(proj_dir, "results", "screening")   # Python output, final screening (read only)
plan_dir   <- file.path(proj_dir, "results", "screening_as_planned")   # Python output, plan's rules alone (read only)
r_out_dir  <- file.path(proj_dir, "results", "R")           # R tables, model cache
stim_dir   <- file.path(proj_dir, "results", "stimuli")     # stimulus measures (stimulus_spectra.py)
plot_dir   <- file.path(proj_dir, "plots")                  # figures
values_tex <- file.path(proj_dir, "results", "latex_values.tex")
for (d in c(r_out_dir, plot_dir)) dir.create(d, recursive = TRUE, showWarnings = FALSE)

ratings_csv        <- file.path(data_dir, "ratings.csv")         # row order = presentation order within a session
quest_csv          <- file.path(data_dir, "questionnaire.csv")
sessions_csv       <- file.path(data_dir, "sessions.csv")
session_counts_csv <- file.path(data_dir, "session_counts.csv")
local({
  need <- c(ratings_csv, quest_csv, sessions_csv, session_counts_csv)
  if (any(!file.exists(need)))
    stop("missing in data/: ", paste(basename(need[!file.exists(need)]), collapse = ", "), call. = FALSE)
})

# Data collection ended on 2026-11-23 at 09:18 CET (results endpoint closed); data/ holds the final export, so the
# report has no interim note.
collection_end <- as.Date("2026-11-23")
data_final     <- TRUE

# Label of the data for report titles: the period in which the published sessions were completed
collection_dates <- local({
  sc <- utils::read.csv(session_counts_csv, colClasses = "character")
  d  <- sc$value[sc$variable == "collection_date"]
  setNames(as.Date(d), sc$level[sc$variable == "collection_date"])
})
data_label <- sprintf("sessions completed %s to %s", collection_dates[["first"]], collection_dates[["last"]])
