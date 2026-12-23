# The formulas for random effects that the function doesn't back-transform.
back_transformation_url <- paste0(
  "https://pascal-kueng.github.io/dyadMLM/articles/apim.html",
  "#back-transformation-formulas"
)

# Public interface ------------------------------------------------------------

#' Recover member-level covariance from exchangeable random-effect blocks
#'
#' Models for exchangeable dyads split random effects into a shared part and a
#' member-difference part, which are hard to interpret. This function turns them
#' back into the variances of the two members and the covariance between them.
#' The result is on the fitted random effects' linear-predictor scale.
#' In non-Gaussian models, it therefore describes a Gaussian latent covariance,
#' not response-scale residual covariance.
#'
#' @param model A fitted `glmmTMB` or single-response `brmsfit` model. For
#'   `glmmTMB`, only conditional-model random effects are processed.
#' @param dyad Column that identifies the dyads, such as `coupleID`, with or
#'   without quotes.
#' @param member Only needed if you use your own `member_contrast` and the data
#'   have repeated measures. Column that identifies each person, such as
#'   `personID`, with or without quotes.
#' @param member_contrast Only needed if your member contrasts don't come from
#'   [prepare_dyad_data()]. Your own member contrasts, with or without quotes. Use
#'   `c()` for several, such as `c(diff_women, diff_men)`. A member contrast is
#'   `1` in all rows of one member, `-1` in all rows of the other, and `0` for
#'   dyads of other compositions.
#' @param posterior For `brms` models, return posterior `"mean"` matrices
#'   (default), `"median"` matrices, or full posterior `"draws"`. Ignored for
#'   `glmmTMB` models.
#' @param data The data used to fit the model. Needed when a column named here, or
#'   the member contrast, is not in the model formula.
#'
#' @details
#' If the data come from [prepare_dyad_data()], the model and the dyad column are
#' usually enough:
#'
#' ```r
#' recover_exchangeable_covariance(model, dyad = coupleID)
#' ```
#'
#' When you have a custom member contrast:
#'
#' ```r
#' # us(1 + time | coupleID) + us(0 + my_diff + my_diff:time | coupleID)
#' recover_exchangeable_covariance(
#'   model,
#'   dyad = coupleID,
#'   member = personID,
#'   member_contrast = my_diff,
#'   data = my_data
#' )
#' ```
#'
#' Blocks with a member contrast are difference blocks, the other blocks of the
#' dyad are shared blocks. Write a term the same way in every block, and slopes
#' with a contrast as `my_diff:time`.
#'
#' You can create model constraints by leaving out terms from either the shared or
#' the difference block, or by omitting whole blocks. You can also split blocks,
#' and use other covariance structures, such as `diag()` or `homcs()`. For
#' instance, without a difference block, both partners have the same random
#' effect, so their variances are equal and their correlation is `1`. This is then
#' reflected in the member-level covariance.
#'
#' You can also recover the member-level covariance of `ar1()` or `ou()` terms. A
#' shared and a difference `ar1()` block together represent a VAR(1) process of
#' the random effects, with equal effects for both partners. `ou()` is the version
#' for unequal time intervals.
#'
#' This also works for models with multiple compositions. To estimate such models,
#' to treat a distinguishable composition as exchangeable, or to pool
#' compositions, see the
#' [vignette on multiple dyad compositions](https://pascal-kueng.github.io/dyadMLM/articles/multiple-compositions.html).
#'
#' @section What the result includes:
#' The function adds up all blocks of the same level that share a term. A level is
#' often the dyad, and in intensive longitudinal data also the dyad on one day.
#' Each level gets its own result, just like blocks over time, such as
#' `ar1(0 + day | coupleID)`.
#'
#' - A shared block gives both members the same random effect. If it is included
#'   without a corresponding difference block, it implies a correlation of `1`
#'   between the partners' random effects.
#' - A difference block gives the members opposite random effects. If it is
#'   included without a corresponding shared block, it implies a correlation of
#'   `-1` between the partners' random effects.
#' - The residual variance of a Gaussian model, and a block per person such as
#'   `(1 | personID)`, add to the variances, but not to the covariance between the
#'   partners.
#'
#' A warning names terms that do not have both a shared and a difference part, in
#' case they were omitted by accident. A message lists blocks that are not included,
#' such as `(1 | school)`.
#'
#' @return An `exchangeable_covariance` object: a named list with one element
#'   per level, composition, and set of terms, named `covariance_1`,
#'   `covariance_2`, and so on. Each element contains:
#'
#'   - `composition`: the composition it describes, or `""` if there is only
#'     one. It is also `""` if the model doesn't identify it. In that case, supply
#'     the fitting data in `data`, or name one contrast per composition in
#'     `member_contrast`.
#'   - `level`: the grouping factor of the level, such as `coupleID:day`.
#'   - `shared_blocks`, `difference_blocks` and `member_blocks`: the blocks that
#'     were added up, as text. `member_blocks` also names the residual variance
#'     if it was added.
#'   - `varcov`: the member-level variance-covariance matrix. `member_1` and
#'     `member_2` are arbitrary positions, not roles.
#'   - `sdcor`: the same matrix as standard deviations (diagonal) and
#'     correlations.
#'   - `is_fixed`: a matrix that is `TRUE` for the correlations in `sdcor` that
#'     the model fixes at 1, -1 or 0. In the printed output, they and the
#'     matching covariances are marked with `*`.
#'   - `shared_only_terms` and `difference_only_terms`: the terms without a
#'     difference or without a shared part.
#'
#'   `varcov` and `sdcor` are matrices, except when `posterior = "draws"` for a
#'   `brms` model, where they are *draw by coefficient by coefficient* arrays. Any
#'   `brms` quantities are transformed draw by draw before summarizing. For `brms`
#'   summaries, you can choose `posterior = "mean"` (default) or `"median"`.
#'   `varcov` and `sdcor` are then summarized separately, element by element, and
#'   may not always agree. Because the median is taken element by element, the
#'   resulting matrix may not be a valid covariance matrix. Use `"mean"` if you
#'   need a valid matrix.
#'
#' @seealso The
#'   [exchangeable APIM vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#exchangeable-residual-structure)
#'   for the model specification, covariance derivation, and an example with
#'   omitted terms. Run `vignette("apim", package = "dyadMLM")` to open the
#'   installed version.
#'
#' @examples
#' # Cross-sectional data
#' if (requireNamespace("glmmTMB", quietly = TRUE)) {
#'   example_data <- prepare_dyad_data(
#'     dyads_cross,
#'     dyad = coupleID,
#'     member = personID,
#'     role = gender,
#'     model_types = "none",
#'     # All three observed compositions in `dyads_cross` are detected and retained
#'     # by default. This example focuses on `female-female` dyads, so we restrict
#'     # the analysis here.
#'     keep_compositions = "female-female",
#'     seed = 123
#'   )
#'
#'   model <- glmmTMB::glmmTMB(
#'     closeness ~ 1 +
#'       us(1 | coupleID) +
#'       us(0 + .member_contrast_arbitrary | coupleID),
#'     dispformula = ~ 0,
#'     data = example_data
#'   )
#'
#'   recover_exchangeable_covariance(model, dyad = coupleID)
#' }
#'
#' # Daily diary data with a random slope
#' if (requireNamespace("glmmTMB", quietly = TRUE)) {
#'   diary_data <- prepare_dyad_data(
#'     dyads_ild,
#'     dyad = coupleID,
#'     member = personID,
#'     role = gender,
#'     time = diaryday,
#'     predictors = provided_support,
#'     model_types = "apim",
#'     keep_compositions = "female-female",
#'     seed = 123
#'   )
#'
#'   diary_model <- glmmTMB::glmmTMB(
#'     closeness ~ 1 +
#'       .provided_support_cwp_actor +
#'       .provided_support_cwp_partner +
#'
#'       # Random intercept and slope of each member
#'       us(1 + .provided_support_cwp_actor | coupleID) +
#'       us(0 +
#'         .member_contrast_arbitrary +
#'         .member_contrast_arbitrary:.provided_support_cwp_actor | coupleID) +
#'
#'       # Positive covariance between the partners on the same day
#'       us(1 | coupleID:diaryday),
#'     data = diary_data
#'   )
#'
#'   recover_exchangeable_covariance(diary_model, dyad = coupleID)
#' }
#'
#' @export
recover_exchangeable_covariance <- function(
  model,
  dyad,
  member = NULL,
  member_contrast = NULL,
  posterior = c("mean", "median", "draws"),
  data = NULL
) {
  posterior <- match.arg(posterior)
  # R cuts warnings and errors after 1,000 characters by default.
  withr::local_options(warning.length = 8170L)
  # The quosure is also missing if a wrapper with `{{ id }}` got no `id`.
  if (rlang::quo_is_missing(rlang::enquo(dyad))) {
    stop(
      "`dyad` is missing, so the function can't tell which rows belong to the ",
      "same dyad. Name the column that identifies the dyads, such as ",
      "`dyad = coupleID`.",
      call. = FALSE
    )
  }

  # 1. Get the random-effect blocks and the fitted rows.
  extracted <- extract_exchangeable_residual_blocks(model)
  if (identical(extracted$backend, "brms") &&
      "unstr" %in% all.names(model$formula$formula)) {
    message(
      "The result does not include the residual correlations from `unstr()`, ",
      "because the model estimates them directly on the member level. This ",
      "means that the result describes the random effects only.\n\nTo see the ",
      "residual correlations, use `summary(model)` and look for `cortime`."
    )
  }
  if (length(extracted$blocks) == 0L) {
    stop(
      "The model has no random effects that this function can use. It needs a ",
      "random effect for the dyads in the main model formula, such as ",
      "`(1 | coupleID)`.",
      call. = FALSE
    )
  }
  model_frame <- stats::model.frame(model)
  dyad_ids <- resolve_fitted_row_argument(
    rlang::enquo(dyad), "dyad", model_frame, data
  )

  # 2. Find out which member and which composition each row belongs to.
  member_contrast <- resolve_contrast_names(
    rlang::enquo(member_contrast), model_frame, data
  )
  contrasts <- find_member_contrasts(member_contrast, model_frame, data)
  rows <- describe_fitted_rows(dyad_ids, contrasts, model_frame)
  # Only the user's own contrasts can have mistakes. Those from
  # prepare_dyad_data() never change within a person.
  has_own_contrast <- !all(grepl(
    paste0("^", generated_contrast_pattern, "$"), member_contrast
  ))
  if (has_own_contrast) {
    member_ids <- resolve_fitted_row_argument(
      rlang::enquo(member), "member", model_frame, data, allow_null = TRUE
    )
    validate_member_signs(rows, member_ids)
  }

  # 3. Sort the grouping factors: dyad level, member level, or neither.
  groups <- sort_exchangeable_groups(extracted$group_ids, rows)
  if (has_own_contrast) {
    validate_two_members(extracted$group_ids, groups, rows)
  }

  # 4. Add the residual variance as a block with one more intercept per member, at
  # the level where each member has one row. If there are several such levels, it
  # can't be assigned.
  residual_levels <- character()
  for (level in unique(stats::na.omit(groups$level))) {
    if (has_one_row_per_member(extracted$group_ids[[level]], rows)) {
      residual_levels <- c(residual_levels, level)
    }
  }
  if (!is.null(extracted$residual_variance)) {
    n_draws <- length(extracted$residual_variance)
    extracted$blocks[[length(extracted$blocks) + 1L]] <- list(
      group = "residual variance",
      coefficients = "(Intercept)",
      values = rep(1, nrow(rows)),
      term = "residual variance",
      covariance = array(extracted$residual_variance, c(n_draws, 1L, 1L)),
      structure = "us"
    )
    groups <- tibble::add_row(
      groups,
      group = "residual variance",
      level = if (length(residual_levels) == 1L) residual_levels else NA,
      is_member_level = TRUE
    )
  }

  # 5. Keep the blocks at the dyad or the member level.
  all_blocks <- extracted$blocks
  kept_groups <- groups$group[!is.na(groups$level)]
  is_kept <- logical(length(all_blocks))
  for (i in seq_along(all_blocks)) {
    is_kept[[i]] <- all_blocks[[i]]$group %in% kept_groups
  }
  extracted$blocks <- all_blocks[is_kept]
  if (!any(is_kept)) {
    stop(
      "The function found no random effect that groups the two members of a ",
      "dyad together. Check that `dyad` names the right column, and that both ",
      "members of the dyads have data. The model also needs a random effect for ",
      "each dyad, such as `(1 | coupleID)`, or for each dyad and day, such as ",
      "`(1 | coupleID:day)`.",
      call. = FALSE
    )
  }

  # 6. Add up the blocks of each dyad level, and name what is not included.
  coefficients <- read_exchangeable_coefficients(
    extracted$blocks, groups, names(contrasts), model_frame, rows
  )
  collected <- collect_exchangeable_covariances(
    extracted$blocks, coefficients, rows, model_frame
  )
  covariances <- collected$results
  if (length(covariances) == 0L) {
    stop(
      "The model has no random effects that the function can use for ",
      "exchangeable dyads. If it has only separate random effects for each ",
      "role, such as women and men, you don't need this function. ",
      "`VarCorr(model)` shows their variances and correlations. Otherwise, add ",
      "a random effect for the exchangeable dyads, such as `(1 | coupleID)`.",
      call. = FALSE
    )
  }
  names(covariances) <- paste0("covariance_", seq_along(covariances))
  message_about_left_out_blocks(
    all_blocks[!is_kept], collected$left_out, residual_levels, rows
  )
  # A residual variance that is not in a result can still be a part of the others.
  is_residual <- groups$group == "residual variance" & is.na(groups$level)
  other_blocks <- if (any(is_residual)) all_blocks[length(all_blocks)]
  if (!is.null(extracted$residual_changes)) {
    values <- cbind(1, extracted$residual_changes)
    other_blocks <- list(list(
      group = "residual variance",
      values = values,
      term = "residual variance",
      covariance = array(0, c(1L, ncol(values), ncol(values))),
      structure = "dispformula"
    ))
  }
  arbitrary <- find_arbitrary_results(
    covariances, c(extracted$blocks, other_blocks), extracted$group_ids, rows
  )
  warn_about_arbitrary_results(arbitrary)
  # A yes/no or ordinal answer has a fixed residual variance on the link scale
  # instead of an estimated one. If the random effects describe every single
  # answer, they can take over this variance, and their size is then arbitrary.
  # This can also concern one composition only.
  unscaled <- list(results = character())
  answer_levels <- character()
  if (extracted$has_single_answers) {
    compositions <- unique(rows$composition_id)
    unscaled <- find_arbitrary_results(
      covariances[!names(covariances) %in% arbitrary$results],
      extracted$blocks, extracted$group_ids, rows,
      required_block = list(
        group = "answer variance",
        values = 1 * outer(rows$composition_id, compositions, "=="),
        term = "answer variance",
        covariance = array(
          diag(length(compositions)), c(1L, rep(length(compositions), 2L))
        ),
        structure = "diag"
      )
    )
    warn_about_unscaled_results(covariances[unscaled$results])
    answer_levels <- residual_levels
  }
  # The other warnings would contradict the advice for these results.
  is_arbitrary <- names(covariances) %in% c(arbitrary$results, unscaled$results)
  warn_about_one_sided_terms(
    covariances[!is_arbitrary],
    model_frame,
    extracted$has_single_answers,
    answer_levels
  )
  if (length(extracted$residual_obstacles) > 0L) {
    warn_about_unknown_residual(
      covariances[!is_arbitrary],
      residual_levels,
      extracted$residual_obstacles
    )
  }

  # 7. Turn covariances into correlations, and summarize the brms draws.
  results <- covariances
  for (i in seq_along(results)) {
    result <- results[[i]]
    result$sdcor <- covariance_array_to_sdcor(result$varcov)
    # A glmmTMB estimate is a single draw, so its mean is the estimate.
    if (extracted$backend == "glmmTMB" || posterior != "draws") {
      point_summary <- if (posterior == "median") stats::median else mean
      result$varcov <- apply(result$varcov, c(2L, 3L), point_summary)
      result$sdcor <- apply(
        result$sdcor, c(2L, 3L), point_summary, na.rm = TRUE
      )
      result$sdcor[is.nan(result$sdcor)] <- NA_real_
    }
    results[[i]] <- result
  }

  # 8. Warn about singular fits.
  if (identical(extracted$backend, "glmmTMB")) {
    warn_about_singular_fit(model, results[!is_arbitrary], model_frame)
  }

  # 9. Keep what users need.
  for (i in seq_along(results)) {
    results[[i]] <- results[[i]][c(
      "composition", "level", "shared_blocks", "difference_blocks",
      "member_blocks", "varcov", "sdcor", "is_fixed", "shared_only_terms",
      "difference_only_terms"
    )]
  }
  class(results) <- c("exchangeable_covariance", "list")
  return(results)
}

