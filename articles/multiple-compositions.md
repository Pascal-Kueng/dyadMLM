# Multiple Dyad Compositions in One Model

This vignette fits distinguishable and exchangeable dyads in one model
and tests which parameters they can share. For example, you may study
how support relates to closeness in female-male, female-female and
male-male couples. It assumes you know the [APIM
vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.md).

Earlier multilevel implementations of APIMs that include multiple
compositions seem to be relatively rare, and I found no example that
does not restrict the residual structure. In one implementation, all
couples shared one exchangeable covariance structure (West et al. 2008;
Spahr and Robbins 2025). In another, each couple type had its own
exchangeable structure, but in that structure, women and men in
different-gender couples shared one residual variance (Wickham et al.
2016). If compositions or roles differ, such restrictions can distort
standard errors and tests, so these restrictions should be tested.
Multiple-group structural equation models can give each composition its
own structure (Ledermann et al. 2017; see Bolger et al. 2025 for a
framework in development), but I know of no such framework for
multilevel models, and no prior work that has fitted such multilevel
models in R.

I thus present the following framework that fits models with `glmmTMB`.
`brms` does not yet support this workflow directly. With members coded 1
and 2, its `unstr()` structure assumes the same residual correlation in
every composition.

## One model for several compositions

In a regular model, the intercept is a hidden column with the value `1`
for every person in the dataset. An actor effect `x` is `x` times this
column, which reduces to `x` because the 1 is constant across rows. A
random intercept `(1 | coupleID)` uses the same column.

In a dual-intercept model such as the distinguishable APIM, we remove
that global column by writing `0 + ...`. We then add a column that is 1
for the first role and 0 for the other role, and vice versa. Used for
the intercepts and in the interactions, these role indicators let us
estimate two models in one. The excerpts below leave out partner effects
and `dispformula = ~ 0`, which the full models further down include.

``` r

closeness ~ 0 + # No global intercept

  # One intercept per role
  .is_female +
  .is_male +

  # One actor effect per role
  .is_female:.provided_support_gmc_actor +
  .is_male:.provided_support_gmc_actor +

  # Residual covariance: one variance per role and their covariance
  us(0 + .is_female + .is_male | coupleID)
```

This concept extends to multiple compositions.

An exchangeable composition would usually be modelled on its own with
the shared and difference blocks of del Rosario and West (2025):

``` r

closeness ~ 1 + # One intercept

  # One pooled actor effect for both members of the dyad
  .provided_support_gmc_actor +

  # One residual covariance, expressed as a shared and a difference block
  us(1 | coupleID) +
  us(0 + .member_contrast_arbitrary | coupleID)
```

To model it alongside other compositions, we replace the global `1` with
the composition’s indicator, and use its own member contrast:

``` r

closeness ~ 0 + # No global intercept
  .is_female_x_female + # Female-female intercept

  # Pooled actor effect, active only in female-female dyads
  .is_female_x_female:.provided_support_gmc_actor +

  # Female-female residual covariance: shared and difference block
  us(0 + .is_female_x_female | coupleID) +
  us(0 + .member_contrast_female_x_female_arbitrary | coupleID)
```

A distinguishable composition is modelled on its own as in the excerpt
above. To model it alongside other compositions, we use the role
indicators of that composition, which are 0 on all other rows:

``` r

closeness ~ 0 + # No global intercept

  # One intercept per role, active only in female-male dyads
  .is_female_x_male_female +
  .is_female_x_male_male +

  # One actor effect per role, active only in female-male dyads
  .is_female_x_male_female:.provided_support_gmc_actor +
  .is_female_x_male_male:.provided_support_gmc_actor +

  # Female-male residual covariance: one variance per role and their covariance
  us(0 + .is_female_x_male_female + .is_female_x_male_male | coupleID)
```

The same terms side by side:

|  | One composition | Several compositions |
|:---|:---|:---|
| **Exchangeable (female-female)** |  |  |
| Intercept | `1` | `0 + .is_female_x_female` |
| Actor effect | `x` | `.is_female_x_female:x` |
| Shared block | `us(1 | coupleID)` | `us(0 + .is_female_x_female | coupleID)` |
| Difference block | `us(0 + .member_contrast_arbitrary | coupleID)` | `us(0 + .member_contrast_female_x_female_arbitrary | coupleID)` |
| **Distinguishable (female-male)** |  |  |
| Intercepts | `0 + .is_female + .is_male` | `0 + .is_female_x_male_female + .is_female_x_male_male` |
| Actor effects | `.is_female:x + .is_male:x` | `.is_female_x_male_female:x + .is_female_x_male_male:x` |
| Residual covariance | `us(0 + .is_female + .is_male | coupleID)` | `us(0 + .is_female_x_male_female + .is_female_x_male_male | coupleID)` |

Each person has exactly one active indicator, so the model separates
into one APIM per composition. Covariances across compositions are not
estimated, because each dyad belongs to only one composition. Each
parameter belongs to one composition, so fitting the compositions
together does not pull their estimates toward each other. Separate fits
per composition, on the same prepared data, estimate the same
parameters, apart from small numerical differences. Partial pooling
would need a different model, such as a common effect plus random
deviations per composition.

