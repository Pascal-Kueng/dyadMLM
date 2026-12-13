# Covariance-pooling checks across outcome families

## What these plots compare

Two models allow different means and actor and partner effects for
female-female, female-male, and male-male dyads. The **pooled model**
uses one exchangeable covariance for all dyads. The **full model**
estimates a separate covariance for each composition. We make pooling
wrong by changing the female/male SD ratio in female-male dyads or the
partner correlations across compositions. These changes leave the pooled
covariance unchanged. The [partner-dependence
study](https://pascal-kueng.github.io/dyadMLM/articles/partner-dependence-simulation.md)
shows how often the check detects an omitted partner correlation.

- **Orange:** composition checks of the pooled model,
  `check_partner_dependence(role = gender)`. A flag means at least one
  of 14 summaries lies outside its middle 95% simulated range.
- **Green:** model comparison of the pooled and full models, a
  likelihood-ratio test at 5% with
  [`compare_nested_models()`](https://pascal-kueng.github.io/dyadMLM/reference/compare_nested_models.md).
- **Grey (false-alarm plots of other families):** the same checks of the
  full model, which has the correct structure.

When pooling was correct, composition checks raised false alarms in
10–29% of datasets, and model comparison in 1–16%. The checks flagged
wrong pooling more often than model comparison in most settings, partly
because of these extra false alarms. For the non-Gaussian families with
40 dyads, the checks flagged 14–21% of correctly pooled datasets, and no
more than 22–35% of wrongly pooled ones, depending on the family. So a
flag or its absence says little.

Use model comparison when both models can be fitted. A non-significant
comparison does not show that pooling is harmless (see [Interval
coverage when pooling is
wrong](#interval-coverage-when-pooling-is-wrong)). The checks show where
a simpler model misfits and still work when the full model cannot be
fitted. Checking all dyads together (`role = NULL`) rarely flagged
anything: at most 9% in any condition.

Study details

Gaussian outcomes have the covariance on the outcome scale, with
residual SDs of 1 and partner correlations of 0.3 under correct pooling.
For the other families, each partner has a Gaussian latent effect on the
log scale, with SDs of 0.6 and correlations of 0.3 under correct
pooling. Outcomes are then drawn from the family. These families passed
a [fitting and recovery
screen](https://github.com/Pascal-Kueng/dyadMLM/blob/main/dev/diagnostic_checks/simulation-studies/generalized-covariance-pooling/screen-families.R)
of 21 candidates.

Dyads are split roughly equally among the three compositions, so 100
total dyads means about 33 per composition. Predictors are standard
normal, with partner correlation 0.3. Mean coefficients differ by role
and composition, and the mean model is correct throughout. In practice,
omitted predictors can also cause mismatches.

Checks subtract fitted fixed-effect predictions and use simulations from
the fitted model, without refitting. Failed fits, convergence or Hessian
problems, and unavailable checks are excluded. For the other families,
all methods use the same datasets: those where both checks and the model
comparison were available. The pooled model could be checked in nearly
all datasets, but the full model often had no usable fit with 40 or 100
dyads.

The report uses saved results. See the study code for [Gaussian
outcomes](https://github.com/Pascal-Kueng/dyadMLM/blob/main/dev/diagnostic_checks/simulation-studies/covariance-pooling/run.R)
and [other
families](https://github.com/Pascal-Kueng/dyadMLM/blob/main/dev/diagnostic_checks/simulation-studies/generalized-covariance-pooling/run.R),
the [plot
code](https://github.com/Pascal-Kueng/dyadMLM/blob/main/dev/diagnostic_checks/simulation-studies/covariance-pooling/plot.R),
and the [study
notes](https://github.com/Pascal-Kueng/dyadMLM/blob/main/dev/diagnostic_checks/simulation-studies/README.md).

## Gaussian

![Gaussian: detection of incorrect covariance pooling by number of
dyads.](covariance-pooling_files/figure-html/family-results-1.png)![Gaussian:
false alarms when pooling is correct, by number of
dyads.](covariance-pooling_files/figure-html/family-results-2.png)

Model settings and checks

All 60,000 fits were usable. The table also counts flags on a summary
that truly differed, in the expected direction, and results with unequal
group sizes (20 female-female, 60 female-male, and 20 male-male dyads).

| Setting | Dyads | Any flag | Flag in expected direction | Model comparison |
|:---|:---|:---|:---|:---|
| SD ratio 1.25 | 100 | 43% | 35% | 21% |
| SD ratio 1.25 | 100 (20 / 60 / 20) | 56% | 46% | 29% |
| SD ratio 1.25 | 400 | 82% | 80% | 54% |
| SD ratio 1.50 | 100 | 75% | 70% | 48% |
| SD ratio 1.50 | 100 (20 / 60 / 20) | 93% | 91% | 73% |
| SD ratio 1.50 | 400 | 100% | 100% | 99% |
| Correlations 0.10 / 0.30 / 0.50 | 100 | 52% | 45% | 29% |
| Correlations 0.10 / 0.30 / 0.50 | 100 (20 / 60 / 20) | 46% | 40% | 20% |
| Correlations 0.10 / 0.30 / 0.50 | 400 | 94% | 94% | 86% |
| Correlations -0.10 / 0.30 / 0.70 | 100 | 98% | 98% | 92% |
| Correlations -0.10 / 0.30 / 0.70 | 100 (20 / 60 / 20) | 88% | 87% | 69% |
| Correlations -0.10 / 0.30 / 0.70 | 400 | 100% | 100% | 100% |

## Poisson

![Poisson: detection of incorrect covariance pooling by number of
dyads.](covariance-pooling_files/figure-html/family-results-3.png)![Poisson:
false alarms when pooling is correct, by number of
dyads.](covariance-pooling_files/figure-html/family-results-4.png)

Model settings and checks

**Response:** Poisson mean; log link.

**Datasets with all methods available:** 168–212 of 500 at 40 dyads;
397–459 of 500 at 100 dyads; 499–500 of 500 at 400 dyads.

## COM-Poisson

![COM-Poisson: detection of incorrect covariance pooling by number of
dyads.](covariance-pooling_files/figure-html/family-results-5.png)![COM-Poisson:
false alarms when pooling is correct, by number of
dyads.](covariance-pooling_files/figure-html/family-results-6.png)

Model settings and checks

**Response:** phi = 0.5 (nu = 2); log link.

**Datasets with all methods available:** 223–287 of 500 at 40 dyads;
395–461 of 500 at 100 dyads; 488–492 of 500 at 400 dyads.

Simulations failed for 62 fitted models (sampler overflow or non-finite
draws).

## Zero-truncated Poisson

![Zero-truncated Poisson: detection of incorrect covariance pooling by
number of
dyads.](covariance-pooling_files/figure-html/family-results-7.png)![Zero-truncated
Poisson: false alarms when pooling is correct, by number of
dyads.](covariance-pooling_files/figure-html/family-results-8.png)

Model settings and checks

**Response:** Poisson mean; truncated at zero; log link.

**Datasets with all methods available:** 161–190 of 500 at 40 dyads;
375–443 of 500 at 100 dyads; 499–500 of 500 at 400 dyads.

## Tweedie

![Tweedie: detection of incorrect covariance pooling by number of
dyads.](covariance-pooling_files/figure-html/family-results-9.png)![Tweedie:
false alarms when pooling is correct, by number of
dyads.](covariance-pooling_files/figure-html/family-results-10.png)

Model settings and checks

**Response:** phi = 1; power = 1.5; log link.

**Datasets with all methods available:** 180–196 of 500 at 40 dyads;
283–351 of 500 at 100 dyads; 462–495 of 500 at 400 dyads.

Simulations used an equivalent, faster sampler
([details](https://github.com/Pascal-Kueng/dyadMLM/blob/main/dev/diagnostic_checks/simulation-studies/README.md#tweedie-simulation-repair)).

Model comparison was unavailable for 1 dataset because the full model
had a lower log-likelihood than the pooled model.

## Bell

![Bell: detection of incorrect covariance pooling by number of
dyads.](covariance-pooling_files/figure-html/family-results-11.png)![Bell:
false alarms when pooling is correct, by number of
dyads.](covariance-pooling_files/figure-html/family-results-12.png)

Model settings and checks

**Response:** Bell mean; log link.

**Datasets with all methods available:** 102–125 of 500 at 40 dyads;
282–340 of 500 at 100 dyads; 459–499 of 500 at 400 dyads.

## Zero-inflated Poisson

![Zero-inflated Poisson: detection of incorrect covariance pooling by
number of
dyads.](covariance-pooling_files/figure-html/family-results-13.png)![Zero-inflated
Poisson: false alarms when pooling is correct, by number of
dyads.](covariance-pooling_files/figure-html/family-results-14.png)

Model settings and checks

**Response:** Poisson mean; extra-zero probability = 0.25; log link.

**Datasets with all methods available:** 36–46 of 500 at 40 dyads;
187–235 of 500 at 100 dyads; 470–492 of 500 at 400 dyads.

Both models estimate a zero-inflation intercept without random effects.

Model comparison was unavailable for 9 datasets because the full model
had a lower log-likelihood than the pooled model.

## Interval coverage when pooling is wrong

Wrong pooling matters most for contrasts with a small composition, such
as the difference between its intercept and that of a larger
composition. A pooled covariance mostly reflects the larger
compositions. If the small composition varies more, intervals for these
contrasts are too narrow. If it varies less, they are too wide. The loss
in coverage depends on the small composition’s share of dyads and on how
much more it varies, but hardly on the total number of dyads. With
compositions of similar size, pooling hardly affects these intervals.

![Coverage of pooled 95% intervals by the small composition's share of
dyads. Coverage falls below 95% when the small composition varies more
and rises above it when it varies less. Both effects shrink as the share
approaches
50%.](covariance-pooling_files/figure-html/coverage-figure-1.svg)

The table shows how often model comparison detected the wrong pooling
and how often 95% intervals covered the true difference, with 300 dyads
in the large composition. With few dyads in the small composition, the
comparison often missed it. A non-significant comparison is no
reassurance. In those datasets, pooled intervals covered no better than
in all datasets. Choosing the model by the comparison therefore
recovered only part of the coverage. The full model, or the larger of
the two standard errors, gave about 94% with 30 dyads in the small
composition. With 15 dyads, every approach stayed below 94%. Maximum
likelihood underestimates the small composition’s variance, and Wald
intervals do not account for the uncertainty in this estimate.

| SD ratio | Dyads in small composition | Comparison significant | Pooled | Chosen by comparison | Full | Larger SE |
|---:|---:|---:|---:|---:|---:|---:|
| 1.25 | 15 | 30% | 89% | 90% | 92% | 93% |
| 1.25 | 30 | 54% | 90% | 93% | 94% | 94% |
| 1.25 | 60 | 81% | 91% | 94% | 95% | 95% |
| 1.25 | 120 | 96% | 92% | 95% | 95% | 95% |
| 1.5 | 15 | 77% | 82% | 91% | 93% | 93% |
| 1.5 | 30 | 97% | 84% | 94% | 94% | 94% |
| 1.5 | 60 | 100% | 86% | 94% | 94% | 94% |
| 1.5 | 120 | 100% | 90% | 95% | 95% | 95% |

Coverage study details

The large composition has 300 dyads with member SDs of 1. The small
composition has 15 to 300 dyads with member SDs of 0.8, 1, 1.25, 1.5.
Members are exchangeable in both, with partner correlations of 0.3, and
the true intercepts are equal. Outcomes are Gaussian, cross-sectional,
and complete. Both models estimate one intercept per composition by
maximum likelihood. The pooled model has one exchangeable covariance for
all dyads, the full model one for each composition. Intervals are 95%
Wald intervals, as glmmTMB reports them. Model comparison is a
likelihood-ratio test at 5%. The table’s “Larger SE” uses the larger of
the pooled and full models’ standard errors. Each setting has 20,000
datasets, so a simulated coverage near 95% has a standard error of about
0.15 percentage points.

With exchangeable members, a dyad’s sum and difference are independent,
so maximum likelihood has closed forms. On five datasets, estimates,
standard errors, and likelihood-ratio statistics matched glmmTMB and
[`compare_nested_models()`](https://pascal-kueng.github.io/dyadMLM/reference/compare_nested_models.md)
to within about 0.00003. The lines in the figure show the coverage that
pooled intervals approach in large samples. It depends only on the small
composition’s share of dyads and on the ratio of the two compositions’
dyad-sum variances, which is the squared SD ratio when the partner
correlations are equal.

The study did not run the composition checks or include distinguishable
compositions, predictors, or random slopes. See the code for the
[study](https://github.com/Pascal-Kueng/dyadMLM/blob/main/dev/diagnostic_checks/simulation-studies/pooling-coverage/run.R),
the [closed
forms](https://github.com/Pascal-Kueng/dyadMLM/blob/main/dev/diagnostic_checks/simulation-studies/pooling-coverage/helpers.R),
and the [glmmTMB
check](https://github.com/Pascal-Kueng/dyadMLM/blob/main/dev/diagnostic_checks/simulation-studies/pooling-coverage/check-glmmTMB.R).
