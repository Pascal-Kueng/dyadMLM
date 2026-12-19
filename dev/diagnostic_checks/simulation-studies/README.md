# Partner-dependence studies

These studies assess descriptive predictive checks, not calibrated significance
tests. Each study has its own script folder and compact tables in `report-data/`.
Public report sources stay in `vignettes/articles/`.

| Folder | Purpose | Report |
| --- | --- | --- |
| [family-comparison](family-comparison/run.R) | Raw versus model-centred correlation checks across response families | [Full report](../../../vignettes/articles/partner-dependence-simulation.Rmd) |
| [covariance-pooling](covariance-pooling/run.R) | Gaussian composition checks and model comparison | [Full report](../../../vignettes/articles/covariance-pooling.Rmd) |
| [generalized-covariance-pooling](generalized-covariance-pooling/run.R) | Screen families, then compare pooled and full latent covariance | [Full report](../../../vignettes/articles/covariance-pooling.Rmd) |
| [pooling-coverage](pooling-coverage/run.R) | Interval coverage when one covariance is pooled across compositions of unequal size | [Full report](../../../vignettes/articles/covariance-pooling.Rmd) |
| [ild-partner-dependence](ild-partner-dependence/run.R) | Member-mean and same-occasion checks under correct and restricted longitudinal models | [Full report](../../../vignettes/articles/ild-partner-dependence.Rmd) |
| [mixed-apim-recovery](mixed-apim-recovery/README.md) | Fixed-effect and covariance recovery for mixed-composition Gaussian APIMs | [Recovery report](../../vignettes/articles/mixed-apim-recovery.Rmd) |
| [distribution-checks](distribution-checks/run.R) | Residual and outcome flags, pooled versus role checks, and paired PIT centring | [Report](../../../vignettes/articles/distribution-checks.Rmd) |
| [validation](validation/validation.R) | Earlier sensitivity studies and focused fitting checks | [Recorded findings](validation/results-summary.md) |

