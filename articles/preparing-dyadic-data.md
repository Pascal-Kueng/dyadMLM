# Preparing Dyadic Data

## About this vignette

`dyadMLM` helps researchers prepare cross-sectional and intensive
longitudinal dyadic data for (generalized) multilevel models (MLMs). For
a comparison of MLM and structural equation modeling (SEM) approaches to
dyadic data, see Ledermann and Kenny (2017).

**This vignette provides an overview of data preparation with
[`dyadMLM::prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md).**
It shows what the data must look like, what the function can do, and
which columns it adds. The model vignettes show the full workflow from
data preparation to model fitting and interpretation, using the
`glmmTMB` package:

| Vignette | Covers |
|:---|:---|
| [Actor-Partner Interdependence Model](https://pascal-kueng.github.io/dyadMLM/articles/apim.md) | Distinguishable and exchangeable APIMs for cross-sectional and diary data, testing distinguishability, recovering the exchangeable covariance, and model checks |
| [Multiple dyad compositions](https://pascal-kueng.github.io/dyadMLM/articles/multiple-compositions.md) | Distinguishable and exchangeable compositions in one APIM, comparing their effects, and pooling them |
| [Dyad-Individual Model](https://pascal-kueng.github.io/dyadMLM/articles/dim.md) | The DIM and its equivalence to the exchangeable APIM |
| [Dyadic Score Model](https://pascal-kueng.github.io/dyadMLM/articles/dsm.md) | The DSM and its equivalence to the distinguishable APIM |

For installation and a short example from data preparation to model
checks, see the [package
overview](https://pascal-kueng.github.io/dyadMLM/), which also has the
current online versions of these vignettes and the complete function
reference.

``` r

library(dyadMLM)
```

## Data format

The basic data structure needed for `dyadMLM` is a long data frame where
dyads are stacked on top of each other and both members of a dyad appear
as separate rows.

Roughly, the expected structure for `dyadMLM` is:

- For cross-sectional data: one row per `dyad x member`

| dyad | member |   x |   y |
|-----:|-------:|----:|----:|
|    1 |      1 | 4.2 | 7.1 |
|    1 |      2 | 5.0 | 6.4 |
|    2 |      1 | 3.8 | 5.9 |
|    2 |      2 | 4.5 | 6.8 |

- For intensive longitudinal data: at most one row per
  `dyad x time x member`

| dyad | time | member |   x |   y |
|-----:|-----:|-------:|----:|----:|
|    1 |    1 |      1 | 4.2 | 7.1 |
|    1 |    1 |      2 | 5.0 | 6.4 |
|    1 |    2 |      1 | 4.0 | 6.9 |
|    1 |    2 |      2 | 5.3 | 6.6 |

Measured variables may contain missing values, but `dyad`, `member`, and
optional `time` must be complete; missing measurement occasions may
instead be represented by absent rows.

If your raw data are currently in wide format (for time or dyads or
both), reshape them to this long structure first. See the [tidyr
pivoting vignette](https://tidyr.tidyverse.org/articles/pivot.html) or
the [`pivot_longer()`
reference](https://tidyr.tidyverse.org/reference/pivot_longer.html).

Select the rows to analyze before preparing the data, for example with
`keep_compositions` or by filtering the raw data. Centered and
decomposed predictors are computed from the rows that are prepared, so
filtering the prepared data afterwards leaves them centered on the wrong
rows.

## What `prepare_dyad_data()` does

[`dyadMLM::prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md)
works in these steps:

1.  It checks the data. `dyad`, `member` and, if supplied, `time` must
    be complete. Each dyad must have exactly two members. With `role`,
    each member must have one consistent role. In longitudinal data, it
    is enough to observe it on one row, and the function fills in the
    other rows. By default, a dyad with only one observed member, or
    with a member whose role is never observed (so the dyad’s
    composition is unknown), stops with an error.
    `incomplete_dyads = "drop"` and `missing_role = "drop"` remove such
    dyads instead.
