# Public interface ------------------------------------------------------------

#' Recover member-level covariance from exchangeable random-effect blocks
#'
#' Models for exchangeable dyads split random effects into a shared part and a
#' member-difference part, which are hard to interpret. This function turns them
#' back into the variances of the two members and the covariance between them.
#' The result is on the fitted random effects' linear-predictor scale.
#' In non-Gaussian models, it therefore describes a Gaussian latent covariance,
#' not response-scale residual covariance. For the model specification,
#' derivation, and interpretation, see the
#' [exchangeable APIM vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#exchangeable-residual-structure).
#'
#' @param model A fitted `glmmTMB` or single-response `brmsfit` model. For
#'   `glmmTMB`, only conditional-model random effects are processed.
#' @param dyad Column that identifies the dyads, such as `coupleID`.
#' @param member_contrast Names of your own member contrasts, as a character
#'   vector. A member contrast is `1` for one member and `-1` for the other, and
#'   `0` for dyads of other compositions. In diary data, a member must keep the
#'   same value on all days. The function cannot check this. The contrasts that
#'   [prepare_dyad_data()] adds are found without this argument.
#' @param posterior For `brms` models, return posterior `"mean"` matrices
#'   (default), `"median"` matrices, or full posterior `"draws"`. Ignored for
#'   `glmmTMB` models.
#' @param data The data used to fit the model. Needed when the model formula does
#'   not use the `dyad` column or a member contrast, for example because you left
#'   out all difference blocks.
#'
#' @details
#' If the model uses the member contrasts from [prepare_dyad_data()], the model and
#' the dyad column are usually enough:
#'
#' ```r
#' result <- dyadMLM::recover_exchangeable_covariance(model, dyad = coupleID)
#' print(result)
#' ```
#'
#' A block or slope with a member contrast is a difference block, any other block
#' of the dyad is a shared block. The function adds up all blocks of the same
#' level that have a term in common. The level is the couple, for example, or the
#' couple on one day. You can therefore also split a block, for example to leave
#' out the correlation between two slopes.
#'
#' Terms are compared by name, so write them the same way in every block. For
#' example, `x:day` and `I(x * day)` count as two terms.
#'
#' For your own contrast:
#'
#' ```r
#' # us(1 + time | coupleID) + us(0 + my_diff + my_diff:time | coupleID)
#' recover_exchangeable_covariance(
#'   model,
#'   dyad = coupleID,
#'   member_contrast = "my_diff"
#' )
#' ```
#'
#' To fit a distinguishable composition as exchangeable, for example to test
#' whether it is distinguishable with [compare_nested_models()], add up its role
#' indicators in the shared block and use its member contrast in the difference
#' block:
#'
#' ```r
#' us(0 + I(.is_female_x_male_female + .is_female_x_male_male) | coupleID) +
#'   us(0 + .member_contrast_female_x_male_arbitrary | coupleID)
#' ```
#'
#' To pool compositions, add up their indicators in the shared block and their
#' member contrasts in the difference block:
#'
#' ```r
#' us(0 + I(.is_female_x_female + .is_male_x_male) | coupleID) +
#'   us(0 + I(.member_contrast_female_x_female_arbitrary +
#'            .member_contrast_male_x_male_arbitrary) | coupleID)
#' ```
#'
#' @section What omitted blocks and terms mean:
#' You can leave out terms, or a whole shared or difference block. The result
#' then shows the model as it was fitted, and a warning names what is missing, in
#' case you left it out by accident. Without the other parts:
#'
#' - A shared block gives both members the same random effect. Their correlation
#'   is `1`.
#' - A difference block gives the members opposite random effects. Their
#'   correlation is `-1`.
#' - A block such as `(1 | personID)` or a residual variance gives the members
#'   unrelated effects. Their correlation is `0`.
#'
#' A block such as `(1 | personID)` or a residual variance can replace the
#' difference block, so there is no warning about a missing difference part then.
#'
#' See the example in the
#' [exchangeable APIM vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#fitted-constraints-and-omitted-blocks).
#'
#' @section Which blocks count:
#' - Blocks that group by dyad, or by a part of a dyad such as `coupleID:day`,
#'   count as shared and difference blocks. Each such level gets its own result.
#' - Blocks that never group the two members together, such as `(1 | personID)`,
#'   add to each member's own variance, but not to the covariance between them.
#'   If no block of the dyad has the same terms, they are left out, and a message
#'   names them.
#' - Blocks that group members of different dyads together, such as
#'   `(1 | school)` or `(1 | gender)`, are left out, and a message names them. The
#'   result is then the covariance beyond these blocks. This also happens with
#'   person IDs that are 1 and 2 in every dyad, and with persons who are in more
#'   than two dyads on average.
#' - All covariance structures of `glmmTMB` count, such as `us()`, `diag()`,
#'   `cs()`, `homcs()`, `ar1()` and `ou()`.
#' - Blocks over time, such as `ar1(0 + day | coupleID)`, get their own result,
#'   with one row per member and time point. The result for single occasions does
#'   not include them. For the whole covariance on one day, add the values that
#'   the blocks over time have for this day. If a composition has no data for a
#'   time point, its result has no rows for it.
#' - Only dyads with a member contrast are described. Blocks with separate effects
#'   for the two roles are left out, because `glmmTMB::VarCorr()` shows them on the
#'   member scale already. If the same terms also have a shared or difference
#'   block, all of these blocks are left out, with a warning. Supply `data` to
#'   see this for dyads whose member contrast is not in the model.
#'
#' The residual variance of a Gaussian model with an identity link is added at
#' the level where each member has one row, such as `coupleID:day` in diary data.
#' If there is no such level, more than one, or no intercept at that level, it is
#' left out, and a message names it. With a dispersion formula, a t model, or
#' `se()`, `mi(error)` or a residual correlation such as `ar()` in `brms`, it is not
#' added, and a result at that level gets a warning. A residual variance that
#' `dispformula = ~ 0` fixes is not added either.
#'
#' A product computed in the data, such as `x_diff <- my_diff * x`, cannot be
#' recognized as a difference slope of `x`. It counts as a shared slope, so the
#' partner covariance has the wrong sign. Write `my_diff:x` in the formula, not
#' `I(my_diff * x)`. The same goes for slopes with a composition indicator.
#'
#' @section Backend note:
#' In `brms`, cross-sectional and same-occasion partner dependence can be
#' represented directly with
#' `unstr(time = member_position, gr = residual_group)`. With Gaussian
#' outcomes, `sigma ~ 1` supplies the common residual scale. For families
#' such as Poisson and negative binomial, `unstr()` adds a latent residual
#' scale and correlation on the linear-predictor scale. Here, `member_position`
#' identifies the same two arbitrary positions within every group, and
#' `residual_group` identifies dyads in cross-sectional data or dyad-occasions in
#' longitudinal data. This direct specification applies when
#' one covariance structure is sufficient. Separate composition-specific
#' `unstr()` structures for mixed dyad types are not currently supported in a
#' standard single-response `brms` model. For Gaussian mixed-dyad residual
#' covariance, use `glmmTMB`. Shared/difference blocks remain relevant for
#' higher-level random effects and can represent latent link-scale covariance
#' in non-Gaussian models.
#'
#' @return An `exchangeable_covariance` object: a named list with one element
#'   per level, composition, and set of terms, named `pair_1`, `pair_2`, and so
#'   on. Each element contains:
#'
#'   - `composition`: the composition it describes, or `""` if there is only
#'     one. It is also `""` if the model doesn't identify it. In that case, supply
#'     the fitting data in `data`, or name one contrast per composition in
#'     `member_contrast`.
#'   - `shared_term`, `difference_term` and `member_term`: the blocks that were
#'     added up, as text. `member_term` also names the residual variance if it
#'     was added.
#'   - `varcov`: the member-level variance-covariance matrix. `member_1` and
#'     `member_2` are arbitrary positions, not roles.
#'   - `sdcor`: the same matrix as standard deviations (diagonal) and
#'     correlations.
#'   - `shared_only_terms` and `difference_only_terms`: the terms without a
#'     difference or without a shared part.
#'
#'   `varcov` and `sdcor` are matrices, except when `posterior = "draws"` for a
#'   `brms` model, where they are draw by coefficient by coefficient arrays.
#'   `brms` quantities are transformed draw by draw before summarizing.
#'   For `brms` summaries (`posterior = "mean"` or `"median"`), `varcov` and
#'   `sdcor` are summarized separately, element by element, and therefore need
#'   not agree. The median is also taken element by element, so the resulting
#'   matrix need not be a valid covariance matrix.
#'
#' @seealso The
#'   [exchangeable APIM vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#exchangeable-residual-structure)
#'   for the model specification, covariance derivation, and an example with
#'   omitted terms. Run `vignette("apim", package = "dyadMLM")` to open the
#'   installed version.
#'
#' @examples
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
#' @export
recover_exchangeable_covariance <- function(
  model,
  dyad,
  member_contrast = NULL,
  posterior = c("mean", "median", "draws"),
  data = NULL
) {
  posterior <- match.arg(posterior)
  if (missing(dyad)) {
    stop(
      "Supply the column that identifies the dyads, such as ",
      "`dyad = coupleID`.",
      call. = FALSE
    )
  }

  # 1. Get the random-effect blocks and the fitted rows.
  extracted <- extract_exchangeable_residual_blocks(model)
  if (identical(extracted$backend, "brms") &&
      "unstr" %in% all.names(model$formula$formula)) {
    message(
      "The model has an `unstr()` term. It estimates the residual ",
      "correlation directly, so this output does not include it. Read it ",
      "from `summary(model)` (`cortime`)."
    )
  }
  if (length(extracted$blocks) == 0L) {
    stop("The model has no random effects.", call. = FALSE)
  }
  model_frame <- stats::model.frame(model)
  dyad_ids <- resolve_fitted_row_argument(
    rlang::enquo(dyad), "dyad", model_frame, data
  )

  # 2. Find out which member and which composition each row belongs to.
  contrasts <- find_member_contrasts(member_contrast, model_frame, data)
  rows <- describe_fitted_rows(dyad_ids, contrasts, model_frame)

  # 3. Sort the grouping factors: dyad level, member level, or neither.
  groups <- sort_exchangeable_groups(extracted$group_ids, rows)
  validate_member_signs(extracted$group_ids, groups, rows, member_contrast)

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
      covariance = array(extracted$residual_variance, c(n_draws, 1L, 1L))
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
      "No random-effect block groups by `dyad`, or by a part of a dyad such ",
      "as a day. Check the column in `dyad`.",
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
      "No random-effect block describes exchangeable members. Role-specific ",
      "blocks are on the member scale already, see `VarCorr()`.",
      call. = FALSE
    )
  }
  names(covariances) <- paste0("pair_", seq_along(covariances))
  message_about_left_out_blocks(all_blocks[!is_kept], collected$left_out, rows)
  warn_about_one_sided_terms(covariances, model_frame)
  if (extracted$has_unknown_residual) {
    warn_about_unknown_residual(covariances, residual_levels)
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
    results[[i]] <- result[c(
      "composition", "shared_term", "difference_term", "member_term",
      "varcov", "sdcor", "shared_only_terms", "difference_only_terms"
    )]
  }

  # 8. Warn about singular fits.
  if (identical(extracted$backend, "glmmTMB")) {
    warn_about_singular_fit(model, results, model_frame)
  }
  class(results) <- c("exchangeable_covariance", "list")
  return(results)
}