# Describe the terms with no shared or no difference part for the printed output,
# one line per kind.
describe_one_sided_terms <- function(result) {
  lines <- character()
  if (length(result$shared_only_terms) > 0L) {
    lines <- c(lines, paste0(
      "Only shared: ",
      paste0("`", result$shared_only_terms, "`", collapse = ", "),
      " (the same for both members, partner correlation of 1)"
    ))
  }
  if (length(result$difference_only_terms) > 0L) {
    lines <- c(lines, paste0(
      "Not shared: ",
      paste0("`", result$difference_only_terms, "`", collapse = ", "),
      " (partner correlation of 0 or below)"
    ))
  }
  return(lines)
}

# Terms or blocks can be left out on purpose or by accident, so say what is
# missing, what this means, and how to add it. A slope without a difference part
# can also be a product with the contrast. In models with single yes/no or ordinal
# answers, each person has one answer per group of the `answer_levels`. Adding the
# missing intercept there would make the result arbitrary.
warn_about_one_sided_terms <- function(
  collected,
  model_frame,
  has_single_answers,
  answer_levels
) {
  not_enough_answers <- paste0(
    "This is not enough to estimate both what the partners share and how they ",
    "differ."
  )
  several_answers_needed <- if (has_single_answers) {
    paste0(
      " This only works if enough people have several yes/no or ordinal answers ",
      "for each of these random effects."
    )
  }
  for (name in names(collected)) {
    result <- collected[[name]]
    label <- paste0("`", name, "`")
    if (nzchar(result$composition)) {
      label <- paste0(label, " (composition `", result$composition, "`)")
    }
    shared_only <- result$shared_only_terms
    difference_only <- result$difference_only_terms
    is_answer_level <- result$level %in% answer_levels
    if (length(shared_only) > 0L) {
      possible_products <- intersect(shared_only, names(model_frame))
      is_single <- length(shared_only) == 1L
      these_effects <- if (is_single) "this random effect" else "these random effects"
      warning(
        label, ": The model includes ",
        if (is_single) "a random effect for " else "random effects for ",
        paste0("`", shared_only, "`", collapse = ", "),
        " that both partners of a dyad share, but it has no matching random ",
        "effect with the member contrast. This means that both partners always ",
        "get the same value for ", these_effects, ", so their correlation is 1.",
        "\n\nIf this constraint was set on purpose, you can ignore this warning.",
        "\n\n",
        if (is_answer_level && "(Intercept)" %in% shared_only) {
          paste0(
            "For the intercept, this is the usual choice here, because each ",
            "person has only one yes/no or ordinal answer per `", result$level,
            "`. ", not_enough_answers, " The variance of this random intercept ",
            "describes how strongly the partners' answers are related. If it is ",
            "almost zero, try only the random intercept with the member ",
            "contrast instead."
          )
        } else {
          paste0(
            "If the partners should be able to differ in ", these_effects,
            ", add a separate random effect on the same level that includes your ",
            "member contrast, such as `(0 + .member_contrast_arbitrary | ",
            result$level, ")` for the intercept, or ",
            "`(0 + .member_contrast_arbitrary:predictor | ", result$level,
            ")` for a slope. The interaction must be specified in the formula as ",
            "shown (`contrast:predictor`).", several_answers_needed
          )
        },
        if (length(possible_products) > 0L) {
          paste0(
            " If you calculated ",
            paste0("`", possible_products, "`", collapse = " or "),
            " in the data as a predictor times the member contrast, the ",
            "recovered result is wrong."
          )
        },
        call. = FALSE
      )
    }
    if (length(difference_only) > 0L) {
      is_single <- length(difference_only) == 1L
      these_effects <- if (is_single) "this random effect" else "these random effects"
      warning(
        label, ": The model includes ",
        if (is_single) "a random effect for " else "random effects for ",
        paste0("`", difference_only, "`", collapse = ", "),
        " that differ", if (is_single) "s", " between the partners of a dyad, ",
        "but it has no matching random effect that both partners share. This ",
        "means that ",
        # Effects of each person, such as the residual variance, are unrelated.
        if (length(result$member_blocks) > 0L) {
          paste0(
            "the correlation between the partners can only be zero or negative ",
            "for ", these_effects, "."
          )
        } else {
          paste0(
            "both partners always get opposite values for ", these_effects,
            ", so their correlation is -1."
          )
        },
        "\n\nIf this constraint was set on purpose, you can ignore this warning.",
        "\n\n",
        if (is_answer_level && "(Intercept)" %in% difference_only) {
          paste0(
            "If the partners' answers are more similar at this level than the ",
            "rest of the model explains, use a shared random intercept instead, ",
            "such as `(1 | ", result$level, ")`. Do not use both, because each ",
            "person has only one yes/no or ordinal answer per `", result$level,
            "`. ", not_enough_answers
          )
        } else {
          paste0(
            "If the partners should be able to be similar in ", these_effects,
            ", add a shared random effect on the same level, such as `(1 | ",
            result$level, ")` for the intercept, or `(0 + predictor | ",
            result$level, ")` for a slope.", several_answers_needed
          )
        },
        # The two intercepts then describe the residual variance completely.
        if ("(Intercept)" %in% difference_only &&
            "residual variance" %in% result$member_blocks &&
            !nzchar(result$composition)) {
          paste0(
            " If all dyads then have both random effects, also set ",
            "`dispformula = ~ 0` in a `glmmTMB` model."
          )
        },
        call. = FALSE
      )
    }
  }
  return(invisible(collected))
}