[Shared family generators](shared/family-margins.R) are used by both family studies.
The separate [family checks](../README.md#validation) and package tests check
implementation details such as category scoring and fitted-row alignment.

## Saved results and reproduction

Run commands below from the repository root. Limit numerical libraries to one
thread per worker, and use at most ten workers across jobs. On Windows, use one
worker. Seeds do not depend on worker count.

```sh
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
```

Git keeps the scripts, report sources, and compact aggregate tables under
`report-data/<study>/`. Local outputs under `results/` are ignored, including
checkpoints, logs, archives, and local libraries. Rendered files are ignored too.
Checkpoints save per-dataset statistics, fit diagnostics, and seeds, plus covariance
recovery for screening. They do not save complete fitted model objects.

The family comparison and covariance studies resume saved runs. Reports rebuild
from exported tables without refitting. New diagnostics may require refitting;
changes to the study design require a new run. Failed fits remain recorded and
are excluded from check rates. Reference simulations keep fitted parameters fixed.
Reported rate intervals are 95% Wilson intervals.

## Residual and outcome checks

One run covers 44 conditions with 500 datasets and 1,000 reference simulations
per dataset:

- Main conditions at 40, 100, and 400 dyads with dyad SD 0.6. Gaussian: correct
  specification, two omitted role mean differences, and two role SD ratios.
  Counts: correct NB2 models, two amounts of NB2 overdispersion fitted as
  Poisson, and two omitted zero-inflation probabilities.
- Correct Gaussian and NB2 models with dyad SD 1.2 at 100 and 400 dyads, and
  three severe mismatches with the same dyad SD and sample sizes: an omitted
  partner effect, a residual SD of exp(actor predictor - 1), and NB2 size 1
  fitted as Poisson.
- Correct five-category ordinal models at 100 and 400 dyads: the Gaussian
  model's predictors and dyad effect, without intercept, scaled by pi/sqrt(3),
  plus standard logistic noise, cut at -3.05, -1.23, 1.23, and 3.05 (about
  10/20/40/20/10%).
- Gaussian longitudinal data with 100 dyads, six occasions, and person-specific
  AR(1) processes, with a correct model or omitted role means of +/-0.2.

All fitted models keep actor and partner effects and a shared dyad intercept,
apart from the omitted partner effect. Each fit records the actor and partner
estimates, SEs, and 95% Wald coverage. Every dataset is checked pooled (with
`dyad`) and by role, both with actor and partner predictor pages. The default
residual check and the same check without centring share their data, fitted
model, simulation bank, and PIT seed. Ordinal PIT residuals are never centred,
so ordinal models have no uncentred copy. Outcome checks reuse the same bank.
Correct Gaussian and NB2 models also use a separate known-parameter reference,
evaluated regardless of fitting success.

Rates describe individual panels and two unions of numerical flags: `any`
without and `any_pages` with the predictor pages, for each check and both
checks, pooled or in either role. The unions have no promised 5% false-alarm
rate. Ordinal category ranges (`category_any`) are reported separately and
never enter a union. The ECDF display has no numerical flag rule.

```sh
Rscript dev/diagnostic_checks/simulation-studies/distribution-checks/check.R
OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 FLEXIBLAS_NUM_THREADS=1 \
  Rscript dev/diagnostic_checks/simulation-studies/distribution-checks/run.R 500 1000 9 run
```

Arguments are datasets per condition, reference simulations, workers, and `run`
or `summarise`. An optional fifth argument selects comma-separated condition
numbers, in the order they start. Starting the slowest conditions first (43,
18, 34, 32, 44, ...) shortens the run. Without the thread limits, the
longitudinal AR(1) fits can stall. Dataset seeds are 1,210,000,000 + 100,000 x
condition + dataset; simulation, known-parameter, and PIT seeds add 10,000,000,
20,000,000, and 30,000,000. Seeds do not depend on workers or selection.
Checkpoints save every five datasets under
`results/distribution-checks/<settings>/`; rerun the same command to resume.
Changed generators or package code (roxygen lines excepted) or software
versions require archiving the old run before restarting. The full run takes
about 100 CPU hours, or about 11 hours with nine workers.

For a short workflow check, use `3 1000 8 run`. This is a pilot, not evidence of
precise flag rates. `summarise` updates tables without fitting.
Only a complete 500-by-1,000 run exports public tables to
`report-data/distribution-checks/`: conditions, summary, paired comparison,
fits, inference, largest-deviation ties, source hashes, and session information.
The session information is written before glmmTMB loads, so it omits glmmTMB and
TMB. This run used glmmTMB 1.1.15 from GitHub (commit `93c77471`, with
`ordinal()`) and TMB 1.9.25.

Saved checkpoints contain per-dataset flags, scalar limits, seeds, warnings,
errors, fitting diagnostics, and actor and partner estimates, without fitted
models or simulation matrices. Rates exclude failed fits and checks without
retry; unavailable statistics do not count as agreement. Longitudinal
conditions evaluate these marginal checks under time dependence, not their
ability to detect serial-correlation errors.

Earlier runs recorded panels that the package no longer shows (the PIT
histogram, outlier count, count category bars, and PIT distance patterns).
Their scripts and tables are in the history of PR #77: the main study and its
add-on at commit `0ceacd4c`, and a confirmation run at commit `fc2276ff`. The
current panels were chosen from those runs. This run uses new seeds.

## Gaussian covariance pooling

Both models use the package's data preparation and covariance terms, with the
same correctly specified, distinguishable fixed effects. Five settings cover
correct pooling, two sizes of role SD differences, and two sizes of correlation
differences between compositions. All retain the same pooled population variance
and covariance. Samples contain 40, 60, 100, 200, or 400 dyads. A further 100-dyad
setting contains 20 female-female, 60 female-male, and 20 male-male dyads.

```sh
Rscript dev/diagnostic_checks/simulation-studies/covariance-pooling/run.R 1000 1000 4 run
```

Arguments are datasets per condition, reference simulations per fit, workers, and
`run` or `summarise`; the command shows the defaults. Progress is saved every ten
datasets under `results/covariance-pooling/`. `summarise` refreshes tables without
refitting. A complete default run exports four tables to
`report-data/covariance-pooling/` and renders the standalone report.

For a short development run, use `5 1000 4 run`. Render the report source with
`rmarkdown::render()` and its absolute output directory as `gaussian_directory`.
Treat those results as preliminary.

## Generalized covariance pooling

This study is complete. The [screen](generalized-covariance-pooling/screen-families.R) used
50 datasets per setting at 40, 100, and 400 dyads. It covers correct pooling,
a latent role SD ratio of 1.5, and latent correlations of -0.1, 0.3, and 0.7 across
compositions. Both fitted models retain dependence and distinguishable fixed effects.

Selection requires at least 90% usable fits for both models in every setting at
400 dyads. Across the full model's compositions and settings, median relative
variance bias must be at most 25%, median absolute relative variance error at most
50%, and absolute median correlation bias at most 0.15. Passing these practical
criteria does not guarantee reliable fitting in other settings.

Ordinal-probit and skew-normal models are excluded before numerical screening.
The full latent structure leaves the ordinal scale unidentified. For skew-normal
responses, Gaussian variation can move between the response distribution and
latent effects. These limits concern this parameterization, not package support.

```sh
Rscript dev/diagnostic_checks/simulation-studies/generalized-covariance-pooling/screen-families.R 50 10
Rscript dev/diagnostic_checks/simulation-studies/generalized-covariance-pooling/check.R
Rscript dev/diagnostic_checks/simulation-studies/generalized-covariance-pooling/run.R 500 1000 10
```

The [known-parameter check](generalized-covariance-pooling/check.R) compares the
generators' response moments with native glmmTMB simulations. The main study uses
fresh seeds, 500 datasets per condition, 1,000 reference simulations per fitted
model, and the same three sample sizes. It checks pooled and full models across
all five covariance settings. Family dispersion, where present, is estimated in
both. Flags concern response summaries, so their direction is not inferred from
latent covariance changes.

Screening saves progress every five datasets. The main study runs one batch of
datasets at a time, up to the worker count, and saves each completed batch.
Screening tables go to
`report-data/generalized-covariance-screening/`; main-study tables go to
`report-data/generalized-covariance-pooling/` only after the complete default run,
which also renders the local report. The [helpers](generalized-covariance-pooling/helpers.R) reuse Gaussian preparation
and the shared family generators. Bell requires `gsl`. Tweedie results
used the isolated sampler repair described below.

## Pooling coverage

Two exchangeable compositions of unequal size, with Gaussian, cross-sectional
outcomes. Closed-form maximum likelihood replaces glmmTMB fits, so the run takes
seconds. The [glmmTMB check](pooling-coverage/check-glmmTMB.R) compares the closed
forms with glmmTMB and `compare_nested_models()` on five datasets.

```sh
Rscript dev/diagnostic_checks/simulation-studies/pooling-coverage/run.R
Rscript dev/diagnostic_checks/simulation-studies/pooling-coverage/check-glmmTMB.R
```

Both scripts write their tables to `report-data/pooling-coverage/`.

## Longitudinal partner-dependence checks

This study checks member means and same-occasion deviations separately. Gaussian,
Poisson and ordinal settings cover correct models and omitted partner covariance.
Gaussian settings also impose equal occasion variances or omit serial dependence.
Zero-covariance Gaussian, Poisson and ordinal settings check false alarms under a true
restriction. Lagged-outcome Gaussian and NB2 models are practical sensitivity
analyses, not clean calibration controls. See the [design](../ild-partner-dependence-plan.md#7-validation-after-implementation-once).

```sh
Rscript dev/diagnostic_checks/simulation-studies/ild-partner-dependence/check.R
Rscript -e 'source("dev/diagnostic_checks/simulation-studies/ild-partner-dependence/run.R"); run_occasion_study(500L, 1000L, 10L, "run")'
Rscript -e 'source("dev/diagnostic_checks/simulation-studies/ild-partner-dependence/run.R"); run_occasion_study(500L, 1000L, 10L, "summarise")'
```

`check.R` checks the generator and study bookkeeping. The runner's arguments are
datasets per cell, reference simulations per fit, workers, and
`run` or `summarise`. The defaults are shown. Use `2L, 200L, 10L, "run"` for a short
pilot. Run from a fixed checkout. Rerun the same command to resume saved blocks.
Changed simulation code or settings require a new output directory.

Results go to `results/ild-partner-dependence/<datasets>-datasets-<draws>-draws/`.
Only a complete default run exports the six tables to
`report-data/ild-partner-dependence/`: cells, statistic flags, figure flags, fit
diagnostics, parameter recovery and response-scale effect sizes. Flags under the
rank limits are computed from saved counts, and flags under the earlier quantile
limits from saved limits.
[serial-recovery.R](ild-partner-dependence/serial-recovery.R) rereads the saved
checkpoints and writes `serial-recovery.csv`, the stable-correlation estimates of
the model without AR at φ = 0.7:

```sh
Rscript dev/diagnostic_checks/simulation-studies/ild-partner-dependence/serial-recovery.R dev/diagnostic_checks/simulation-studies/results/ild-partner-dependence/500-datasets-1000-draws
```

[consequences.R](ild-partner-dependence/consequences.R) is a separate Gaussian
run for the article's section on flags and estimates. It uses 50 or 200 dyads
and 14 complete occasions. It varies one feature at a time: stable correlation
(0, .1, .2, .4), occasion correlation (0, .1, .2, .3) or the ratio of occasion
SDs (1, 1.1, 1.25, 1.5). Each dataset fits the full model and the matching
restriction. `check-consequences.R` checks the generator.

```sh
Rscript dev/diagnostic_checks/simulation-studies/ild-partner-dependence/check-consequences.R
Rscript -e 'source("dev/diagnostic_checks/simulation-studies/ild-partner-dependence/consequences.R"); run_consequences(500L, 1000L, 10L, "run")'
Rscript dev/diagnostic_checks/simulation-studies/ild-partner-dependence/paired-inference.R dev/diagnostic_checks/simulation-studies/results/ild-partner-dependence-consequences/500-datasets-1000-draws
```

Results go to `results/ild-partner-dependence-consequences/<datasets>-datasets-<draws>-draws/`.
Only a complete default run exports five tables to
`report-data/ild-partner-dependence-consequences/`: conditions, inference,
statistic flags, figure flags and fit diagnostics.
[paired-inference.R](ild-partner-dependence/paired-inference.R) rereads the
saved checkpoints and writes `paired-inference.csv`, the coverage change of the
restricted model on datasets where both fits are usable.

Render the saved results without rerunning simulations:

```r
rmarkdown::render("vignettes/articles/ild-partner-dependence.Rmd")
# For a pilot, pass its absolute results directory:
# params = list(output_directory = "/absolute/path/to/pilot/results")
```

## Raw versus model-centred checks

This completed study covers 20 supported families, zero-inflated Poisson, and
hurdle NB2. Both checks use the same fitted model and reference simulations. Only
subtraction of fixed-effect predictions differs. Actor and partner effects are
0.5 and 0.3, with standard normal predictors correlated at 0.3. Models include
these effects but omit the remaining partner dependence.

The [generators](shared/family-margins.R) calibrate residual correlations of
0, 0.10, 0.30, and 0.50 after subtracting the true conditional response means.
Independent calibration checks are saved. Ordinal outcomes use category scores;
zero-inflated and hurdle outcomes include zeros. Sample sizes are 20, 40, 60, 80,
100, 150, 200, 300, 400, 500, and 1,000 dyads.

For positive correlations, detection requires exceeding the reference's 97.5th
percentile. Opposite-direction flags are reported separately. At zero correlation,
either tail counts as a false alarm. The 5% plot line is a benchmark, not a
promised rate. The study also records paired differences and fitting failures.

```sh
Rscript dev/diagnostic_checks/simulation-studies/family-comparison/run.R 500 1000 8 run
Rscript dev/diagnostic_checks/simulation-studies/family-comparison/run.R 500 1000 8 plot
```

Arguments are datasets per condition, reference simulations per fit, workers,
`run` or `plot`, and optional comma-separated families, such as
`gaussian,nbinom2,zi_poisson,hurdle_nbinom2`. The first command shows the defaults.
Progress is saved every 25 datasets under `results/family-comparison/<settings>/`.
`plot` redraws saved results. Full runs require `gsl` and glmmTMB with `ordinal()`.
COM-Poisson settings can be slow.

A complete default run exports four tables to `report-data/family-comparison/`
and renders the report and the [vignette draft](../partner-dependence-vignette-draft.Rmd). The folder also contains
[plotting](family-comparison/plot.R), [summarising](family-comparison/summarise.R),
and [export](family-comparison/export-report-data.R) helpers.

## Rebuild completed reports

After changing text or plots, rebuild from the compact tables without simulations:

```r
pkgdown::build_article("articles/partner-dependence-simulation")
pkgdown::build_article("articles/covariance-pooling")
pkgdown::build_article("articles/ild-partner-dependence")
pkgdown::build_article("articles/distribution-checks")
```

After updating saved family-comparison results, first refresh its exported tables:

```sh
Rscript dev/diagnostic_checks/simulation-studies/family-comparison/export-report-data.R
```

More reference simulations refine each fit's reference range. More generated
datasets improve the precision of the plotted flag rates. They serve different
purposes; the family study uses 1,000 and 500, respectively.

## Tweedie simulation repair

The family comparison used glmmTMB commit
`93c774717c0f10b600c25dd21f393d03155efc3f`. Four Tweedie conditions stalled when
fitted power approached 2 because the sampler added millions of Gamma draws per
response. The two-line [patch](family-comparison/tweedie-sampler.patch) replaces
that sum with one Gamma draw with its shape multiplied by the number of terms,
matching TMB 1.9.25. The distribution and fitting code are unchanged, but random
realizations differ.

The remaining 1,450 datasets in those conditions used the repair; completed
results were retained. Checks confirmed unchanged estimates and expected response
moments and zero probabilities. Resumed repetition ranges and validation results
are saved in `results/family-comparison/tweedie-repair/`.

To build the repair separately, with TMB 1.9.25 and glmmTMB build dependencies:

```sh
study_directory="$PWD/dev/diagnostic_checks/simulation-studies"
tweedie_library="$study_directory/results/tweedie-library"
mkdir -p "$tweedie_library"
git clone https://github.com/glmmTMB/glmmTMB.git "$study_directory/results/tweedie-source"
git -C "$study_directory/results/tweedie-source" checkout 93c774717c0f10b600c25dd21f393d03155efc3f
patch -d "$study_directory/results/tweedie-source" -p1 < "$study_directory/family-comparison/tweedie-sampler.patch"
R CMD INSTALL --library="$tweedie_library" "$study_directory/results/tweedie-source/glmmTMB"
R_LIBS="$tweedie_library" Rscript dev/diagnostic_checks/simulation-studies/family-comparison/run.R 500 1000 10 run tweedie
```

`R_LIBS` selects this repair without replacing the normal installation. The saved
study combines both samplers, so a fresh run will not reproduce every draw exactly.

## Earlier validation and fitting examples

The retained [sensitivity study](validation/sensitivity.R) uses intercept-only
Gaussian, NB2, ordinal, and lognormal models at 50, 200, and 1,000 dyads. Defaults
remain 200 datasets and 499 reference simulations to reproduce earlier results.
Copula correlations are -0.25, 0, 0.10, 0.25, and 0.50. Separate SD settings use
second/first ratios of 1.10, 1.25, and 1.50 with independent partners; one combined
setting uses correlation 0.25 and ratio 1.25.

Before changing the second SD, Gaussian responses have mean 0 and SD 1; NB2 and
lognormal responses have mean 3 and SD 2. Ordinal scores have mean 2.5 and SD 0.8.
Correlated normal draws are transformed to these distributions. Copula correlation
usually differs from response correlation. Checks use raw responses and first/second
roles. These intercept-only settings are not directly comparable with the family
study above. New runs save all six summary statistics.

```sh
Rscript dev/diagnostic_checks/simulation-studies/validation/sensitivity.R 200 499 4
Rscript dev/diagnostic_checks/simulation-studies/validation/sensitivity.R 200 499 4 plot
Rscript dev/diagnostic_checks/simulation-studies/family-comparison/check.R
Rscript dev/diagnostic_checks/simulation-studies/validation/validation.R 20 199 200
Rscript dev/diagnostic_checks/simulation-studies/validation/fitting-examples/ordinal.R
Rscript dev/diagnostic_checks/simulation-studies/validation/fitting-examples/lognormal.R
```

For sensitivity, `plot` refreshes saved summaries without refitting. Fits with
convergence or Hessian problems are excluded without retry. Absent ordinal
categories are recorded as study exclusions. Warnings and undefined draws remain
saved. With 200 datasets, the maximum Monte Carlo SE is about 3.5 percentage points.

`validation.R` takes datasets, reference simulations, and dyads; defaults are shown
above. It checks known-parameter references, Gaussian covariance restrictions,
and omission of response and zero-component dyad effects. These short runs check
behavior, not precise flag rates. Fitting examples use one original dataset and
shared random draws. Ordinal fitting requires the `ordinal` package. These examples
illustrate fitting discrepancies without establishing their frequency.

Validation and fitting examples replace outputs for the same settings. Historical
results and retired scripts remain in ignored archives
`results/before-consolidation-20260921.tar.gz` and
`results/before-apim-retirement-20260923.tar.gz`. Their contents were verified before
cleanup. See [recorded findings](validation/results-summary.md) for context.