# Describe the terms with no shared or no difference part, one line per kind.
describe_one_sided_terms <- function(result) {
  lines <- character()
  if (length(result$shared_only_terms) > 0L) {
    lines <- c(lines, paste0(
      "No difference part: ",
      paste0("`", result$shared_only_terms, "`", collapse = ", "),
      " (the same for both members)"
    ))
  }
  if (length(result$difference_only_terms) > 0L) {
    lines <- c(lines, paste0(
      "No shared part: ",
      paste0("`", result$difference_only_terms, "`", collapse = ", "),
      " (the two members cannot be positively correlated)"
    ))
  }
  return(lines)
}

# Terms or blocks can be left out on purpose or by accident, so name them. A slope
# without a difference part can also be a product with the contrast.
warn_about_one_sided_terms <- function(collected, model_frame) {
  for (i in seq_along(collected)) {
    lines <- describe_one_sided_terms(collected[[i]])
    if (length(lines) > 0L) {
      warning(
        "`", names(collected)[[i]], "`: ", paste(lines, collapse = ". "),
        ". If this is not on purpose, check the random effects of the model.",
        if (any(collected[[i]]$shared_only_terms %in% names(model_frame))) {
          paste0(
            " If you computed a slope as the product of a predictor and the ",
            "member contrast, write `contrast:predictor` in the formula ",
            "instead."
          )
        },
        call. = FALSE
      )
    }
  }
  return(invisible(collected))
}