# Different values of the variances and correlations can fit the data equally well.
# For example, us(0 + time | couple) for a factor can take any covariance between
# the times, so it already includes the random intercept of the couple. The model
# then divides the variance between the two arbitrarily, often without a
# convergence warning. Returns the names of the `results` that this concerns, and
# the `terms` of the blocks involved. With a `required_block`, only changes that
# this block takes part in count.
find_arbitrary_results <- function(
  collected,
  blocks,
  group_ids,
  rows,
  required_block = NULL
) {
  if (!is.null(required_block)) {
    blocks <- c(blocks, list(required_block))
  }

  # 1. The covariance between two rows of a dyad is a sum over the blocks. Split
  # each block into the parts that the model estimates separately.
  parts <- list()
  for (i in seq_along(blocks)) {
    block <- blocks[[i]]
    # toep() for three times plus an intercept has as many parameters as us(),
    # and usually two solutions with the same fit. Treat it as us(), which
    # includes the intercept.
    if (block$structure == "toep" && NCOL(block$values) == 3L) {
      intercept <- rowSums(block$values)
      for (other_block in blocks[-i]) {
        if (other_block$group == block$group &&
            any(colSums(abs(as.matrix(other_block$values) - intercept)) == 0)) {
          block$structure <- "us"
        }
      }
    }
    parts <- c(parts, split_block_covariance(block, i))
  }

  # 2. Get the size of each part in every pair of rows of a dyad. A triangular
  # matrix keeps all that is needed from the dyads before. Dyads with the same
  # design add nothing new.
  design <- NULL
  group_numbers <- NULL
  for (block in blocks) {
    ids <- group_ids[[block$group]]
    # The variance of a residual or an answer has one group per row.
    ids <- if (is.null(ids)) seq_len(nrow(rows)) else match(ids, ids)
    design <- cbind(design, block$values)
    group_numbers <- cbind(group_numbers, ids)
  }
  parts_per_pair <- NULL
  has_effect <- logical(length(parts))
  known_designs <- character()
  for (dyad_rows in split(seq_len(nrow(rows)), rows$dyad, drop = TRUE)) {
    dyad_groups <- apply(
      group_numbers[dyad_rows, , drop = FALSE], 2L,
      function(ids) return(match(ids, ids))
    )
    dyad_design <- paste(design[dyad_rows, ], collapse = " ") |>
      paste(paste(dyad_groups, collapse = " "))
    if (dyad_design %in% known_designs) {
      next
    }
    known_designs <- c(known_designs, dyad_design)

    dyad_groups <- matrix(dyad_groups, length(dyad_rows))
    is_pair <- lower.tri(diag(length(dyad_rows)), diag = TRUE)
    dyad_parts <- matrix(0, sum(is_pair), length(parts))
    for (k in seq_along(parts)) {
      values <- parts[[k]]$values[dyad_rows, , drop = FALSE]
      ids <- dyad_groups[, parts[[k]]$block]
      covariance <- values %*% parts[[k]]$covariance %*% t(values) *
        outer(ids, ids, "==")
      dyad_parts[, k] <- covariance[is_pair]
    }
    has_effect <- has_effect | colSums(dyad_parts != 0) > 0
    decomposition <- qr(rbind(parts_per_pair, dyad_parts), LAPACK = TRUE)
    parts_per_pair <- qr.R(decomposition)[
      , order(decomposition$pivot), drop = FALSE
    ]
  }

  # 3. Find the exchanges: combinations of parts that cancel out in every pair.
  # A part without an effect on any pair is an exchange on its own.
  sizes <- sqrt(colSums(parts_per_pair^2))
  parts_per_pair[, !has_effect] <- 0
  sizes[!has_effect] <- 1
  decomposition <- svd(sweep(parts_per_pair, 2L, sizes, "/"), nv = length(parts))
  strengths <- c(
    decomposition$d, rep(0, length(parts) - length(decomposition$d))
  )
  exchanges <- decomposition$v[, strengths < 1e-7, drop = FALSE]
  # Drop the exchanges without the required block. The product projects each part
  # of this block onto the exchanges, so other exchanges don't get mixed in.
  if (!is.null(required_block)) {
    is_required <- logical(length(parts))
    for (k in seq_along(parts)) {
      is_required[[k]] <- parts[[k]]$block == length(blocks)
    }
    exchanges <- exchanges %*% t(exchanges[is_required, , drop = FALSE])
  }
  exchanges[abs(exchanges) < 1e-8] <- 0

  # 4. Find the results that an exchange changes. Most models have a harmless one:
  # the residual variance is a part of the shared and the difference block of a
  # day, but the result is their sum.
  affected <- character()
  terms <- character()
  for (k in seq_len(ncol(exchanges))) {
    changed_blocks <- blocks
    for (i in seq_along(blocks)) {
      n_coefficients <- NCOL(blocks[[i]]$values)
      changed_blocks[[i]]$covariance <- array(0, c(1L, rep(n_coefficients, 2L)))
    }
    for (j in seq_along(parts)) {
      i <- parts[[j]]$block
      changed_blocks[[i]]$covariance[1L, , ] <-
        changed_blocks[[i]]$covariance[1L, , ] +
        exchanges[j, k] / sizes[[j]] * parts[[j]]$block_covariance
    }
    is_affected <- logical()
    for (name in names(collected)) {
      coefficients <- collected[[name]]$coefficients
      change <- add_up_exchangeable_blocks(changed_blocks, coefficients)$varcov
      scale <- coefficients$scale[!duplicated(coefficients$term)]
      change <- change[1L, , ] * tcrossprod(c(scale, scale))
      is_affected[[name]] <- any(abs(change) > 1e-6)
    }
    if (any(is_affected)) {
      affected <- union(affected, names(collected)[is_affected])
      for (i in seq_along(blocks)) {
        if (any(changed_blocks[[i]]$covariance != 0)) {
          terms <- union(terms, blocks[[i]]$term)
        }
      }
    }
  }

  return(list(results = affected, terms = terms))
}

# Say which random effects the data can't determine, and what helps.
warn_about_arbitrary_results <- function(arbitrary) {
  terms <- arbitrary$terms
  if (length(arbitrary$results) > 0L) {
    is_residual <- terms == "residual variance"
    warning(
      paste0("`", arbitrary$results, "`", collapse = " and "),
      ": The data can't determine all of these random effects: ",
      paste0("`", terms[!is_residual], "`", collapse = ", "),
      ". This means that other values would fit the data equally well, so do ",
      "not interpret these results, even if the model converged.",
      "\n\nCheck which of these reasons applies, and change the model:\n\n",
      if (any(is_residual)) {
        paste0(
          "- The model can't separate the residual variance from the random ",
          "effects for some measurements. If the random effects already describe ",
          "every single measurement, set `dispformula = ~ 0` in `glmmTMB`. ",
          "Otherwise, use fewer random effects, or a simpler model for the ",
          "residual variance.\n"
        )
      },
      "- A random effect for a factor, such as `us(0 + time | coupleID)`, ",
      "already includes the intercept of `(1 | coupleID)` or ",
      "`(1 + x | coupleID)`. Remove this intercept, and use `time` both with ",
      "and without the member contrast, such as ",
      "`(0 + time + x | coupleID) + ",
      "(0 + contrast:time + contrast:x | coupleID)`. Or remove the random ",
      "effect for `time`. Then remove `dispformula = ~ 0` as well, unless the ",
      "model still has random effects for every single measurement, both with ",
      "and without the member contrast.\n",
      "- A random slope is for a predictor with two values that never changes ",
      "within its group, such as a treatment of both members in ",
      "`(1 + treatment | coupleID)`, or for its product with time. Remove this ",
      "slope.",
      call. = FALSE
    )
  }
  return(invisible(arbitrary))
}

# With one yes/no or ordinal answer per row, random effects for every single
# answer have no fixed size: larger variances and larger fixed effects give the
# same probabilities, exactly for probit and almost for other links. The
# variances of all other levels and the fixed effects then grow too.
warn_about_unscaled_results <- function(unscaled) {
  if (length(unscaled) == 0L) {
    return(invisible(unscaled))
  }
  terms <- character()
  has_member_blocks <- FALSE
  for (result in unscaled) {
    terms <- union(
      terms,
      c(result$shared_blocks, result$difference_blocks, result$member_blocks)
    )
    has_member_blocks <- has_member_blocks || length(result$member_blocks) > 0L
  }
  result_names <- paste0("`", names(unscaled), "`", collapse = " and ")
  warning(
    result_names, ": Each row has only one yes/no or ordinal answer. This is ",
    "not enough to estimate both what the partners share and how they differ at ",
    "this level, as the model does with ",
    paste0("`", terms, "`", collapse = ", "),
    ". This means that very different values can fit the data almost equally ",
    "well. Do not interpret the variances and correlations in ", result_names,
    ", even if the model converged. The size of all other variances and of the ",
    "fixed effects can also be affected.",
    "\n\nTo change this, use only the shared random effect if the partners' ",
    "answers are more similar at this level than the rest of the model explains, ",
    "or only the one with the member contrast if they are less similar. If you ",
    "are not sure, start with the shared one. If its variance is almost zero, ",
    "try the other one.",
    if (has_member_blocks) " Remove the random effect for each person.",
    call. = FALSE
  )
  return(invisible(unscaled))
}

# Split the covariance of a block into the parts that the model estimates
# separately: its variances and its correlations. `block_covariance` is the part
# itself. `values` and `covariance` describe the same part for the rows, in a form
# without numerical problems.
split_block_covariance <- function(block, block_number) {
  values <- as.matrix(block$values)
  n_coefficients <- ncol(values)
  structure <- block$structure
  covariance <- matrix(colMeans(block$covariance), n_coefficients)
  row_numbers <- row(covariance)
  column_numbers <- col(covariance)
  distance <- abs(row_numbers - column_numbers)
  sds <- sqrt(diag(covariance))
  part_covariances <- list()

  # 1. The variances. All coefficients have the same variance in the structures
  # that are not listed here, such as ar1() and homcs(). The residual variance
  # has one part per parameter of `dispformula`, multiplied by a column of ones.
  if (structure == "dispformula") {
    for (k in 2:n_coefficients) {
      part <- 1 * (row_numbers == 1L & column_numbers == k)
      part_covariances <- c(part_covariances, list(part))
    }
  } else if (structure %in% c("us", "diag", "cs", "toep", "hetar1")) {
    for (k in seq_len(n_coefficients)) {
      if (structure %in% c("us", "diag")) {
        part <- 1 * (row_numbers == k & column_numbers == k)
      } else {
        # The derivative with respect to the SD, on the log scale.
        part <- covariance * ((row_numbers == k) + (column_numbers == k))
      }
      part_covariances <- c(part_covariances, list(part))
    }
  } else {
    part_covariances <- list(covariance)
  }

  # 2. The correlations: one for each pair, one for each distance, one for all
  # pairs, or one that decays with the distance.
  if (n_coefficients > 1L && structure == "us") {
    for (k in 2:n_coefficients) {
      for (l in seq_len(k - 1L)) {
        is_pair <- (row_numbers == k & column_numbers == l) |
          (row_numbers == l & column_numbers == k)
        part_covariances <- c(part_covariances, list(1 * is_pair))
      }
    }
  } else if (n_coefficients > 1L && structure %in% c("toep", "homtoep")) {
    for (k in seq_len(n_coefficients - 1L)) {
      part_covariances <- c(
        part_covariances, list(tcrossprod(sds) * (distance == k))
      )
    }
  } else if (n_coefficients > 1L && structure %in% c("cs", "homcs")) {
    part_covariances <- c(
      part_covariances, list(tcrossprod(sds) * (distance > 0))
    )
  } else if (n_coefficients > 1L && structure %in% c("ar1", "hetar1", "ou")) {
    # The derivative with respect to the parameter of the decay.
    decay <- covariance * log(abs(covariance / tcrossprod(sds)))
    decay[distance == 0 | !is.finite(decay)] <- 0
    part_covariances <- c(part_covariances, list(decay))
  }

  # 3. An unstructured block means the same after a linear change of its columns.
  # Orthogonal columns avoid numerical problems, such as with years.
  back <- diag(n_coefficients)
  if (structure == "us") {
    columns <- qr(values)
    if (columns$rank == n_coefficients) {
      values <- zapsmall(qr.Q(columns), digits = 12L)
      back <- solve(qr.R(columns))
    }
  }
  parts <- list()
  for (k in seq_along(part_covariances)) {
    parts[[k]] <- list(
      block = block_number,
      values = values,
      covariance = part_covariances[[k]],
      block_covariance = back %*% part_covariances[[k]] %*% t(back)
    )
  }
  return(parts)
}

# Warn about singular fits in a glmmTMB model. Every term of every result
# is checked for two cases:
# 1. Its SD is practically zero: the SD times the typical size of the term's
#    predictor is below 1% of the outcome SD, or below 0.01 on a log, logit or
#    similar scale. With a log link, that is 1% of the expected outcome. Other
#    links, such as the inverse, have no fixed scale and are not checked.
# 2. Its partner correlation is +1 or -1, because the variance of the shared
#    part or of everything else is practically zero.
# Both cases follow lme4::isSingular(), which also flags variances near zero
# and correlations near +1 or -1. The cutoffs (1% and 0.999) are somewhat
# arbitrary. They are looser than lme4's tolerance of 1e-4, because glmmTMB
# estimates log-SDs and stops at small values instead of zero. There is no
# consensus on a tolerance yet, so adapt the cutoffs once there is one.
warn_about_singular_fit <- function(
  model,
  results,
  frame = stats::model.frame(model)
) {
  family <- stats::family(model)
  is_outcome_scale <- family$link == "identity" &&
    family$family == "gaussian"
  reference_size <- NA_real_
  if (is_outcome_scale) {
    reference_size <- stats::sd(stats::model.response(frame))
  } else if (family$link %in% c("log", "logit", "probit", "cloglog", "cauchit")) {
    reference_size <- 1
  }

  notes <- character()
  for (i in seq_along(results)) {
    sdcor <- results[[i]]$sdcor
    coefficients <- results[[i]]$coefficients
    member_1 <- seq_len(nrow(sdcor) / 2)
    terms <- sub("^member_1: ", "", rownames(sdcor)[member_1])
    for (k in seq_along(terms)) {
      term <- terms[[k]]
      label <- paste0("`", term, "` in `", names(results)[[i]], "`")

      # 1. Practically zero SD. Both members have the same SD.
      predictor_size <- coefficients$scale[[match(term, coefficients$term)]]
      effect_size <- sdcor[k, k] * predictor_size
      if (isTRUE(effect_size > 0 && effect_size < 0.01 * reference_size)) {
        notes <- c(notes, paste0(
          label, ": This random effect ",
          if (is_outcome_scale) {
            paste0(
              "explains almost no variation in the outcome (below 1% of its ",
              "standard deviation)"
            )
          } else {
            "is estimated to be almost zero"
          },
          ". This means that its correlations can't be interpreted. Consider ",
          "removing the random effects for it."
        ))
        next
      }

      # 2. Partner correlation of +1 or -1. A term without a shared or a
      # difference part has its own warning.
      has_both_parts <- !term %in% c(
        results[[i]]$shared_only_terms,
        results[[i]]$difference_only_terms
      )
      partner_correlation <- sdcor[k, length(terms) + k]
      if (has_both_parts && isTRUE(abs(partner_correlation) > 0.999)) {
        notes <- c(notes, paste0(
          label, ": The partner correlation is almost ",
          if (partner_correlation > 0) {
            paste0(
              "+1. This means that the two members hardly differ in it. If it ",
              "has a separate random effect with the member contrast, consider ",
              "removing that one."
            )
          } else {
            paste0(
              "-1. This means that the shared random effect is almost zero, ",
              "and what remains is opposite for the two members. Consider ",
              "removing the shared random effect."
            )
          }
        ))
      }
    }
  }
  if (length(notes) > 0L) {
    warning(
      "Some random effects may be too complex for these data (singular fit):",
      "\n\n- ", paste(notes, collapse = "\n- "),
      call. = FALSE
    )
  }
  return(invisible(NULL))
}

