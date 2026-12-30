# At every start renv compares the installed packages with renv.lock, and to do so reads every
# R file here: 12 to 15 seconds, three times per commit (scripts/hooks). A script does not wait
# for it since patch 0205. A session at the console still gets it, and renv::status() runs it at
# any time.
if (!interactive()) options(renv.config.synchronized.check = FALSE)
source("renv/activate.R")
