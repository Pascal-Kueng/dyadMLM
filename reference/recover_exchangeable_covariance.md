# Recover member-level covariance from exchangeable random-effect blocks

Models for exchangeable dyads split random effects into a shared part
and a member-difference part, which are hard to interpret. This function
turns them back into the variances of the two members and the covariance
between them. The result is on the fitted random effects'
linear-predictor scale. In non-Gaussian models, it therefore describes a
Gaussian latent covariance, not response-scale residual covariance.

## Usage

``` r
recover_exchangeable_covariance(
  model,
  dyad,
  member = NULL,
  member_contrast = NULL,
  posterior = c("mean", "median", "draws"),
  data = NULL
)
```

## Arguments

- model:

  A fitted `glmmTMB` or single-response `brmsfit` model. For `glmmTMB`,
  only conditional-model random effects are processed.

- dyad:

  Column that identifies the dyads, such as `coupleID`, with or without
  quotes.

- member:

  Only needed if you use your own `member_contrast` and the data have
  repeated measures. Column that identifies each person, such as
  `personID`, with or without quotes.

- member_contrast:

  Only needed if your member contrasts don't come from
  [`prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md).
  Your own member contrasts, with or without quotes. Use
  [`c()`](https://rdrr.io/r/base/c.html) for several, such as
  `c(diff_women, diff_men)`. A member contrast is `1` in all rows of one
  member, `-1` in all rows of the other, and `0` for dyads of other
  compositions.

- posterior:

  For `brms` models, return posterior `"mean"` matrices (default),
  `"median"` matrices, or full posterior `"draws"`. Ignored for
  `glmmTMB` models.

- data:

  The data used to fit the model. Needed when a column named here, or
  the member contrast, is not in the model formula.

## Value

An `exchangeable_covariance` object: a named list with one element per
level, composition, and set of terms, named `covariance_1`,
`covariance_2`, and so on. Each element contains:

- `composition`: the composition it describes, or `""` if there is only
  one. It is also `""` if the model doesn't identify it. In that case,
  supply the fitting data in `data`, or name one contrast per
  composition in `member_contrast`.

- `level`: the grouping factor of the level, such as `coupleID:day`.

- `shared_blocks`, `difference_blocks` and `member_blocks`: the blocks
  that were added up, as text. `member_blocks` also names the residual
  variance if it was added.

- `varcov`: the member-level variance-covariance matrix. `member_1` and
  `member_2` are arbitrary positions, not roles.

- `sdcor`: the same matrix as standard deviations (diagonal) and
  correlations.

- `is_fixed`: a matrix that is `TRUE` for the correlations in `sdcor`
  that the model fixes at 1, -1 or 0. In the printed output, they and
  the matching covariances are marked with `*`.

- `shared_only_terms` and `difference_only_terms`: the terms without a
  difference or without a shared part.

`varcov` and `sdcor` are matrices, except when `posterior = "draws"` for
a `brms` model, where they are *draw by coefficient by coefficient*
arrays. Any `brms` quantities are transformed draw by draw before
summarizing. For `brms` summaries, you can choose `posterior = "mean"`
(default) or `"median"`. `varcov` and `sdcor` are then summarized
separately, element by element, and may not always agree. Because the
median is taken element by element, the resulting matrix may not be a
valid covariance matrix. Use `"mean"` if you need a valid matrix.

## Details

If the data come from
[`prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md),
the model and the dyad column are usually enough:

    recover_exchangeable_covariance(model, dyad = coupleID)

When you have a custom member contrast:

    # us(1 + time | coupleID) + us(0 + my_diff + my_diff:time | coupleID)
    recover_exchangeable_covariance(
      model,
      dyad = coupleID,
      member = personID,
      member_contrast = my_diff,
      data = my_data
    )

Blocks with a member contrast are difference blocks, the other blocks of
the dyad are shared blocks. Write a term the same way in every block,
and slopes with a contrast as `my_diff:time`.