# Put a title into a horizontal line, so that several results are easy to tell
# apart. Not all consoles can show the line character.
format_title_line <- function(title) {
  line <- if (l10n_info()[["UTF-8"]]) "\u2500" else "-"
  n_after <- min(getOption("width"), 80L) - nchar(title) - 4L
  return(paste0(
    strrep(line, 2L), " ", title, " ", strrep(line, max(n_after, 2L))
  ))
}

#' Print recovered exchangeable member-level covariance
#'
#' @param x An object returned by [recover_exchangeable_covariance()].
#' @param representation Which representation to print: `"both"` (default),
#'   `"varcov"`, or `"sdcor"`.
#' @param digits Number of decimal places to print.
#' @param ... Additional arguments passed to [print()] when printing matrices.
#'
#' @return `x`, invisibly.
#'
#' @keywords internal
#'
#' @export
print.exchangeable_covariance <- function(
  x,
  representation = c("both", "varcov", "sdcor"),
  digits = 3L,
  ...
) {
  representation <- match.arg(representation)
  components <- if (identical(representation, "both")) {
    c("varcov", "sdcor")
  } else {
    representation
  }

  title <- if (length(x) == 1L) {
    "Estimates for the members of exchangeable dyads"
  } else {
    paste0(
      "Estimates for the members of exchangeable dyads (", length(x), " results)"
    )
  }
  cat(title, "\n", sep = "")

  for (i in seq_along(x)) {
    # For example "Covariance 1: female_x_male, level coupleID:day".
    covariance_title <- paste0(
      sub("^covariance_", "Covariance ", names(x)[[i]]), ": ",
      if (nzchar(x[[i]]$composition)) paste0(x[[i]]$composition, ", "),
      "level ", x[[i]]$level
    )
    cat("\n", format_title_line(covariance_title), "\n", sep = "")

    block_terms <- list(
      "Shared:     " = x[[i]]$shared_blocks,
      "Difference: " = x[[i]]$difference_blocks,
      "Per member: " = x[[i]]$member_blocks
    )
    for (label in names(block_terms)) {
      if (any(nzchar(block_terms[[label]]))) {
        cat(label, paste(block_terms[[label]], collapse = " + "), "\n", sep = "")
      }
    }
    writeLines(describe_one_sided_terms(x[[i]]))

    for (component in components) {
      heading <- if (identical(component, "varcov")) {
        "Variances (diagonal) and covariances:"
      } else {
        "Standard deviations (diagonal) and correlations:"
      }
      cat("\n", heading, "\n", sep = "")

      value <- x[[i]][[component]]
      if (is.matrix(value)) {
        # Print each complete coefficient name once, on the left. Numbering the
        # rows and using the same numbers as column labels keeps wide symmetric
        # matrices readable.
        numbers <- seq_len(nrow(value))
        dimnames(value) <- list(paste(numbers, rownames(value)), numbers)
        formatted_value <- formatC(value, format = "f", digits = digits)
        # A random effect without variance has no correlation to fix.
        is_marked <- x[[i]]$is_fixed & !is.na(x[[i]]$sdcor)
        formatted_value[is_marked] <- paste0(formatted_value[is_marked], "*")
        print(noquote(formatted_value), ...)
        if (any(is_marked)) {
          # A fixed correlation also fixes the covariance, but relative to the
          # estimated variance.
          cat(
            if (component == "sdcor") {
              "* fixed by the model, not estimated\n"
            } else {
              paste0(
                "* fixed by the model to be equal to the variance (or minus the ",
                "variance), or zero\n"
              )
            }
          )
        }
      } else {
        # With posterior = "draws", brms results retain every posterior draw.
        # Avoid printing thousands of matrices.
        dimensions <- dim(value)
        cat(
          "<", dimensions[[1L]], " posterior draws x ",
          dimensions[[2L]], " coefficients x ", dimensions[[3L]],
          " coefficients>\n",
          "To get the draws, use `result$", names(x)[[i]], "$", component,
          "`, where `result` is the name of your result.\n",
          sep = ""
        )
      }
    }
  }
  invisible(x)
}

#' Subset recovered exchangeable member-level covariance
#'
#' Keeps the class, so that a subset such as `result[2]` prints like the full
#' result.
#'
#' @param x An object returned by [recover_exchangeable_covariance()].
#' @param i The covariances to keep, by position or name.
#'
#' @return An `exchangeable_covariance` object with the selected
#'   covariances.
#'
#' @keywords internal
#'
#' @export
`[.exchangeable_covariance` <- function(x, i) {
  selected_covariances <- unclass(x)[i]
  # An unknown name or a position past the end gives an element named NA.
  if (anyNA(names(selected_covariances))) {
    stop(
      "You selected a covariance that is not in the result. Choose from ",
      paste0("`", names(x), "`", collapse = ", "), ".",
      call. = FALSE
    )
  }
  class(selected_covariances) <- class(x)
  return(selected_covariances)
}

# Backend dispatch ------------------------------------------------------------

# Bring the random-effect blocks of glmmTMB and brms models into the same form:
# - `backend`: "glmmTMB" or "brms"
# - `blocks`: one record per random-effect block, with its `group`,
#   `coefficients`, their `values` on the fitted rows, `term`, and `covariance`,
#   an array of draws by coefficients by coefficients, and its covariance
#   `structure`, such as "us" or "ar1"
# - `group_ids`: the group of each fitted row, for each grouping factor
# - `residual_variance`: the draws of a single Gaussian residual variance, or NULL
# - `residual_obstacles`: the parts of the model, as text, that make its residual
#   variance different from that, such as "a Student-t family"
# - `residual_changes`: for a Gaussian model with predictors in `dispformula` or
#   of `sigma`, how each of their parameters changes the residual variance of
#   each row, or NULL
# - `has_single_answers`: whether each row is one yes/no or ordinal answer
extract_exchangeable_residual_blocks <- function(model) {
  if (inherits(model, "glmmTMB")) {
    return(glmmTMB_extract_exchangeable_residual_blocks(model))
  }
  if (inherits(model, "brmsfit")) {
    return(brms_extract_exchangeable_residual_blocks(model))
  }
  stop(
    "`model` is not a model fitted with `glmmTMB` or `brms`. The function can ",
    "only use these models.",
    call. = FALSE
  )
}

# Reading and sorting random-effect blocks ------------------------------------

# The names of the contrasts that prepare_dyad_data() adds.
generated_contrast_pattern <- "\\.member_contrast_[[:alnum:]_.]*arbitrary"

# Get the column names in `member_contrast`, with or without quotes. They can be
# columns of the model or of `data`, or parts of a sum in the model, such as
# I(contrast_a + contrast_b).
resolve_contrast_names <- function(contrast_quo, model_frame, data) {
  # The quosure is missing if a wrapper with `{{ contrast }}` got no `contrast`.
  if (rlang::quo_is_missing(contrast_quo)) {
    return(character())
  }
  possible_names <- c(names(model_frame), names(data))
  for (column in names(model_frame)) {
    possible_names <- c(possible_names, split_indicator_sum(column))
  }
  possible_names <- unique(possible_names)
  selected <- tryCatch(
    tidyselect::eval_select(
      contrast_quo,
      data = stats::setNames(seq_along(possible_names), possible_names),
      allow_rename = FALSE
    ),
    error = function(e) {
      stop(
        "The function can't find the columns in `member_contrast`. Give the ",
        "names of columns that are in the model or in `data`, not their values, ",
        "such as `member_contrast = my_contrast`. Check the spelling. If the ",
        "columns are not in the model, supply the data used to fit the model ",
        "with `data = your_data`.\n\n",
        "The error was: ", conditionMessage(e),
        call. = FALSE
      )
    }
  )
  return(names(selected))
}

# Find the member contrasts: the generated columns, such as
# .member_contrast_arbitrary, and the columns named in `member_contrast`.
# Returns their values per fitted row. The columns can be in the model or, if
# the model doesn't use them, in `data`.
find_member_contrasts <- function(member_contrast, model_frame, data) {
  # 1. Find the names. A generated name can also be part of a sum, such as
  # I(.member_contrast_a_arbitrary + .member_contrast_b_arbitrary).
  pattern <- generated_contrast_pattern
  columns <- names(model_frame)
  in_model <- regmatches(columns, gregexpr(pattern, columns))
  in_data <- character()
  if (length(member_contrast) == 0L) {
    in_data <- grep(paste0("^", pattern, "$"), names(data), value = TRUE)
  }
  single_names <- unique(c(unlist(in_model), in_data, member_contrast))
  if (length(single_names) == 0L) {
    stop(
      "No member contrast was found. This is a column that is 1 for one member ",
      "of a dyad and -1 for the other, such as `.member_contrast_arbitrary`.",
      "\n\n- If your data come from `prepare_dyad_data()`, supply the data used ",
      "to fit the model with `data = your_data`.\n",
      "- If you made the member contrast yourself, name it in the function, ",
      "such as `member_contrast = my_contrast`. With repeated observations, also ",
      "supply `member = personID` and `data = your_data`.\n",
      "- If your model has only separate random effects for each role, such as ",
      "women and men, you don't need this function. `VarCorr(model)` shows their ",
      "variances and correlations.",
      call. = FALSE
    )
  }

  # 2. A sum of contrasts, such as I(contrast_a + contrast_b), is a contrast of
  # its own. The model frame may not have the single columns then.
  contrast_names <- single_names
  for (column in names(model_frame)) {
    summed <- split_indicator_sum(column)
    if (length(summed) > 1L && all(summed %in% single_names)) {
      absent <- setdiff(summed, c(names(model_frame), names(data)))
      contrast_names <- c(setdiff(contrast_names, absent), column)
    }
  }

  # 3. Get the values.
  contrasts <- list()
  for (contrast_name in contrast_names) {
    values <- resolve_fitted_row_argument(
      rlang::new_quosure(contrast_name), "member_contrast", model_frame, data
    )
    values <- as.vector(values)
    # Data for one composition keep the contrasts of the others, all zero.
    if (!contrast_name %in% member_contrast && all(values == 0)) {
      next
    }
    if (!is.numeric(values) || !all(values %in% c(-1, 0, 1)) ||
        !all(c(-1, 1) %in% values)) {
      stop(
        "The member contrast `", contrast_name, "` must be a numeric column ",
        "that is 1 for one member of a dyad and -1 for the other. In dyads of ",
        "other compositions, it must be 0 for both. Check that you named the ",
        "right column, and correct its values if needed. If the model uses this ",
        "column, fit it again afterwards.",
        call. = FALSE
      )
    }
    contrasts[[contrast_name]] <- values
  }
  if (length(contrasts) == 0L) {
    stop(
      "The member contrast is 0 in all rows that the model uses, so the ",
      "function finds no exchangeable dyads. Check that your data include ",
      "them. If you made the member contrast yourself, name it in the function, ",
      "such as `member_contrast = my_contrast`.",
      call. = FALSE
    )
  }
  return(contrasts)
}

