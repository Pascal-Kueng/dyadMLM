# Actor-Partner Interdependence Model (APIM)

``` r

library(dyadMLM)
```

This vignette focuses on Gaussian cross-sectional and intensive
longitudinal Actor-Partner Interdependence Models for distinguishable
and exchangeable dyads. The intensive longitudinal examples cover
concurrent associations, member-specific residual persistence, and a
brief lagged-outcome extension.

For data preparation options, see the [vignette on preparing dyadic
data](https://pascal-kueng.github.io/dyadMLM/articles/preparing-dyadic-data.md).
For an overview of the available model-specific vignettes, including the
[Dyad-Individual
Model](https://pascal-kueng.github.io/dyadMLM/articles/dim.md) and
[Dyadic Score
Model](https://pascal-kueng.github.io/dyadMLM/articles/dsm.md), see the
[online package overview](https://pascal-kueng.github.io/dyadMLM/). To
fit distinguishable and exchangeable compositions in one APIM and pool
them, see the [vignette on multiple dyad
compositions](https://pascal-kueng.github.io/dyadMLM/articles/multiple-compositions.md).

A vignette with non-Gaussian APIM examples is planned.

## Cross-sectional APIMs

These examples use `add_apim_gmc_predictors = TRUE`, which retains raw
APIM columns and adds variants centered over all retained non-missing
source values. Using raw columns instead changes only the intercept
reference. Do not include both variants in a model with an intercept.

### The distinguishable APIM

A conceptual example for distinguishable female-male dyads:

![Path diagram for a distinguishable cross-sectional APIM.
Grand-mean-centered female and male predictors each have an actor path
to their own outcome and a partner path to the other member's outcome.
Female and male outcomes have separate intercepts, and their residuals
covary.](apim_files/figure-html/distinguishable-apim-diagram-1.svg)

Conceptual cross-sectional APIM for distinguishable female-male dyads,
with both predictors centered using one pooled grand mean. Intercepts
$`b_\mathrm{0}`$, actor effects $`a`$, and partner effects $`p`$ can
differ by the role of the outcome member (F and M), and the two outcome
residuals covary within dyads.

For univariate MLM software like `glmmTMB`, this model is fitted in long
format with one outcome row per member, which can be visualized as:

![Two-panel path diagram for a distinguishable female-male APIM with
grand-mean-centered predictors. In the female outcome panel, female X is
the actor predictor and male X is the partner predictor of female Y,
with coefficients a F and p F. In the male outcome panel, male X is the
actor predictor and female X is the partner predictor of male Y, with
coefficients a M and p M. The outcomes have separate intercepts and
their residuals
covary.](apim_files/figure-html/distinguishable-apim-member-diagram-1.svg)

Individual-level representation of the distinguishable cross-sectional
APIM used for the long-format multilevel model. Both predictors use one
pooled grand-mean reference. For the female outcome, the female
predictor is the actor predictor and the male predictor is the partner
predictor. These roles reverse for the male outcome. Intercepts, actor
coefficients, and partner coefficients may differ by outcome role, and
the two member residuals may have different variances and covary.

#### Residual random-effects structure

For a distinguishable female-male dyad, the two members can have
different residual variances. In the notation below, the member role is
written first and $`i`$ indexes dyads. The within-dyad residual
covariance block (shared across dyads) is:

``` math
\operatorname{Cov}
\begin{pmatrix}
\epsilon_{Fi} \\
\epsilon_{Mi}
\end{pmatrix}
= \Sigma_{\epsilon}
= \begin{bmatrix}
\sigma_{\epsilon_F}^{2}
& \rho_{\epsilon_F\epsilon_M}\sigma_{\epsilon_F}\sigma_{\epsilon_M} \\
\rho_{\epsilon_F\epsilon_M}\sigma_{\epsilon_F}\sigma_{\epsilon_M}
& \sigma_{\epsilon_M}^{2}
\end{bmatrix}
```

And the full residual covariance matrix for all dyads (first three
shown) is then block-diagonal:

``` math
\Sigma_{\mathrm{model}}
= \begin{bmatrix}
\Sigma_{\epsilon} & 0 & 0 & \cdots \\
0 & \Sigma_{\epsilon} & 0 & \cdots \\
0 & 0 & \Sigma_{\epsilon} & \cdots \\
\vdots & \vdots & \vdots & \ddots
\end{bmatrix}
```

This structure is estimated with an unstructured random-effects block
such as `us(0 + .is_female + .is_male | coupleID)` and
`dispformula = ~ 0`.

The residual correlation is the correlation between the two partners’
outcomes that the fixed effects do not explain. It can come from shared
causes that are not in the model or from partners influencing each
other, and the model cannot tell these apart.

#### Fitting the distinguishable APIM with glmmTMB

We first prepare the example data with
[`dyadMLM::prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md):

``` r

apim_distinguishable_data <- dyadMLM::prepare_dyad_data(
  data = dyads_cross,
  dyad = coupleID,
  member = personID,
  role = gender,
  predictors = provided_support,
  model_types = "apim",
  add_apim_gmc_predictors = TRUE,
  # All three observed compositions in `dyads_cross` are detected and retained by
  # default. This example focuses on `female-male` dyads, so we restrict the
  # analysis here.
  keep_compositions = "female-male",
  seed = 123
)

print(apim_distinguishable_data, n=4)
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

The member contrast `.member_contrast_arbitrary` is used later for the
restricted model.

``` r

apim_distinguishable_model <- glmmTMB::glmmTMB(
  closeness ~

    # Gender-specific intercepts
    0 +
    .is_female +
    .is_male +

    # Gender-specific actor effects
    .is_female:.provided_support_gmc_actor +
    .is_male:.provided_support_gmc_actor +

    # Gender-specific partner effects
    .is_female:.provided_support_gmc_partner +
    .is_male:.provided_support_gmc_partner +

    # Dyad-level unstructured random effects represent the two partner
    # residual variances and their covariance when dispformula = ~ 0.
    # This is glmmTMB-specific syntax! `brms` uses different syntax.
    us(0 +
         .is_female +
         .is_male
       | coupleID)

  , dispformula = ~ 0
  , family = gaussian()
  , data = apim_distinguishable_data
)

summary(apim_distinguishable_model)
#>  Family: gaussian  ( identity )
#> Formula:          
#> closeness ~ 0 + .is_female + .is_male + .is_female:.provided_support_gmc_actor +  
#>     .is_male:.provided_support_gmc_actor + .is_female:.provided_support_gmc_partner +  
#>     .is_male:.provided_support_gmc_partner + us(0 + .is_female +  
#>     .is_male | coupleID)
#> Dispersion:                 ~0
#> Data: apim_distinguishable_data
#> 
#>       AIC       BIC    logLik -2*log(L)  df.resid 
#>     652.2     683.5    -317.1     634.2       231 
#> 
#> Random effects:
#> 
#> Conditional model:
#>  Groups   Name       Variance Std.Dev. Corr 
#>  coupleID .is_female 0.8916   0.9442        
#>           .is_male   0.8343   0.9134   0.30 
#> Number of obs: 240, groups:  coupleID, 120
#> 
#> Conditional model:
#>                                          Estimate Std. Error z value Pr(>|z|)
#> .is_female                                5.61050    0.08860   63.32  < 2e-16
#> .is_male                                  4.58410    0.08571   53.48  < 2e-16
#> .is_female:.provided_support_gmc_actor    1.46654    0.12321   11.90  < 2e-16
#> .is_male:.provided_support_gmc_actor      0.91142    0.10777    8.46  < 2e-16
#> .is_female:.provided_support_gmc_partner  0.34944    0.11141    3.14  0.00171
#> .is_male:.provided_support_gmc_partner    0.22226    0.11918    1.86  0.06219
#>                                             
#> .is_female                               ***
#> .is_male                                 ***
#> .is_female:.provided_support_gmc_actor   ***
#> .is_male:.provided_support_gmc_actor     ***
#> .is_female:.provided_support_gmc_partner ** 
#> .is_male:.provided_support_gmc_partner   .  
#> ---
#> Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1
```

With the common centering, the two intercepts are the expected female
and male closeness scores when both partners’ provided support equals
the pooled sample mean. The estimated coefficients map as follows:

![Fitted distinguishable APIM. Female and male intercepts 5.61 and 4.58;
actor effects 1.47 and 0.91; partner effects 0.35 and 0.22; residual SDs
0.94 and 0.91, with correlation
0.30.](apim_files/figure-html/fitted-distinguishable-apim-diagram-1.svg)

Fitted cross-sectional distinguishable APIM for the example data. Fixed
effects, residual standard deviations, and the residual correlation are
extracted from the fitted model.

The actor effect is the expected difference in a member’s closeness for
a one-point difference in their own provided support, when the partner’s
support is the same. The partner effect is the expected difference for a
one-point difference in the partner’s support, when the member’s own
support is the same. “Effect” is the usual name for these coefficients.
They are associations, averaged over dyads, and do not describe one
particular couple.

In a non-experimental design, a partner effect does not by itself show
that partners influence each other. Unmodelled shared causes or
measurement error in a predictor on which partners are similar can also
produce one, and a partner effect near zero does not rule out influence
(Kenny et al. 2006).

### The exchangeable APIM

Conceptually, the exchangeable APIM constrains several of the effects to
be equal:

![Path diagram for an exchangeable cross-sectional APIM with
grand-mean-centered predictors. Both outcomes have the same intercept.
Each member's predictor has the same actor path to their own outcome and
the same partner path to the other member's outcome. The two outcome
residuals have equal variances and
covary.](apim_files/figure-html/exchangeable-apim-diagram-1.svg)

Conceptual cross-sectional APIM for exchangeable dyads, with both
predictors centered using one pooled grand mean. The two members share
one intercept, one actor effect, and one partner effect. Their outcome
residuals have equal variances, yet still covary within dyads.

Because the member labels are arbitrary, swapping members 1 and 2 does
**not** change the model.

To estimate this model in a univariate MLM framework, we can draw a
conceptual diagram as such:

![Two-panel path diagram for an exchangeable APIM with
grand-mean-centered predictors. Both outcomes have the same intercept.
For arbitrary member 1, X 1 is the actor predictor and X 2 is the
partner predictor of Y 1. For arbitrary member 2, X 2 is the actor
predictor and X 1 is the partner predictor of Y 2. Both panels use the
same actor coefficient a and partner coefficient p, and their outcome
residuals
covary.](apim_files/figure-html/exchangeable-apim-member-diagram-1.svg)

Individual-level representation of the exchangeable cross-sectional APIM
used for the long-format multilevel model. Both predictors use one
pooled grand-mean reference. The members share the same intercept. Each
member’s own predictor has the shared actor effect, and the other
member’s predictor has the shared partner effect. The two residual
variances are equal and the residuals may covary.

#### Modeling the residual random-effects structure

For a simple random-intercept structure, equal member variances and
their covariance can be specified directly. The specification becomes
more difficult when the same exchangeability constraints must cover
several random slopes. A single homogeneous structure would impose one
variance across intercepts and slopes, whereas separate structures would
omit their correlations.

The shared/difference representation works for residuals and other
random-effect terms, including random slopes. Following del Rosario and
West (2025),
[`dyadMLM::prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md)
generates an arbitrary member-difference column, named
`.member_contrast_*`. This contrast is `+1` for one member and `-1` for
the other. The exchangeable residual structure is represented by two
separate random-effects terms: a shared dyad random intercept and a
random coefficient for this difference column. Additional random slopes
can be included in both blocks without changing this logic. Use the
`.member_contrast_*` column only in a random-effect block of its own,
separate from the shared block. If results change with `seed`, the
column is used in another part of the model, for example as a fixed
effect.

We fit a simple exchangeable APIM and then use
[`dyadMLM::recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md)
to back-transform its shared/difference representation into a
member-level residual covariance matrix.

#### Fitting the restricted exchangeable APIM with glmmTMB

The restricted model omits gender-specific fixed effects and uses the
shared/difference residual representation. We reuse
`apim_distinguishable_data`, so both models use exactly the same
prepared rows and centering. `set_exchangeable_compositions` would
instead reclassify the composition when it should be treated as
exchangeable throughout an analysis.

We then use the columns to fit the model as follows:

``` r

apim_exchangeable_model <- glmmTMB::glmmTMB(
  closeness ~
    
    # Pooled single intercept
    1 +
    
    # Pooled single actor and partner effects
    .provided_support_gmc_actor +
    .provided_support_gmc_partner +
    
    # Residual variance covariance matrix via the shared/difference
    # specification in two uncorrelated blocks
    us(1 | coupleID) +
    us(0 + .member_contrast_arbitrary | coupleID),
  dispformula = ~ 0,
  family = gaussian(),
  data = apim_distinguishable_data
)

summary(apim_exchangeable_model)
#>  Family: gaussian  ( identity )
#> Formula:          
#> closeness ~ 1 + .provided_support_gmc_actor + .provided_support_gmc_partner +  
#>     us(1 | coupleID) + us(0 + .member_contrast_arbitrary | coupleID)
#> Dispersion:                 ~0
#> Data: apim_distinguishable_data
#> 
#>       AIC       BIC    logLik -2*log(L)  df.resid 
#>     731.7     749.1    -360.8     721.7       235 
#> 
#> Random effects:
#> 
#> Conditional model:
#>  Groups     Name                       Variance Std.Dev.
#>  coupleID   (Intercept)                0.5695   0.7547  
#>  coupleID.1 .member_contrast_arbitrary 0.6156   0.7846  
#> Number of obs: 240, groups:  coupleID, 120
#> 
#> Conditional model:
#>                               Estimate Std. Error z value Pr(>|z|)    
#> (Intercept)                    5.11917    0.06889   74.31   <2e-16 ***
#> .provided_support_gmc_actor    1.28459    0.09408   13.65   <2e-16 ***
#> .provided_support_gmc_partner  0.17553    0.09408    1.87   0.0621 .  
#> ---
#> Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1
```

We use
[`dyadMLM::recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md)
to recover the interpretable variance-covariance matrix:

``` r

backtransformed <- dyadMLM::recover_exchangeable_covariance(
  apim_exchangeable_model,
  dyad = coupleID
)

# residual variance-covariance and SD-correlation representations
print(backtransformed)
#> Estimates for the members of exchangeable dyads
#> 
#> ── Covariance 1: level coupleID ────────────────────────────────────────────────
#> Shared:     us(1 | coupleID)
#> Difference: us(0 + .member_contrast_arbitrary | coupleID)
#> 
#> Variances (diagonal) and covariances:
#>                         1      2     
#> 1 member_1: (Intercept) 1.185  -0.046
#> 2 member_2: (Intercept) -0.046 1.185 
#> 
#> Standard deviations (diagonal) and correlations:
#>                         1      2     
#> 1 member_1: (Intercept) 1.089  -0.039
#> 2 member_2: (Intercept) -0.039 1.089
```

#### Back-transformation formulas

The back-transformation follows directly from the shared and
member-difference random effects. If $`u_j`$ is the shared effect for
dyad $`j`$ and $`\widetilde{u}_j`$ its member-difference effect, the two
member effects are

``` math
u_{1j} = u_j + \widetilde{u}_j,
\qquad
u_{2j} = u_j - \widetilde{u}_j.
```

Because the two fitted blocks are independent,

``` math
\operatorname{Var}(u_{1j}) = \operatorname{Var}(u_{2j})
= \operatorname{Var}(u_j) + \operatorname{Var}(\widetilde{u}_j),
\qquad
\operatorname{Cov}(u_{1j}, u_{2j})
= \operatorname{Var}(u_j) - \operatorname{Var}(\widetilde{u}_j).
```

With random slopes, the same holds for whole matrices. Write both blocks
with the same terms in the same order. If $`\mathbf{S}`$ is the
covariance matrix of the shared block and $`\mathbf{D}`$ that of the
member-difference block, then $`\mathbf{S} + \mathbf{D}`$ is the
covariance matrix within each member, and $`\mathbf{S} - \mathbf{D}`$
the one between the two members. Add and subtract variances and
covariances, not standard deviations and correlations.

The formulas also apply to shared and member-difference blocks that
[`recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md)
leaves out, such as those of a zero-inflation part. The result is then
on the linear-predictor scale of that part.

#### Results of the fitted exchangeable APIM

With the common centering, the shared intercept is the expected
closeness of either member when both partners’ provided support equals
the pooled sample mean. The output can now be mapped as follows:

![Fitted exchangeable APIM. Intercept 5.12, actor effect 1.28, partner
effect 0.18, common residual SD 1.09, and residual correlation
-0.04.](apim_files/figure-html/fitted-exchangeable-apim-diagram-1.svg)

Fitted cross-sectional exchangeable APIM for the example data. The
common member residual standard deviation and residual correlation are
back-transformed from the fitted mean and difference components.

### Testing distinguishability

Distinguishability can be evaluated by comparing a full model in which
the two roles may differ with a restricted exchangeable model. This
comparison tests the imposed equality constraints jointly. Here, they
concern the fixed intercepts, actor effects, partner effects, and
residual variances.

Both models use the same prepared data object. The full model uses its
retained role indicators. The restricted model instead uses the
arbitrary member contrast, which is added by default, for the
exchangeability-constrained residual structure.

[`dyadMLM::compare_nested_models()`](https://pascal-kueng.github.io/dyadMLM/reference/compare_nested_models.md)
verifies that both models use equivalent original observations before
performing the likelihood-ratio test:

``` r

dyadMLM::compare_nested_models(
  apim_exchangeable_model,
  apim_distinguishable_model
)
#> Likelihood-ratio test for nested models fitted to equivalent data
#> Assumes mathematical nesting and an appropriate chi-squared reference distribution.
#> 
#>                            Df    AIC    BIC  logLik deviance  Chisq Chi Df
#> apim_exchangeable_model     5 731.67 749.07 -360.83   721.67              
#> apim_distinguishable_model  9 652.22 683.55 -317.11   634.22 87.448      4
#>                            Pr(>Chisq)    
#> apim_exchangeable_model                  
#> apim_distinguishable_model  < 2.2e-16 ***
#> ---
#> Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1
#> 
#> Conclusion (5% level): The likelihood-ratio test provides evidence that `apim_distinguishable_model` fits better than `apim_exchangeable_model` (p < 0.001).
```

The test provides evidence against all restrictions jointly, but it does
not show which parameter differs. The helper also cannot determine
whether the models are mathematically nested. That remains a modeling
requirement.

### Checking partner dependence

The model comparison tests the restrictions jointly. Predictive checks
show whether the restricted model reproduces each role’s variance and
the partner correlation. We supply the original roles to examine their
variances separately.

``` r

apim_simulations <- dyadMLM::simulate_dyad_responses(
  apim_exchangeable_model, seed = 123
)
dyadMLM::check_partner_dependence(
  apim_simulations,
  dyad = coupleID,
  role = gender,
  # Supply the fitting data because gender is not in the model formula.
  data = apim_distinguishable_data
)
```

![Six predictive-check histograms. Member SDs and partner correlation
are in the top row; dyad-average and half-difference summaries are in
the bottom row. Red lines mark observed
values.](apim_files/figure-html/check-cross-apim-1.svg)

The top row shows role-specific SDs and partner correlation. The bottom
row shows the same information using dyad averages and half the
differences between partners. Histograms show simulated values and red
lines mark observed values. A red line far from most simulations
suggests a mismatch.

Here, the restricted model produces a lower partner correlation than
observed. It also overstates how much the partner differences vary
across dyads. The plots do not identify which restriction causes the
mismatch.

By default, the check subtracts the model’s fixed-effect predictions
from observed and simulated responses. Good agreement is often expected
for variances and correlations estimated from the same data. See the
[function
help](https://pascal-kueng.github.io/dyadMLM/reference/check_partner_dependence.html)
for details and interpretation. Simulation studies show how often the
check detects [omitted partner
dependence](https://pascal-kueng.github.io/dyadMLM/articles/partner-dependence-simulation.html)
and [incorrect covariance
pooling](https://pascal-kueng.github.io/dyadMLM/articles/covariance-pooling.html),
and how often it raises false alarms. For intensive longitudinal data,
also supply `member` and `time`. A [separate
study](https://pascal-kueng.github.io/dyadMLM/articles/ild-partner-dependence.html)
covers this case.

### Checking residuals and outcomes

We reuse `apim_simulations` with
[`check_dyad_residuals()`](https://pascal-kueng.github.io/dyadMLM/reference/check_dyad_residuals.html)
and
[`check_dyad_outcomes()`](https://pascal-kueng.github.io/dyadMLM/reference/check_dyad_outcomes.html).
The residual check uses PIT residuals, which rank each outcome from 0
(low) to 1 (high) among its simulated values. The outcome check compares
outcome distributions and summaries.

We check by gender (`role = gender`), even though the restricted model
treats partners as exchangeable. We do this because role differences the
model misses can cancel out when all observations are pooled: if one
role’s outcomes are higher than simulated and the other’s lower, a
pooled check can look fine. Here, the pooled QQ plot (not shown) stays
inside its envelope. Any other column that gives each member a fixed
role, such as older and younger partner, can be checked the same way.

With `predictors`, we add a page of PIT quartiles across the partner’s
provided support. If the model captures the partner effect, the
quartiles stay near their dashed lines at 0.25, 0.5, and 0.75 for all
levels of partner support. With a missing or misspecified partner
effect, they move away from these lines as partner support changes.

``` r

dyadMLM::check_dyad_residuals(
  apim_simulations,
  dyad = coupleID,
  role = gender,
  predictors = ".provided_support_gmc_partner",
  data = apim_distinguishable_data
)
```

![Residual distribution and pattern for women and men: uniform QQ plots
with blue envelopes in the top row and PIT quartiles across predicted
outcomes in the bottom row. Red marks observed
values.](apim_files/figure-html/check-residuals-apim-1.png)![Residual
spread for women and men: mean PIT distance histograms. Red marks
observed
values.](apim_files/figure-html/check-residuals-apim-2.png)![Residual
patterns for women and men: PIT quartiles across the partner's provided
support with blue envelopes. Red curves show observed
values.](apim_files/figure-html/check-residuals-apim-3.png)

``` r

dyadMLM::check_dyad_outcomes(
  apim_simulations,
  dyad = coupleID,
  role = gender,
  data = apim_distinguishable_data
)
```

![Outcome checks for women and men: outcome ECDFs in the top row, then
histograms of the response SD and the largest absolute deviation. Red
marks observed
values.](apim_files/figure-html/check-outcomes-apim-1.png)

Look for flags (red curves outside their blue envelopes, or red lines
outside their dashed limits) that form a pattern across plots. Here,
women’s observed closeness is higher than simulated and men’s closeness
is lower, in the QQ plots, the PIT quartiles, and the outcome ECDFs. For
men, the gap grows at high predicted outcomes, as well as at high
partner support. Mean PIT distance, response SDs, and largest absolute
deviations stay within their limits. These panels mainly react to
spread, so the model seems to reproduce how much closeness varies around
its predictions. The pattern suggests that the model omits relevant
gender differences, at least in mean closeness.

Adding gender-specific intercepts (`0 + .is_female + .is_male` instead
of `1`) makes the actor estimate smaller and the partner estimate
larger. Women provide slightly more support than men here, so the
omitted gender difference in mean closeness had shifted both estimates.
Rechecking this model (not shown) flags only men’s PIT quartiles across
predicted outcomes. The distinguishable APIM, which also lets actor and
partner effects and residual variances differ by gender, shows no flags.
The [simulation
study](https://pascal-kueng.github.io/dyadMLM/articles/distribution-checks.html)
shows how often these panels flag correct and mismatched models.

If you know [DHARMa](https://CRAN.R-project.org/package=DHARMa): the
uniform QQ plot and the PIT quartiles across predicted outcomes use the
same principle as its residual plots and are read the same way. Two
things differ:

1.  Our simulations redraw all random effects. DHARMa’s default (since
    version 0.5.0) holds them at their fitted values and redraws only
    the residual variation. In APIMs fitted with `dispformula = ~ 0`, as
    here, the random effects absorb all residual variation, so these
    simulations would reproduce the data almost exactly. Redrawing all
    random effects also keeps partner dependence in the reference.
2.  The blue envelopes are global envelopes (Myllymäki et al. 2017)
    built from whole simulated datasets, which keep the fitted partner
    and time dependence. They are an alternative to DHARMa’s tests,
    which assume independent residuals.

See [why we do not use DHARMa
directly](https://pascal-kueng.github.io/dyadMLM/articles/distribution-checks.html#why-not-use-dharma-directly).

### Intensive longitudinal APIMs

For longitudinal APIMs, time-varying predictors are decomposed into
within-person and between-person components before actor and partner
variables are constructed (Bolger and Laurenceau 2013; Gistelinck and
Loeys 2020). The default `"auto"` selects `"2l"` when both `time` and
`predictors` are supplied. The within-person (`cwp`) component captures
occasion-specific deviations from each member’s observed mean, whereas
the between-person (`cbp`) component captures each member’s observed
mean relative to the average of all members’ means.

Note that observed person means used to construct the between-person
(`cbp`) predictors can be unreliable when each member contributes **few
occasions**, which can bias between-person estimates (Gottfredson 2019).

#### Concurrent ILD Gaussian APIM for distinguishable dyads

The decomposition above can be combined with role-specific effects. We
first retain the female-male distinction when preparing the data:

``` r

ild_distinguishable_data <- dyadMLM::prepare_dyad_data(
  dyads_ild,
  dyad = coupleID,
  member = personID,
  role = gender,
  time = diaryday,
  predictors = provided_support,
  model_types = "apim",
  keep_compositions = "female-male"
) |>
  dplyr::mutate(
    # we grand-mean center in this example to help convergence and
    # interpretation
    diaryday_gmc = diaryday - mean(diaryday)
  )
```

The following model allows the intercepts, time trends, and within- and
between-person actor and partner effects to differ between female and
male members. Centering `diaryday` makes the role-specific intercepts
refer to the middle of the study (day 6.5):

``` r

ild_distinguishable_model <- glmmTMB::glmmTMB(
  closeness ~
    0 +

    # Role-specific intercepts
    .is_female +
    .is_male +

    # Role-specific time trends
    .is_female:diaryday_gmc +
    .is_male:diaryday_gmc +

    # Role-specific within-person actor effects
    .is_female:.provided_support_cwp_actor +
    .is_male:.provided_support_cwp_actor +

    # Role-specific within-person partner effects
    .is_female:.provided_support_cwp_partner +
    .is_male:.provided_support_cwp_partner +

    # Role-specific between-person actor effects
    .is_female:.provided_support_cbp_actor +
    .is_male:.provided_support_cbp_actor +

    # Role-specific between-person partner effects
    .is_female:.provided_support_cbp_partner +
    .is_male:.provided_support_cbp_partner +

    # Stable dyad-level covariance
    us(0 + .is_female + .is_male | coupleID) +

    # Same-occasion covariance
    us(0 + .is_female + .is_male |
         coupleID:diaryday),
  dispformula = ~ 0,
  family = gaussian(),
  data = ild_distinguishable_data,
  # A slightly larger fixed residual SD avoids wrong false-convergence warnings.
  control = glmmTMB::glmmTMBControl(
    zerodisp_val = log(0.001 * sd(ild_distinguishable_data$closeness))
  )
)
```

This model sets `zerodisp_val` in its `control` argument, which helps
avoid a wrong “false convergence” warning. With `dispformula = ~ 0`,
glmmTMB fixes the residual SD at a very small value (about 0.0001). In
diary models, the optimizer then sometimes reports “false convergence
(8)”, even when the estimates are fine, because it freaks out about the
small manually set value. Here the residual SD is fixed at 0.1% of the
outcome’s SD, instead of the default 0.0001. This removes the warning
and is still negligible for the variance-covariance matrix we model with
the random effects. This setting does not hide real problems.

##### Adding role-specific residual AR(1)

The same-occasion block above allows the partners’ residuals to covary
within a day, but it does not describe persistence across days. In
glmmTMB, we can model independent persistent AR(1) components per
member.

For distinguishable dyads, we add one term for each role while retaining
the same-occasion covariance. We spell out the complete model so the
concurrent and persistent components are visible together.

``` r

ild_distinguishable_ar_model <- glmmTMB::glmmTMB(
  closeness ~
    0 +

    # Role-specific intercepts
    .is_female +
    .is_male +

    # Role-specific time trends
    .is_female:diaryday_gmc +
    .is_male:diaryday_gmc +

    # Role-specific within-person actor effects
    .is_female:.provided_support_cwp_actor +
    .is_male:.provided_support_cwp_actor +

    # Role-specific within-person partner effects
    .is_female:.provided_support_cwp_partner +
    .is_male:.provided_support_cwp_partner +

    # Role-specific between-person actor effects
    .is_female:.provided_support_cbp_actor +
    .is_male:.provided_support_cbp_actor +

    # Role-specific between-person partner effects
    .is_female:.provided_support_cbp_partner +
    .is_male:.provided_support_cbp_partner +

    # Stable dyad-level covariance
    us(0 + .is_female + .is_male | coupleID) +

    # Same-occasion covariance
    us(0 + .is_female + .is_male |
         coupleID:diaryday) +

    # Role-specific residual persistence
    ar1(0 + .is_female:factor(diaryday) | coupleID) +
    ar1(0 + .is_male:factor(diaryday) | coupleID),
  dispformula = ~ 0,
  family = gaussian(),
  data = ild_distinguishable_data,
  # A slightly larger fixed residual SD avoids wrong false-convergence warnings.
  control = glmmTMB::glmmTMBControl(
    zerodisp_val = log(0.001 * sd(ild_distinguishable_data$closeness))
  )
)

glmmTMB::VarCorr(ild_distinguishable_ar_model)
#> 
#> Conditional model:
#>  Groups            Name                         Std.Dev. Corr        
#>  coupleID          .is_female                   0.88813              
#>                    .is_male                     0.83006  0.334       
#>  coupleID.diaryday .is_female                   0.83203              
#>                    .is_male                     0.81486  0.253       
#>  coupleID.1        .is_female:factor(diaryday)0 0.49445  0.592 (ar1) 
#>  coupleID.2        .is_male:factor(diaryday)0   0.57570  0.658 (ar1)
```

The two AR standard deviations and correlations describe each role’s
persistent component. They are not correlations of the complete residual
and do not describe dependence between partners. The dyad-day block
continues to describe the remaining same-day variances and partner
covariance.

##### Unequally spaced occasions

`ar1()` assumes equally spaced occasions and goes by position. This
works, for instance, for daily diary data with one report per day at
around the same time of day. However, with unequal spacing, such as
several reports per day with a longer gap overnight, or with irregular
intervals, `ar1()` would force the residual correlation to be the same
for longer and shorter gaps, which is incorrect. In this case, `ou()`
can be used to model continuous-time autocorrelation. It uses the actual
elapsed time instead, so persistence is weaker across longer gaps. With
equally spaced occasions, `ar1()` and `ou()` give the same fit.

``` r

# Time since the start of the study, for example in hours.
# numFactor() must be applied to the data. It does not work inside the formula.
data$elapsed_time <- glmmTMB::numFactor(data$hours)

# Distinguishable dyads: replace the two ar1() terms with
ou(0 + .is_female:elapsed_time | coupleID) +
ou(0 + .is_male:elapsed_time | coupleID)

# Exchangeable dyads: replace the ar1() term with
ou(0 + elapsed_time | coupleID:personID)
```

##### Random slopes

For example, role-specific within-person actor random slopes can be
added by replacing the stable dyad-level block above with:

``` r

us(
  0 +
    .is_female +
    .is_male +
    .is_female:.provided_support_cwp_actor +
    .is_male:.provided_support_cwp_actor
  | coupleID
)
```

This block estimates the covariance among the two role-specific random
intercepts and actor slopes.

#### Concurrent ILD Gaussian APIM for exchangeable dyads

In longitudinal Gaussian exchangeable APIMs, the sum-and-difference
parametrization from del Rosario and West (2025) can be extended to the
dyad-occasion level to represent same-occasion residual dependence.

We first prepare within-person (`cwp`) and between-person (`cbp`) actor
and partner predictors. We retain the female-female dyads as one
substantively exchangeable composition:

``` r

ild_apim_data <- dyadMLM::prepare_dyad_data(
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

print(ild_apim_data, n = 4)
#> # dyadMLM data
#> # Rows: 3360 | Dyads: 120 | Intensive longitudinal: yes
#> # Structure: dyad = coupleID, member = personID, role = gender, time = diaryday
#> #
#> # Dyad compositions:
#> # female_x_female exchangeable 120 dyads
#> #
#> # Added columns:
#> #   .composition                inferred dyad composition
#> #   .composition_role           composition-specific member role
#> #   .is_exchangeable            composition-role indicator columns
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
#> # A tibble: 3,360 × 18
#>   personID coupleID diaryday gender closeness provided_support .composition   
#>      <int>    <int>    <int> <fct>      <dbl>            <dbl> <fct>          
#> 1      241      121        0 female      6.60             6.18 female_x_female
#> 2      242      121        0 female      5.22             5.70 female_x_female
#> 3      241      121        1 female      8.33             4.57 female_x_female
#> 4      242      121        1 female      5.24             5.30 female_x_female
#> # ℹ 3,356 more rows
#> # ℹ 11 more variables: .composition_role <fct>, .is_exchangeable <dbl>,
#> #   .member_contrast_arbitrary <dbl>, .provided_support_cwp <dbl>,
#> #   .provided_support_cbp <dbl>, .provided_support_actor <dbl>,
#> #   .provided_support_partner <dbl>, .provided_support_cwp_actor <dbl>,
#> #   .provided_support_cwp_partner <dbl>, .provided_support_cbp_actor <dbl>,
#> #   .provided_support_cbp_partner <dbl>
```

The example below estimates same-day associations between support and
closeness and includes `diaryday` to adjust for a linear time trend. Its
stable and same-occasion covariance blocks impose exchangeability
through paired shared and member-contrast terms.

``` r

ild_apim_model <- glmmTMB::glmmTMB(
  closeness ~
    1 +

    diaryday +

    # Within-person actor and partner effects
    .provided_support_cwp_actor +
    .provided_support_cwp_partner +

    # Between-person actor and partner effects
    .provided_support_cbp_actor +
    .provided_support_cbp_partner +

    # Stable exchangeable dyad-level covariance
    us(1 | coupleID) +
    us(0 + .member_contrast_arbitrary | coupleID) +

    # Same-occasion exchangeable covariance
    us(1 | coupleID:diaryday) +
    us(0 + .member_contrast_arbitrary | coupleID:diaryday)

  , dispformula = ~ 0
  , family = gaussian()
  , data = ild_apim_data
  # A slightly larger fixed residual SD avoids wrong false-convergence warnings.
  , control = glmmTMB::glmmTMBControl(
      zerodisp_val = log(0.001 * sd(ild_apim_data$closeness))
    )
)

summary(ild_apim_model)
#>  Family: gaussian  ( identity )
#> Formula:          
#> closeness ~ 1 + diaryday + .provided_support_cwp_actor + .provided_support_cwp_partner +  
#>     .provided_support_cbp_actor + .provided_support_cbp_partner +  
#>     us(1 | coupleID) + us(0 + .member_contrast_arbitrary | coupleID) +  
#>     us(1 | coupleID:diaryday) + us(0 + .member_contrast_arbitrary |  
#>     coupleID:diaryday)
#> Dispersion:                 ~0
#> Data: ild_apim_data
#> 
#>       AIC       BIC    logLik -2*log(L)  df.resid 
#>    9901.1    9962.3   -4940.6    9881.1      3350 
#> 
#> Random effects:
#> 
#> Conditional model:
#>  Groups              Name                       Variance Std.Dev.
#>  coupleID            (Intercept)                0.5372   0.7330  
#>  coupleID.1          .member_contrast_arbitrary 0.3021   0.5496  
#>  coupleID.diaryday   (Intercept)                0.5718   0.7561  
#>  coupleID.diaryday.1 .member_contrast_arbitrary 0.3714   0.6094  
#> Number of obs: 3360, groups:  coupleID, 120; coupleID:diaryday, 1680
#> 
#> Conditional model:
#>                               Estimate Std. Error z value Pr(>|z|)    
#> (Intercept)                   5.906484   0.075513   78.22  < 2e-16 ***
#> diaryday                      0.006260   0.004576    1.37    0.171    
#> .provided_support_cwp_actor   0.236696   0.024720    9.58  < 2e-16 ***
#> .provided_support_cwp_partner 0.245030   0.024720    9.91  < 2e-16 ***
#> .provided_support_cbp_actor   1.198977   0.076546   15.66  < 2e-16 ***
#> .provided_support_cbp_partner 0.354492   0.076546    4.63 3.64e-06 ***
#> ---
#> Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1
```

##### Adding pooled residual AR(1)

Under exchangeability, each member still has a separate time series, but
the AR standard deviation and correlation are pooled. We add one term
grouped by the member nested within the dyad:

``` r

ild_exchangeable_ar_model <- glmmTMB::glmmTMB(
  closeness ~
    1 +

    diaryday +

    # Within-person actor and partner effects
    .provided_support_cwp_actor +
    .provided_support_cwp_partner +

    # Between-person actor and partner effects
    .provided_support_cbp_actor +
    .provided_support_cbp_partner +

    # Stable exchangeable dyad-level covariance
    us(1 | coupleID) +
    us(0 + .member_contrast_arbitrary | coupleID) +

    # Same-occasion exchangeable covariance
    us(1 | coupleID:diaryday) +
    us(0 + .member_contrast_arbitrary | coupleID:diaryday) +

    # Pooled residual persistence across member series
    ar1(0 + factor(diaryday) | coupleID:personID),
  dispformula = ~ 0,
  family = gaussian(),
  data = ild_apim_data,
  # A slightly larger fixed residual SD avoids wrong false-convergence warnings.
  control = glmmTMB::glmmTMBControl(
    zerodisp_val = log(0.001 * sd(ild_apim_data$closeness))
  )
)

glmmTMB::VarCorr(ild_exchangeable_ar_model)
#> 
#> Conditional model:
#>  Groups              Name                       Std.Dev. Corr       
#>  coupleID            (Intercept)                0.71486             
#>  coupleID.1          .member_contrast_arbitrary 0.52485             
#>  coupleID.diaryday   (Intercept)                0.67201             
#>  coupleID.diaryday.1 .member_contrast_arbitrary 0.49488             
#>  coupleID.personID   factor(diaryday)0          0.55221  0.598 (ar1)
```

The pooled AR parameters describe the persistent within-member
component. The dyad-day blocks continue to describe same-day partner
covariance. For unequally spaced occasions, see
[`ou()`](#unequal-spacing-ou).

For the fitted AR model, we can recover the member-level covariance
matrices for both the stable dyad effects and the same-occasion residual
dependence. The two levels are returned separately. The AR(1) term is
left out, with a message, because it is estimated per person and needs
no back-transformation. Couple-level AR(1) terms, with a shared and a
difference process, are recovered (see the [vignette on multiple
compositions](https://pascal-kueng.github.io/dyadMLM/articles/multiple-compositions.html#persistence-across-days)).

``` r


recovered_covariance <- dyadMLM::recover_exchangeable_covariance(
  ild_exchangeable_ar_model,
  dyad = coupleID
)
#> The back-transformed variances and correlations do not include `ar1(0 + factor(diaryday) | coupleID:personID)`, because it does not seem to be a shared random effect of the dyad or one with the member contrast. This is intended and correct for random effects that several dyads share (such as those of a school), for separate random effects of each role, and for random effects of each person without a matching one for the dyad. To see all random effects, use `VarCorr(model)`.
#> 
#> If you expected this random effect to be included in the back-transformation, check if the grouping variable and the column in `dyad` are correct.

print(recovered_covariance)
#> Estimates for the members of exchangeable dyads (2 results)
#> 
#> ── Covariance 1: level coupleID ────────────────────────────────────────────────
#> Shared:     us(1 | coupleID)
#> Difference: us(0 + .member_contrast_arbitrary | coupleID)
#> 
#> Variances (diagonal) and covariances:
#>                         1     2    
#> 1 member_1: (Intercept) 0.786 0.236
#> 2 member_2: (Intercept) 0.236 0.786
#> 
#> Standard deviations (diagonal) and correlations:
#>                         1     2    
#> 1 member_1: (Intercept) 0.887 0.300
#> 2 member_2: (Intercept) 0.300 0.887
#> 
#> ── Covariance 2: level coupleID:diaryday ───────────────────────────────────────
#> Shared:     us(1 | coupleID:diaryday)
#> Difference: us(0 + .member_contrast_arbitrary | coupleID:diaryday)
#> 
#> Variances (diagonal) and covariances:
#>                         1     2    
#> 1 member_1: (Intercept) 0.697 0.207
#> 2 member_2: (Intercept) 0.207 0.697
#> 
#> Standard deviations (diagonal) and correlations:
#>                         1     2    
#> 1 member_1: (Intercept) 0.835 0.297
#> 2 member_2: (Intercept) 0.297 0.835
```

When an AR(1) term is in the model in addition to the same-occasion
terms that represent the level-1 residual structure (here
`... | coupleID:diaryday`), the residual covariance is decomposed into
two parts:

- The part of the residual that persists across days. The AR(1)
  correlation represents how strongly this part is correlated from one
  day to the next, and the AR(1) standard deviation represents how large
  it is.
- The part of the residual that does **not** persist across days. This
  is the same-day residual variance that is back-transformed via
  [`recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md)
  (`covariance_2`). Its partner correlation describes only this
  day-specific part.

For the whole same-day residual, add the AR(1) variance to each member’s
variance. The model treats the partners’ persistent parts as unrelated,
so the covariance stays the same:

``` r

ar1_block <- glmmTMB::VarCorr(
  ild_exchangeable_ar_model
)$cond[["coupleID.personID"]]
ar1_variance <- ar1_block[1, 1]

whole_same_day <- recovered_covariance$covariance_2$varcov + diag(ar1_variance, 2)
sqrt(diag(whole_same_day)) # SDs
#> member_1: (Intercept) member_2: (Intercept) 
#>              1.000721              1.000721
stats::cov2cor(whole_same_day) # partner correlation
#>                       member_1: (Intercept) member_2: (Intercept)
#> member_1: (Intercept)             1.0000000             0.2063889
#> member_2: (Intercept)             0.2063889             1.0000000
```

Report this value as the same-day residual partner correlation.
`covariance_2` alone gives a correlation further from zero, because it
leaves out the persistent part.

The `cwp` terms estimate actor and partner associations for
occasion-specific deviations from each member’s usual support. The `cbp`
terms estimate actor and partner associations involving members’ usual
support levels. These are concurrent associations. They do not by
themselves represent temporal carryover.

The `cwp` terms compare a member’s occasions with that member’s own
average. Stable differences between persons or dyads therefore cannot
produce them.

##### Extension to exchangeable random slopes

For a focused random-slope demonstration, we branch from the concurrent
base model and replace its stable intercept blocks with shared and
member-contrast intercept-and-slope blocks. This advanced fit does not
include the AR term above, so its covariance estimates illustrate the
parameterization rather than complete recovery of the simulation.

``` r

ild_apim_random_slope_model <- update(
  ild_apim_model,
  formula = . ~ . -
    us(1 | coupleID) -
    us(0 + .member_contrast_arbitrary | coupleID) +
    us(1 + .provided_support_cwp_actor | coupleID) +
    us(0 +
         .member_contrast_arbitrary +
         .member_contrast_arbitrary:
           .provided_support_cwp_actor
       | coupleID),
  # Non-default settings help this example converge.
  control = glmmTMB::glmmTMBControl(
    profile = TRUE,
    optimizer = stats::optim,
    optArgs = list(method = "BFGS"),
    zerodisp_val = log(0.001 * sd(ild_apim_data$closeness))
  )
)

random_slope_covariance <- dyadMLM::recover_exchangeable_covariance(
  ild_apim_random_slope_model,
  dyad = coupleID
)

print(random_slope_covariance)
#> Estimates for the members of exchangeable dyads (2 results)
#> 
#> ── Covariance 1: level coupleID:diaryday ───────────────────────────────────────
#> Shared:     us(1 | coupleID:diaryday)
#> Difference: us(0 + .member_contrast_arbitrary | coupleID:diaryday)
#> 
#> Variances (diagonal) and covariances:
#>                         1     2    
#> 1 member_1: (Intercept) 0.861 0.193
#> 2 member_2: (Intercept) 0.193 0.861
#> 
#> Standard deviations (diagonal) and correlations:
#>                         1     2    
#> 1 member_1: (Intercept) 0.928 0.225
#> 2 member_2: (Intercept) 0.225 0.928
#> 
#> ── Covariance 2: level coupleID ────────────────────────────────────────────────
#> Shared:     us(1 + .provided_support_cwp_actor | coupleID)
#> Difference: us(0 + .member_contrast_arbitrary + .member_contrast_arbitrary:.provided_support_cwp_actor | coupleID)
#> 
#> Variances (diagonal) and covariances:
#>                                         1     2     3     4    
#> 1 member_1: (Intercept)                 0.845 0.038 0.236 0.097
#> 2 member_1: .provided_support_cwp_actor 0.038 0.166 0.097 0.007
#> 3 member_2: (Intercept)                 0.236 0.097 0.845 0.038
#> 4 member_2: .provided_support_cwp_actor 0.097 0.007 0.038 0.166
#> 
#> Standard deviations (diagonal) and correlations:
#>                                         1     2     3     4    
#> 1 member_1: (Intercept)                 0.919 0.101 0.279 0.260
#> 2 member_1: .provided_support_cwp_actor 0.101 0.408 0.260 0.044
#> 3 member_2: (Intercept)                 0.279 0.260 0.919 0.101
#> 4 member_2: .provided_support_cwp_actor 0.260 0.044 0.101 0.408
```

The same shared/difference back-transformation described above applies
separately to every random slope. It also applies to covariances among
the random intercept, actor slope, and partner slope.

##### Testing random-effect constraints

The random-slope model above estimates both a shared and a
member-contrast actor random slope. We can first test a smaller model
that omits only the actor random slope from the member-contrast block.
The member-contrast random intercept and both same-occasion blocks
remain in the model:

``` r

ild_apim_no_contrast_slope <- update(
  ild_apim_random_slope_model,
  formula = . ~ . -
    us(0 +
         .member_contrast_arbitrary +
         .member_contrast_arbitrary:
           .provided_support_cwp_actor
       | coupleID) +
    us(0 + .member_contrast_arbitrary | coupleID)
)

dyadMLM::compare_nested_models(
  ild_apim_no_contrast_slope,
  ild_apim_random_slope_model
)
#> Likelihood-ratio test for nested models fitted to equivalent data
#> Assumes mathematical nesting and an appropriate chi-squared reference distribution.
#> 
#>                             Df    AIC    BIC  logLik deviance  Chisq Chi Df
#> ild_apim_no_contrast_slope  12 9849.5 9922.9 -4912.8   9825.5              
#> ild_apim_random_slope_model 14 9800.8 9886.4 -4886.4   9772.8 52.744      2
#>                             Pr(>Chisq)    
#> ild_apim_no_contrast_slope                
#> ild_apim_random_slope_model  3.522e-12 ***
#> ---
#> Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1
#> 
#> Conclusion (5% level): The likelihood-ratio test provides evidence that `ild_apim_random_slope_model` fits better than `ild_apim_no_contrast_slope` (p < 0.001).
```

Without the member-contrast slope, the two members have identical actor
random slopes at the stable dyad level, so their correlation is 1. A
warning says that the actor slope has no difference part, in case it was
left out by accident. Here we left it out on purpose, so the warning is
expected.

``` r

no_contrast_slope_covariance <- dyadMLM::recover_exchangeable_covariance(
  ild_apim_no_contrast_slope,
  dyad = coupleID
)
#> Warning: `covariance_2`: The model includes a random effect for `.provided_support_cwp_actor` that both partners of a dyad share, but it has no matching random effect with the member contrast. This means that both partners always get the same value for this random effect, so their correlation is 1.
#> 
#> If this constraint was set on purpose, you can ignore this warning.
#> 
#> If the partners should be able to differ in this random effect, add a separate random effect on the same level that includes your member contrast, such as `(0 + .member_contrast_arbitrary | coupleID)` for the intercept, or `(0 + .member_contrast_arbitrary:predictor | coupleID)` for a slope. The interaction must be specified in the formula as shown (`contrast:predictor`). If you calculated `.provided_support_cwp_actor` in the data as a predictor times the member contrast, the recovered result is wrong.

print(no_contrast_slope_covariance, representation = "sdcor")
#> Estimates for the members of exchangeable dyads (2 results)
#> 
#> ── Covariance 1: level coupleID:diaryday ───────────────────────────────────────
#> Shared:     us(1 | coupleID:diaryday)
#> Difference: us(0 + .member_contrast_arbitrary | coupleID:diaryday)
#> 
#> Standard deviations (diagonal) and correlations:
#>                         1     2    
#> 1 member_1: (Intercept) 0.948 0.206
#> 2 member_2: (Intercept) 0.206 0.948
#> 
#> ── Covariance 2: level coupleID ────────────────────────────────────────────────
#> Shared:     us(1 + .provided_support_cwp_actor | coupleID)
#> Difference: us(0 + .member_contrast_arbitrary | coupleID)
#> Only shared: `.provided_support_cwp_actor` (the same for both members, partner correlation of 1)
#> 
#> Standard deviations (diagonal) and correlations:
#>                                         1     2      3     4     
#> 1 member_1: (Intercept)                 0.918 0.263  0.281 0.263 
#> 2 member_1: .provided_support_cwp_actor 0.263 0.294  0.263 1.000*
#> 3 member_2: (Intercept)                 0.281 0.263  0.918 0.263 
#> 4 member_2: .provided_support_cwp_actor 0.263 1.000* 0.263 0.294 
#> * fixed by the model, not estimated
```

We can impose the stronger constraint by omitting the full
member-contrast block at the stable dyad level. The same-occasion
member-contrast block again remains in the model:

``` r

ild_apim_no_contrast_block <- update(
  ild_apim_random_slope_model,
  formula = . ~ . -
    us(0 +
         .member_contrast_arbitrary +
         .member_contrast_arbitrary:
           .provided_support_cwp_actor
       | coupleID)
)

dyadMLM::compare_nested_models(
  ild_apim_no_contrast_block,
  ild_apim_random_slope_model
)
#> Likelihood-ratio test for nested models fitted to equivalent data
#> Assumes mathematical nesting and an appropriate chi-squared reference distribution.
#> 
#>                             Df     AIC     BIC  logLik deviance  Chisq Chi Df
#> ild_apim_no_contrast_block  11 10566.7 10634.1 -5272.4  10544.7              
#> ild_apim_random_slope_model 14  9800.8  9886.4 -4886.4   9772.8 771.97      3
#>                             Pr(>Chisq)    
#> ild_apim_no_contrast_block                
#> ild_apim_random_slope_model  < 2.2e-16 ***
#> ---
#> Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1
#> 
#> Conclusion (5% level): The likelihood-ratio test provides evidence that `ild_apim_random_slope_model` fits better than `ild_apim_no_contrast_block` (p < 0.001).
```

Here, both members have identical random intercepts and actor random
slopes at the stable dyad level. The warning now names both terms:

``` r

no_contrast_block_covariance <- dyadMLM::recover_exchangeable_covariance(
  ild_apim_no_contrast_block,
  dyad = coupleID
)
#> Warning: `covariance_2`: The model includes random effects for `(Intercept)`, `.provided_support_cwp_actor` that both partners of a dyad share, but it has no matching random effect with the member contrast. This means that both partners always get the same value for these random effects, so their correlation is 1.
#> 
#> If this constraint was set on purpose, you can ignore this warning.
#> 
#> If the partners should be able to differ in these random effects, add a separate random effect on the same level that includes your member contrast, such as `(0 + .member_contrast_arbitrary | coupleID)` for the intercept, or `(0 + .member_contrast_arbitrary:predictor | coupleID)` for a slope. The interaction must be specified in the formula as shown (`contrast:predictor`). If you calculated `.provided_support_cwp_actor` in the data as a predictor times the member contrast, the recovered result is wrong.

print(no_contrast_block_covariance, representation = "sdcor")
#> Estimates for the members of exchangeable dyads (2 results)
#> 
#> ── Covariance 1: level coupleID:diaryday ───────────────────────────────────────
#> Shared:     us(1 | coupleID:diaryday)
#> Difference: us(0 + .member_contrast_arbitrary | coupleID:diaryday)
#> 
#> Standard deviations (diagonal) and correlations:
#>                         1      2     
#> 1 member_1: (Intercept) 1.100  -0.102
#> 2 member_2: (Intercept) -0.102 1.100 
#> 
#> ── Covariance 2: level coupleID ────────────────────────────────────────────────
#> Shared:     us(1 + .provided_support_cwp_actor | coupleID)
#> Only shared: `(Intercept)`, `.provided_support_cwp_actor` (the same for both members, partner correlation of 1)
#> 
#> Standard deviations (diagonal) and correlations:
#>                                         1      2      3      4     
#> 1 member_1: (Intercept)                 0.734  0.406  1.000* 0.406 
#> 2 member_1: .provided_support_cwp_actor 0.406  0.276  0.406  1.000*
#> 3 member_2: (Intercept)                 1.000* 0.406  0.734  0.406 
#> 4 member_2: .provided_support_cwp_actor 0.406  1.000* 0.406  0.276 
#> * fixed by the model, not estimated
```

These are constraints on the stable dyad-level random effects, not on
the same-occasion residual structure. Both comparisons remove variances.
Because a variance cannot be negative, their p-values are too large, so
the tests favor the smaller model somewhat too often (Self and Liang
1987; Stram and Lee 1994).

#### When carryover is the research question

Residual AR(1) and lagged-outcome models answer different questions. The
AR(1) terms above retain the concurrent APIM mean model while describing
residual persistence. When temporal carryover is itself the research
question, the member’s own and the partner’s lagged outcomes can enter
the mean model (Gistelinck and Loeys 2020; del Rosario and West 2025). A
partner-lag coefficient is an association. Interpreting it as influence
requires stronger assumptions. Residual dependence should still be
assessed after adding outcome lags.

By adding the outcome to `predictors` and selecting it with
`lag1_predictors`,
[`dyadMLM::prepare_dyad_data()`](https://pascal-kueng.github.io/dyadMLM/reference/prepare_dyad_data.md)
returns lag-1 raw and within-person scores alongside the contemporaneous
scores. Between-person scores are not lagged because they describe
stable differences between members.

Here, `lag1_predictors` creates the lagged actor and partner outcome
columns:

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
```

This returns lag-1 raw and within-person closeness scores. Lags match
exactly `diaryday - 1`, so omitted diary days are not bridged.

These data were generated with residual AR(1), not a lagged-outcome mean
model. The following unevaluated model demonstrates the specification
only; its coefficients would not recover the data-generating process.

``` r

lagged_outcome_example <- glmmTMB::glmmTMB(
  closeness ~ 1 +

    # Own-outcome lag (stability association)
    .closeness_actor_lag1 +

    # Partner-outcome lag association
    .closeness_partner_lag1 +

    # Linear time trend
    diaryday +

    # Stable exchangeable dyad-level covariance
    us(1 | coupleID) +
    us(0 + .member_contrast_arbitrary | coupleID) +

    # Same-day exchangeable dyad-level covariance
    us(1 | coupleID:diaryday) +
    us(0 + .member_contrast_arbitrary | coupleID:diaryday)

  , dispformula = ~ 0
  , family = gaussian()
  , data = ild_apim_data_dynamic
  # Non-default settings help this example converge.
  , control = glmmTMB::glmmTMBControl(
      profile = TRUE,
      optimizer = stats::optim,
      optArgs = list(method = "BFGS"),
      zerodisp_val = log(0.001 * sd(ild_apim_data_dynamic$closeness))
    )
)
```

The model uses raw outcome lags. Within-person-centered alternatives end
in `_cwp_actor_lag1` and `_cwp_partner_lag1`, but person-mean centering
can bias carryover downward in short panels (Hamaker and Grasman 2015;
Nickell 1981). Raw lags avoid that centering bias but can remain related
to stable member levels (Gistelinck et al. 2021). For short panels, an
LD-APIM can model the initial outcomes jointly with those stable levels
(Gistelinck and Loeys 2020).

Independent member AR(1) terms do not represent cross-partner residual
carryover. A full residual VAR or RDSEM is a different model and is not
directly available through the `glmmTMB` interface used here (Asparouhov
and Muthén 2020; McNeish and Hamaker 2020).

------------------------------------------------------------------------

From here, choose the model-specific vignette that matches the research
question:

- [Dyad-Individual Model
  vignette](https://pascal-kueng.github.io/dyadMLM/articles/dim.md) for
  the exchangeable DIM parameterization; or
- [Dyadic Score Model
  vignette](https://pascal-kueng.github.io/dyadMLM/articles/dsm.md) for
  the distinguishable DSM parameterization.

Or return to the [online package
overview](https://pascal-kueng.github.io/dyadMLM/).

### References

Asparouhov, Tihomir, and Bengt Muthén. 2020. “Comparison of Models for
the Analysis of Intensive Longitudinal Data.” *Structural Equation
Modeling: A Multidisciplinary Journal* 27 (2): 275–97.
<https://doi.org/10.1080/10705511.2019.1626733>.

Bolger, Niall, and Jean-Philippe Laurenceau. 2013. *Intensive
Longitudinal Methods: An Introduction to Diary and Experience Sampling
Research*. Guilford Press.
<https://www.guilford.com/books/Intensive-Longitudinal-Methods/Bolger-Laurenceau/9781462506781>.

Gistelinck, Fien, and Tom Loeys. 2020. “Multilevel Autoregressive Models
for Longitudinal Dyadic Data.” *TPM - Testing, Psychometrics,
Methodology in Applied Psychology* 27 (3): 433–52.
<https://doi.org/10.4473/TPM27.3.7>.

Gistelinck, Fien, Tom Loeys, and Nele Flamant. 2021. “Multilevel
Autoregressive Models When the Number of Time Points Is Small.”
*Structural Equation Modeling: A Multidisciplinary Journal* 28 (1):
15–27. <https://doi.org/10.1080/10705511.2020.1753517>.

Gottfredson, Nisha C. 2019. “A Straightforward Approach for Coping with
Unreliability of Person Means When Parsing Within-Person and
Between-Person Effects in Longitudinal Studies.” *Addictive Behaviors*
94: 156–61. <https://doi.org/10.1016/j.addbeh.2018.09.031>.

Hamaker, Ellen L., and Raoul P. P. P. Grasman. 2015. “To Center or Not
to Center? Investigating Inertia with a Multilevel Autoregressive
Model.” *Frontiers in Psychology* 5: 1492.
<https://doi.org/10.3389/fpsyg.2014.01492>.

Kenny, David A, Deborah A Kashy, and William L Cook. 2006. *Dyadic Data
Analysis*. Guilford Press.

McNeish, Daniel, and Ellen L. Hamaker. 2020. “A Primer on Two-Level
Dynamic Structural Equation Models for Intensive Longitudinal Data in
Mplus.” *Psychological Methods* 25 (5): 610–35.
<https://doi.org/10.1037/met0000250>.

Myllymäki, Mari, Tomáš Mrkvička, Pavel Grabarnik, Henri Seijo, and Ute
Hahn. 2017. “Global Envelope Tests for Spatial Processes.” *Journal of
the Royal Statistical Society: Series B (Statistical Methodology)* 79
(2): 381–404. <https://doi.org/10.1111/rssb.12172>.

Nickell, Stephen. 1981. “Biases in Dynamic Models with Fixed Effects.”
*Econometrica* 49 (6): 1417–26. <https://doi.org/10.2307/1911408>.

Rosario, Kareena S. del, and Tessa V. West. 2025. “A Practical Guide to
Specifying Random Effects in Longitudinal Dyadic Multilevel Modeling.”
*Advances in Methods and Practices in Psychological Science* 8 (3):
25152459251351286. <https://doi.org/10.1177/25152459251351286>.

Self, Steven G., and Kung-Yee Liang. 1987. “Asymptotic Properties of
Maximum Likelihood Estimators and Likelihood Ratio Tests Under
Nonstandard Conditions.” *Journal of the American Statistical
Association* 82 (398): 605–10.
<https://doi.org/10.1080/01621459.1987.10478472>.

Stram, Daniel O., and Jae Won Lee. 1994. “Variance Components Testing in
the Longitudinal Mixed Effects Model.” *Biometrics* 50 (4): 1171–77.
<https://doi.org/10.2307/2533455>.