You can create model constraints by leaving out terms from either the
shared or the difference block, or by omitting whole blocks. You can
also split blocks, and use other covariance structures, such as
[`diag()`](https://rdrr.io/r/base/diag.html) or `homcs()`. For instance,
without a difference block, both partners have the same random effect,
so their variances are equal and their correlation is `1`. This is then
reflected in the member-level covariance.

You can also recover the member-level covariance of `ar1()` or `ou()`
terms. A shared and a difference `ar1()` block together represent a
VAR(1) process of the random effects, with equal effects for both
partners. `ou()` is the version for unequal time intervals.

This also works for models with multiple compositions. To estimate such
models, to treat a distinguishable composition as exchangeable, or to
pool compositions, see the [vignette on multiple dyad
compositions](https://pascal-kueng.github.io/dyadMLM/articles/multiple-compositions.html).

## What the result includes

The function adds up all blocks of the same level that share a term. A
level is often the dyad, and in intensive longitudinal data also the
dyad on one day. Each level gets its own result, just like blocks over
time, such as `ar1(0 + day | coupleID)`.

- A shared block gives both members the same random effect. If it is
  included without a corresponding difference block, it implies a
  correlation of `1` between the partners' random effects.

- A difference block gives the members opposite random effects. If it is
  included without a corresponding shared block, it implies a
  correlation of `-1` between the partners' random effects.

- The residual variance of a Gaussian model, and a block per person such
  as `(1 | personID)`, add to the variances, but not to the covariance
  between the partners.

A warning names terms that do not have both a shared and a difference
part, in case they were omitted by accident. A message lists blocks that
are not included, such as `(1 | school)`.

## See also

The [exchangeable APIM
vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#exchangeable-residual-structure)
for the model specification, covariance derivation, and an example with
omitted terms. Run
[`vignette("apim", package = "dyadMLM")`](https://pascal-kueng.github.io/dyadMLM/articles/apim.md)
to open the installed version.

## Examples

``` r
# Cross-sectional data
if (requireNamespace("glmmTMB", quietly = TRUE)) {
  example_data <- prepare_dyad_data(
    dyads_cross,
    dyad = coupleID,
    member = personID,
    role = gender,
    model_types = "none",
    # All three observed compositions in `dyads_cross` are detected and retained
    # by default. This example focuses on `female-female` dyads, so we restrict
    # the analysis here.
    keep_compositions = "female-female",
    seed = 123
  )

  model <- glmmTMB::glmmTMB(
    closeness ~ 1 +
      us(1 | coupleID) +
      us(0 + .member_contrast_arbitrary | coupleID),
    dispformula = ~ 0,
    data = example_data
  )

  recover_exchangeable_covariance(model, dyad = coupleID)
}
#> Estimates for the members of exchangeable dyads
#> 
#> ── Covariance 1: level coupleID ────────────────────────────────────────────────
#> Shared:     us(1 | coupleID)
#> Difference: us(0 + .member_contrast_arbitrary | coupleID)
#> 
#> Variances (diagonal) and covariances:
#>                         1     2    
#> 1 member_1: (Intercept) 2.283 1.348
#> 2 member_2: (Intercept) 1.348 2.283
#> 
#> Standard deviations (diagonal) and correlations:
#>                         1     2    
#> 1 member_1: (Intercept) 1.511 0.590
#> 2 member_2: (Intercept) 0.590 1.511

# Daily diary data with a random slope
if (requireNamespace("glmmTMB", quietly = TRUE)) {
  diary_data <- prepare_dyad_data(
    dyads_ild,
    dyad = coupleID,
    member = personID,
    role = gender,
    time = diaryday,
    predictors = provided_support,
    model_types = "apim",
    keep_compositions = "female-female",
    seed = 123
  )

  diary_model <- glmmTMB::glmmTMB(
    closeness ~ 1 +
      .provided_support_cwp_actor +
      .provided_support_cwp_partner +

      # Random intercept and slope of each member
      us(1 + .provided_support_cwp_actor | coupleID) +
      us(0 +
        .member_contrast_arbitrary +
        .member_contrast_arbitrary:.provided_support_cwp_actor | coupleID) +

      # Positive covariance between the partners on the same day
      us(1 | coupleID:diaryday),
    data = diary_data
  )

  recover_exchangeable_covariance(diary_model, dyad = coupleID)
}
#> Estimates for the members of exchangeable dyads (2 results)
#> 
#> ── Covariance 1: level coupleID ────────────────────────────────────────────────
#> Shared:     us(1 + .provided_support_cwp_actor | coupleID)
#> Difference: us(0 + .member_contrast_arbitrary + .member_contrast_arbitrary:.provided_support_cwp_actor | coupleID)
#> 
#> Variances (diagonal) and covariances:
#>                                         1     2     3     4    
#> 1 member_1: (Intercept)                 2.222 0.086 1.334 0.119
#> 2 member_1: .provided_support_cwp_actor 0.086 0.166 0.119 0.006
#> 3 member_2: (Intercept)                 1.334 0.119 2.222 0.086
#> 4 member_2: .provided_support_cwp_actor 0.119 0.006 0.086 0.166
#> 
#> Standard deviations (diagonal) and correlations:
#>                                         1     2     3     4    
#> 1 member_1: (Intercept)                 1.491 0.142 0.600 0.196
#> 2 member_1: .provided_support_cwp_actor 0.142 0.407 0.196 0.038
#> 3 member_2: (Intercept)                 0.600 0.196 1.491 0.142
#> 4 member_2: .provided_support_cwp_actor 0.196 0.038 0.142 0.407
#> 
#> ── Covariance 2: level coupleID:diaryday ───────────────────────────────────────
#> Shared:     us(1 | coupleID:diaryday)
#> Per member: residual variance
#> 
#> Variances (diagonal) and covariances:
#>                         1     2    
#> 1 member_1: (Intercept) 0.862 0.196
#> 2 member_2: (Intercept) 0.196 0.862
#> 
#> Standard deviations (diagonal) and correlations:
#>                         1     2    
#> 1 member_1: (Intercept) 0.928 0.228
#> 2 member_2: (Intercept) 0.228 0.928
```