# Warn about singular fits in a glmmTMB model. Every term of every pair is
# checked for two cases:
# 1. Its SD is practically zero: the SD times the typical size of the term's
#    predictor is below 1% of the outcome SD. This needs the outcome's scale,
#    so it covers Gaussian identity-link models only.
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
  outcome_sd <- NA_real_
  if (identical(family$family, "gaussian") &&
      identical(family$link, "identity")) {
    outcome_sd <- stats::sd(stats::model.response(frame))
  }

  notes <- character()
  for (i in seq_along(results)) {
    sdcor <- results[[i]]$sdcor
    member_1 <- seq_len(nrow(sdcor) / 2)
    terms <- sub("^member_1: ", "", rownames(sdcor)[member_1])
    for (k in seq_along(terms)) {
      term <- terms[[k]]
      label <- paste0("`", term, "` in `", names(results)[[i]], "`")

      # 1. Practically zero SD. Both members have the same SD. The predictor's
      # size is unknown for some terms, for example for interactions.
      predictor_size <- NA_real_
      if (identical(term, "(Intercept)")) {
        predictor_size <- 1
      } else if (term %in% names(frame) && is.numeric(frame[[term]])) {
        predictor_size <- sqrt(mean(frame[[term]]^2))
      }
      effect_size <- sdcor[k, k] * predictor_size
      if (isTRUE(effect_size > 0 && effect_size < 0.01 * outcome_sd)) {
        notes <- c(notes, paste0(
          label, ": the SD is practically zero (below 1% of the outcome SD). ",
          "Its correlations are not interpretable. Consider removing this ",
          "random effect."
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
          label, ": the partner correlation is practically ",
          if (partner_correlation > 0) {
            "+1, because the two members practically do not differ in it. "
          } else {
            "-1, because the two members practically share nothing in it. "
          },
          "Consider simpler random effects."
        ))
      }
    }
  }
  if (length(notes) > 0L) {
    warning(
      "Singular fit:\n\n- ", paste(notes, collapse = "\n- "),
      call. = FALSE
    )
  }
  return(invisible(NULL))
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
    "Recovered exchangeable member-level covariance"
  } else {
    paste0(
      "Recovered exchangeable member-level covariances (",
      length(x),
      " pairs)"
    )
  }
  cat(title, "\n", sep = "")

  for (i in seq_along(x)) {
    cat("\nPair `", names(x)[[i]], "`\n", sep = "")

    block_terms <- list(
      "Composition: " = x[[i]]$composition,
      "Shared:     " = x[[i]]$shared_term,
      "Difference: " = x[[i]]$difference_term,
      "Per member: " = x[[i]]$member_term
    )
    for (label in names(block_terms)) {
      if (any(nzchar(block_terms[[label]]))) {
        cat(label, paste(block_terms[[label]], collapse = " + "), "\n", sep = "")
      }
    }
    writeLines(describe_one_sided_terms(x[[i]]))

    for (component in components) {
      heading <- if (identical(component, "varcov")) {
        "Variance-covariance:"
      } else {
        "Standard deviations and correlations:"
      }
      cat("\n", heading, "\n", sep = "")

      value <- x[[i]][[component]]
      if (is.matrix(value)) {
        # Print each complete coefficient name once, on the left. Numbering the
        # rows and using the same numbers as column labels keeps wide symmetric
        # matrices readable.
        numbers <- seq_len(nrow(value))
        coefficient_names <- sub(
          "^member_([12]): ", "member\\1: ", rownames(value)
        )
        dimnames(value) <- list(paste(numbers, coefficient_names), numbers)
        formatted_value <- formatC(value, format = "f", digits = digits)
        print(noquote(formatted_value), ...)
      } else {
        # With posterior = "draws", brms results retain every posterior draw.
        # Avoid printing thousands of matrices.
        dimensions <- dim(value)
        cat(
          "<", dimensions[[1L]], " posterior draws x ",
          dimensions[[2L]], " coefficients x ", dimensions[[3L]],
          " coefficients>\n",
          "Extract with `x[[", i, "]]$", component,
          "` to inspect the draw array.\n",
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
#' @param i The pairs to keep, by position or name.
#'
#' @return An `exchangeable_covariance` object with the selected pairs.
#'
#' @keywords internal
#'
#' @export
`[.exchangeable_covariance` <- function(x, i) {
  selected_pairs <- unclass(x)[i]
  # An unknown name or a position past the end gives a pair named NA.
  if (anyNA(names(selected_pairs))) {
    stop(
      "The selection includes pairs that are not in the result. Its pairs ",
      "are ", paste0("`", names(x), "`", collapse = ", "), ".",
      call. = FALSE
    )
  }
  class(selected_pairs) <- class(x)
  return(selected_pairs)
}

# Backend dispatch ------------------------------------------------------------

# Bring the random-effect blocks of glmmTMB and brms models into the same form:
# - `backend`: "glmmTMB" or "brms"
# - `blocks`: one record per random-effect block, with its `group`,
#   `coefficients`, their `values` on the fitted rows, `term`, and `covariance`,
#   an array of draws by coefficients by coefficients
# - `group_ids`: the group of each fitted row, for each grouping factor
# - `residual_variance`: the draws of a single Gaussian residual variance, or NULL
# - `has_unknown_residual`: whether the model has another residual variance
extract_exchangeable_residual_blocks <- function(model) {
  if (inherits(model, "glmmTMB")) {
    return(glmmTMB_extract_exchangeable_residual_blocks(model))
  }
  if (inherits(model, "brmsfit")) {
    return(brms_extract_exchangeable_residual_blocks(model))
  }
  stop(
    "`model` must be a fitted `glmmTMB` or `brmsfit` model.",
    call. = FALSE
  )
}

# Reading and sorting random-effect blocks ------------------------------------

# Find the member contrasts: the generated columns, such as
# .member_contrast_arbitrary, and the columns named in `member_contrast`.
# Returns their values per fitted row. The columns can be in the model or, if
# the model doesn't use them, in `data`.
find_member_contrasts <- function(member_contrast, model_frame, data) {
  # 1. Find the names. A generated name can also be part of a sum, such as
  # I(.member_contrast_a_arbitrary + .member_contrast_b_arbitrary).
  pattern <- "\\.member_contrast_[[:alnum:]_.]*arbitrary"
  columns <- names(model_frame)
  in_model <- regmatches(columns, gregexpr(pattern, columns))
  in_data <- character()
  if (is.null(member_contrast)) {
    in_data <- grep(paste0("^", pattern, "$"), names(data), value = TRUE)
  }
  single_names <- unique(c(unlist(in_model), in_data, member_contrast))
  if (length(single_names) == 0L) {
    stop(
      "No member contrast was found, such as `.member_contrast_arbitrary`. ",
      "If the data come from `prepare_dyad_data()`, supply them in `data`. ",
      "Otherwise, name your contrast in `member_contrast`.",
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
        "The member contrast `", contrast_name, "` must be 1 for one member ",
        "and -1 for the other, and 0 for dyads of other compositions.",
        call. = FALSE
      )
    }
    contrasts[[contrast_name]] <- values
  }
  if (length(contrasts) == 0L) {
    stop(
      "The member contrasts are 0 in all fitted rows. Check that the data ",
      "include exchangeable dyads, or name your contrast in ",
      "`member_contrast`.",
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
        "The member contrasts must agree on which member is 1. `",
        contrast_name, "` has the opposite sign of another one in ",
        sum(disagrees), " fitted rows. Use the same sign for a member in all ",
        "contrasts.",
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
      "Some dyads belong to more than one composition. A member contrast must ",
      "be 0 for both members of a dyad or for none of them.",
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
        "`", groups$group[[i]], "` groups the two members together in some ",
        "dyads, but never in ", n_apart, " others. "
      )
      if (length(unique(in_member)) == length(unique(paste(dyads, signs)))) {
        stop(
          problem, "These dyads have different covariances. To give each ",
          "member a random effect, group by a person ID.",
          call. = FALSE
        )
      }
      warning(
        problem, "The results do not apply to these ", n_apart, " dyads, ",
        "unless the only reason is that their two members were never measured ",
        "at the same time.",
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

# A contrast that the user named can have the same sign for both members, such
# as sex in same-sex couples.
validate_member_signs <- function(group_ids, groups, rows, member_contrast) {
  if (is.null(member_contrast)) {
    return(invisible(rows))
  }
  hint <- paste0(
    " It must be 1 for one member and -1 for the other, and 0 for dyads that ",
    "are not exchangeable in the model."
  )

  # 1. Two rows in a group of at most two are the two members.
  for (group in unique(stats::na.omit(groups$level))) {
    ids <- group_ids[[group]]
    if (max(table(ids)) == 2L && !has_one_row_per_member(ids, rows)) {
      stop(
        "The member contrast has the same sign for both members in some ",
        "groups of `", group, "`, or the data have a member twice.", hint,
        call. = FALSE
      )
    }
  }

  # 2. Otherwise a dyad with one sign may also miss a partner.
  members <- unique(rows[rows$sign != 0, c("dyad", "sign")])
  n_signs <- table(as.character(members$dyad))
  if (!any(n_signs == 2L)) {
    stop(
      "The member contrast has only one sign in every dyad. Check the columns ",
      "in `dyad` and `member_contrast`.", hint,
      call. = FALSE
    )
  }
  if (any(n_signs == 1L)) {
    warning(
      "The member contrast has only one sign in ", sum(n_signs == 1L), " of ",
      length(n_signs), " dyads. This is fine if their partners are missing. ",
      "Otherwise, the results are wrong.",
      hint,
      call. = FALSE
    )
  }
  return(invisible(rows))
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
        "Cannot read the coefficient `", coefficients$label[[k]], "` in `",
        coefficients$block_term[[k]], "`. Write slopes with a member contrast ",
        "or a composition indicator as `a:b`, not `I(a * b)`. Add up contrasts ",
        "or indicators with `I(a + b)`, and use only one member contrast per ",
        "coefficient.",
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
      composition_text <- if (nzchar(composition)) paste0(" for ", composition)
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
          "The blocks of `", level, "`", composition_text, " combine effects ",
          "per role with effects of exchangeable members. These blocks are ",
          "left out.",
          call. = FALSE
        )
      }
      if (any(selected$is_left_out)) {
        left_out <- c(left_out, paste0(
          "`", unique(selected$block_term[selected$is_left_out]), "`",
          composition_text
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

      # 5. Add up the blocks of each result.
      for (result_id in unique(selected$result_id)) {
        in_result <- selected[selected$result_id == result_id, ]
        result <- add_up_exchangeable_blocks(blocks, in_result)
        result$composition <- composition
        result$level <- level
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
        "` tells the two members apart in the same way in every dyad, like a ",
        "member contrast or a role indicator. If it is your contrast, name it ",
        "in `member_contrast`. Role indicators describe distinguishable dyads, ",
        "whose covariance `VarCorr()` shows directly.",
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
          "` are the same predictor, one of them multiplied by the member ",
          "contrast. Write the product as `contrast:predictor` in the ",
          "formula, and name your own contrast in `member_contrast`.",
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
      "The random-effect blocks code the same terms differently: ",
      paste0("`", unique(coefficients$term), "`", collapse = ", "),
      ". Write the terms the same way in every block. For a factor, use a ",
      "numeric 0/1 column, or `0 + factor` in every block. If a shared or ",
      "difference block is missing, add it. If these are indicators of your ",
      "own compositions, name one contrast per composition in ",
      "`member_contrast`.",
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
  for (i in unique(coefficients$block)) {
    block <- blocks[[i]]
    in_block <- coefficients[coefficients$block == i, ]
    difference <- in_block$position[in_block$is_difference]
    shared <- in_block$position[!in_block$is_difference]
    if (any(block$covariance[, shared, difference] != 0)) {
      stop(
        "`", block$term, "` estimates a covariance between shared and ",
        "difference effects, so the two members are not exchangeable. Put ",
        "the difference effects in their own block that starts with `0 +`.",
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
      }
    }
  }

  # 3. Member 2 has the same variances and covariances.
  member_1 <- seq_along(terms)
  member_2 <- length(terms) + member_1
  varcov[, member_2, member_2] <- varcov[, member_1, member_1]
  varcov[, member_2, member_1] <- varcov[, member_1, member_2]

  return(list(
    shared_term = unique(coefficients$block_term[is_shared]),
    difference_term = unique(coefficients$block_term[is_difference]),
    member_term = unique(coefficients$block_term[is_member_level]),
    varcov = varcov,
    shared_only_terms = setdiff(terms, coefficients$term[!is_shared]),
    difference_only_terms = setdiff(terms, coefficients$term[is_shared])
  ))
}

# Name the blocks that no result includes, and count the dyads without a
# contrast.
message_about_left_out_blocks <- function(other_blocks, left_out, rows) {
  for (block in other_blocks) {
    left_out <- c(left_out, paste0("`", block$term, "`"))
  }
  if (length(left_out) > 0L) {
    message(
      "Left out: ", paste(left_out, collapse = ", "), ".",
      if ("`residual variance`" %in% left_out) {
        paste0(
          " The residual variance is only added at a level where each member ",
          "has one row and an intercept. For diary data, this needs a block ",
          "such as `(1 | coupleID:day)`. Otherwise, check that the IDs in ",
          "`dyad` are unique."
        )
      }
    )
  }
  n_dyads <- length(unique(rows$dyad[rows$sign == 0]))
  if (n_dyads > 0L) {
    message(
      "The result does not cover ", n_dyads, " dyads, because the model has ",
      "no member contrast for them. For dyads with separate effects for the ",
      "two roles, see `VarCorr()`. If they are exchangeable, supply the ",
      "fitting data in `data`, and name your own contrasts in ",
      "`member_contrast`."
    )
  }
  return(invisible(left_out))
}

# Warn about a residual variance that can't be read, because the results at its
# level miss it.
warn_about_unknown_residual <- function(collected, residual_levels) {
  for (i in seq_along(collected)) {
    if (collected[[i]]$level %in% residual_levels) {
      warning(
        "`", names(collected)[[i]], "` is at the residual level, but does not ",
        "include the model's residual variance, because it varies between ",
        "rows, has its own formula, is correlated, or is not Gaussian. The ",
        "member variances are too small, and the partner correlations can be ",
        "wrong too.",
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
      "The model has random-effect covariances that are not finite. Check ",
      "that it converged.",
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
      "Random effects in non-conditional `glmmTMB` components were ignored (",
      paste(ignored_components, collapse = ", "),
      "). `recover_exchangeable_covariance()` only processes conditional-model ",
      "random effects.",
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
        "Cannot read the full covariance matrix of `", term_labels[[i]], "`. ",
        "If the model was fitted with `glmmTMBControl(full_cor = FALSE)`, refit ",
        "it with `full_cor = TRUE`.",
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
      covariance = covariance_array
    )
  }

  # 4. A Gaussian model has a residual variance outside all random-effect blocks.
  # `dispformula = ~ 0` fixes it near zero. Other formulas than `~ 1` make it
  # vary between rows. The variance of a t model isn't read either.
  family <- stats::family(model)
  dispersion_formula <- deparse1(model$modelInfo$allForm$dispformula)
  has_residual <- family$family %in% c("gaussian", "t") &&
    family$link == "identity" && dispersion_formula != "~0"
  has_known_residual <- has_residual && family$family == "gaussian" &&
    dispersion_formula == "~1"
  return(list(
    backend = "glmmTMB",
    blocks = blocks,
    group_ids = group_ids,
    residual_variance = if (has_known_residual) stats::sigma(model)^2,
    has_unknown_residual = has_residual && !has_known_residual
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
      "Multivariate `brms` models are not supported. `model` must contain one ",
      "response.",
      call. = FALSE
    )
  }

  re_terms <- model$ranef
  # Only ordinary response-mean random effects have the covariance
  # interpretation needed here.
  unsupported_parameter_rows <- nzchar(re_terms$dpar) | nzchar(re_terms$nlpar)
  if (any(unsupported_parameter_rows)) {
    warning(
      "Random effects for distributional or nonlinear parameters were ",
      "ignored. `recover_exchangeable_covariance()` only processes ordinary ",
      "response-mean random effects.",
      call. = FALSE
    )
  }
  re_terms <- re_terms[!unsupported_parameter_rows, , drop = FALSE]
  if (nrow(re_terms) == 0L) {
    return(list(backend = "brms", blocks = list(), group_ids = list()))
  }
  model_frame <- stats::model.frame(model)
  # The SDs that brms reports for Student-t random effects are only scales.
  if (any(nzchar(c(re_terms$by, re_terms$cov), keepNA = TRUE), na.rm = TRUE) ||
      any(re_terms$dist == "student")) {
    stop(
      "Random-effect terms using `gr(..., by = ...)`, `gr(..., cov = ...)` or ",
      "`gr(..., dist = \"student\")` are not supported. Refit the exchangeable ",
      "blocks without them before using `recover_exchangeable_covariance()`.",
      call. = FALSE
    )
  }

  # `id` identifies one fitted covariance block, and `group` its grouping factor.
  # Several independent blocks can share a group.
  if (anyDuplicated(unique(re_terms[c("id", "gn")])$id)) {
    stop(
      "Linked `brms` random-effect blocks containing more than one ",
      "formula term are not supported. Fit the shared and difference terms ",
      "as separate random-effect blocks, using different `| ID |` labels or ",
      "no shared ID.",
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
        "Cannot read the random-effect term `", deparse1(block$form[[1L]]),
        "`. Special `brms` terms, such as `mo()`, are not supported.",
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
      covariance = covariance_array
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
  has_known_residual <- has_residual && family$family == "gaussian" &&
    !is.null(residual_sd) && ncol(residual_sd) == 1L &&
    is.null(model_terms$dpars$mu$ac) && !has_measurement_error
  return(list(
    backend = "brms",
    blocks = blocks,
    group_ids = group_ids,
    residual_variance = if (has_known_residual) residual_sd[, 1L]^2,
    has_unknown_residual = has_residual && !has_known_residual
  ))
}
