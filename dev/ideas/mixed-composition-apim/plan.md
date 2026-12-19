# Mixed compositions and singletons in the APIM

Working paper idea, 2 October 2026. Assessed on 6 December 2026: not a methods
paper as it stands (see [Assessment](#assessment-6-december-2026)).

## Research question and possible contribution

How can researchers fit and interpret one Gaussian APIM for distinguishable and
exchangeable dyad compositions, while retaining people observed alone and
distinguishing an absent partner from missing partner data?

The ingredients have precedents. The possible contribution is an explicit,
reproducible framework connecting composition-specific means, actor/partner
slopes, covariance choices and singleton status, with evidence about when the
choices matter. A different software parameterization alone is insufficient to
establish methodological novelty. See the [literature review](literature-review.md)
and [bibliography](references.bib).

## Proposed manuscript structure

1. **Applied problem.** One running example with female–male, female–female and
   male–male dyads, plus people observed alone. Define composition, role,
   participation and relationship status separately.
2. **Model and choices.** Paired outcome equations; composition/role means and
   slopes; unrestricted distinguishable and exchangeable covariance blocks;
   pooled or separate singleton variances; two-part partner predictors and
   actor-slope differences by status. Explain equivalence to existing Gaussian
   models before introducing implementation details.
3. **Worked analysis.** A short `glmmTMB` implementation and interpretation,
   ideally with an empirical example. Use a diagram and compact parameter table
   only where they clarify a modeling choice.
4. **Validation.** Parameter recovery, interval coverage and fit availability;
   then a focused comparison of plausible pooling choices under the same data
   generation. Put full conditions and parameter tables in the supplement.
5. **Practical guidance.** When pooling is defensible, what singletons inform,
   limits from missing predictors and weak covariance identification, and the
   limits of the evidence.

Start with cross-sectional Gaussian models. Longitudinal random-intercept models
can illustrate an extension; extensive random slopes need stronger fitting and
validation evidence before becoming a main recommendation. Generalized outcomes,
changing partners and latent centering are outside the initial scope.

## Existing material and evidence

- [Draft vignette](../../vignettes/pooling-compositions.Rmd): model specifications. The
  singleton examples are in `vignettes/partner-exists.Rmd` on the parked branch
  `mixed-dyad-vignette` (#88).
- [Recovery study](../../diagnostic_checks/simulation-studies/mixed-apim-recovery/README.md)
  and [report](../../vignettes/articles/mixed-apim-recovery.Rmd): 12 correctly
  specified Gaussian conditions, 500 datasets each, 120 or 360 dyads.
- The saved full run contains 6,000 attempts. Cross-sectional and
  random-intercept models returned 4,000/4,000 usable fits; fixed-effect 95% Wald
  coverage ranged from 91.6% to 97.8% across their coefficients and conditions.
  Random-slope usable-fit rates ranged from 30.8% to 58.6%. These findings support
  the simpler specifications but do not establish uniformly calibrated inference.
- The study excludes singletons, missingness and extra serial dependence. It
  reports covariance point recovery, not covariance-interval coverage. Pooled
  and separate conditions have different generating parameters, so they do not
  isolate the consequence of choosing the wrong pooling structure.

## Before developing the paper

Clarify the precise advance through further citation searching and model
comparison. Verify matched Gaussian likelihoods against direct residual-covariance
implementations. Add a small singleton study covering true absence versus partner
nonparticipation, pooled versus separate variances, and shared versus different
actor slopes. Evaluate pooling under both matching and mismatching generating
structures. Select an empirical dataset that makes at least one of these choices
substantively useful. These are proposed next steps, not completed studies.

## Assessment (6 December 2026)

A review with a literature search and numerical checks concluded that this is
not a methods paper as it stands. Most sources were checked at the abstract
level only. West et al. (2008) and Ledermann et al. (2017) were checked in the
full text. See the [literature review](literature-review.md) for details.

- **The model exists in SEM.** For complete cross-sectional Gaussian data, our
  model with one block per composition matches a three-group SEM with
  exchangeable same-sex groups, as in the multiple group version of Ledermann,
  Rudaz and Grob (2017, Table B2). Their main model shares one residual
  structure across all couples. The hybrid model of Bolger, Laurenceau and
  DiGiovanni (2025) is a two-group variant. In a simulated check, both SEMs
  gave the same outcome log-likelihood, estimates and standard errors as the
  matching version of our model.
- **Joint MLMs are common.** The applied studies we checked fit all
  compositions in one MLM, mostly with one exchangeable structure for all
  couples. Wickham et al. (2016) already gave each couple type its own
  exchangeable covariance.
- **Not found in published work:** one MLM with an unstructured block for
  female–male couples and exchangeable blocks for same-sex couples, in R, with
  singletons and diary data. West et al. (2008) already kept people whose
  partner's data were missing, with one shared structure. The combination is
  what dyadMLM adds. Unlike the SEM, it needs no fit test that must be
  corrected for the arbitrary member order. The SEM keeps full-information
  estimation with missing predictors and absolute fit indices.

The realistic outcome is a dyadMLM vignette. An applied tutorial (for example in
*Personal Relationships*, *JSPR* or *AMPPS*) needs one result that the
literature lacks. The tutorial would have to show that the common default, one
shared covariance structure for all couples, gives miscalibrated composition
contrasts when a small composition has a different variance. A rough analytic
check gave about 89% coverage of 95% intervals when the small composition's
variance is 1.5 times the pooled one. If coverage stays close to 95% at
realistic variance ratios, keep the vignette only. The singleton study should
include partners who do not take part for reasons related to the relationship,
because partner participation predicts breakup (Park, Impett and MacDonald,
2021).