# Describe each fitted row: its dyad, its member (`sign`, 1 or -1, and 0 for
# dyads without a contrast), and its composition with a readable name.
describe_fitted_rows <- function(dyad_ids, contrasts, model_frame) {
  rows <- tibble::tibble(
    dyad = dyad_ids, sign = 0, composition_id = "", composition_name = ""
  )

  # 1. Get the signs, and the dyads that each contrast describes.
  dyad_columns <- list()
  for (contrast_name in names(contrasts)) {
    values <- contrasts[[contrast_name]]
    dyad_columns[[contrast_name]] <- as.character(abs(values))
    # 1 and -1 give -1. Rows without one of the signs give 0.
    disagrees <- values * rows$sign == -1
    if (any(disagrees)) {
      stop(
        "The member contrasts contradict each other. In ", sum(disagrees),
        " rows, `", contrast_name, "` is 1 where another member contrast is ",
        "-1, or the other way around. Give each person the same sign in all ",
        "member contrasts for their dyad. If the model uses the corrected ",
        "column, fit it again afterwards.",
        call. = FALSE
      )
    }
    rows$sign <- ifelse(values == 0, rows$sign, values)
  }

  # 2. Find the compositions. Dyads with the same contrasts and the same
  # generated indicators, such as .is_female_x_male, are one composition.
  for (column in names(model_frame)) {
    if (is_generated_indicator(column, model_frame, rows) &&
        !is_role_indicator(column, model_frame, dyad_ids)) {
      dyad_columns[[column]] <- as.character(model_frame[[column]])
    }
  }
  rows$composition_id <- do.call(paste, unname(dyad_columns))
  if (anyDuplicated(unique(rows[c("dyad", "composition_id")])$dyad)) {
    stop(
      "Some dyads belong to more than one composition. First check that `dyad` ",
      "names the right column. Then check your member contrast. It must be 0 in ",
      "all rows of a dyad or in none of them. If you correct it and the model ",
      "uses it, fit the model again.",
      call. = FALSE
    )
  }
  if (length(unique(rows$composition_id)) == 1L) {
    return(rows)
  }

  # 3. Name a composition by the column that describes exactly its dyads.
  marker_text <- "^\\.is_|^\\.member_contrast_((.*)_)?arbitrary$"
  for (composition_id in unique(rows$composition_id)) {
    in_composition <- rows$composition_id == composition_id
    for (column in names(dyad_columns)) {
      values <- dyad_columns[[column]]
      value <- values[in_composition][[1L]]
      if (value != "0" && all((values == value) == in_composition)) {
        # A factor such as .composition has the name as its value.
        if (value == "1") {
          value <- paste(
            sub(marker_text, "\\2", split_indicator_sum(column)),
            collapse = " + "
          )
        }
        rows$composition_name[in_composition] <- value
        break
      }
    }
  }
  return(rows)
}

# Sort the grouping factors by comparing which rows they group, not their names.
# Only dyads with a member contrast count. Returns one row per factor:
# - `level`: the dyad-level factor that it belongs to, such as coupleID or
#   coupleID:day. NA when it is left out.
# - `is_member_level`: whether it never groups two partners together, as
#   personID does. Its `level` is then the dyad-level factor that it splits by
#   member.
# A factor that groups members of different dyads together, such as school or
# gender, is a source of its own and left out.
sort_exchangeable_groups <- function(group_ids, rows) {
  has_sign <- rows$sign != 0
  dyads <- rows$dyad[has_sign]
  signs <- rows$sign[has_sign]
  groups <- tibble::tibble(
    group = names(group_ids),
    level = NA_character_,
    is_member_level = FALSE,
    is_dyad_level = FALSE,
    ids_in_dyads = "",
    ids_in_members = ""
  )

  # 1. Find the factors that never group partners together, and those that group
  # within dyads. A few persons can belong to several dyads, so compare partners
  # within each dyad. But a group with members of more than two dyads on average
  # is no person: gender, for example, or person IDs that repeat in every dyad.
  for (i in seq_len(nrow(groups))) {
    ids <- group_ids[[i]][has_sign]
    in_dyad <- paste(dyads, ids)
    in_member <- paste(in_dyad, signs)
    is_joined <- in_dyad %in% in_dyad[signs == 1] &
      in_dyad %in% in_dyad[signs == -1]
    dyads_per_group <- length(unique(in_dyad)) / length(unique(ids))
    groups$is_member_level[[i]] <- !any(is_joined) && dyads_per_group <= 2
    groups$is_dyad_level[[i]] <- any(is_joined) && dyads_per_group == 1
    # The first row of each row's group is the same for factors with the same
    # groups. As one text, the row numbers are easy to compare.
    groups$ids_in_dyads[[i]] <- paste(match(in_dyad, in_dyad), collapse = " ")
    groups$ids_in_members[[i]] <- paste(
      match(in_member, in_member), collapse = " "
    )

    # A household or couple/gender can group the partners of some dyads only.
    # These dyads need another result than the others. A group that differs
    # within members, such as couple:day, can also miss common days.
    n_apart <- length(setdiff(
      intersect(dyads[signs == 1], dyads[signs == -1]), dyads[is_joined]
    ))
    if (groups$is_dyad_level[[i]] && n_apart > 0L) {
      problem <- paste0(
        "In some dyads, the two members are in the same group of `",
        groups$group[[i]], "`. In others, they never are (number of dyads: ",
        n_apart, "). This means that "
      )
      if (length(unique(in_member)) == length(unique(paste(dyads, signs)))) {
        stop(
          problem, "the function can't describe both kinds of dyads together.",
          "\n\nFor a random effect that both members share, group by the dyad, such ",
          "as `(1 | coupleID)`. For a random effect of each person, group by ",
          "the person, such as `(1 | personID)`, and keep one for the dyad.",
          call. = FALSE
        )
      }
      warning(
        problem, "the result may not apply to these dyads. If the only reason ",
        "is that these members were never measured at the same time, it does ",
        "apply, and you can ignore this warning.\n\nOtherwise, check the values ",
        "of the grouping variable.",
        call. = FALSE
      )
    }
  }

  # 2. Dyad-level factors with the same groups share a level.
  for (i in which(groups$is_dyad_level)) {
    has_same_groups <- groups$is_dyad_level &
      groups$ids_in_dyads == groups$ids_in_dyads[[i]]
    groups$level[[i]] <- groups$group[has_same_groups][[1L]]
  }

  # 3. A member-level factor belongs to the level that it splits by member. It
  # must be the only one.
  for (i in which(groups$is_member_level)) {
    is_split <- groups$is_dyad_level &
      groups$ids_in_members == groups$ids_in_members[[i]]
    split_levels <- unique(groups$level[is_split])
    if (length(split_levels) == 1L) {
      groups$level[[i]] <- split_levels
    }
  }
  return(groups[c("group", "level", "is_member_level")])
}

# Whether each member has at most one row per group, so that the residual is one
# more random intercept per member and group.
has_one_row_per_member <- function(ids, rows) {
  has_sign <- rows$sign != 0
  return(!anyDuplicated(data.frame(ids, rows$sign)[has_sign, ]))
}

# Check that the user's member contrast stays the same for a person, and that it
# differs between the two members of a dyad.
validate_member_signs <- function(rows, member_ids) {
  has_sign <- rows$sign != 0
  if (is.null(member_ids)) {
    if (max(table(as.character(rows$dyad[has_sign]))) > 2L) {
      stop(
        "`member` is missing. Your dyads have more than two rows, so the ",
        "function can't check your member contrast without knowing which rows ",
        "belong to the same person. Name the column that identifies the ",
        "persons, such as `member = personID`.",
        call. = FALSE
      )
    }
    # With two rows per dyad, each row is one person.
    member_ids <- seq_len(nrow(rows))
  }

  members <- unique(tibble::tibble(rows, member = member_ids)[has_sign, ])
  changes <- duplicated(members[c("dyad", "member")])
  if (any(changes)) {
    stop(
      "The member contrast changes within a person, for example in dyad `",
      members$dyad[changes][[1L]], "` (dyads with this problem: ",
      length(unique(members$dyad[changes])), "). Give each person the same ",
      "value, 1 or -1, in all of their rows. If the member contrast is right, ",
      "check that `dyad` and `member` name the right columns.",
      call. = FALSE
    )
  }
  is_same <- duplicated(members[c("dyad", "sign")])
  if (any(is_same)) {
    stop(
      "The member contrast is the same for both members, for example in dyad `",
      members$dyad[is_same][[1L]], "` (dyads with this problem: ",
      length(unique(members$dyad[is_same])), "). It must be 1 for one member ",
      "and -1 for the other. If the member contrast is right, check that ",
      "`dyad` and `member` name the right columns.",
      call. = FALSE
    )
  }

  # A mistake in the person IDs can look like a missing partner.
  n_members <- table(as.character(members$dyad))
  if (any(n_members == 1L)) {
    message(
      "Dyads with data from only one member: ", sum(n_members == 1L), " of ",
      length(n_members), ". This means that these dyads don't show how similar ",
      "the partners are. If the other member has no data, or if the model left ",
      "out their rows because of missing values, you can ignore this message.",
      "\n\nOtherwise, check the columns in `dyad`, `member` and ",
      "`member_contrast`."
    )
  }
  return(invisible(rows))
}

# Two rows in a group of at most two, such as a couple on one day, must be the two
# members. A mistake in the person IDs can give both rows the same sign.
validate_two_members <- function(group_ids, groups, rows) {
  for (level in unique(stats::na.omit(groups$level))) {
    ids <- group_ids[[level]]
    if (max(table(ids)) == 2L && !has_one_row_per_member(ids, rows)) {
      stop(
        "Some groups of `", level, "` have two rows with the same member ",
        "contrast, but each member can have only one row there. Check your data ",
        "for duplicate rows, and for mistakes in the person IDs and the member ",
        "contrast.",
        call. = FALSE
      )
    }
  }
  return(invisible(groups))
}

# Split a coefficient name such as contrast:x into its parts. A double colon, as
# in splines::ns(x, 2), stays.
split_at_single_colons <- function(name) {
  return(strsplit(name, "(?<!:):(?!:)", perl = TRUE)[[1L]])
}

# Split a sum of columns, such as I(a + b), into its column names.
split_indicator_sum <- function(part) {
  inside <- sub("^I\\((.*)\\)$", "\\1", part)
  return(trimws(strsplit(inside, " + ", fixed = TRUE)[[1L]]))
}

# Whether a name is a column from prepare_dyad_data() that selects dyads or
# roles, a level of such a factor, or a sum of such columns. Predictors such as
# .is_active_cwp_actor start the same way, but an indicator is 0 or 1 in all rows
# of a member.
is_generated_indicator <- function(name, model_frame, rows) {
  pattern <- "^\\.(is_|composition)[^()*]*$"
  if (!all(grepl(pattern, split_indicator_sum(name)))) {
    return(FALSE)
  }
  values <- find_column_values(name, model_frame)
  members <- unique(data.frame(rows[c("dyad", "sign")], values)[rows$sign != 0, ])
  return(!is.numeric(values) || (all(values %in% c(0, 1, NA)) &&
    !anyDuplicated(members[c("dyad", "sign")])))
}

# Whether a generated indicator selects one member of a dyad only, such as
# .is_female_x_male_female. Check all dyads, because one with a missing partner
# doesn't show it.
is_role_indicator <- function(name, model_frame, dyad_ids) {
  values <- find_column_values(name, model_frame)
  return(nrow(unique(data.frame(dyad_ids, values))) > length(unique(dyad_ids)))
}

