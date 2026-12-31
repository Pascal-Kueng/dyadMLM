# Changelog

## dyadMLM (development version)

- [`simulate_dyad_responses()`](https://pascal-kueng.github.io/dyadMLM/reference/simulate_dyad_responses.md)
  and the predictive checks now support
  [`binomial()`](https://rdrr.io/r/stats/family.html) models with one
  0/1 outcome per row (numeric, logical, or a two-level factor). The
  outcome check shows bars for 0 and 1. Grouped binomial responses and
  proportions remain unsupported
  ([\#78](https://github.com/Pascal-Kueng/dyadMLM/issues/78)).

- [`recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md)
  now adds up all random effects of a dyad. You can leave out or split
  shared and difference blocks (a warning lists what is missing)
  ([\#176](https://github.com/Pascal-Kueng/dyadMLM/issues/176)).

  - A new argument `dyad` is now required, e.g.,
    `recover_exchangeable_covariance(model, dyad = coupleID)`.
  - `block_pairings` was removed. The function does not need it anymore.
    Only if your member contrasts don’t come from
    [`prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md),
    name them in `member_contrast`.
  - Results now include the residual variance and random effects per
    person. Thus, recovered numbers can differ from 0.3.1.
  - Sums such as `I(a + b)` and factors such as `factor(day)` in the
    formula are supported.

- [`recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md)
  now warns about more results that can’t be interpreted
  ([\#229](https://github.com/Pascal-Kueng/dyadMLM/issues/229)):

  - random effects that are almost zero in count models and other
    non-Gaussian `glmmTMB` models
  - binary and ordinal models with both a shared and a difference block
    for the same single answers. Use only one of the two.

- `pool_compositions` in
  [`prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md)
  is superseded for APIMs. It still works. The fit is equivalent to a
  model adding up the compositions’ indicators and member contrasts with
  [`I()`](https://rdrr.io/r/base/AsIs.html) in the formula.
  [`I()`](https://rdrr.io/r/base/AsIs.html) is recommended, because one
  prepared dataset can then fit and compare the pooled and unpooled
  models. The [vignette on multiple dyad
  compositions](https://pascal-kueng.github.io/dyadMLM/articles/multiple-compositions.html)
  shows this step by step. `pool_compositions` is still needed to
  prepare DIM columns for several compositions while `role` is supplied.

- The Getting Started vignette is now an overview of data preparation
  and is called “Preparing Dyadic Data”. Open it with
  [`vignette("preparing-dyadic-data")`](https://pascal-kueng.github.io/dyadMLM/articles/preparing-dyadic-data.md)
  instead of `vignette("getting-started")`. The detailed pooling
  workflow is in the vignette on multiple dyad compositions.

- New vignette
  [`vignette("multiple-compositions")`](https://pascal-kueng.github.io/dyadMLM/articles/multiple-compositions.md)
  shows how to fit distinguishable and exchangeable dyad compositions in
  one APIM, compare their effects, and pool them step by step, in
  cross-sectional and diary data.

- [`prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md)
  now adds `.member_contrast_*` columns for distinguishable compositions
  by default (`include_arbitrary_member_contrast = TRUE`). The prepared
  data can then fit both models of the distinguishability test in
  [`compare_nested_models()`](https://pascal-kueng.github.io/dyadMLM/reference/compare_nested_models.md)
  without preparing the data again
  ([\#235](https://github.com/Pascal-Kueng/dyadMLM/issues/235)).

## dyadMLM 0.3.1

CRAN release: 2026-11-28

- [`recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md)
  now warns when a `glmmTMB` model also has a term with a time
  structure, such as `ar1()` or `ou()`. The recovered same-occasion
  covariance does not include that term’s variance
  ([\#199](https://github.com/Pascal-Kueng/dyadMLM/issues/199)).

- [`prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md)
  now rejects role labels that start with `x_` or end with `_x`.
  Combined with other labels, they could give two different compositions
  the same label
  ([\#173](https://github.com/Pascal-Kueng/dyadMLM/issues/173)).

- [`prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md)
  now removes leading and trailing spaces from `role` values and says so
  in a message. Before, a label such as `"mother "` counted as a role of
  its own, and labels with such spaces were reported as unknown in
  `keep_compositions` and `dsm_role_order`
  ([\#62](https://github.com/Pascal-Kueng/dyadMLM/issues/62)).

- Composition labels, generated column names, factor levels, and the
  order of roles in the model checks no longer depend on the machine’s
  language settings. Role labels are now sorted ignoring case, the same
  way on every machine. Labels with capital letters, `_` or non-ASCII
  letters can therefore be ordered differently than before (thanks to
  [@asimht](https://github.com/asimht),
  [\#174](https://github.com/Pascal-Kueng/dyadMLM/issues/174)).

- In diary data prepared for the DIM or DSM, the lagged dyad-mean column
  `.{x}_dyad_mean_gmc_lag1` is now centered on the same mean as
  `.{x}_dyad_mean_gmc`, so it is the lag of that column. Its values
  shift by a constant. The slope of this column does not change, but
  other estimates can, for example the intercept
  ([\#172](https://github.com/Pascal-Kueng/dyadMLM/issues/172)).

- [`recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md)
  now warns about singular fits in `glmmTMB` models: when a recovered
  standard deviation is practically zero (Gaussian models only), and
  when a partner correlation is +1 or -1
  ([\#170](https://github.com/Pascal-Kueng/dyadMLM/issues/170)).

- [`check_dyad_outcomes()`](https://pascal-kueng.github.io/dyadMLM/reference/check_dyad_outcomes.md)
  warns when fewer than 39 simulated datasets are supplied, because the
  95% limits are then infinite and nothing can be flagged (thanks to
  [@Soham1660](https://github.com/Soham1660),
  [\#180](https://github.com/Pascal-Kueng/dyadMLM/issues/180)).

- [`recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md)
  now warns when a Gaussian `glmmTMB` model has a residual variance that
  the recovered residual-level covariance leaves out. This happens when
  the model is fitted without `dispformula = ~ 0`. Member variances were
  then too small and partner correlations too far from zero
  ([\#162](https://github.com/Pascal-Kueng/dyadMLM/issues/162)).

- [`recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md)
  now gives a message when a `brms` model has an `unstr()` term, because
  the residual correlation is then read from the model summary. The
  advice to refit with `unstr()` now gives the reason and is shown for
  Gaussian models only
  ([\#162](https://github.com/Pascal-Kueng/dyadMLM/issues/162)).

- Fixed
  [`prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md)
  treating occasions a person missed as observed when the `dyad`,
  `member`, or `time` column is also a predictor. Lags, means, and
  partner values of such a predictor now use observed rows only, as for
  any other predictor
  ([\#117](https://github.com/Pascal-Kueng/dyadMLM/issues/117)).

- Fixed
  [`prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md)
  treating occasions a person missed as observed when the `role` column
  is also a predictor in diary data. Its lags and partner values now use
  observed rows only
  ([\#152](https://github.com/Pascal-Kueng/dyadMLM/issues/152)).

- [`simulate_dyad_responses()`](https://pascal-kueng.github.io/dyadMLM/reference/simulate_dyad_responses.md)
  now stops for models fitted with `REML = TRUE`. For these fits,
  `predicted_response` did not match the fitted model, which affected
  [`check_partner_dependence()`](https://pascal-kueng.github.io/dyadMLM/reference/check_partner_dependence.md),
  [`check_dyad_outcomes()`](https://pascal-kueng.github.io/dyadMLM/reference/check_dyad_outcomes.md)
  and
  [`check_dyad_residuals()`](https://pascal-kueng.github.io/dyadMLM/reference/check_dyad_residuals.md).
  Refit with `REML = FALSE`
  ([\#164](https://github.com/Pascal-Kueng/dyadMLM/issues/164)).

- Fixed
  [`compare_nested_models()`](https://pascal-kueng.github.io/dyadMLM/reference/compare_nested_models.md)
  stopping with “The larger model has a lower log-likelihood” when the
  larger model adds nothing, for example a variance estimated at zero.
  The statistic is then 0 and the p-value 1. The help now names a
  `glmmTMB` setting that often helps when a Gaussian model with
  `dispformula = ~ 0` does not converge
  ([\#163](https://github.com/Pascal-Kueng/dyadMLM/issues/163)).

- Documentation: the APIM vignette now shows `ou()` for unequally spaced
  occasions and the whole same-day residual in the AR(1) example. Its
  note on random-effect comparisons now says that their p-values are too
  large. The diary models in the vignettes set `zerodisp_val` to avoid
  false convergence. The within-dyad effect quoted in the DIM vignette
  is corrected. Several help pages gained cautions, for example on where
  `.member_contrast_*` columns may be used (thanks to
  [@asimht](https://github.com/asimht),
  [@sridhar007-ah](https://github.com/sridhar007-ah) and
  [@Voyagerroc](https://github.com/Voyagerroc),
  [\#181](https://github.com/Pascal-Kueng/dyadMLM/pull/181),
  [\#185](https://github.com/Pascal-Kueng/dyadMLM/pull/185),
  [\#188](https://github.com/Pascal-Kueng/dyadMLM/pull/188),
  [\#193](https://github.com/Pascal-Kueng/dyadMLM/pull/193),
  [\#194](https://github.com/Pascal-Kueng/dyadMLM/pull/194),
  [\#195](https://github.com/Pascal-Kueng/dyadMLM/pull/195),
  [\#197](https://github.com/Pascal-Kueng/dyadMLM/pull/197),
  [\#198](https://github.com/Pascal-Kueng/dyadMLM/pull/198)).

## dyadMLM 0.3.0

CRAN release: 2026-10-27

- [`prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md)
  now rejects pool names that match generated role labels in other
  compositions, preventing distinct groups from silently sharing an
  indicator column (thanks to [@JorAlEs](https://github.com/JorAlEs),
  [\#108](https://github.com/Pascal-Kueng/dyadMLM/pull/108)).

- Changed the package license from MIT to GPL-3.

- Added experimental
  [`simulate_dyad_responses()`](https://pascal-kueng.github.io/dyadMLM/reference/simulate_dyad_responses.md)
  and
  [`check_partner_dependence()`](https://pascal-kueng.github.io/dyadMLM/reference/check_partner_dependence.md)
  to check response variances and partner correlations in `glmmTMB`
  models with Gaussian or selected non-Gaussian responses, including
  ordinal, zero-inflated, and hurdle models. Checks can be performed
  separately for each dyad composition. For repeated occasions, supply
  `member` and `time` to
  [`check_partner_dependence()`](https://pascal-kueng.github.io/dyadMLM/reference/check_partner_dependence.md)
  to check member means and same-occasion deviations separately.

- Added experimental
  [`check_dyad_residuals()`](https://pascal-kueng.github.io/dyadMLM/reference/check_dyad_residuals.md)
  for simulated probability integral transform (PIT) residuals and
  [`check_dyad_outcomes()`](https://pascal-kueng.github.io/dyadMLM/reference/check_dyad_outcomes.md)
  for response distributions, SDs, extremes, and zero counts. Both use
  the output from
  [`simulate_dyad_responses()`](https://pascal-kueng.github.io/dyadMLM/reference/simulate_dyad_responses.md).
  The PIT residuals follow Florian Hartig’s DHARMa approach and Dunn and
  Smyth’s (1996) randomized quantile residuals, but the simulations and
  reference distributions account for the dyadic and temporal dependence
  the model includes. DHARMa is not required. A [simulation
  study](https://pascal-kueng.github.io/dyadMLM/articles/distribution-checks.html)
  evaluates sensitivity and false-positive flags.

- Added `quartile_lines = "qgam"` to
  [`check_dyad_residuals()`](https://pascal-kueng.github.io/dyadMLM/reference/check_dyad_residuals.md)
  to fit the PIT quartile lines with the qgam package, as DHARMa does.
  These lines can show trends near the ends of a numeric axis more
  clearly, but take much longer, and their envelopes are approximate.

- Improved function help and the model-comparison example (thanks to
  [@musanyaks](https://github.com/musanyaks),
  [\#50](https://github.com/Pascal-Kueng/dyadMLM/pull/50)).

- Fixed an internal vctrs error in
  [`prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md)
  when no member rows are missing and the data contain, for example, an
  `hms` column while the hms package is not loaded.

- Fixed
  [`recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md)
  accepting a custom shared indicator with values other than 0 and 1,
  such as 0.5, when `difference_block = NULL`. It now gives an error.

- Fixed predictive means for `glmmTMB` 1.1.15.2 and later when the
  zero-inflation component has random effects but no fixed effects.

- Fixed
  [`compare_nested_models()`](https://pascal-kueng.github.io/dyadMLM/reference/compare_nested_models.md)
  reporting a likelihood-ratio test for `glmmTMB` models fitted with
  `priors`. It now asks to refit them without priors.

- Fixed
  [`prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md)
  silently using another column when `predictors` or `lag1_predictors`
  renamed a column, as in `c(z = x)`. Renaming now gives an error.

- Fixed
  [`prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md)
  failing when an APIM predictor is also the `dyad`, `member`, or `time`
  column, as in growth models that use time as a predictor.

- Fixed
  [`prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md)
  failing with dplyr 1.1.0. dyadMLM now requires dplyr 1.1.1 or later.

- Fixed
  [`prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md)
  keeping incomplete dyads despite `incomplete_dyads = "drop"` when the
  `dyad` column was named `n_members`. Messages and metadata also showed
  member counts instead of dyad IDs.

- [`prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md)
  now gives a clear error when `data` is supplied twice, for example
  through the pipe and as an argument.

- [`prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md)
  warns when all lag-1 values of a predictor are missing, for example
  when `time` counts years with two-year waves
  ([\#83](https://github.com/Pascal-Kueng/dyadMLM/issues/83)).

- Fixed
  [`recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md)
  accepting member contrasts from
  [`prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md)
  when no fitted group contained both partners, for example in a model
  grouped by person instead of couple. It now gives an error.

## dyadMLM 0.2.0

CRAN release: 2026-08-21

- This early API-stabilization release intentionally makes a few direct,
  breaking changes from 0.1.0. Compatibility wrappers are not retained.

- Retained generated columns now use a single leading dot instead of
  `.dy_` for more readable model formulas. For example, `.dy_x_actor`
  becomes `.x_actor`. The `.dy_` prefix is reserved for temporary
  implementation columns.

- [`prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md)
  now uses compact composition-column names when the final data contain
  one composition, such as `.is_female` and
  `.member_contrast_arbitrary`. Set `short_colnames = FALSE` to retain
  composition-qualified names.
  [`recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md)
  recognizes both forms.

- `prepare_dyad_data(include_arbitrary_member_contrast = TRUE)` can now
  add arbitrary member contrasts for distinguishable compositions
  without changing their metadata or role indicators. This supports full
  and exchangeability-constrained APIMs from the same prepared data.
  `set_exchangeable_compositions` still performs reclassification for
  pooling and DIM preparation.

- Added a [`summary()`](https://rdrr.io/r/base/summary.html) method for
  prepared data that prints the dyadic structure followed by standard
  summaries of all columns.

- Printing prepared data now uses current dyad and composition counts.
  If a required column has been removed, the unavailable summary is
  identified instead of displaying its preparation-time count.

- Generated-column tracking now records all retained composition and
  modeling columns. Printing and model comparison use these records
  rather than inferring column ownership from a prefix, and generated
  names are checked for collisions and valid R syntax before they are
  written.

- `prepare_dyad_data(add_apim_gmc_predictors = TRUE)` now adds GMC
  source, actor, and partner columns alongside raw APIM columns, plus
  lagged variants when requested. It uses one mean over retained
  non-missing values, warns about skipped non-numeric predictors in
  mixed selections, and leaves DIM/DSM centering unchanged.

- For longitudinal data,
  [`prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md)
  now temporarily adds an all-missing partner row when only one member
  is present at an observed dyad-occasion. This preserves partner CBP
  values and exact source-occasion APIM, DIM, and DSM lags. Temporary
  rows are removed before the prepared data are returned. This is
  structural completion for column construction, not imputation or the
  addition of analysis rows.

- Numeric structural columns and numeric predictors selected for
  preparation now reject `Inf` and `-Inf` before model-ready columns are
  generated. Errors identify the affected columns and input rows; `NA`
  and `NaN` remain supported as missing predictor values.

- Renamed `compare_nested_glmmTMB_models()` to
  [`compare_nested_models()`](https://pascal-kueng.github.io/dyadMLM/reference/compare_nested_models.md).
  Its printed conclusion now uses a configurable `alpha` level and no
  longer recommends a model solely because the likelihood-ratio test is
  not significant.

- [`recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md)
  now returns an `exchangeable_covariance` object instead of an
  `exchangeable_rescov` object, with a clearer member-level print
  heading.

- For `brms` models,
  [`recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md)
  now returns posterior- mean matrices by default. Use
  `posterior = "median"` or `"draws"` for the corresponding
  alternatives.

- Added package-level help at
  [`?dyadMLM`](https://pascal-kueng.github.io/dyadMLM/reference/dyadMLM-package.md),
  with links to the main functions, example datasets, and
  getting-started documentation.

- Example datasets no longer include the redundant `dyad_composition`
  column. Instead, `dyads_ild` now includes member-specific AR(1)
  residual processes.

## dyadMLM 0.1.0

CRAN release: 2026-07-30

- Initial release.
- Cleaned up the pre-release public API with these direct migration
  mappings: `group` to `dyad`, `lag_predictors` to `lag1_predictors`,
  `model_type` to `model_types`, `temporal_predictor_decomposition` to
  `temporal_decomposition`, `"time_2l"` to `"2l"`,
  `include_compositions` to `keep_compositions`, `compare_dyad_models()`
  to `compare_nested_glmmTMB_models()`, `exchangeable_rescov()` to
  [`recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md),
  `pairs` to `block_pairings`, pairing fields `shared` and `difference`
  to `shared_block` and `difference_block`, and print argument `what` to
  `representation`.
- Renamed generated exchangeable-member contrasts from
  `.dy_diff_{composition}_arbitrary` to
  `.dy_member_contrast_{composition}_arbitrary`.
- Renamed the package from `interdep` to `dyadMLM`. Package-generated
  columns now use the `.dy_` prefix instead of `.i_`.
- Added validation and preparation of cross-sectional and intensive
  longitudinal dyadic data with distinguishable, exchangeable, and mixed
  dyad compositions.
- Added composition filtering, exchangeability overrides, and pooling.
- Exchangeable-dyad difference columns now use an `_arbitrary` suffix.
- Added temporal predictor decomposition and model-ready columns for
  APIM, DIM, and DSM parameterizations.
- Added `compare_nested_glmmTMB_models()` for compatible nested
  `glmmTMB` models and
  [`recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md)
  for back-transforming shared/difference random-effect covariance
  structures.
- Added example datasets, getting-started and model-specific vignettes,
  and a concise print method for prepared data.