The main benefits of estimating everything in one model instead of
separate ones are that effects can be compared directly across
compositions with statistical tests (for example with
[`marginaleffects::hypotheses()`](https://rdrr.io/pkg/marginaleffects/man/hypotheses.html)),
and that some parameters can be pooled across compositions and the
constraints tested, as shown further down. Pooled parameters are
estimated from more dyads, which can increase power.

To pool compositions, for example to estimate one APIM for all
same-gender dyads instead of separate ones for female-female and
male-male dyads, use an indicator that is 1 in all compositions that
should be pooled. A simple way to do this without additional data
preparation is [`I()`](https://rdrr.io/r/base/AsIs.html) in the model
formula, which computes a column as if it were done on the data frame.
For example, `I(.is_female_x_female + .is_male_x_male)` is 1 on every
row where either indicator is 1, and 0 otherwise. If we pool all
compositions, the indicator is 1 on every row, and we are back at the
ordinary APIM with one intercept.

## Prepare the data

`dyads_cross` contains female-male, female-female and male-male dyads.
`include_arbitrary_member_contrast = TRUE` (the default) adds a member
contrast for the female-male composition as well, which we need to fit
it as exchangeable.

``` r

mixed_data <- dyadMLM::prepare_dyad_data(
  dyadMLM::dyads_cross,
  dyad = coupleID,
  member = personID,
  role = gender,
  predictors = provided_support,
  model_types = "apim",
  add_apim_gmc_predictors = TRUE,
  include_arbitrary_member_contrast = TRUE,
  seed = 123
)

print(mixed_data, n = 4)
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
#> #   .{pred}_actor                      APIM actor predictor: actor's original
#> #                                      predictor values
#> #   .{pred}_partner                    APIM partner predictor: partner's
#> #                                      original predictor values
#> #   .{pred}_gmc                        APIM grand-mean-centered predictor
#> #                                      source: original values minus the mean
#> #                                      across all retained non-missing
#> #                                      observations
#> #   .{pred}_gmc_actor                  APIM grand-mean-centered actor
#> #                                      predictor: actor's value relative to the
#> #                                      mean across all retained non-missing
#> #                                      observations
#> #   .{pred}_gmc_partner                APIM grand-mean-centered partner
#> #                                      predictor: partner's value relative to
#> #                                      the mean across all retained non-missing
#> #                                      observations
#> #
#> # A tibble: 720 × 19
#>   personID coupleID gender closeness provided_support .composition 
#>      <int>    <int> <fct>      <dbl>            <dbl> <fct>        
#> 1        1        1 female      4.71             4.49 female_x_male
#> 2        2        1 male        4.61             4.76 female_x_male
#> 3        3        2 female      6.69             4.09 female_x_male
#> 4        4        2 male        5.98             6.20 female_x_male
#> # ℹ 716 more rows
#> # ℹ 13 more variables: .composition_role <fct>, .is_female_x_female <dbl>,
#> #   .is_female_x_male_female <dbl>, .is_female_x_male_male <dbl>,
#> #   .is_male_x_male <dbl>, .member_contrast_female_x_female_arbitrary <dbl>,
#> #   .member_contrast_female_x_male_arbitrary <dbl>,
#> #   .member_contrast_male_x_male_arbitrary <dbl>, .provided_support_gmc <dbl>,
#> #   .provided_support_actor <dbl>, .provided_support_partner <dbl>, …
```

## Fit the full model

Each composition has its own intercept, actor effect, partner effect and
residual covariance (random-effect blocks). In female-male dyads, the
intercepts, effects and residual variances can differ by role, and the
residual covariance is a free 2 × 2 block. Each same-gender composition
has an exchangeable residual covariance, written as a shared and a
difference block (see the [APIM
vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#exchangeable-residual-structure)).

``` r

full_model <- glmmTMB::glmmTMB(
  closeness ~ 0 + # No global intercept

    # Female-female: intercept, actor and partner effect
    .is_female_x_female +
    .is_female_x_female:.provided_support_gmc_actor +
    .is_female_x_female:.provided_support_gmc_partner +

    # Male-male: intercept, actor and partner effect
    .is_male_x_male +
    .is_male_x_male:.provided_support_gmc_actor +
    .is_male_x_male:.provided_support_gmc_partner +

    # Female-male: separate intercepts, actor and partner effects for women
    # and men
    .is_female_x_male_female +
    .is_female_x_male_male +
    .is_female_x_male_female:.provided_support_gmc_actor +
    .is_female_x_male_male:.provided_support_gmc_actor +
    .is_female_x_male_female:.provided_support_gmc_partner +
    .is_female_x_male_male:.provided_support_gmc_partner +

    # Female-female residual covariance: shared and difference block
    us(0 + .is_female_x_female | coupleID) +
    us(0 + .member_contrast_female_x_female_arbitrary | coupleID) +

    # Male-male residual covariance: shared and difference block
    us(0 + .is_male_x_male | coupleID) +
    us(0 + .member_contrast_male_x_male_arbitrary | coupleID) +

    # Female-male residual covariance: one variance per role and their
    # covariance
    us(0 + .is_female_x_male_female + .is_female_x_male_male | coupleID),
  dispformula = ~ 0, # Residual variance is in the random part
  family = gaussian(),
  data = mixed_data
)

summary(full_model)
#>  Family: gaussian  ( identity )
#> Formula:          
#> closeness ~ 0 + .is_female_x_female + .is_female_x_female:.provided_support_gmc_actor +  
#>     .is_female_x_female:.provided_support_gmc_partner + .is_male_x_male +  
#>     .is_male_x_male:.provided_support_gmc_actor + .is_male_x_male:.provided_support_gmc_partner +  
#>     .is_female_x_male_female + .is_female_x_male_male + .is_female_x_male_female:.provided_support_gmc_actor +  
#>     .is_female_x_male_male:.provided_support_gmc_actor + .is_female_x_male_female:.provided_support_gmc_partner +  
#>     .is_female_x_male_male:.provided_support_gmc_partner + us(0 +  
#>     .is_female_x_female | coupleID) + us(0 + .member_contrast_female_x_female_arbitrary |  
#>     coupleID) + us(0 + .is_male_x_male | coupleID) + us(0 + .member_contrast_male_x_male_arbitrary |  
#>     coupleID) + us(0 + .is_female_x_male_female + .is_female_x_male_male |  
#>     coupleID)
#> Dispersion:                 ~0
#> Data: mixed_data
#> 
#>       AIC       BIC    logLik -2*log(L)  df.resid 
#>    1948.4    2035.4    -955.2    1910.4       701 
#> 
#> Random effects:
#> 
#> Conditional model:
#>  Groups     Name                                       Variance Std.Dev. Corr 
#>  coupleID   .is_female_x_female                        0.5781   0.7603        
#>  coupleID.1 .member_contrast_female_x_female_arbitrary 0.3286   0.5732        
#>  coupleID.2 .is_male_x_male                            0.5719   0.7562        
#>  coupleID.3 .member_contrast_male_x_male_arbitrary     0.2810   0.5301        
#>  coupleID.4 .is_female_x_male_female                   0.8916   0.9442        
#>             .is_female_x_male_male                     0.8343   0.9134   0.30 
#> Number of obs: 720, groups:  coupleID, 360
#> 
#> Conditional model:
#>                                                        Estimate Std. Error
#> .is_female_x_female                                     5.42800    0.07659
#> .is_male_x_male                                         4.30486    0.07939
#> .is_female_x_male_female                                5.50400    0.08908
#> .is_female_x_male_male                                  4.51762    0.08617
#> .is_female_x_female:.provided_support_gmc_actor         1.19898    0.07655
#> .is_female_x_female:.provided_support_gmc_partner       0.35449    0.07655
#> .provided_support_gmc_actor:.is_male_x_male             0.79591    0.07608
#> .provided_support_gmc_partner:.is_male_x_male           0.26435    0.07608
#> .provided_support_gmc_actor:.is_female_x_male_female    1.46654    0.12321
#> .provided_support_gmc_actor:.is_female_x_male_male      0.91142    0.10777
#> .provided_support_gmc_partner:.is_female_x_male_female  0.34944    0.11141
#> .provided_support_gmc_partner:.is_female_x_male_male    0.22226    0.11918
#>                                                        z value Pr(>|z|)    
#> .is_female_x_female                                      70.87  < 2e-16 ***
#> .is_male_x_male                                          54.22  < 2e-16 ***
#> .is_female_x_male_female                                 61.79  < 2e-16 ***
#> .is_female_x_male_male                                   52.43  < 2e-16 ***
#> .is_female_x_female:.provided_support_gmc_actor          15.66  < 2e-16 ***
#> .is_female_x_female:.provided_support_gmc_partner         4.63 3.64e-06 ***
#> .provided_support_gmc_actor:.is_male_x_male              10.46  < 2e-16 ***
#> .provided_support_gmc_partner:.is_male_x_male             3.47 0.000512 ***
#> .provided_support_gmc_actor:.is_female_x_male_female     11.90  < 2e-16 ***
#> .provided_support_gmc_actor:.is_female_x_male_male        8.46  < 2e-16 ***
#> .provided_support_gmc_partner:.is_female_x_male_female    3.14 0.001710 ** 
#> .provided_support_gmc_partner:.is_female_x_male_male      1.86 0.062197 .  
#> ---
#> Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1
```

The shared and difference blocks of exchangeable compositions are
rotated, so they can be hard to interpret and to compare with the
female-male block, which is on the member scale.
[`recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md)
transforms each shared and difference pair back to the member scale, so
all blocks can be read the same way.

``` r

print(
  dyadMLM::recover_exchangeable_covariance(full_model, dyad = coupleID),
  representation = "sdcor"
)
#> The back-transformed result does not include 120 dyads, because the model has no member contrast for them. This is usually the case when they are modelled as distinguishable. In this case, that's the correct and expected result, and to see their variances and correlations, use `VarCorr(model)`.
#> 
#> If you wanted to model them as exchangeable, supply the data used to fit the model in `data`. If you made the member contrast yourself, also name it in the function, such as `member_contrast = my_contrast`.
#> Estimates for the members of exchangeable dyads (2 results)
#> 
#> ── Covariance 1: female_x_female, level coupleID ───────────────────────────────
#> Shared:     us(0 + .is_female_x_female | coupleID)
#> Difference: us(0 + .member_contrast_female_x_female_arbitrary | coupleID)
#> 
#> Standard deviations (diagonal) and correlations:
#>                         1     2    
#> 1 member_1: (Intercept) 0.952 0.275
#> 2 member_2: (Intercept) 0.275 0.952
#> 
#> ── Covariance 2: male_x_male, level coupleID ───────────────────────────────────
#> Shared:     us(0 + .is_male_x_male | coupleID)
#> Difference: us(0 + .member_contrast_male_x_male_arbitrary | coupleID)
#> 
#> Standard deviations (diagonal) and correlations:
#>                         1     2    
#> 1 member_1: (Intercept) 0.924 0.341
#> 2 member_2: (Intercept) 0.341 0.924
```

## Compare effects across compositions

To test which fixed effects differ across compositions, one
straightforward approach is to use
[`marginaleffects::hypotheses()`](https://rdrr.io/pkg/marginaleffects/man/hypotheses.html)
to test contrasts between coefficients. In the hypotheses,
`conditional_` refers to coefficients of the mean model. With the
grand-mean centered predictors, an intercept is the expected closeness
when both members report the average support. A positive estimate means
the left side is higher. The names in the hypothesis have to be written
exactly the way `summary(full_model)` prints them. Names that contain
`:` have to be written in backticks. `re.form = NA` does not change
these results, because the hypotheses compare fixed-effect coefficients
directly. It is used here because `marginaleffects` otherwise produces a
warning meant for predictions that include random effects.

``` r

# Female-female versus male-male intercept
marginaleffects::hypotheses(
  full_model,
  hypothesis = "conditional_.is_female_x_female = conditional_.is_male_x_male",
  re.form = NA
)
#> 
#>                                                   Hypothesis Estimate
#>  conditional_.is_female_x_female=conditional_.is_male_x_male     1.12
#>  Std. Error    z Pr(>|z|)    S 2.5 % 97.5 %
#>        0.11 10.2   <0.001 78.5 0.907   1.34

# Actor effect of men in female-male versus male-male dyads
marginaleffects::hypotheses(
  full_model,
  hypothesis = paste(
    "`conditional_.provided_support_gmc_actor:.is_female_x_male_male` =",
    "`conditional_.provided_support_gmc_actor:.is_male_x_male`"
  ),
  re.form = NA
)
#> 
#>                                                                                                                  Hypothesis
#>  `conditional_.provided_support_gmc_actor:.is_female_x_male_male`=`conditional_.provided_support_gmc_actor:.is_male_x_male`
#>  Estimate Std. Error     z Pr(>|z|)   S  2.5 % 97.5 %
#>     0.116      0.132 0.876    0.381 1.4 -0.143  0.374

# Average actor effect in female-male versus same-gender dyads
marginaleffects::hypotheses(
  full_model,
  hypothesis = paste(
    "(`conditional_.provided_support_gmc_actor:.is_female_x_male_female` +",
    "`conditional_.provided_support_gmc_actor:.is_female_x_male_male`) / 2 =",
    "(`conditional_.is_female_x_female:.provided_support_gmc_actor` +",
    "`conditional_.provided_support_gmc_actor:.is_male_x_male`) / 2"
  ),
  re.form = NA
)
#> 
#>                                                                                                                                                                                                                                                           Hypothesis
#>  (`conditional_.provided_support_gmc_actor:.is_female_x_male_female`+`conditional_.provided_support_gmc_actor:.is_female_x_male_male`)/2=(`conditional_.is_female_x_female:.provided_support_gmc_actor`+`conditional_.provided_support_gmc_actor:.is_male_x_male`)/2
#>  Estimate Std. Error    z Pr(>|z|)   S   2.5 % 97.5 %
#>     0.192     0.0932 2.05   0.0399 4.6 0.00883  0.374
```

The averages in the last test weight the two roles and the two
same-gender compositions equally, unlike a pooled model. These tests
compare fixed effects only, so they cannot show differences in the
covariance.

## Pool parameters across compositions

Instead of comparing individual coefficients with `hypotheses()`, we can
also use model comparisons to test various combinations of pooled
parameters. For instance, we can test whether treating the female-male
composition as exchangeable significantly worsens the fit or not. We can
also test whether pooling male-male and female-female dyads worsens the
fit. If it does not, pooling can often make sense, as it can increase
power and simplify the model. Of course, this does not establish that no
differences exist, since other factors, such as the number of dyads in
each composition, also play a role (see [Test the
constraints](#test-the-constraints)).

One can pool just the fixed effects (for example, when the effects are
similar but the residual variances or partner correlations are not),
just the residual covariance (when the variances and partner
correlations are similar but the effects are not), or both. Pooling both
simplifies the model the most, but also relies most on the pooled
compositions or roles being alike. The examples below pool both. To pool
only one part, use the pooled terms in that part only.

### Treat female-male dyads as exchangeable

So far, women and men in female-male dyads have their own intercept,
actor effect, partner effect and residual variance. In this first
example, we treat them as fully exchangeable, so they share all four. To
do so, we use [`I()`](https://rdrr.io/r/base/AsIs.html) in the model
formula to add up the two role indicators into one pooled indicator. The
difference block uses the female-male member contrast.

``` r

fm_exchangeable_model <- glmmTMB::glmmTMB(
  closeness ~ 0 + # No global intercept

    # Female-female: intercept, actor and partner effect
    .is_female_x_female +
    .is_female_x_female:.provided_support_gmc_actor +
    .is_female_x_female:.provided_support_gmc_partner +

    # Male-male: intercept, actor and partner effect
    .is_male_x_male +
    .is_male_x_male:.provided_support_gmc_actor +
    .is_male_x_male:.provided_support_gmc_partner +

    # Female-male: one intercept, actor and partner effect for both roles
    I(.is_female_x_male_female + .is_female_x_male_male) +
    I(.is_female_x_male_female + .is_female_x_male_male):.provided_support_gmc_actor +
    I(.is_female_x_male_female + .is_female_x_male_male):.provided_support_gmc_partner +

    # Female-female residual covariance: shared and difference block
    us(0 + .is_female_x_female | coupleID) +
    us(0 + .member_contrast_female_x_female_arbitrary | coupleID) +

    # Male-male residual covariance: shared and difference block
    us(0 + .is_male_x_male | coupleID) +
    us(0 + .member_contrast_male_x_male_arbitrary | coupleID) +

    # Female-male residual covariance: shared and difference block
    us(0 + I(.is_female_x_male_female + .is_female_x_male_male) | coupleID) +
    us(0 + .member_contrast_female_x_male_arbitrary | coupleID),
  dispformula = ~ 0, # Residual variance is in the random part
  family = gaussian(),
  data = mixed_data
)

print(
  dyadMLM::recover_exchangeable_covariance(fm_exchangeable_model, dyad = coupleID),
  representation = "sdcor"
)
#> Estimates for the members of exchangeable dyads (3 results)
#> 
#> ── Covariance 1: female_x_female, level coupleID ───────────────────────────────
#> Shared:     us(0 + .is_female_x_female | coupleID)
#> Difference: us(0 + .member_contrast_female_x_female_arbitrary | coupleID)
#> 
#> Standard deviations (diagonal) and correlations:
#>                         1     2    
#> 1 member_1: (Intercept) 0.952 0.275
#> 2 member_2: (Intercept) 0.275 0.952
#> 
#> ── Covariance 2: male_x_male, level coupleID ───────────────────────────────────
#> Shared:     us(0 + .is_male_x_male | coupleID)
#> Difference: us(0 + .member_contrast_male_x_male_arbitrary | coupleID)
#> 
#> Standard deviations (diagonal) and correlations:
#>                         1     2    
#> 1 member_1: (Intercept) 0.924 0.341
#> 2 member_2: (Intercept) 0.341 0.924
#> 
#> ── Covariance 3: female_x_male, level coupleID ─────────────────────────────────
#> Shared:     us(0 + I(.is_female_x_male_female + .is_female_x_male_male) | coupleID)
#> Difference: us(0 + .member_contrast_female_x_male_arbitrary | coupleID)
#> 
#> Standard deviations (diagonal) and correlations:
#>                         1      2     
#> 1 member_1: (Intercept) 1.089  -0.039
#> 2 member_2: (Intercept) -0.039 1.089
```

The pooled female-male SD (1.09) is larger than either role’s SD in the
full model, where female-male dyads are distinguishable (0.94 and 0.91).
The partner correlation is close to zero (-0.04), whereas before it was
0.30. This is because in these data, women systematically score higher
than men (intercepts of 5.50 and 4.52 in the full model). Once both
roles share one intercept and the same effects, the model predicts
women’s closeness too low by 0.49 on average and men’s too high by 0.49.
These differences move into the residuals, which raises the SD. Because
they go in opposite directions, they also lower the partner correlation.
In this instance, a model comparison using
[`compare_nested_models()`](https://pascal-kueng.github.io/dyadMLM/reference/compare_nested_models.md)
shows that this model fits worse than the full model (p \< 0.001, see
[Test the constraints](#test-the-constraints) further down for caveats
and interpretation). Model checks by role show the misfit visually (see
the [APIM
vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#checking-partner-dependence)).
Each check draws pages for all three compositions. Only the female-male
page is shown here.

``` r

fm_simulations <- dyadMLM::simulate_dyad_responses(
  fm_exchangeable_model, seed = 123
)
dyadMLM::check_partner_dependence(
  fm_simulations,
  dyad = coupleID,
  role = gender,
  # Supply the fitting data because gender is not in the model formula.
  data = mixed_data
)
```

![Partner dependence checks for female-male dyads: histograms of
simulated SDs for women and men, partner correlation, dyad-average SD,
half-difference SD, and their correlation. The observed partner
correlation lies above its simulated 95% interval and the
half-difference SD below. Red lines mark observed
values.](multiple-compositions_files/figure-html/fm-dependence-1.png)

The observed partner correlation lies above the 95% interval of the
simulated correlations, and differences between members vary less than
simulated. So the model’s partner correlation is too low. The residual
check shows why:

``` r

dyadMLM::check_dyad_residuals(
  fm_simulations,
  dyad = coupleID,
  role = gender,
  # Supply the fitting data because gender is not in the model formula.
  data = mixed_data
)
```

![Residual distribution and pattern for women and men in female-male
dyads: uniform QQ plots with blue envelopes in the top row and PIT
quartiles across predicted outcomes in the bottom row. The women's QQ
curve lies above its envelope and the men's below. Red marks observed
values.](multiple-compositions_files/figure-html/fm-check-1.png)

The women’s QQ curve lies above its envelope, so their outcomes are
higher than the model simulates, and the men’s curve lies below. This
means that in practice, we would keep the full model. However, for this
example, we will keep simplifying the model in the next sections.

### Pool the same-gender compositions (male-male and female-female)

So far, female-female and male-male dyads have their own intercept,
effects and residual covariance. In the next example, we pool them, so
they share all of these. Female-male dyads stay exchangeable, as in the
previous step. The shared block adds up the same-gender indicators, and
the difference block their member contrasts.

``` r

same_gender_model <- glmmTMB::glmmTMB(
  closeness ~ 0 + # No global intercept

    # Same-gender dyads: one intercept, actor and partner effect
    I(.is_female_x_female + .is_male_x_male) +
    I(.is_female_x_female + .is_male_x_male):.provided_support_gmc_actor +
    I(.is_female_x_female + .is_male_x_male):.provided_support_gmc_partner +

    # Female-male: one intercept, actor and partner effect for both roles
    I(.is_female_x_male_female + .is_female_x_male_male) +
    I(.is_female_x_male_female + .is_female_x_male_male):.provided_support_gmc_actor +
    I(.is_female_x_male_female + .is_female_x_male_male):.provided_support_gmc_partner +

    # Same-gender residual covariance: summed shared and difference blocks
    us(0 + I(.is_female_x_female + .is_male_x_male) | coupleID) +
    us(0 + I(.member_contrast_female_x_female_arbitrary +
             .member_contrast_male_x_male_arbitrary) | coupleID) +

    # Female-male residual covariance: shared and difference block
    us(0 + I(.is_female_x_male_female + .is_female_x_male_male) | coupleID) +
    us(0 + .member_contrast_female_x_male_arbitrary | coupleID),
  dispformula = ~ 0, # Residual variance is in the random part
  family = gaussian(),
  data = mixed_data
)

print(
  dyadMLM::recover_exchangeable_covariance(same_gender_model, dyad = coupleID),
  representation = "sdcor"
)
#> Estimates for the members of exchangeable dyads (2 results)
#> 
#> ── Covariance 1: female_x_female + male_x_male, level coupleID ─────────────────
#> Shared:     us(0 + I(.is_female_x_female + .is_male_x_male) | coupleID)
#> Difference: us(0 + I(.member_contrast_female_x_female_arbitrary + .member_contrast_male_x_male_arbitrary) | coupleID)
#> 
#> Standard deviations (diagonal) and correlations:
#>                         1     2    
#> 1 member_1: (Intercept) 1.074 0.464
#> 2 member_2: (Intercept) 0.464 1.074
#> 
#> ── Covariance 2: female_x_male, level coupleID ─────────────────────────────────
#> Shared:     us(0 + I(.is_female_x_male_female + .is_female_x_male_male) | coupleID)
#> Difference: us(0 + .member_contrast_female_x_male_arbitrary | coupleID)
#> 
#> Standard deviations (diagonal) and correlations:
#>                         1      2     
#> 1 member_1: (Intercept) 1.089  -0.039
#> 2 member_2: (Intercept) -0.039 1.089
```

The pooled SD and partner correlation (1.07 and 0.46) are larger than in
either composition before (0.95 and 0.92, and 0.28 and 0.34). At average
support, predicted closeness is higher for female-female than for
male-male dyads (5.43 against 4.30). With one shared intercept, that
difference moves into the shared block, which raises both members’ SD
and their correlation. This model also fits worse than the previous one
(p \< 0.001). Yet, for the sake of this example, we will keep
simplifying.

### Pool all compositions

So far, female-male and same-gender dyads have their own intercept,
effects and residual covariance. In the last example, we pool all
compositions. Adding up all four indicators gives 1 on every row, so
this is the ordinary exchangeable APIM, with `1` for the intercept and
the shared block. Only the difference block still needs
[`I()`](https://rdrr.io/r/base/AsIs.html), because the data have one
member contrast per composition.

``` r

all_pooled_model <- glmmTMB::glmmTMB(
  closeness ~ 1 + # One intercept for all dyads

    # One actor and partner effect for all dyads
    .provided_support_gmc_actor +
    .provided_support_gmc_partner +

    # One residual covariance for all dyads: shared and difference block
    us(1 | coupleID) +
    us(0 + I(.member_contrast_female_x_female_arbitrary +
             .member_contrast_female_x_male_arbitrary +
             .member_contrast_male_x_male_arbitrary) | coupleID),
  dispformula = ~ 0, # Residual variance is in the random part
  family = gaussian(),
  data = mixed_data
)

print(
  dyadMLM::recover_exchangeable_covariance(all_pooled_model, dyad = coupleID),
  representation = "sdcor"
)
#> Estimates for the members of exchangeable dyads
#> 
#> ── Covariance 1: level coupleID ────────────────────────────────────────────────
#> Shared:     us(1 | coupleID)
#> Difference: us(0 + I(.member_contrast_female_x_female_arbitrary + .member_contrast_female_x_male_arbitrary + .member_contrast_male_x_male_arbitrary) | coupleID)
#> 
#> Standard deviations (diagonal) and correlations:
#>                         1     2    
#> 1 member_1: (Intercept) 1.085 0.288
#> 2 member_2: (Intercept) 0.288 1.085
```

This model again fits worse than the previous one (p \< 0.001).

### Test the constraints

Each model restricts the one before it, so
[`compare_nested_models()`](https://pascal-kueng.github.io/dyadMLM/reference/compare_nested_models.md)
tests each step.

``` r

dyadMLM::compare_nested_models(full_model, fm_exchangeable_model)
#> Likelihood-ratio test for nested models fitted to equivalent data
#> Assumes mathematical nesting and an appropriate chi-squared reference distribution.
#> 
#>                       Df    AIC    BIC  logLik deviance  Chisq Chi Df
#> fm_exchangeable_model 15 2027.9 2096.6 -998.94   1997.9              
#> full_model            19 1948.4 2035.4 -955.21   1910.4 87.448      4
#>                       Pr(>Chisq)    
#> fm_exchangeable_model               
#> full_model             < 2.2e-16 ***
#> ---
#> Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1
#> 
#> Conclusion (5% level): The likelihood-ratio test provides evidence that `full_model` fits better than `fm_exchangeable_model` (p < 0.001).
dyadMLM::compare_nested_models(fm_exchangeable_model, same_gender_model)
#> Likelihood-ratio test for nested models fitted to equivalent data
#> Assumes mathematical nesting and an appropriate chi-squared reference distribution.
#> 
#>                       Df    AIC    BIC   logLik deviance  Chisq Chi Df
#> same_gender_model     10 2114.6 2160.3 -1047.28   2094.6              
#> fm_exchangeable_model 15 2027.9 2096.6  -998.94   1997.9 96.685      5
#>                       Pr(>Chisq)    
#> same_gender_model                   
#> fm_exchangeable_model  < 2.2e-16 ***
#> ---
#> Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1
#> 
#> Conclusion (5% level): The likelihood-ratio test provides evidence that `fm_exchangeable_model` fits better than `same_gender_model` (p < 0.001).
dyadMLM::compare_nested_models(same_gender_model, all_pooled_model)
#> Likelihood-ratio test for nested models fitted to equivalent data
#> Assumes mathematical nesting and an appropriate chi-squared reference distribution.
#> 
#>                   Df    AIC    BIC  logLik deviance  Chisq Chi Df Pr(>Chisq)
#> all_pooled_model   5 2139.1 2162.0 -1064.5   2129.1                         
#> same_gender_model 10 2114.6 2160.3 -1047.3   2094.6 34.541      5  1.858e-06
#>                      
#> all_pooled_model     
#> same_gender_model ***
#> ---
#> Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1
#> 
#> Conclusion (5% level): The likelihood-ratio test provides evidence that `same_gender_model` fits better than `all_pooled_model` (p < 0.001).
```

Each test covers all constraints of its step at the same time (means,
effects, covariance). In these examples, every step fits significantly
worse (p \< 0.001). This does not mean that every pooled parameter
differs. To narrow this down, we can test the fixed effects and the
residual covariance separately by only pooling one at a time, or, for
fixed effects, use
[`marginaleffects::hypotheses()`](https://rdrr.io/pkg/marginaleffects/man/hypotheses.html).

A non-significant test does not prove that pooling is appropriate. When
compositions differ greatly in size, a pooled covariance mostly reflects
the larger one. If, for instance, a smaller composition has more
variance, confidence intervals for contrasts involving that composition
may be too narrow. With few dyads in the smaller composition, model
comparison may not reliably detect such a misfit. When in doubt, keep
the more complex model if it converges without problems.

## Diary data

`dyads_ild` has the same three compositions as before, but now observed
across 14 days with diaries. We now estimate the APIMs on both the
within-person level and the between-person level.

``` r

ild_data <- dyadMLM::prepare_dyad_data(
  dyadMLM::dyads_ild,
  dyad = coupleID,
  member = personID,
  role = gender,
  time = diaryday,
  predictors = provided_support,
  include_arbitrary_member_contrast = TRUE,
  seed = 123
) |>
  dplyr::mutate(diaryday_gmc = diaryday - mean(diaryday))

print(ild_data, n = 4)
#> # dyadMLM data
#> # Rows: 10080 | Dyads: 360 | Intensive longitudinal: yes
#> # Structure: dyad = coupleID, member = personID, role = gender, time = diaryday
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
#> #   .{pred}_cwp                        within-person predictor: momentary
#> #                                      deviations from each person's usual
#> #                                      level
#> #   .{pred}_cbp                        between-person predictor: stable
#> #                                      differences from the average person's
#> #                                      usual level
#> #   .{pred}_actor                      APIM actor predictor: actor's original
#> #                                      predictor values
#> #   .{pred}_partner                    APIM partner predictor: partner's
#> #                                      original predictor values
#> #   .{pred}_cwp_actor                  APIM within-person actor predictor:
#> #                                      actor's momentary deviations from their
#> #                                      usual level
#> #   .{pred}_cwp_partner                APIM within-person partner predictor:
#> #                                      partner's momentary deviations from
#> #                                      their usual level
#> #   .{pred}_cbp_actor                  APIM between-person actor predictor:
#> #                                      actor's stable difference from the
#> #                                      average person's usual level
#> #   .{pred}_cbp_partner                APIM between-person partner predictor:
#> #                                      partner's stable difference from the
#> #                                      average person's usual level
#> #
#> # A tibble: 10,080 × 24
#>   personID coupleID diaryday gender closeness provided_support .composition 
#>      <int>    <int>    <int> <fct>      <dbl>            <dbl> <fct>        
#> 1        1        1        0 female      3.74             4.93 female_x_male
#> 2        2        1        0 male        5.91             5.59 female_x_male
#> 3        1        1        1 female      3.72             4.89 female_x_male
#> 4        2        1        1 male        6.32             5.18 female_x_male
#> # ℹ 10,076 more rows
#> # ℹ 17 more variables: .composition_role <fct>, .is_female_x_female <dbl>,
#> #   .is_female_x_male_female <dbl>, .is_female_x_male_male <dbl>,
#> #   .is_male_x_male <dbl>, .member_contrast_female_x_female_arbitrary <dbl>,
#> #   .member_contrast_female_x_male_arbitrary <dbl>,
#> #   .member_contrast_male_x_male_arbitrary <dbl>, .provided_support_cwp <dbl>,
#> #   .provided_support_cbp <dbl>, .provided_support_actor <dbl>, …
```

### Same-day covariance

As in the distinguishable diary APIM of the [APIM
vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#concurrent-ild-gaussian-apim-for-distinguishable-dyads),
each composition and role has its own intercept, time trend, and within-
and between-person actor and partner effects. Centering `diaryday` makes
the intercepts refer to the middle of the study (day 6.5).

``` r

ild_same_day_model <- glmmTMB::glmmTMB(
  closeness ~ 0 + # No global intercept

    # Intercepts
    .is_female_x_female +
    .is_male_x_male +
    .is_female_x_male_female +
    .is_female_x_male_male +

    # Time trend and within- and between-person actor and partner effects.
    # a:(x + y) is short for a:x + a:y.
    .is_female_x_female:(diaryday_gmc +
      .provided_support_cwp_actor + .provided_support_cwp_partner +
      .provided_support_cbp_actor + .provided_support_cbp_partner) +
    .is_male_x_male:(diaryday_gmc +
      .provided_support_cwp_actor + .provided_support_cwp_partner +
      .provided_support_cbp_actor + .provided_support_cbp_partner) +
    .is_female_x_male_female:(diaryday_gmc +
      .provided_support_cwp_actor + .provided_support_cwp_partner +
      .provided_support_cbp_actor + .provided_support_cbp_partner) +
    .is_female_x_male_male:(diaryday_gmc +
      .provided_support_cwp_actor + .provided_support_cwp_partner +
      .provided_support_cbp_actor + .provided_support_cbp_partner) +

    # Stable dyad-level covariance
    us(0 + .is_female_x_female | coupleID) +
    us(0 + .member_contrast_female_x_female_arbitrary | coupleID) +
    us(0 + .is_male_x_male | coupleID) +
    us(0 + .member_contrast_male_x_male_arbitrary | coupleID) +
    us(0 + .is_female_x_male_female + .is_female_x_male_male | coupleID) +

    # Same-day covariance
    us(0 + .is_female_x_female | coupleID:diaryday) +
    us(0 + .member_contrast_female_x_female_arbitrary | coupleID:diaryday) +
    us(0 + .is_male_x_male | coupleID:diaryday) +
    us(0 + .member_contrast_male_x_male_arbitrary | coupleID:diaryday) +
    us(0 + .is_female_x_male_female + .is_female_x_male_male |
         coupleID:diaryday),
  dispformula = ~ 0, # Residual variance is in the random part
  family = gaussian(),
  data = ild_data,

  # A slightly larger fixed residual SD avoids wrong false-convergence warnings
  control = glmmTMB::glmmTMBControl(
    zerodisp_val = log(0.001 * sd(ild_data$closeness))
  )
)

print(
  dyadMLM::recover_exchangeable_covariance(ild_same_day_model, dyad = coupleID),
  representation = "sdcor"
)
#> The back-transformed result does not include 120 dyads, because the model has no member contrast for them. This is usually the case when they are modelled as distinguishable. In this case, that's the correct and expected result, and to see their variances and correlations, use `VarCorr(model)`.
#> 
#> If you wanted to model them as exchangeable, supply the data used to fit the model in `data`. If you made the member contrast yourself, also name it in the function, such as `member_contrast = my_contrast`.
#> Estimates for the members of exchangeable dyads (4 results)
#> 
#> ── Covariance 1: female_x_female, level coupleID ───────────────────────────────
#> Shared:     us(0 + .is_female_x_female | coupleID)
#> Difference: us(0 + .member_contrast_female_x_female_arbitrary | coupleID)
#> 
#> Standard deviations (diagonal) and correlations:
#>                         1     2    
#> 1 member_1: (Intercept) 0.916 0.280
#> 2 member_2: (Intercept) 0.280 0.916
#> 
#> ── Covariance 2: male_x_male, level coupleID ───────────────────────────────────
#> Shared:     us(0 + .is_male_x_male | coupleID)
#> Difference: us(0 + .member_contrast_male_x_male_arbitrary | coupleID)
#> 
#> Standard deviations (diagonal) and correlations:
#>                         1     2    
#> 1 member_1: (Intercept) 0.886 0.349
#> 2 member_2: (Intercept) 0.349 0.886
#> 
#> ── Covariance 3: female_x_female, level coupleID:diaryday ──────────────────────
#> Shared:     us(0 + .is_female_x_female | coupleID:diaryday)
#> Difference: us(0 + .member_contrast_female_x_female_arbitrary | coupleID:diaryday)
#> 
#> Standard deviations (diagonal) and correlations:
#>                         1     2    
#> 1 member_1: (Intercept) 0.971 0.212
#> 2 member_2: (Intercept) 0.212 0.971
#> 
#> ── Covariance 4: male_x_male, level coupleID:diaryday ──────────────────────────
#> Shared:     us(0 + .is_male_x_male | coupleID:diaryday)
#> Difference: us(0 + .member_contrast_male_x_male_arbitrary | coupleID:diaryday)
#> 
#> Standard deviations (diagonal) and correlations:
#>                         1     2    
#> 1 member_1: (Intercept) 0.974 0.252
#> 2 member_2: (Intercept) 0.252 0.974
```

[`recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md)
returns the exchangeable covariances. The female-male blocks are already
on the member scale, so obtain them directly from
`summary(ild_same_day_model)`.

To add random slopes, include the slope in the stable blocks of a
composition. For example, to include an actor slope in this example,
replace the stable blocks with:

``` r
# Female-male dyads: role-specific random intercepts and actor slopes
us(
  0 +
    .is_female_x_male_female +
    .is_female_x_male_male +
    .is_female_x_male_female:.provided_support_cwp_actor +
    .is_female_x_male_male:.provided_support_cwp_actor |
    coupleID
) +

# Female-female dyads: shared and difference block, each with the slope
us(
  0 +
    .is_female_x_female +
    .is_female_x_female:.provided_support_cwp_actor |
    coupleID
) +
us(
  0 +
    .member_contrast_female_x_female_arbitrary +
    .member_contrast_female_x_female_arbitrary:.provided_support_cwp_actor |
    coupleID
) +

# Male-male dyads: repeat both female-female blocks with the male-male columns
```

This estimates a very large covariance structure, which many datasets do
not support.

### Persistence across days

The generated indicators can be used for a first-order vector
autoregression (VAR(1)) in the mean (see [the APIM
vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#dynamic-models))
and for latent autoregressive processes in the residuals, with `ar1()`,
or `ou()` for unequally spaced occasions. In either case, the effects or
processes can be specified per composition or pooled as needed.

The AR processes are added to the same-day model, and its same-day
blocks need to stay. With `dispformula = ~ 0`, they hold the
day-specific part of the residual, while the AR processes hold the part
that carries over across days.

For the full model, give each exchangeable composition an autoregressive
dyad-mean process and an autoregressive dyad-difference process. The
mean process carries the members’ joint persistence, and the difference
process carries persistence in how they differ. Together, the two
processes are the full latent VAR(1) for exchangeable dyads.
[`recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md)
gives the member-level covariance of the two processes. It returns the
full matrix, with one row and column per member and day (28 × 28 here),
which can be very large.

Unfortunately, glmmTMB has no full VAR(1) for distinguishable dyads’
residuals. Instead, there are several options to get something similar,
each with its own drawbacks.

#### Share one VAR(1) across roles

One option is to use an exchangeable VAR(1) structure, as for the
same-gender dyads. The roles then share the same AR variance,
persistence and carryover, while the same-day block stays
distinguishable. For female-male dyads, the mean process uses the sum of
the role indicators, and the difference process uses the female-male
member contrast. The model below uses this structure for every
composition:

``` r

ild_ar_model <- update(
  ild_same_day_model,
  . ~ . +

    # Mean and difference AR processes for each composition (full VAR(1))
    ar1(0 + .is_female_x_female:factor(diaryday) | coupleID) +
    ar1(0 + .member_contrast_female_x_female_arbitrary:factor(diaryday) |
          coupleID) +
    ar1(0 + .is_male_x_male:factor(diaryday) | coupleID) +
    ar1(0 + .member_contrast_male_x_male_arbitrary:factor(diaryday) |
          coupleID) +
    ar1(0 + I(.is_female_x_male_female + .is_female_x_male_male):
          factor(diaryday) | coupleID) +
    ar1(0 + .member_contrast_female_x_male_arbitrary:factor(diaryday) |
          coupleID)
)
```

#### Give each role its own AR(1) process

Alternatively, we can give each female-male role its own independent
AR(1) process. Both roles then get their own AR variance and
persistence, but there is no carryover between members. Both models have
four AR parameters for the female-male dyads and are not nested, so
compare their log-likelihoods directly:

``` r

ild_ar_roles_model <- update(
  ild_same_day_model,
  . ~ . +

    # Same-gender dyads: as before
    ar1(0 + .is_female_x_female:factor(diaryday) | coupleID) +
    ar1(0 + .member_contrast_female_x_female_arbitrary:factor(diaryday) |
          coupleID) +
    ar1(0 + .is_male_x_male:factor(diaryday) | coupleID) +
    ar1(0 + .member_contrast_male_x_male_arbitrary:factor(diaryday) |
          coupleID) +

    # Female-male dyads: one AR process per role
    ar1(0 + .is_female_x_male_female:factor(diaryday) | coupleID) +
    ar1(0 + .is_female_x_male_male:factor(diaryday) | coupleID)
)

sapply(list(exchangeable = ild_ar_model, roles = ild_ar_roles_model), logLik)
#> exchangeable        roles 
#>    -14605.35    -14605.37
```

Here, the two fit about equally well.

#### Add a shared couple process

To let the members’ persistent parts move together, add a shared process
for the couple to the role processes. The lagged covariance from women
to men then equals that from men to women:

``` r

ild_ar_shared_model <- update(
  ild_ar_roles_model,
  . ~ . + ar1(0 + I(.is_female_x_male_female + .is_female_x_male_male):
                factor(diaryday) | coupleID)
)
```

To let them move apart instead (a negative correlation between the
members’ persistent parts), use
`.member_contrast_female_x_male_arbitrary` in place of the sum. Do not
add both couple processes. Together with the role processes, they are
hard to tell apart, and glmmTMB may then give wrong estimates without a
warning. A sign of this is a log-likelihood lower than that of a smaller
model nested in it.

Here, the shared process has an SD of about zero, because the data were
simulated without a couple process, and glmmTMB reports a convergence
problem. In such a case, keep the previous model.

#### Model carryover in the mean

A last option is to model carryover in the mean with lagged outcomes.
This is then a full distinguishable VAR(1) in the mean. However, the
model answers a different question and can be biased in short panels
(see [the APIM
vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#dynamic-models)).

#### Handle missing days and unequal spacing

If a day is missing for everyone, `ar1()` treats the days around it as
one step apart. To keep the gap, use a time factor column with every
scheduled day as a level, and set `drop_unused_levels = FALSE` in
`glmmTMBControl()`.

With unequally spaced occasions, replace each `ar1()` term with `ou()`
and a time column made with
[`glmmTMB::numFactor()`](https://rdrr.io/pkg/glmmTMB/man/numFactor.html),
such as `ou(0 + .is_female_x_male_female:elapsed_time | coupleID)` (see
[the APIM
vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#unequal-spacing-ou)).
Note one important caveat: `ou()` correlations cannot be negative. A
difference process with `ou()` therefore cannot show a carryover between
members larger than the own carryover.

## Summary

Modelling multiple exchangeable and/or distinguishable dyad compositions
in the same model allows the comparison of effects between them. Each
composition can keep its own parameters, or compositions can be pooled
as needed. These constraints can be tested with model comparisons
([`compare_nested_models()`](https://pascal-kueng.github.io/dyadMLM/reference/compare_nested_models.md))
and checked visually with
[`check_partner_dependence()`](https://pascal-kueng.github.io/dyadMLM/reference/check_partner_dependence.md)
and
[`check_dyad_residuals()`](https://pascal-kueng.github.io/dyadMLM/reference/check_dyad_residuals.md).
This way, differences between compositions can be tested instead of
assumed.

## References

Bolger, Niall, Jean-Philippe Laurenceau, and Ana DiGiovanni. 2025.
“Unified Analysis Model for Indistinguishable and Distinguishable
Dyads.” *Innovations in Interpersonal Relationships and Health Research:
Advancing the Integration of Interdisciplinary Approaches to Dyadic
Behavior Change*. <https://doi.org/10.17605/OSF.IO/WYDCJ>.

Ledermann, Thomas, Myriam Rudaz, and Alexander Grob. 2017. “Analysis of
Group Composition in Multimember Multigroup Data.” *Personal
Relationships* 24 (2): 242–64. <https://doi.org/10.1111/pere.12176>.

Rosario, Kareena S. del, and Tessa V. West. 2025. “A Practical Guide to
Specifying Random Effects in Longitudinal Dyadic Multilevel Modeling.”
*Advances in Methods and Practices in Psychological Science* 8 (3):
25152459251351286. <https://doi.org/10.1177/25152459251351286>.

Spahr, Chandler M., and Megan L. Robbins. 2025. “Spill the Tea, Honey:
Gossiping Predicts Well-Being in Same- and Different-Gender Couples.”
*Journal of Social and Personal Relationships* 42 (12).
<https://doi.org/10.1177/02654075251375147>.

West, Tessa V., Danielle Popp, and David A. Kenny. 2008. “A Guide for
the Estimation of Gender and Sexual Orientation Effects in Dyadic Data:
An Actor-Partner Interdependence Model Approach.” *Personality and
Social Psychology Bulletin* 34 (3): 321–36.
<https://doi.org/10.1177/0146167207311199>.

Wickham, Robert E., Charlotte L. Beard, Ellen D. B. Riggle, Esther D.
Rothblum, Sharon S. Rostosky, and Kimberly F. Balsam. 2016. “Accuracy
and Bias in Perceptions of Conflict Style Among Same-Sex and
Heterosexual Couples.” *Journal of Research in Personality* 65: 109–19.
<https://doi.org/10.1016/j.jrp.2016.10.004>.