# Read the random-effect coefficients, one row each. Taking the member contrast
# and the role indicators out of a name leaves the label of its term, such as day
# for .member_contrast_arbitrary:day. Only the parts between colons and
# sums of columns, such as I(a + b), are read. Other calculations stay as they
# are.
read_exchangeable_coefficients <- function(
  blocks,
  groups,
  contrast_names,
  model_frame,
  rows
) {
  single_contrasts <- character()
  for (contrast_name in contrast_names) {
    single_contrasts <- c(single_contrasts, split_indicator_sum(contrast_name))
  }
  coefficients <- list()
  for (i in seq_along(blocks)) {
    coefficients[[i]] <- tibble::tibble(
      block = i,
      block_term = blocks[[i]]$term,
      position = seq_along(blocks[[i]]$coefficients),
      group = blocks[[i]]$group,
      label = blocks[[i]]$coefficients,
      is_difference = FALSE,
      is_role = FALSE
    )
  }
  coefficients <- dplyr::bind_rows(coefficients) |>
    dplyr::left_join(groups, by = "group")

  for (k in seq_len(nrow(coefficients))) {
    n_contrasts <- 0L
    is_readable <- TRUE
    label_parts <- character()
    for (part in split_at_single_colons(coefficients$label[[k]])) {
      is_indicator <- is_generated_indicator(part, model_frame, rows)
      if (all(split_indicator_sum(part) %in% single_contrasts)) {
        n_contrasts <- n_contrasts + 1L
      } else if (is_indicator && is_role_indicator(part, model_frame, rows$dyad)) {
        coefficients$is_role[[k]] <- TRUE
      } else {
        # Composition indicators stay, find_terms() drops them.
        label_parts <- c(label_parts, part)
        # A contrast or an indicator inside another calculation, such as
        # I(contrast * day), can't be read.
        names_used <- regmatches(part, gregexpr("[[:alnum:]_.]+", part))[[1L]]
        for (name in names_used[!is_indicator]) {
          is_readable <- is_readable && !name %in% single_contrasts &&
            !is_generated_indicator(name, model_frame, rows)
        }
      }
    }

    # Two contrasts would cancel each other out.
    if (n_contrasts > 1L || !is_readable) {
      stop(
        "The function can't read `", coefficients$label[[k]], "` in `",
        coefficients$block_term[[k]], "`. Write a slope with a member contrast ",
        "or a composition column as `contrast:day`, not as ",
        "`I(contrast * day)`. To pool compositions, add up their columns with ",
        "`I(a + b)`. Use only one member contrast in each term.",
        call. = FALSE
      )
    }
    if (length(label_parts) == 0L) {
      label_parts <- "(Intercept)"
    }
    coefficients$label[[k]] <- paste(label_parts, collapse = ":")
    coefficients$is_difference[[k]] <- n_contrasts == 1L
  }
  return(coefficients)
}

# Collecting blocks into member-level covariances -----------------------------

# Add up all blocks that describe the same random effects. Returns one record
# per dyad level, composition, and set of terms with its member covariance, and
# the blocks that only have an effect per member.
#
# A shared coefficient has the values of its term. A difference coefficient has
# them times the sign, so the sign takes it out again. A coefficient whose values
# are 0 for all dyads of a composition doesn't describe them.
collect_exchangeable_covariances <- function(
  blocks,
  coefficients,
  rows,
  model_frame
) {
  has_sign <- rows$sign != 0
  collected <- list()
  block_ranges <- matrix(nrow = 0L, ncol = 2L)
  left_out <- character()

  # 1. Get the values of the terms.
  term_values <- NULL
  for (block in blocks) {
    term_values <- cbind(term_values, block$values)
  }
  is_difference <- coefficients$is_difference
  term_values[, is_difference] <- term_values[, is_difference] * rows$sign

  # 2. Find the coefficients that each composition has.
  composition_ids <- unique(rows$composition_id[has_sign])
  is_used <- matrix(FALSE, nrow(coefficients), length(composition_ids))
  for (i in seq_along(composition_ids)) {
    in_composition <- has_sign & rows$composition_id == composition_ids[[i]]
    values <- term_values[in_composition, , drop = FALSE]
    is_used[, i] <- colSums(values != 0) > 0
    validate_no_unnamed_contrasts(
      coefficients[is_used[, i], ],
      values[, is_used[, i], drop = FALSE],
      rows[in_composition, ],
      model_frame[in_composition, ]
    )
  }

  for (level in unique(coefficients$level)) {
    # 3. Put the compositions with the same coefficients together, because they
    # have the same covariance.
    is_used_in_level <- is_used & coefficients$level == level
    used_sets <- apply(is_used_in_level, 2L, paste, collapse = " ")
    for (used_set in unique(used_sets)) {
      same_compositions <- which(used_sets == used_set)
      is_selected <- is_used_in_level[, same_compositions[[1L]]]
      if (!any(is_selected)) {
        next
      }
      in_compositions <- has_sign &
        rows$composition_id %in% composition_ids[same_compositions]
      composition_names <- unique(rows$composition_name[in_compositions])
      composition <- ""
      if (all(nzchar(composition_names))) {
        composition <- paste(composition_names, collapse = " + ")
      }

      # 4. Find the terms and which blocks share them. Leave out members without
      # a dyad block, and effects per role, which are on the member scale.
      composition_text <- if (nzchar(composition)) {
        paste0(" (composition `", composition, "`)")
      } else if (length(same_compositions) < length(composition_ids)) {
        n_dyads <- length(unique(rows$dyad[in_compositions]))
        paste0(" (for ", n_dyads, " dyads)")
      }
      values <- term_values[in_compositions, is_selected, drop = FALSE]
      selected <- find_terms(
        coefficients[is_selected, ], values, model_frame[in_compositions, ]
      ) |>
        dplyr::mutate(
          is_mixed = any(.data$is_role) &&
            any(!.data$is_role & !.data$is_member_level),
          is_left_out = any(.data$is_role) || all(.data$is_member_level),
          .by = "result_id"
        )
      if (any(selected$is_mixed)) {
        warning(
          "The result does not include ",
          paste0(
            "`", unique(selected$block_term[selected$is_mixed]), "`",
            collapse = ", "
          ),
          composition_text, ", because these random effects treat the members ",
          "both as exchangeable and as different in their roles. This means that ",
          "only `VarCorr(model)` shows them. If this is on purpose, you can ",
          "ignore this warning.\n\nIf the members are exchangeable, remove the ",
          "random effects of each role. If their roles matter, such as women and ",
          "men, use only the random effects of each role.",
          call. = FALSE
        )
      }
      is_listed <- selected$is_left_out & !selected$is_mixed
      if (any(is_listed)) {
        left_out <- c(left_out, paste0(
          "`", unique(selected$block_term[is_listed]), "`", composition_text
        ))
      }
      is_kept <- !selected$is_left_out
      # The residual variance would hide a random intercept that is coded
      # differently, so the check leaves it out.
      is_checked <- is_kept & selected$group != "residual variance"
      validate_same_coding(
        selected[is_checked, ], values[, is_checked, drop = FALSE]
      )
      selected <- selected[is_kept, ]
      values <- values[, is_kept, drop = FALSE]

      # 5. Add up the blocks of each result.
      for (result_id in unique(selected$result_id)) {
        in_result <- selected[selected$result_id == result_id, ]
        result <- add_up_exchangeable_blocks(blocks, in_result)
        result$composition <- composition
        result$level <- level
        # The typical size of the values. Zeros don't count, so that the days of
        # a factor have size 1.
        result_values <- values[, selected$result_id == result_id, drop = FALSE]
        in_result$scale <- sqrt(
          colSums(result_values^2) / colSums(result_values != 0)
        )
        result$coefficients <- in_result
        collected[[length(collected) + 1L]] <- result
        block_ranges <- rbind(block_ranges, range(in_result$block))
      }
    }
  }

  # 6. Order the results by their blocks.
  return(list(
    results = collected[order(block_ranges[, 1L], block_ranges[, 2L])],
    left_out = left_out
  ))
}

# Find out which coefficients of a composition describe the same random effects.
# `values` and `model_frame` have the rows of this composition. Adds two columns:
# - `term`: the name of the term, the same for all its coefficients
# - `result_id`: the same number for all blocks that have a term in common.
#   Blocks without a common term, such as (1 | couple) and
#   ar1(0 + day | couple), are independent and get separate results.
find_terms <- function(coefficients, values, model_frame) {
  # 1. Name the terms. A coefficient that is 1 in all rows is the intercept.
  # Otherwise, drop the parts that are 1 in all rows, because they only select
  # this composition: my_type:x and x are the same term.
  coefficients$term <- "(Intercept)"
  sorted_names <- rep("(Intercept)", nrow(coefficients))
  for (k in seq_len(nrow(coefficients))) {
    if (all(values[, k] == 1)) {
      next
    }
    term_parts <- character()
    for (part in split_at_single_colons(coefficients$label[[k]])) {
      if (!all(find_column_values(part, model_frame) %in% 1)) {
        term_parts <- c(term_parts, part)
      }
    }
    coefficients$term[[k]] <- paste(term_parts, collapse = ":")
    sorted_names[[k]] <- paste(sort(term_parts), collapse = ":")
  }
  # x:day and day:x are the same term. Use the first spelling for both.
  coefficients$term <- coefficients$term[match(sorted_names, sorted_names)]

  # 2. Link the blocks with a common term.
  coefficients$result_id <- coefficients$block
  for (term in unique(coefficients$term)) {
    linked <- coefficients$result_id[coefficients$term == term]
    coefficients$result_id[coefficients$result_id %in% linked] <- linked[[1L]]
  }
  return(coefficients)
}

# Find the values of a part of a coefficient name: a column, a sum of columns, or
# a level of a factor, text or logical column, such as my_typea. Returns NA for
# anything else.
find_column_values <- function(name, model_frame) {
  # glmmTMB stores a sum such as I(a + b) as a column, and brms its columns.
  if (name %in% names(model_frame)) {
    return(model_frame[[name]])
  }
  columns <- split_indicator_sum(name)
  if (all(columns %in% names(model_frame))) {
    return(rowSums(model_frame[columns]))
  }
  for (column in names(model_frame)[startsWith(name, names(model_frame))]) {
    level <- substring(name, nchar(column) + 1L)
    if (!is.numeric(model_frame[[column]]) && level %in% model_frame[[column]]) {
      return(as.numeric(model_frame[[column]] == level))
    }
  }
  return(NA_real_)
}

# Whether a predictor has the same two values for the two members of every dyad.
# It then can't be an ordinary predictor, unless there is only one dyad.
is_like_contrast <- function(values, rows) {
  members <- unique(data.frame(rows[c("dyad", "sign")], values))
  if (anyDuplicated(members[c("dyad", "sign")])) {
    # The predictor varies over time.
    return(FALSE)
  }
  # Every complete dyad must have both of the same two values.
  pairs <- dplyr::filter(members, dplyr::n() == 2L, .by = "dyad")
  return(nrow(pairs) > 2L && length(unique(pairs$values)) == 2L &&
    !anyDuplicated(pairs[c("dyad", "values")]))
}

# Stop for contrasts that the names don't show, because reading them as
# ordinary slopes would give a misleading covariance.
validate_no_unnamed_contrasts <- function(
  coefficients,
  values,
  rows,
  model_frame
) {
  for (k in which(!coefficients$is_role)) {
    # 1. Find a second contrast or a role indicator, also in a slope such as
    # my_role:x.
    is_contrast <- is_like_contrast(values[, k], rows)
    for (part in split_at_single_colons(coefficients$label[[k]])) {
      is_contrast <- is_contrast ||
        is_like_contrast(find_column_values(part, model_frame), rows)
    }
    if (is_contrast) {
      stop(
        "`", coefficients$label[[k]], "` in `", coefficients$block_term[[k]],
        "`, or a part of it, tells the two members apart in the same way in every ",
        "dyad. If it ",
        "contains your member contrast, name that column in the function, such ",
        "as `member_contrast = my_contrast`. It must be 1 for one member and -1 ",
        "for the other. If it contains a role, such as women and men, the ",
        "members are distinguishable. You don't need this function then. Use ",
        "`VarCorr(model)` to see the random effects.",
        call. = FALSE
      )
    }

    # 2. Find a product with the contrast, such as a column computed in the data.
    signed_values <- values[, k] * rows$sign
    for (other in seq_len(k - 1L)) {
      if (isTRUE(all.equal(signed_values, values[, other])) &&
          !isTRUE(all.equal(values[, k], values[, other]))) {
        stop(
          "`", coefficients$label[[k]], "` and `", coefficients$label[[other]],
          "` differ only by a multiplication with the member contrast. This ",
          "means that the function can't tell the shared random effect from the ",
          "one with the member contrast. Do not calculate this product in the ",
          "data. Write it in the ",
          "formula as `contrast:predictor`, in a random effect of its own, such ",
          "as `(0 + contrast:predictor | coupleID)`. If you made the member ",
          "contrast yourself, name it in the function, such as ",
          "`member_contrast = my_contrast`.",
          call. = FALSE
        )
      }
    }
  }
  return(invisible(coefficients))
}