2.  It recognizes each dyad’s composition from `role`, for example
    female-male or female-female. Without `role`, all dyads are treated
    as one exchangeable composition. `keep_compositions` can be used to
    select which of these compositions to keep in the prepared data.
    `set_exchangeable_compositions` and `pool_compositions` can be used
    to recode them, for instance to treat a distinguishable composition
    as exchangeable, or to combine female-female and male-male into a
    single same-gender composition (see [Working with multiple dyad
    compositions](#working-with-multiple-dyad-compositions)).
3.  It adds the composition columns `.composition` and
    `.composition_role`, the `.is_*` indicators for role-specific or
    composition-specific effects, and the `.member_contrast_*` columns
    for the exchangeable covariance structure.
4.  In longitudinal data, it splits numeric `predictors` into
    within-person and between-person components by default
    (`temporal_decomposition`). Otherwise,
    `add_apim_gmc_predictors = TRUE` adds grand-mean-centered versions
    of numeric predictors. The two can’t be combined. Predictors that
    are also named in `lag1_predictors` get lagged versions.
5.  It adds the predictor columns for the requested `model_types`:
    `"apim"`, `"dim"` or `"dsm"`. `"apim"` can be combined with `"dim"`
    or `"dsm"` in one call, but `"dim"` and `"dsm"` can’t be combined.

The added columns start with a dot.
[`print()`](https://rdrr.io/r/base/print.html) lists them with a short
description. The sections below show these steps with the example data.

When only one composition is in the data (e.g., only opposite-gender
couples), `short_colnames = TRUE` (the default) leaves the composition
out of the `.is_*` and `.member_contrast_*` names, for example
`.is_female` instead of `.is_female_x_male_female`.

## Data preparation for distinguishable dyads

`dyads_cross` is a simulated cross-sectional dataset that contains three
dyad compositions.

    #>   personID coupleID gender closeness provided_support
    #> 1        1        1 female  4.705258         4.494570
    #> 2        2        1   male  4.608436         4.757241
    #> 3        3        2 female  6.690937         4.092390
    #> 4        4        2   male  5.976549         6.199226
    #> 5        5        3 female  5.272910         4.223651
    #> 6        6        3   male  4.366967         5.029079

We validate and prepare the data with the function
[`dyadMLM::prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md).

``` r

cross_distinguishable_data <- dyadMLM::prepare_dyad_data(
  data = dyads_cross,
  dyad = coupleID,
  member = personID,
  role = gender,
  predictors = provided_support,
  model_types = "apim",
  add_apim_gmc_predictors = TRUE, # Optional grand-mean centering

  # All three observed compositions in `dyads_cross` are detected and retained by
  # default. This example focuses on `female-male` dyads, so we restrict the
  # analysis here.
  keep_compositions = "female-male",
  seed = 123
)

print(cross_distinguishable_data, n = 4)
#> # dyadMLM data
#> # Rows: 240 | Dyads: 120 | Intensive longitudinal: no
#> # Structure: dyad = coupleID, member = personID, role = gender
#> #
#> # Dyad compositions:
#> # female_x_male distinguishable 120 dyads
#> #
#> # Added columns:
#> #   .composition                inferred dyad composition
#> #   .composition_role           composition-specific member role
#> #   .is_{role}                  composition-role indicator columns
#> #   .member_contrast_arbitrary  composition-specific member contrasts coded
#> #                               -1/+1 in arbitrary direction for
#> #                               exchangeability-constrained random effects.
#> #                               Values are 0 for other compositions
#> #   .{pred}_actor               APIM actor predictor: actor's original
#> #                               predictor values
#> #   .{pred}_partner             APIM partner predictor: partner's original
#> #                               predictor values
#> #   .{pred}_gmc                 APIM grand-mean-centered predictor source:
#> #                               original values minus the mean across all
#> #                               retained non-missing observations
#> #   .{pred}_gmc_actor           APIM grand-mean-centered actor predictor:
#> #                               actor's value relative to the mean across all
#> #                               retained non-missing observations
#> #   .{pred}_gmc_partner         APIM grand-mean-centered partner predictor:
#> #                               partner's value relative to the mean across all
#> #                               retained non-missing observations
#> #
#> # A tibble: 240 × 15
#>   personID coupleID gender closeness provided_support .composition 
#>      <int>    <int> <fct>      <dbl>            <dbl> <fct>        
#> 1        1        1 female      4.71             4.49 female_x_male
#> 2        2        1 male        4.61             4.76 female_x_male
#> 3        3        2 female      6.69             4.09 female_x_male
#> 4        4        2 male        5.98             6.20 female_x_male
#> # ℹ 236 more rows
#> # ℹ 9 more variables: .composition_role <fct>, .is_female <dbl>,
#> #   .is_male <dbl>, .member_contrast_arbitrary <dbl>,
#> #   .provided_support_gmc <dbl>, .provided_support_actor <dbl>,
#> #   .provided_support_partner <dbl>, .provided_support_gmc_actor <dbl>,
#> #   .provided_support_gmc_partner <dbl>
```

The function retained 120 female-male dyads and created raw and
grand-mean centered APIM variables (Kenny and Cook 1999). For one
couple, each member’s actor value is their own support and the partner
value is the other member’s support:

``` r

as.data.frame(cross_distinguishable_data)[
  1:2,
  c("coupleID", "gender", "provided_support",
    ".provided_support_actor", ".provided_support_partner")
]
#>   coupleID gender provided_support .provided_support_actor
#> 1        1 female         4.494570                4.494570
#> 2        1   male         4.757241                4.757241
#>   .provided_support_partner
#> 1                  4.757241
#> 2                  4.494570
```

The member contrast `.member_contrast_arbitrary` is added for
distinguishable dyads too, so the same data can also fit the
exchangeable model.

For fitted APIM examples using these columns, see the [Actor-Partner
Interdependence Model
vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.md).

## Data preparation for exchangeable dyads

For this example, we pretend that we have a dataset with no
distinguishing variable (e.g., same-gender friend dyads). Then, we
simply omit the `role` argument. All 360 dyads in `dyads_cross` are then
treated as one exchangeable composition. To fit only the 120 female-male
dyads as exchangeable, use `cross_distinguishable_data` from above (see
[testing distinguishability in the APIM
vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#testing-distinguishability)).
From here on, we show only the names of the added columns.

``` r

cross_exchangeable_data <- dyadMLM::prepare_dyad_data(
  data = dyads_cross,
  dyad = coupleID,
  member = personID,
  predictors = provided_support,
  model_types = "apim",
  add_apim_gmc_predictors = TRUE,
  seed = 123
)

grep("^\\.", names(cross_exchangeable_data), value = TRUE)
#> [1] ".composition"                  ".composition_role"            
#> [3] ".is_exchangeable"              ".member_contrast_arbitrary"   
#> [5] ".provided_support_gmc"         ".provided_support_actor"      
#> [7] ".provided_support_partner"     ".provided_support_gmc_actor"  
#> [9] ".provided_support_gmc_partner"
```

The generated `.member_contrast_arbitrary` contrast assigns `-1` and `1`
to the two members of each exchangeable dyad (del Rosario and West
2025). Its direction is arbitrary, and `seed` makes the assignment
reproducible.

Refer to the APIM vignette’s [exchangeable APIM
section](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#exchangeable-residual-structure)
for how to use these columns to specify an exchangeable dyadic APIM and
recover the constrained actor-partner variance-covariance structure with
[`dyadMLM::recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.html).

## Generating DIM and DSM columns

For exchangeable dyads, we can request DIM predictor columns. **DIM
preparation requires exactly one exchangeable composition**. This can be
achieved by omitting `role`. For more control over compositions, see
[Working with multiple dyad
compositions](#working-with-multiple-dyad-compositions).

``` r

cross_dim_data <- dyadMLM::prepare_dyad_data(
  data = dyads_cross,
  dyad = coupleID,
  member = personID,
  predictors = provided_support,
  model_types = "dim",
  seed = 123
)

grep("^\\.", names(cross_dim_data), value = TRUE)
#> [1] ".composition"                      ".composition_role"                
#> [3] ".is_exchangeable"                  ".member_contrast_arbitrary"       
#> [5] ".provided_support_dyad_mean_gmc"   ".provided_support_within_dyad_dev"
```

For distinguishable dyads, we can request DSM columns. **DSM preparation
currently requires exactly one distinguishable composition**. To compute
these columns, an explicit role order is required. The role order
defines the direction of all DSM predictor differences and the DSM role
contrast (Iida et al. 2018).

``` r

cross_dsm_data <- dyadMLM::prepare_dyad_data(
  data = dyads_cross,
  dyad = coupleID,
  member = personID,
  role = gender,
  predictors = provided_support,
  model_types = "dsm",
  dsm_role_order = c("female", "male"),
  keep_compositions = "female-male",
  seed = 123
)

grep("^\\.", names(cross_dsm_data), value = TRUE)
#> [1] ".composition"                       ".composition_role"                 
#> [3] ".is_female"                         ".is_male"                          
#> [5] ".member_contrast_arbitrary"         ".dsm_role_contrast"                
#> [7] ".provided_support_dyad_mean_gmc"    ".provided_support_within_dyad_diff"
```

DIM and DSM dyad means are grand-mean centered automatically, using only
dyads where both partners have a value. APIM centering uses every
non-missing value, so the two centering constants can differ slightly
when one partner’s value is missing.

## Intensive longitudinal dyadic data

`dyads_ild` is a simulated intensive longitudinal dyadic dataset. Each
dyad has repeated observations over `diaryday`, with one row per
person-day.

    #> # A tibble: 6 × 6
    #>   personID coupleID diaryday gender closeness provided_support
    #>      <int>    <int>    <int> <fct>      <dbl>            <dbl>
    #> 1        1        1        0 female      3.74             4.93
    #> 2        2        1        0 male        5.91             5.59
    #> 3        1        1        1 female      3.72             4.89
    #> 4        2        1        1 male        6.32             5.18
    #> 5        1        1        2 female      2.45             4.38
    #> 6        2        1        2 male        3.44             4.99

To prepare intensive longitudinal data, pass the `time` variable to
[`dyadMLM::prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md).

``` r

ild_apim_data <- dyadMLM::prepare_dyad_data(
  dyads_ild,
  dyad = coupleID,
  member = personID,
  role = gender,
  time = diaryday,
  predictors = provided_support,
  model_types = "apim",
  keep_compositions = "female-male",
  seed = 123
)

print(ild_apim_data, n = 6)
#> # dyadMLM data
#> # Rows: 3360 | Dyads: 120 | Intensive longitudinal: yes
#> # Structure: dyad = coupleID, member = personID, role = gender, time = diaryday
#> #
#> # Dyad compositions:
#> # female_x_male distinguishable 120 dyads
#> #
#> # Added columns:
#> #   .composition                inferred dyad composition
#> #   .composition_role           composition-specific member role
#> #   .is_{role}                  composition-role indicator columns
#> #   .member_contrast_arbitrary  composition-specific member contrasts coded
#> #                               -1/+1 in arbitrary direction for
#> #                               exchangeability-constrained random effects.
#> #                               Values are 0 for other compositions
#> #   .{pred}_cwp                 within-person predictor: momentary deviations
#> #                               from each person's usual level
#> #   .{pred}_cbp                 between-person predictor: stable differences
#> #                               from the average person's usual level
#> #   .{pred}_actor               APIM actor predictor: actor's original
#> #                               predictor values
#> #   .{pred}_partner             APIM partner predictor: partner's original
#> #                               predictor values
#> #   .{pred}_cwp_actor           APIM within-person actor predictor: actor's
#> #                               momentary deviations from their usual level
#> #   .{pred}_cwp_partner         APIM within-person partner predictor: partner's
#> #                               momentary deviations from their usual level
#> #   .{pred}_cbp_actor           APIM between-person actor predictor: actor's
#> #                               stable difference from the average person's
#> #                               usual level
#> #   .{pred}_cbp_partner         APIM between-person partner predictor:
#> #                               partner's stable difference from the average
#> #                               person's usual level
#> #
#> # A tibble: 3,360 × 19
#>   personID coupleID diaryday gender closeness provided_support .composition 
#>      <int>    <int>    <int> <fct>      <dbl>            <dbl> <fct>        
#> 1        1        1        0 female      3.74             4.93 female_x_male
#> 2        2        1        0 male        5.91             5.59 female_x_male
#> 3        1        1        1 female      3.72             4.89 female_x_male
#> 4        2        1        1 male        6.32             5.18 female_x_male
#> 5        1        1        2 female      2.45             4.38 female_x_male
#> 6        2        1        2 male        3.44             4.99 female_x_male
#> # ℹ 3,354 more rows
#> # ℹ 12 more variables: .composition_role <fct>, .is_female <dbl>,
#> #   .is_male <dbl>, .member_contrast_arbitrary <dbl>,
#> #   .provided_support_cwp <dbl>, .provided_support_cbp <dbl>,
#> #   .provided_support_actor <dbl>, .provided_support_partner <dbl>,
#> #   .provided_support_cwp_actor <dbl>, .provided_support_cwp_partner <dbl>,
#> #   .provided_support_cbp_actor <dbl>, .provided_support_cbp_partner <dbl>
```

By default, numeric predictors in longitudinal data are decomposed into
within-person and between-person components (Bolger and Laurenceau
2013). This temporal predictor decomposition is controlled by
`temporal_decomposition`. The default `"auto"` setting selects `"2l"`
(2-level temporal decomposition).

In longitudinal data, `add_apim_gmc_predictors = TRUE` only works with
`temporal_decomposition = "none"`, since the between-person component is
already grand-mean centered.

Note that observed person means used to construct the between-person
(`cbp`) predictors can be unreliable when each member contributes few
occasions, which can bias between-person estimates (Gottfredson 2019).

For fitted concurrent examples and AR(1) specifications for
distinguishable and exchangeable dyads, refer to the [intensive
longitudinal APIM
section](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#intensive-longitudinal-apims).

### Preparing lagged predictors

Lagged versions of variables, including an outcome that is also passed
to `predictors` for dynamic models, can be obtained through the
`lag1_predictors` argument. Each lagged variable must also be in
`predictors`, and `time` must be an integer-valued index.

Lagging respects the dyad and member structure, matches observations at
exactly `time - 1`, and does not bridge missing occasions when rows are
missing in the dataset.

``` r

ild_apim_data_dynamic <- dyadMLM::prepare_dyad_data(
  dyads_ild,
  dyad = coupleID,
  member = personID,
  role = gender,
  time = diaryday,
  predictors = closeness,
  lag1_predictors = closeness,
  model_types = "apim",
  keep_compositions = "female-female",
  seed = 123
)

grep("lag1", names(ild_apim_data_dynamic), value = TRUE)
#> [1] ".closeness_lag1"             ".closeness_cwp_lag1"        
#> [3] ".closeness_actor_lag1"       ".closeness_partner_lag1"    
#> [5] ".closeness_cwp_actor_lag1"   ".closeness_cwp_partner_lag1"
```

**Note:** Whether to use the prepared raw or within-person-centered
lagged outcome depends on the research question and the data. See the
[dynamic ILD APIM
example](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#dynamic-models)
for a more detailed discussion and guidance.

## Working with multiple dyad compositions

`dyads_cross` contains three dyad compositions: distinguishable
female-male dyads and exchangeable female-female and male-male dyads
(Bolger et al. 2025).

Let’s have `dyadMLM` infer the compositions automatically:

``` r

mixed_cross_data <- dyadMLM::prepare_dyad_data(
  dyads_cross,
  dyad = coupleID,
  member = personID,
  role = gender,
  seed = 123
)

print(mixed_cross_data, n = 4)
#> # dyadMLM data
#> # Rows: 720 | Dyads: 360 | Intensive longitudinal: no
#> # Structure: dyad = coupleID, member = personID, role = gender
#> #
#> # Dyad compositions:
#> # female_x_female exchangeable    120 dyads
#> # female_x_male   distinguishable 120 dyads
#> # male_x_male     exchangeable    120 dyads
#> #
#> # Added columns:
#> #   .composition                       inferred dyad composition
#> #   .composition_role                  composition-specific member role
#> #   .is_{comp-role}                    composition-role indicator columns
#> #   .member_contrast_{comp}_arbitrary  composition-specific member contrasts
#> #                                      coded -1/+1 in arbitrary direction for
#> #                                      exchangeability-constrained random
#> #                                      effects. Values are 0 for other
#> #                                      compositions
#> #
#> # A tibble: 720 × 14
#>   personID coupleID gender closeness provided_support .composition 
#>      <int>    <int> <fct>      <dbl>            <dbl> <fct>        
#> 1        1        1 female      4.71             4.49 female_x_male
#> 2        2        1 male        4.61             4.76 female_x_male
#> 3        3        2 female      6.69             4.09 female_x_male
#> 4        4        2 male        5.98             6.20 female_x_male
#> # ℹ 716 more rows
#> # ℹ 8 more variables: .composition_role <fct>, .is_female_x_female <dbl>,
#> #   .is_female_x_male_female <dbl>, .is_female_x_male_male <dbl>,
#> #   .is_male_x_male <dbl>, .member_contrast_female_x_female_arbitrary <dbl>,
#> #   .member_contrast_female_x_male_arbitrary <dbl>,
#> #   .member_contrast_male_x_male_arbitrary <dbl>
```

With several compositions, each one gets its own member contrast, such
as `.member_contrast_female_x_female_arbitrary`, which is `0` for all
other compositions. By default, this includes distinguishable
compositions.

We can use this data to model these dyad types separately or in one
model. The [vignette on multiple dyad
compositions](https://pascal-kueng.github.io/dyadMLM/articles/multiple-compositions.md)
shows how to fit them in one model and pool them step by step.

### Keeping only selected dyad compositions (filtering)

Sometimes a mixed dataset contains dyad compositions that should not be
part of a given analysis. Use `keep_compositions` to keep only dyads
whose *observed* composition matches the requested labels. The filtering
happens before exchangeability constraints and pooling, so
`set_exchangeable_compositions` and `pool_compositions` (described
later) can only refer to retained dyad compositions.

``` r

mixed_cross_data_included <- dyadMLM::prepare_dyad_data(
  dyads_cross,
  dyad = coupleID,
  member = personID,
  role = gender,
  keep_compositions = c("female-female", "male-male"),
  seed = 123
)

levels(mixed_cross_data_included$.composition)
#> [1] "female_x_female" "male_x_male"
```

*Note* that whenever you need to refer to a dyad type, the order of
members does not matter (e.g., `male-female` and `female-male` will both
work), and you can use different separators like `male_female`,
`male_x_female`, or `male female`.

### Setting distinguishable dyads to be treated as exchangeable

A distinguishable composition can be fitted as an exchangeable one
without having to prepare the data again. Its `.member_contrast_*`
column is added by default (`include_arbitrary_member_contrast = TRUE`),
so the same data can be used to fit both the distinguishable and the
exchangeable model in separate APIMs (see [testing distinguishability in
the APIM
vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#testing-distinguishability)).

`set_exchangeable_compositions` reclassifies a distinguishable
composition as exchangeable in the data itself. This is only needed to
pool it with `pool_compositions`, or to prepare DIM columns for it while
`role` is supplied.

### Pooling dyad compositions

Pooled compositions share some or all parameters. Usually, it is best to
pool in the model formula, by adding up the compositions’ indicators and
member contrasts with [`I()`](https://rdrr.io/r/base/AsIs.html). One
prepared dataset can then fit both the pooled and the unpooled model,
and
[`dyadMLM::compare_nested_models()`](https://pascal-kueng.github.io/dyadMLM/reference/compare_nested_models.md)
can test the pooling. The fixed effects and the covariance can also be
pooled separately. The [vignette on multiple dyad
compositions](https://pascal-kueng.github.io/dyadMLM/articles/multiple-compositions.html#pool-parameters-across-compositions)
shows this step by step.

When the pooling is decided in advance, for example on theoretical
considerations, `pool_compositions` provides an alternative (though the
[`I()`](https://rdrr.io/r/base/AsIs.html) syntax is still recommended).
It pools exchangeable compositions in the data instead. A model fitted
to the pooled data is the same model as the
[`I()`](https://rdrr.io/r/base/AsIs.html) version. `pool_compositions`
is also needed to prepare DIM columns for several compositions while
`role` is supplied, because DIM requires one exchangeable composition.
Here, `male-male` and `female-female` dyads become one `same-gender`
composition:

``` r

mixed_cross_data_pooled <- dyadMLM::prepare_dyad_data(
  dyads_cross,
  dyad = coupleID,
  member = personID,
  role = gender,
  pool_compositions = list(
    "same-gender" = c("male-male", "female-female")
  ),
  seed = 123
)

grep("^\\.(is|member_contrast)_", names(mixed_cross_data_pooled), value = TRUE)
#> [1] ".is_female_x_male_female"                
#> [2] ".is_female_x_male_male"                  
#> [3] ".is_same_gender"                         
#> [4] ".member_contrast_female_x_male_arbitrary"
#> [5] ".member_contrast_same_gender_arbitrary"
```

Only exchangeable compositions can be pooled. To pool `female-male` with
other compositions, first reclassify it with
`set_exchangeable_compositions`.

## Next steps

Continue with the [Actor-Partner Interdependence Model (APIM)
vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.md).

## Citation

If you use `dyadMLM`, please cite the version of the package you use.
Obtain the citation via:

``` r

citation("dyadMLM")
#> To cite package 'dyadMLM' in publications use:
#> 
#>   Küng, P. (2026). dyadMLM: Tools for dyadic multilevel models (Version
#>   0.3.1.9000) [Computer software].
#>   https://doi.org/10.5281/zenodo.21481720
#> 
#> A BibTeX entry for LaTeX users is
#> 
#>   @Manual{,
#>     title = {dyadMLM: Tools for dyadic multilevel models},
#>     author = {Pascal Küng},
#>     year = {2026},
#>     note = {R package version 0.3.1.9000},
#>     doi = {10.5281/zenodo.21481720},
#>   }
```

## References

Bolger, Niall, and Jean-Philippe Laurenceau. 2013. *Intensive
Longitudinal Methods: An Introduction to Diary and Experience Sampling
Research*. Guilford Press.
<https://www.guilford.com/books/Intensive-Longitudinal-Methods/Bolger-Laurenceau/9781462506781>.

Bolger, Niall, Jean-Philippe Laurenceau, and Ana DiGiovanni. 2025.
“Unified Analysis Model for Indistinguishable and Distinguishable
Dyads.” *Innovations in Interpersonal Relationships and Health Research:
Advancing the Integration of Interdisciplinary Approaches to Dyadic
Behavior Change*. <https://doi.org/10.17605/OSF.IO/WYDCJ>.

Gottfredson, Nisha C. 2019. “A Straightforward Approach for Coping with
Unreliability of Person Means When Parsing Within-Person and
Between-Person Effects in Longitudinal Studies.” *Addictive Behaviors*
94: 156–61. <https://doi.org/10.1016/j.addbeh.2018.09.031>.

Iida, Masumi, Gwendolyn Seidman, and Patrick E. Shrout. 2018. “Models of
Interdependent Individuals Versus Dyadic Processes in Relationship
Research.” *Journal of Social and Personal Relationships* 35 (1): 59–88.
<https://doi.org/10.1177/0265407517725407>.

Kenny, David A., and William Cook. 1999. “Partner Effects in
Relationship Research: Conceptual Issues, Analytic Difficulties, and
Illustrations.” *Personal Relationships* 6 (4): 433–48.
<https://doi.org/10.1111/j.1475-6811.1999.tb00202.x>.

Ledermann, Thomas, and David A. Kenny. 2017. “Analyzing Dyadic Data with
Multilevel Modeling Versus Structural Equation Modeling: A Tale of Two
Methods.” *Journal of Family Psychology* 31 (4): 442–52.
<https://doi.org/10.1037/fam0000290>.

Rosario, Kareena S. del, and Tessa V. West. 2025. “A Practical Guide to
Specifying Random Effects in Longitudinal Dyadic Multilevel Modeling.”
*Advances in Methods and Practices in Psychological Science* 8 (3):
25152459251351286. <https://doi.org/10.1177/25152459251351286>.
