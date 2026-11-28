## Test environments

* Fedora Linux 44, R 4.6.1 (2026-06-24), `R CMD check --as-cran`
* GitHub Actions: macOS R-release; Windows R-release; Ubuntu R-oldrel,
  R-release, and R-devel

## R CMD check results

0 errors | 0 warnings | 0 notes

## Reverse dependencies

There are currently no reverse dependencies.

## Release summary

This is a bug-fix release, one month after 0.3.0. It fixes cases in which data
preparation gave wrong values or labels without an error, and
`simulate_dyad_responses()` now stops for REML fits, for which its predictions
did not match the model. `recover_exchangeable_covariance()` gains warnings and
a message for results that are easy to misread.