# Stop when blocks code the same effects in different ways. Check all results of a
# level together, because each one can be fine on its own.
validate_same_coding <- function(coefficients, values) {
  # 1. A term must have the same values in every block.
  first_in_term <- match(coefficients$term, coefficients$term)
  has_same_values <- isTRUE(all.equal(
    values, values[, first_in_term, drop = FALSE], check.attributes = FALSE
  ))

  # 2. The shared coefficients and the others must not have more dimensions in
  # common than terms, as with `1 + phase` and `0 + phase`.
  is_shared <- !coefficients$is_difference & !coefficients$is_member_level
  n_common <- length(intersect(
    coefficients$term[is_shared],
    coefficients$term[!is_shared]
  ))
  n_overlapping <- qr(values[, is_shared, drop = FALSE])$rank +
    qr(values[, !is_shared, drop = FALSE])$rank -
    qr(values)$rank

  if (!has_same_values || n_overlapping > n_common) {
    stop(
      "The random effects describe the same thing in different ways, so the ",
      "function can't add them up: ",
      paste0("`", unique(coefficients$term), "`", collapse = ", "),
      ". Write each term the same way in all random effects:\n\n",
      "- For a factor such as `phase`, use `(0 + phase | coupleID)` and ",
      "`(0 + contrast:phase | coupleID)`. If it has two levels, you can also ",
      "use a 0/1 column everywhere, such as `(1 + phase01 | coupleID)` and ",
      "`(0 + contrast + contrast:phase01 | coupleID)`.\n",
      "- If they are columns for your own compositions, name one member ",
      "contrast per composition in `member_contrast`.",
      call. = FALSE
    )
  }
  return(invisible(coefficients))
}

# Add up the blocks of one result. If u1 = shared + difference and
# u2 = shared - difference, a block with covariance V adds V within both
# members. Between the members, it adds V if it is shared, -V if it is a
# difference, and nothing if it is at the member level, such as (1 | personID).
# Terms that no block has stay zero.
add_up_exchangeable_blocks <- function(blocks, coefficients) {
  # 1. Find the sign of each coefficient between the members: 1 for shared, -1
  # for difference, and 0 for member-level coefficients.
  is_member_level <- coefficients$is_member_level
  is_shared <- !is_member_level & !coefficients$is_difference
  is_difference <- !is_member_level & coefficients$is_difference
  coefficients$between_sign <- is_shared - is_difference

  # 2. Add each block to the rows of member 1.
  terms <- unique(coefficients$term)
  member_terms <- c(paste0("member_1: ", terms), paste0("member_2: ", terms))
  n_draws <- dim(blocks[[coefficients$block[[1L]]]]$covariance)[[1L]]
  varcov <- array(
    0,
    dim = c(n_draws, length(member_terms), length(member_terms)),
    dimnames = list(NULL, member_terms, member_terms)
  )
  # Correlations stay fixed at 0 unless a block estimates them.
  is_fixed <- matrix(
    TRUE, length(member_terms), length(member_terms),
    dimnames = list(member_terms, member_terms)
  )
  for (i in unique(coefficients$block)) {
    block <- blocks[[i]]
    in_block <- coefficients[coefficients$block == i, ]
    difference <- in_block$position[in_block$is_difference]
    shared <- in_block$position[!in_block$is_difference]
    if (any(block$covariance[, shared, difference] != 0)) {
      stop(
        "`", block$term, "` combines shared random effects and random effects ",
        "with the member contrast. The model then estimates a correlation ",
        "between the two, and this means that the members are not ",
        "exchangeable. If you calculated one of these terms in the data as a ",
        "predictor times the member contrast, write it in the formula as ",
        "`contrast:predictor` instead. Then write the two kinds as separate ",
        "random effects, such as ",
        "`(1 | coupleID) + (0 + .member_contrast_arbitrary | coupleID)`.",
        call. = FALSE
      )
    }
    index <- match(in_block$term, terms)
    for (a in seq_along(index)) {
      for (b in seq_along(index)) {
        covariance <- block$covariance[
          , in_block$position[[a]], in_block$position[[b]]
        ]
        own <- index[[b]]
        partner <- length(terms) + own
        varcov[, index[[a]], own] <- varcov[, index[[a]], own] + covariance
        varcov[, index[[a]], partner] <- varcov[, index[[a]], partner] +
          in_block$between_sign[[a]] * covariance
        if (a == b || !block$structure %in% c("diag", "homdiag")) {
          is_fixed[index[[a]], own] <- FALSE
          if (in_block$between_sign[[a]] != 0) {
            is_fixed[index[[a]], partner] <- FALSE
          }
        }
      }
    }
  }

  # 3. A term with only a shared or only a difference part has a partner
  # correlation of 1 or -1.
  member_1 <- seq_along(terms)
  member_2 <- length(terms) + member_1
  shared_only <- setdiff(terms, coefficients$term[!is_shared])
  opposite_only <- setdiff(terms, coefficients$term[!is_difference])
  has_one_part <- terms %in% c(shared_only, opposite_only)
  is_fixed[cbind(member_1, member_2)[has_one_part, , drop = FALSE]] <- TRUE

  # 4. Member 2 has the same variances and covariances.
  varcov[, member_2, member_2] <- varcov[, member_1, member_1]
  varcov[, member_2, member_1] <- varcov[, member_1, member_2]
  is_fixed[member_2, member_2] <- is_fixed[member_1, member_1]
  is_fixed[member_2, member_1] <- is_fixed[member_1, member_2]

  return(list(
    shared_blocks = unique(coefficients$block_term[is_shared]),
    difference_blocks = unique(coefficients$block_term[is_difference]),
    member_blocks = unique(coefficients$block_term[is_member_level]),
    varcov = varcov,
    is_fixed = is_fixed,
    shared_only_terms = shared_only,
    difference_only_terms = setdiff(terms, coefficients$term[is_shared])
  ))
}

# Name the blocks that no result includes, and count the dyads without a
# contrast.
message_about_left_out_blocks <- function(
  other_blocks,
  left_out,
  residual_levels,
  rows
) {
  for (block in other_blocks) {
    left_out <- c(left_out, paste0("`", block$term, "`"))
  }
  is_residual <- startsWith(left_out, "`residual variance`")
  if (any(!is_residual)) {
    is_single <- sum(!is_residual) == 1L
    message(
      "The back-transformed variances and correlations do not include ",
      paste(left_out[!is_residual], collapse = ", "), ", because ",
      if (is_single) {
        "it does not seem to be a shared random effect of the dyad or one "
      } else {
        "they do not seem to be shared random effects of the dyad or ones "
      },
      "with the member contrast. This is intended and correct for random ",
      "effects that several dyads share (such as those of a school), for ",
      "separate random effects of each role, and for random effects of each ",
      "person without a matching one for the dyad. To see all random effects, ",
      "use `VarCorr(model)`.\n\nIf you expected ",
      if (is_single) "this random effect" else "one of these random effects",
      " to be included in the back-transformation, check if the grouping ",
      "variable and the column in `dyad` are correct."
    )
  }
  for (residual in left_out[is_residual]) {
    residual <- sub("`residual variance`", "residual variance", residual)
    if (length(residual_levels) > 1L) {
      message(
        "The result does not include the ", residual, ", because it could ",
        "belong to the random effects of several grouping variables: ",
        paste0("`", residual_levels, "`", collapse = ", "), ". In each of them, ",
        "every partner has only one row per group. This means that the variances ",
        "shown are those of the random effects only. If you only need these, you ",
        "can ignore this message.\n\nTo include the residual variance, use only ",
        "one of these grouping variables."
      )
    } else {
      message(
        "The result does not include the ", residual, ", because the model has ",
        "no random intercept for each dyad and measurement, such as ",
        "`(1 | coupleID:day)`, or `(1 | coupleID:day:beep)` with several ",
        "measurements per day. This means that the result describes the random ",
        "effects only, and that the model assumes that the residuals of the two ",
        "partners are uncorrelated. If this is intended, you can ignore this ",
        "message.\n\nIf the partners can also be similar at the same ",
        "measurement, for example because they share a good day, add this random ",
        "intercept and keep the residual variance (do not set ",
        "`dispformula = ~ 0`). Do not add it if each person has one measurement ",
        "per day and the model already has `us(0 + factor(day) | coupleID)` or ",
        "`diag(0 + factor(day) | coupleID)`, because these already include it. ",
        "If each person has only one row, check that every dyad has its own ID in ",
        "`dyad`."
      )
    }
  }
  n_dyads <- length(unique(rows$dyad[rows$sign == 0]))
  if (n_dyads > 0L) {
    message(
      "The back-transformed result does not include ", n_dyads, " dyads, ",
      "because the model has no member contrast for them. This is usually the ",
      "case when they are modelled as distinguishable. In this case, that's the ",
      "correct and expected result, and to see their variances and ",
      "correlations, use `VarCorr(model)`.\n\nIf you wanted to model them as ",
      "exchangeable, supply the data used to fit the model in `data`. If you ",
      "made the member contrast yourself, also name it in the function, such as ",
      "`member_contrast = my_contrast`."
    )
  }
  return(invisible(left_out))
}

# Warn about a residual variance that can't be read, because the results at its
# level miss it. `residual_obstacles` names the parts of the model that cause it.
warn_about_unknown_residual <- function(
  collected,
  residual_levels,
  residual_obstacles
) {
  obstacles <- paste(residual_obstacles, collapse = " and ")
  for (i in seq_along(collected)) {
    # The residual variance would only be added to an intercept.
    has_intercept <- "(Intercept)" %in% collected[[i]]$coefficients$term
    if (has_intercept && collected[[i]]$level %in% residual_levels) {
      warning(
        "`", names(collected)[[i]], "` does not include the residual variance, ",
        "because the function can't add it when the model has ", obstacles, ". ",
        "This means that the variances and correlations shown are those of the ",
        "random effects only. If you only need these, you can ignore this ",
        "warning.\n\nTo include the residual variance, fit the model without ",
        obstacles, ", if your analysis allows it.",
        call. = FALSE
      )
    }
  }
  return(invisible(collected))
}

# Replace the diagonal of each covariance matrix with standard deviations and
# the rest with correlations.
covariance_array_to_sdcor <- function(varcov) {
  if (!all(is.finite(varcov))) {
    stop(
      "Some variances or covariances in the model are missing or infinite. ",
      "Check whether the model converged. If it did not, try a model with fewer ",
      "random effects.",
      call. = FALSE
    )
  }
  sdcor <- varcov
  for (draw in seq_len(dim(varcov)[[1L]])) {
    standard_deviations <- sqrt(diag(varcov[draw, , ]))
    correlations <- varcov[draw, , ] /
      outer(standard_deviations, standard_deviations)
    # A standard deviation of zero has no correlations.
    correlations[is.nan(correlations)] <- NA_real_
    diag(correlations) <- standard_deviations
    sdcor[draw, , ] <- correlations
  }
  return(sdcor)
}

# Backend adapters ------------------------------------------------------------

# Extract normalized random-effect blocks and point-estimate covariances from
# a fitted glmmTMB model.
glmmTMB_extract_exchangeable_residual_blocks <- function(model) {
  if (!requireNamespace("glmmTMB", quietly = TRUE)) {
    stop(
      "Package `glmmTMB` must be installed to extract covariance ",
      "parameters from a `glmmTMB` model.",
      call. = FALSE
    )
  }

  # 1. Warn about random effects outside the conditional model.
  ignored_components <- character()
  if (length(model$modelInfo$reStruc$ziReStruc) > 0L) {
    ignored_components <- c(ignored_components, "zero-inflation")
  }
  if (length(model$modelInfo$reStruc$dispReStruc) > 0L) {
    ignored_components <- c(ignored_components, "dispersion")
  }
  if (length(ignored_components) > 0L) {
    warning(
      "The result does not include the random effects in these parts of the ",
      "model: ", paste(ignored_components, collapse = ", "), ". This means ",
      "that it only describes those in the main model formula. If you only need ",
      "these, you can ignore this warning.\n\nTo see the others, use ",
      "`VarCorr(model)`. If their shared part and their part with the member ",
      "contrast are separate, uncorrelated random effects, back-transform them ",
      "yourself with the formulas in ",
      back_transformation_url, ".",
      call. = FALSE
    )
  }

  # 2. Get the group of each fitted row. `flist` also has interaction groups
  # such as `coupleID:diaryday`, which are no columns of the model frame.
  re_terms <- model$modelInfo$reTrms$cond
  group_ids <- list()
  for (group in names(re_terms$flist)) {
    values <- re_terms$flist[[group]]
    group_ids[[group]] <- match(values, unique(values))
  }

  # 3. Read each block. `cnms`, `condReStruc` and `VarCorr()` list the blocks in
  # the same order.
  re_structure <- model$modelInfo$reStruc$condReStruc
  fitted_covariances <- glmmTMB::VarCorr(model)$cond
  groups <- names(re_terms$cnms)
  term_labels <- names(re_structure)
  blocks <- vector("list", length(re_structure))
  random_effect_design <- glmmTMB::getME(model, "Z")
  first_column <- 0L
  for (i in seq_along(re_structure)) {
    coefficients <- unname(re_terms$cnms[[i]])
    covariance_matrix <- fitted_covariances[[i]]
    covariance_structure <- names(re_structure[[i]]$blockCode)

    if (
      anyDuplicated(coefficients) ||
        !setequal(rownames(covariance_matrix), coefficients)
    ) {
      stop(
        "The function can't read all correlations of `", term_labels[[i]],
        "`. If you fitted the model with `glmmTMBControl(full_cor = FALSE)`, ",
        "fit it again with `control = glmmTMBControl(full_cor = TRUE)`. ",
        "Otherwise, check whether two of ",
        "its terms have the same name.",
        call. = FALSE
      )
    }

    # A point estimate counts as one draw.
    covariance_array <- array(
      covariance_matrix[coefficients, coefficients],
      dim = c(1L, length(coefficients), length(coefficients)),
      dimnames = list(NULL, coefficients, coefficients)
    )

    # The design has one column per group level and coefficient. Adding up a
    # coefficient's columns gives its values on the fitted rows.
    n_columns <- length(coefficients) * re_structure[[i]]$blockReps
    values <- matrix(0, nrow(random_effect_design), length(coefficients))
    for (k in seq_along(coefficients)) {
      columns <- first_column + seq(k, n_columns, by = length(coefficients))
      values[, k] <- as.vector(
        random_effect_design[, columns, drop = FALSE] %*% rep(1, length(columns))
      )
    }
    first_column <- first_column + n_columns

    blocks[[i]] <- list(
      group = groups[[i]],
      coefficients = coefficients,
      values = values,
      term = paste0(covariance_structure, "(", term_labels[[i]], ")"),
      covariance = covariance_array,
      structure = covariance_structure
    )
  }

  # 4. A Gaussian model has a residual variance outside all random-effect blocks.
  # `dispformula = ~ 0` fixes it near zero. Other formulas than `~ 1` make it
  # vary between rows. The variance of a t model isn't read either.
  family <- stats::family(model)
  dispersion_formula <- deparse1(model$modelInfo$allForm$dispformula)
  has_residual <- family$family %in% c("gaussian", "t") &&
    family$link == "identity" && dispersion_formula != "~0"
  residual_obstacles <- character()
  if (has_residual && family$family == "t") {
    residual_obstacles <- c(residual_obstacles, "a Student-t family")
  }
  if (has_residual && dispersion_formula != "~1") {
    residual_obstacles <- c(
      residual_obstacles, paste0("`dispformula = ", dispersion_formula, "`")
    )
  }
  has_known_residual <- has_residual && length(residual_obstacles) == 0L
  # `dispformula` describes the logarithm of the residual SD. So a change in one
  # of its parameters changes the residual variance of a row in proportion to this
  # variance and to the predictor.
  residual_changes <- NULL
  if (has_residual && !has_known_residual && family$family == "gaussian") {
    variances <- stats::predict(model, type = "disp")^2
    variances <- variances[!is.na(variances)]
    residual_changes <- variances *
      stats::model.matrix(model, component = "disp")
  }

  # 5. A binomial row can also count several trials. `size` is their number.
  has_single_answers <- family$family == "ordinal" ||
    (family$family == "binomial" && all(model$obj$env$data$size <= 1))
  return(list(
    backend = "glmmTMB",
    blocks = blocks,
    group_ids = group_ids,
    residual_variance = if (has_known_residual) stats::sigma(model)^2,
    residual_obstacles = residual_obstacles,
    residual_changes = residual_changes,
    has_single_answers = has_single_answers
  ))
}

# Extract normalized random-effect blocks and posterior covariance draws from a
# fitted single-response brms model.
brms_extract_exchangeable_residual_blocks <- function(model) {
  if (!requireNamespace("brms", quietly = TRUE)) {
    stop(
      "Package `brms` must be installed to extract covariance parameters from ",
      "a `brmsfit` model.",
      call. = FALSE
    )
  }

  # 1. Stop for unsupported models, and leave out unsupported random effects.
  if (inherits(model$formula, "mvbrmsformula")) {
    stop(
      "`model` has more than one outcome. The function can only use `brms` ",
      "models with one outcome.",
      call. = FALSE
    )
  }

  re_terms <- model$ranef
  # Only ordinary response-mean random effects have the covariance
  # interpretation needed here.
  unsupported_parameter_rows <- nzchar(re_terms$dpar) | nzchar(re_terms$nlpar)
  if (any(unsupported_parameter_rows)) {
    warning(
      "The result does not include the random effects for other parameters than ",
      "the mean of the outcome, such as `sigma`, or for nonlinear parameters. ",
      "This means that it only describes those for the mean. If you only need ",
      "these, you can ignore this warning.\n\nTo see the others, use ",
      "`VarCorr(model)`. If their shared part and their part with the member ",
      "contrast are separate, uncorrelated random effects, back-transform them ",
      "yourself with the formulas in ",
      back_transformation_url, ".",
      call. = FALSE
    )
  }
  re_terms <- re_terms[!unsupported_parameter_rows, , drop = FALSE]
  if (nrow(re_terms) == 0L) {
    return(list(backend = "brms", blocks = list(), group_ids = list()))
  }
  model_frame <- stats::model.frame(model)
  # The formulas in the vignette hold in each group of `by`. With `cov`, the
  # variance can differ between dyads. For Student-t random effects, brms reports
  # scales instead of SDs.
  gr_options <- character()
  if (any(nzchar(re_terms$by, keepNA = TRUE), na.rm = TRUE)) {
    gr_options <- c(gr_options, "`gr(..., by = ...)`")
  }
  if (any(nzchar(re_terms$cov, keepNA = TRUE), na.rm = TRUE)) {
    gr_options <- c(gr_options, "`gr(..., cov = ...)`")
  }
  if (any(re_terms$dist == "student")) {
    gr_options <- c(gr_options, "`gr(..., dist = \"student\")`")
  }
  if (length(gr_options) > 0L) {
    stop(
      "The function can't use random effects with ",
      paste(gr_options, collapse = " and "),
      ". If your analysis allows it, fit the model again without ",
      if (length(gr_options) == 1L) "this option" else "these options",
      if (identical(gr_options, "`gr(..., by = ...)`")) {
        paste0(
          ", or back-transform the random effects yourself, separately for ",
          "each group of `by`, with the formulas in ", back_transformation_url
        )
      },
      ".",
      call. = FALSE
    )
  }

  # `id` identifies one fitted covariance block, and `group` its grouping factor.
  # Several independent blocks can share a group.
  if (anyDuplicated(unique(re_terms[c("id", "gn")])$id)) {
    stop(
      "The function can't use random effects that are linked by the same `|ID|` ",
      "label. If they should be correlated, write them as one random effect, ",
      "such as `(1 + time | coupleID)`. If not, such as shared random effects ",
      "and those with the member contrast, remove the label.",
      call. = FALSE
    )
  }
  re_blocks <- unname(split(re_terms, re_terms$id))

  # 2. Read the group of each fitted row and each block. The model frame of brms
  # also has interaction groups such as `coupleID:diaryday`. `cn` is the order
  # of a block's coefficients.
  fitted_covariances <- brms::VarCorr(model, summary = FALSE)
  group_ids <- list()
  blocks <- vector("list", length(re_blocks))
  for (i in seq_along(re_blocks)) {
    block <- re_blocks[[i]][order(re_blocks[[i]]$cn), ]
    group <- block$group[[1L]]
    group_values <- model_frame[[group]]
    if (!is.null(group_values) && !anyNA(group_values)) {
      group_ids[[group]] <- match(group_values, unique(group_values))
    }

    # model.matrix() gives the values, and names that users recognize from their
    # formula. Special brms terms, such as mo(), can't be read this way.
    values <- stats::model.matrix(block$form[[1L]], data = model_frame)
    coefficients <- colnames(values)
    if (length(coefficients) != nrow(block)) {
      stop(
        "The function can't read the random effect `",
        deparse1(block$form[[1L]]), "`. It can't use special `brms` terms, such ",
        "as `mo()`. If your analysis allows it, fit the model again with an ",
        "ordinary predictor.",
        call. = FALSE
      )
    }

    # The stored names find the draws of the block.
    group_covariance_draws <- fitted_covariances[[group]]
    covariance_names <- colnames(group_covariance_draws$sd)
    coefficient_index <- match(block$coef, covariance_names)
    if (anyNA(coefficient_index) || anyDuplicated(covariance_names)) {
      stop(
        "Internal error: `brms` covariance draws could not be aligned with ",
        "their coefficients. Please report an issue with a reproducible model ",
        "and the installed versions of `dyadMLM` and `brms`.",
        call. = FALSE
      )
    }

    sd_draws <- group_covariance_draws$sd[, coefficient_index, drop = FALSE]
    if (is.null(group_covariance_draws$cov)) {
      # When VarCorr() supplies only SD draws, reconstruct this block's
      # diagonal covariance draws.
      covariance_array <- array(
        0,
        dim = c(nrow(sd_draws), length(coefficients), length(coefficients))
      )
      for (j in seq_along(coefficients)) {
        covariance_array[, j, j] <- sd_draws[, j]^2
      }
    } else {
      covariance_array <- group_covariance_draws$cov[
        , coefficient_index, coefficient_index,
        drop = FALSE
      ]
    }
    dimnames(covariance_array) <- list(NULL, coefficients, coefficients)

    formula_rhs <- trimws(sub("^~", "", deparse1(block$form[[1L]])))
    bar <- if (isTRUE(block$cor[[1L]])) "|" else "||"
    blocks[[i]] <- list(
      group = group,
      coefficients = coefficients,
      values = values,
      term = paste0("(", formula_rhs, " ", bar, " ", group, ")"),
      covariance = covariance_array,
      structure = if (isTRUE(block$cor[[1L]])) "us" else "diag"
    )
  }

  # 3. A Gaussian model has a residual SD outside all random-effect blocks. It is
  # unknown here when `sigma` has predictors, or when the model has a residual
  # correlation or measurement errors, from se() or mi(error). For example,
  # `sigma` is the SD of the daily change with ar().
  residual_sd <- fitted_covariances$residual__$sd
  family <- stats::family(model)
  has_residual <- family$family %in% c("gaussian", "student") &&
    family$link == "identity"
  model_terms <- brms::brmsterms(model$formula)
  has_measurement_error <- !is.null(model_terms$adforms$se) ||
    length(model_terms$adforms$mi[[2L]]) > 1L
  residual_obstacles <- character()
  if (has_residual && family$family == "student") {
    residual_obstacles <- c(residual_obstacles, "a Student-t family")
  }
  if (has_residual && !is.null(model_terms$dpars$mu$ac)) {
    residual_obstacles <- c(
      residual_obstacles, "correlated residuals, such as `ar()` or `unstr()`"
    )
  }
  if (has_residual && has_measurement_error) {
    residual_obstacles <- c(
      residual_obstacles, "known measurement errors, from `se()` or `mi()`"
    )
  }
  has_single_sd <- !is.null(residual_sd) && ncol(residual_sd) == 1L
  if (has_residual && !has_single_sd && !has_measurement_error) {
    residual_obstacles <- c(residual_obstacles, "a formula or value for `sigma`")
  }
  has_known_residual <- has_residual && length(residual_obstacles) == 0L
  # Predictors of `sigma` change the residual variance of each row in proportion
  # to it, like `dispformula` in glmmTMB. One draw is enough, and the mean of
  # several draws would not have the structure of the model.
  residual_changes <- NULL
  sigma_formula <- model_terms$dpars$sigma$fe
  if (has_residual && family$family == "gaussian" &&
      !is.null(sigma_formula) && is.null(model_terms$dpars$mu$ac)) {
    sigma_draw <- brms::posterior_epred(model, dpar = "sigma", draw_ids = 1L)
    residual_changes <- sigma_draw[1L, ]^2 *
      stats::model.matrix(sigma_formula, data = model_frame)
  }

  # 4. A binomial row can also count several trials.
  # Sequential and adjacent-category models carry more information per answer.
  has_single_answers <- family$family %in% c("bernoulli", "cumulative") ||
    (family$family == "binomial" && all(brms::standata(model)$trials <= 1))
  return(list(
    backend = "brms",
    blocks = blocks,
    group_ids = group_ids,
    residual_variance = if (has_known_residual) residual_sd[, 1L]^2,
    residual_obstacles = residual_obstacles,
    residual_changes = residual_changes,
    has_single_answers = has_single_answers
  ))
}
