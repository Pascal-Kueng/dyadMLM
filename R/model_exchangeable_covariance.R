# Public interface ------------------------------------------------------------

#' Recover member-level residual covariance from exchangeable random-effect blocks
#'
#' Back-transforms covariance matrices from paired shared and member-difference
#' random-effect blocks to the covariance structure of two exchangeable
#' members. The result is on the fitted random effects' linear-predictor scale.
#' In non-Gaussian models, it therefore describes a Gaussian latent covariance,
#' not response-scale residual covariance. For the model specification,
#' derivation, and interpretation, see the
#' [exchangeable APIM vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#exchangeable-residual-structure).
#'
#' @param model A fitted `glmmTMB` or single-response `brmsfit` model. For
#'   `glmmTMB`, only conditional-model random effects are processed.
#' @param block_pairings `NULL` (default) for automatic block matching. Otherwise, supply
#'   one block-pair specification or a list of block-pair specifications. Each
#'   pair contains:
#'
#'   - `shared_block`: a single string naming the shared random-effect term
#'     copied from the fitted model formula or an equivalent selector (see
#'     Details), or `NULL` if the entire shared block was omitted when fitting;
#'   - `difference_block`: a single string naming the member-difference random-effect
#'     term or an equivalent selector, or `NULL` if the entire difference block
#'     was omitted;
#'   - `difference_indicator`: the exact name of the difference-indicator
#'     column used in `difference_block`, or the sum as R prints it, such as
#'     `I(c1 + c2)`, when the block adds up member contrasts. It is required
#'     when `difference_block` selects a block and optional when
#'     `difference_block = NULL`;
#'   - `shared_indicator`: needed when the shared block uses an indicator
#'     column instead of an intercept, as mixed-dyad models do for each
#'     composition. For `us(0 + .is_female_x_female | coupleID)`, it is
#'     `".is_female_x_female"`. This column is 1 on the rows of the
#'     composition and 0 elsewhere. If the shared block adds up indicator
#'     columns, give the sum with spaces around `+`, such as
#'     `"I(.is_female_x_male_female + .is_female_x_male_male)"`. The default
#'     `"1"` is for a shared block with an ordinary intercept, such as
#'     `us(1 | coupleID)`.
#' @param posterior For `brms` models, return posterior `"mean"` matrices
#'   (default), `"median"` matrices, or full posterior `"draws"`. Ignored for
#'   `glmmTMB` models.
#'
#' @details
#' Automatic matching recognizes the compact `.member_contrast_arbitrary` and
#' composition-qualified `.member_contrast_*_arbitrary` names. It first looks
#' for the corresponding `.is_*` shared block. The two blocks must use the
#' same grouping factor and have at least one term in common. If a term is in
#' only one of them, a warning names it. Most models fitted with
#' `dyadMLM`-generated columns therefore need only:
#'
#' ```r
#' result <- dyadMLM::recover_exchangeable_covariance(model)
#' print(result)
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
#' member contrasts in the difference block. The order of the terms in a sum
#' does not matter:
#'
#' ```r
#' us(0 + I(.is_female_x_female + .is_male_x_male) | coupleID) +
#'   us(0 + I(.member_contrast_female_x_female_arbitrary +
#'            .member_contrast_male_x_male_arbitrary) | coupleID)
#' ```
#'
#' Supply `block_pairings` when automatic matching is ambiguous or when a
#' model uses custom indicators or leaves out a whole block. You can also use
#' it to confirm that you left a term out of one block on purpose. You then get
#' a message instead of a warning.
#' To specify one pair with a custom difference indicator:
#'
#' ```r
#' result <- dyadMLM::recover_exchangeable_covariance(
#'   model,
#'   block_pairings = list(
#'     shared_block = "(1 + time | coupleID)",
#'     difference_block = "(0 + my_diff + I(my_diff * time) | coupleID)",
#'     difference_indicator = "my_diff"
#'   )
#' )
#' ```
#'
#' For multiple covariance levels, wrap the pairings in an outer list. For example,
#' in a Gaussian `glmmTMB` model fitted with `dispformula = ~ 0`, this call
#' recovers both a stable dyad-level covariance with an omitted difference
#' time slope and the same-occasion partner residual covariance:
#'
#' ```r
#' result <- dyadMLM::recover_exchangeable_covariance(
#'   model,
#'   block_pairings = list(
#'     dyad = list(
#'       shared_block = "(1 + diaryday | coupleID)",
#'       difference_block = "(0 + .member_contrast_arbitrary | coupleID)",
#'       difference_indicator =
#'         ".member_contrast_arbitrary"
#'     ),
#'     same_occasion = list(
#'       shared_block = "(1 | coupleID:diaryday)",
#'       difference_block = "(0 + .member_contrast_arbitrary | coupleID:diaryday)",
#'       difference_indicator =
#'         ".member_contrast_arbitrary"
#'     )
#'   )
#' )
#' ```
#'
#' At the dyad level, the fitted model includes a shared time slope but no
#' difference time slope. Thus, the two members' time random effects are
#' identical at this level, with correlation `+1` whenever the shared slope
#' variance is non-zero; at zero variance, the correlation is undefined.
#' Covariances involving the diary-day slope are therefore supplied entirely by
#' the shared block.
#'
#' The random-effect terms may be copied exactly from the model formula.
#' Equivalent backend syntax is also recognized, such as
#' `(1 + time | group)` and `us(1 + time | group)`, or
#' `(0 + x || group)` and `diag(0 + x | group)`. A custom difference-indicator
#' name is supplied literally. Difference slopes may be written in either
#' interaction order or as a simple product inside `I()`. For a sum, write
#' slopes as `I(c1 + c2):time`.
#'
#' When a difference block is supplied and the fitted model frame retains the
#' indicator columns, `difference_indicator` must assign `-1` and `+1` to the
#' two arbitrary member positions consistently within each dyad. For
#' composition-specific blocks, it must be zero where `shared_indicator` is
#' zero.
#'
#' @section What omitted blocks and terms mean:
#' `recover_exchangeable_covariance()` only describes constraints that were already imposed
#' when the model was fitted. It does not remove a block, set a variance to zero,
#' or otherwise constrain the supplied model. Describe only the structure that
#' was actually fitted.
#'
#' If a term occurs in only one selected block, the function represents the
#' missing coordinate as a structural zero:
#'
#' - A term present only in the shared block has no difference component, so
#'   the two members have identical random effects for that term.
#' - A term present only in the difference block has no shared component, so
#'   the two members have equal-magnitude, opposite-sign random effects for
#'   that term.
#'
#' Setting `difference_block = NULL` or `shared_block = NULL` applies the corresponding rule
#' to the entire omitted block. This is valid only when that block is truly
#' absent from the fitted model. Do not use `NULL` merely to ignore an existing
#' block; the resulting back-transformation would be incorrect.
#'
#' See the constrained-block example in the
#' [exchangeable APIM vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#fitted-constraints-and-omitted-blocks).
#'
#' @section Backend note:
#' For `glmmTMB`, random effects in non-conditional components are ignored with
#' a warning. See the vignette's
#' [extension to exchangeable random slopes](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#exchangeable-random-slope-back-transformation)
#' section for the manual calculation.
#'
#' Fit Gaussian `glmmTMB` models with `dispformula = ~ 0`. Otherwise part of
#' each member's variance stays in the residual variance, which the recovered
#' covariance does not include.
#'
#' In `brms`, cross-sectional and same-occasion partner dependence can be
#' represented directly with
#' `unstr(time = member_position, gr = residual_group)`. With Gaussian
#' outcomes, `sigma ~ 1` supplies the common residual scale. For families
#' such as Poisson and negative binomial, `unstr()` adds a latent residual
#' scale and correlation on the linear-predictor scale.
#' Here,
#' `member_position` identifies the same two arbitrary positions within every
#' group, and `residual_group` identifies dyads in cross-sectional data or
#' dyad-occasions in longitudinal data. This direct specification applies when
#' one covariance structure is sufficient. Separate composition-specific
#' `unstr()` structures for mixed dyad types are not currently supported in a
#' standard single-response `brms` model. For Gaussian mixed-dyad residual
#' covariance, use `glmmTMB`. Shared/difference blocks remain relevant for
#' higher-level random effects and can represent latent link-scale covariance
#' in non-Gaussian models.
#'
#' @return An `exchangeable_covariance` object: a named list with one element per
#'   matched block pairing. Each element contains `shared_term` and
#'   `difference_term` (each a fitted term string or `NULL`), plus the member-level
#'   variance-covariance matrix in `varcov` and its standard-deviation/correlation
#'   representation in `sdcor`, with standard deviations on the diagonal and
#'   correlations off the diagonal. `shared_only_terms` and
#'   `difference_only_terms` name the terms fitted in only one of the two
#'   blocks. They are empty when the blocks have the same terms or one block
#'   is `NULL`. Covariance dimension labels `member_1` and
#'   `member_2` denote arbitrary exchangeable positions, not substantive roles
#'   or encodings. Caller-supplied outer names are preserved; unnamed pairings
#'   receive stable names `pair_1`, `pair_2`, and so on in resolved order.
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
#'   for the model specification, covariance derivation, and constrained-block
#'   example. Run `vignette("apim", package = "dyadMLM")` to open the installed
#'   version.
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
#'   recover_exchangeable_covariance(model)
#' }
#'
#' @export
recover_exchangeable_covariance <- function(
  model,
  block_pairings = NULL,
  posterior = c("mean", "median", "draws")
) {
  posterior <- match.arg(posterior)

  # 1. Normalize backend-specific random-effect blocks and covariance estimates.
  extracted <- extract_exchangeable_residual_blocks(model)

  # A brms `unstr()` term is not a random-effect block, so no pair holds it.
  if (identical(extracted$backend, "brms") &&
      "unstr" %in% all.names(model$formula$formula)) {
    message(
      "The model has an `unstr()` term. It estimates the residual ",
      "correlation directly, so this output does not include it. Read it ",
      "from `summary(model)` (`cortime`)."
    )
  }

  # 2. Recover the fitted rows so indicator coding can be checked.
  model_frame <- tryCatch(
    stats::model.frame(model),
    error = function(e) NULL
  )
  if (!is.data.frame(model_frame)) {
    stop(
      "The fitted model frame could not be recovered from `model`, so the ",
      "exchangeable coding cannot be validated. This is unexpected for a ",
      "supported model. Please report an issue on GitHub with a reproducible ",
      "model and your installed package versions.",
      call. = FALSE
    )
  }
  # Matching writes a sum in sorted order, so name the columns the same way.
  # Two columns that then have the same name and that a random-effect block
  # uses must hold the same values.
  sorted_names <- character(length(model_frame))
  for (i in seq_along(model_frame)) {
    sorted_names[[i]] <- sort_indicator_sum(names(model_frame)[[i]])
  }
  block_parts <- character()
  for (block in extracted$blocks) {
    block_parts <- c(block_parts, split_exchangeable_terms(block$coefficients))
  }
  repeated_names <- unique(sorted_names[duplicated(sorted_names)])
  for (name in intersect(repeated_names, block_parts)) {
    same_name <- which(sorted_names == name)
    for (i in same_name[-1L]) {
      # Compare the values only, with a tolerance for rounding.
      is_same_column <- isTRUE(all.equal(
        as.vector(model_frame[[same_name[[1L]]]]),
        as.vector(model_frame[[i]])
      ))
      if (!is_same_column) {
        stop(
          "The model-frame columns `", names(model_frame)[[same_name[[1L]]]],
          "` and `", names(model_frame)[[i]], "` hold different values, but ",
          "matching reads them as the same sum. Rename one of them and refit ",
          "the model.",
          call. = FALSE
        )
      }
    }
  }
  names(model_frame) <- sorted_names
  validate_block_names_without_colons(model_frame, extracted$blocks)

  # 3. Match each shared block to its member-difference block.
  if (is.null(block_pairings)) {
    matched_pairs <- match_exchangeable_residual_blocks(
      extracted$blocks,
      model_frame,
      group_ids = extracted$group_ids
    )
  } else {
    matched_pairs <- match_supplied_exchangeable_residual_blocks(
      extracted$blocks,
      block_pairings,
      model_frame,
      group_ids = extracted$group_ids
    )
  }

  # 4. Flag structures that may act as residual covariance because their
  # grouping units contain no more than two fitted observations.
  warn_about_exchangeable_residual_level(
    extracted,
    matched_pairs
  )

  # 5. Back-transform every matched block pair independently. Internally,
  # both backends use estimate/draw x coefficient x coefficient arrays.
  results <- vector("list", length(matched_pairs))
  has_undefined_correlations <- FALSE # needed for warning

  for (i in seq_along(matched_pairs)) {
    pair <- matched_pairs[[i]]
    aligned <- align_exchangeable_pair_covariances(
      extracted$blocks,
      pair
    )
    varcov <- backtransform_exchangeable_covariances(
      aligned,
      pair$underlying_terms
    )
    sdcor <- covariance_array_to_sdcor(varcov)

    # if ANY loop finds one, this turns TRUE and stays TRUE
    has_undefined_correlations <- has_undefined_correlations || anyNA(sdcor)

    # glmmTMB contributes one point estimate. brms transformations are always
    # draw-wise, then summarized unless the caller requests the draws.
    if (identical(extracted$backend, "glmmTMB")) {
      varcov <- varcov[1L, , , drop = TRUE]
      sdcor <- sdcor[1L, , , drop = TRUE]
    } else if (!identical(posterior, "draws")) {
      point_summary <- if (identical(posterior, "median")) {
        stats::median
      } else {
        mean
      }
      varcov <- apply(varcov, c(2L, 3L), point_summary, na.rm = TRUE)
      sdcor <- apply(sdcor, c(2L, 3L), point_summary, na.rm = TRUE)
      sdcor[is.nan(sdcor)] <- NA_real_
    }
    shared_term <- if (is.na(pair$shared_block_index)) {
      NULL
    } else {
      extracted$blocks[[pair$shared_block_index]]$term
    }
    difference_term <- if (is.na(pair$difference_block_index)) {
      NULL
    } else {
      extracted$blocks[[pair$difference_block_index]]$term
    }
    results[[i]] <- list(
      shared_term = shared_term,
      difference_term = difference_term,
      varcov = varcov,
      sdcor = sdcor,
      shared_only_terms = pair$shared_only_terms,
      difference_only_terms = pair$difference_only_terms
    )
  }

  result_names <- names(matched_pairs)
  if (is.null(result_names)) {
    result_names <- rep("", length(matched_pairs))
  }
  unnamed <- is.na(result_names) | !nzchar(result_names)
  result_names[unnamed] <- paste0("pair_", which(unnamed))
  if (anyDuplicated(result_names)) {
    duplicated_names <- unique(result_names[duplicated(result_names)])
    stop(
      "`block_pairings` must have unique final names. Duplicated name(s): ",
      paste(duplicated_names, collapse = ", "), ".",
      call. = FALSE
    )
  }
  names(results) <- result_names
  if (has_undefined_correlations) {
    warning(
      "Some correlations in `sdcor` are `NA` because the corresponding ",
      "random-effect standard deviation is zero.",
      call. = FALSE
    )
  }
  if (identical(extracted$backend, "glmmTMB")) {
    warn_about_singular_fit(model, results, matched_pairs, model_frame)
  }
  class(results) <- c("exchangeable_covariance", "list")
  return(results)
}

# Warn about singular fits in a glmmTMB model. Every term of every pair is
# checked for two cases:
# 1. Its SD is practically zero: the SD times the typical size of the term's
#    predictor is below 1% of the outcome SD. This needs the outcome's scale,
#    so it covers Gaussian identity-link models only.
# 2. Its partner correlation is +1 or -1, because the variance in one of the
#    pair's two blocks is practically zero.
# Both cases follow lme4::isSingular(), which also flags variances near zero
# and correlations near +1 or -1. The cutoffs (1% and 0.999) are somewhat
# arbitrary. They are looser than lme4's tolerance of 1e-4, because glmmTMB
# estimates log-SDs and stops at small values instead of zero. There is no
# consensus on a tolerance yet, so adapt the cutoffs once there is one.
warn_about_singular_fit <- function(
  model,
  results,
  pairs,
  frame = stats::model.frame(model)
) {
  family <- stats::family(model)
  outcome_sd <- NA_real_
  if (identical(family$family, "gaussian") &&
      identical(family$link, "identity")) {
    outcome_sd <- stats::sd(stats::model.response(frame))
  }

  notes <- character()
  for (i in seq_along(pairs)) {
    pair <- pairs[[i]]
    sdcor <- results[[i]]$sdcor
    terms <- pair$underlying_terms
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
      # An SD of exactly zero gives `NA` correlations and its own warning.
      if (isTRUE(effect_size > 0 && effect_size < 0.01 * outcome_sd)) {
        notes <- c(notes, paste0(
          label, ": the SD is practically zero (below 1% of the outcome SD). ",
          "Its correlations are not interpretable. Consider removing this ",
          "random effect."
        ))
        next
      }

      # 2. Partner correlation of +1 or -1. A term fitted in only one block is
      # there by design.
      in_both_blocks <- !is.na(pair$shared_term_indices[[k]]) &&
        !is.na(pair$difference_term_indices[[k]])
      partner_correlation <- sdcor[k, length(terms) + k]
      if (in_both_blocks && isTRUE(abs(partner_correlation) > 0.999)) {
        notes <- c(notes, paste0(
          label, ": the partner correlation is ",
          if (partner_correlation > 0) "+1" else "-1",
          ", because the variance in the ",
          if (partner_correlation > 0) "difference" else "shared",
          " block is practically zero. Consider removing the term from that ",
          "block."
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
#' @param representation Which representation to print: `"both"` (default), `"varcov"`,
#'   or `"sdcor"`.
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
  dots <- match.call(expand.dots = FALSE)$...
  if ("what" %in% names(dots)) {
    stop(
      "`what` has been renamed to `representation`; use ",
      "`representation = \"varcov\"`, `\"sdcor\"`, or `\"both\"`.",
      call. = FALSE
    )
  }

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
      " block pairs)"
    )
  }
  cat(title, "\n", sep = "")

  for (i in seq_along(x)) {
    cat("\nPair `", names(x)[[i]], "`\n", sep = "")

    shared_term <- x[[i]]$shared_term
    difference_term <- x[[i]]$difference_term
    cat("Shared:     ", if (is.null(shared_term)) "<omitted>" else shared_term, "\n", sep = "")
    cat("Difference: ", if (is.null(difference_term)) "<omitted>" else difference_term, "\n", sep = "")
    shared_only_terms <- x[[i]]$shared_only_terms
    difference_only_terms <- x[[i]]$difference_only_terms
    if (length(shared_only_terms) > 0L) {
      cat(
        "Only in the shared block: ",
        paste0("`", shared_only_terms, "`", collapse = ", "),
        " (the same for both members)\n",
        sep = ""
      )
    }
    if (length(difference_only_terms) > 0L) {
      cat(
        "Only in the difference block: ",
        paste0("`", difference_only_terms, "`", collapse = ", "),
        " (opposite for the two members)\n",
        sep = ""
      )
    }

    # Print each complete coefficient name once, on the left. Numbering the
    # rows and using the same numbers as column labels keeps wide symmetric
    # matrices readable. The stored matrix and its dimension names are unchanged.
    first_component <- x[[i]][[components[[1L]]]]
    numbered_row_labels <- NULL
    column_numbers <- NULL
    if (is.matrix(first_component)) {
      coefficient_numbers <- seq_len(nrow(first_component))
      coefficient_names <- sub(
        "^member_1: ", "member1: ", rownames(first_component)
      )
      coefficient_names <- sub(
        "^member_2: ", "member2: ", coefficient_names
      )
      numbered_row_labels <- paste(coefficient_numbers, coefficient_names)
      column_numbers <- as.character(coefficient_numbers)
    }

    for (component in components) {
      heading <- if (identical(component, "varcov")) {
        "Variance-covariance:"
      } else {
        "Standard deviations and correlations:"
      }
      cat("\n", heading, "\n", sep = "")

      value <- x[[i]][[component]]
      if (is.matrix(value)) {
        dimnames(value) <- list(numbered_row_labels, column_numbers)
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

#' Extract exchangeable random-effect blocks from a fitted model
#'
#' Normalizes the random-effect coefficients and fitted covariance parameters
#' needed by [recover_exchangeable_covariance()] while keeping backend-specific work in two
#' small adapters.
#'
#' @param model A fitted model. Supported classes are `glmmTMB` and `brmsfit`.
#'
#' @return A list containing the model `backend`, one normalized record per
#'   random-effect block, and one grouping-factor ID per fitted row.
#'   Every block record contains `group`, `coefficients`, `correlated`, `term`,
#'   and an estimate/draw-by-coefficients covariance array.
#'
#' @keywords internal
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

# Parsing and validation helpers ---------------------------------------------

# Format the extracted blocks so selection errors show users what is available.
format_exchangeable_block_inventory <- function(blocks) {
  labels <- character(length(blocks))
  for (i in seq_along(blocks)) {
    labels[[i]] <- paste0("  [", i, "] `", blocks[[i]]$term, "`")
  }
  return(paste0(
    "\nAvailable extracted random-effect blocks:\n",
    paste(labels, collapse = "\n")
  ))
}

# Matching splits coefficient names at colons to find interactions, so a colon
# in a variable name, such as factor(day %in% 1:5), or in a factor level, such
# as 08:30, would split one name into several parts. Stop when a block uses
# such a variable or level.
validate_block_names_without_colons <- function(model_frame, blocks) {
  for (block in blocks) {
    # 1. Find the columns that the block's terms use, such as day_f or
    # factor(day), from the part before the bar. Read the term as R code, so
    # that a bar inside a call, such as sub("a|b", "", x), is not taken for the
    # block's bar.
    bar_call <- str2lang(block$term)
    while (is.call(bar_call) && length(bar_call) > 1L && !is_bar_call(bar_call)) {
      bar_call <- bar_call[[2L]]
    }
    if (!is_bar_call(bar_call)) {
      stop("Can't read the random-effect term `", block$term, "`.", call. = FALSE)
    }
    # In a brms term such as (1 | p | g), the terms are left of the first bar.
    lhs <- bar_call[[2L]]
    while (is_bar_call(lhs)) {
      lhs <- lhs[[2L]]
    }
    lhs_terms <- stats::terms(stats::as.formula(call("~", lhs)))
    # Use the rows of the factor table, which leave out removed terms such as
    # `- x`. A name that needs backticks has them there.
    term_factors <- attr(lhs_terms, "factors")
    columns <- character()
    if (length(term_factors) > 0L) {
      columns <- rownames(term_factors)[rowSums(term_factors) > 0L]
      columns <- sub("^`(.*)`$", "\\1", columns)
    }

    # 2. Stop for a variable with a single colon in its name. A double colon,
    # as in splines::ns(x, 2), is fine.
    for (column in columns) {
      if (grepl("(?<!:):(?!:)", column, perl = TRUE)) {
        stop(
          "Variables in random-effect blocks must not contain a colon. `",
          column, "` has one. Create it as a column in the data, and refit ",
          "the model.",
          call. = FALSE
        )
      }
    }

    # 3. Stop for a factor or text column with a colon in a level.
    for (column in columns) {
      values <- model_frame[[column]]
      if (is.factor(values)) {
        column_levels <- levels(values)
      } else if (is.character(values)) {
        column_levels <- unique(values)
      } else {
        next
      }
      has_colon <- grepl(":", column_levels, fixed = TRUE)
      levels_with_colon <- column_levels[has_colon]
      if (length(levels_with_colon) > 0L) {
        stop(
          "Factor levels in random-effect blocks must not contain a colon. `",
          column, "` has the level `", levels_with_colon[[1L]], "`. ",
          "Replace the colons in its levels, for example with `_`, and refit ",
          "the model.",
          call. = FALSE
        )
      }
    }
  }
  return(invisible(model_frame))
}

# Whether a parsed expression is a random-effect bar, `|` or `||`.
is_bar_call <- function(expression) {
  if (!is.call(expression)) {
    return(FALSE)
  }
  operator <- expression[[1L]]
  return(identical(operator, as.name("|")) || identical(operator, as.name("||")))
}

# Parse a coefficient name without evaluating it. A factor written in the
# formula gives names such as factor(day)0, with the level after the term,
# which R cannot parse. Backticks make such a part one name. NULL when the name
# still cannot be parsed.
parse_coefficient_name <- function(coefficient) {
  # 1. Most names, such as support:time or I(a + b), parse as they are.
  parsed_expression <- tryCatch(
    str2lang(coefficient),
    error = function(e) return(NULL)
  )
  if (!is.null(parsed_expression)) {
    return(parsed_expression)
  }

  # 2. Split the name at each single colon and put backticks around each part
  # that does not parse, so .member_contrast_arbitrary:factor(day)0 keeps its
  # two parts. A double colon, as in splines::ns(x, 2)1, does not split. Colons
  # in variable names and factor levels are stopped by
  # validate_block_names_without_colons().
  parts <- strsplit(coefficient, "(?<!:):(?!:)", perl = TRUE)[[1L]]
  for (i in seq_along(parts)) {
    parsed_part <- tryCatch(
      str2lang(parts[[i]]),
      error = function(e) return(NULL)
    )
    if (is.null(parsed_part)) {
      parts[[i]] <- paste0("`", parts[[i]], "`")
    }
  }
  return(tryCatch(
    str2lang(paste(parts, collapse = ":")),
    error = function(e) return(NULL)
  ))
}

# Parse a coefficient without evaluating it. In addition to all variable names,
# recognize the exact form `I(a * b)` because it represents one literal product.
parse_exchangeable_coefficient <- function(coefficient) {
  # 1. Parse the coefficient name. A name that cannot be parsed is not
  # interpreted for matching.
  parsed_expression <- parse_coefficient_name(coefficient)
  if (is.null(parsed_expression)) {
    return(list(variables = character(), literal_product = NULL))
  }

  # 2. Recognize only I(symbol * symbol), for example I(idiff * time).
  literal_product <- NULL
  is_I_call <- is.call(parsed_expression) &&
    length(parsed_expression) == 2L &&
    identical(parsed_expression[[1L]], as.name("I"))

  if (is_I_call) {
    product_call <- parsed_expression[[2L]]
    is_two_symbol_product <- is.call(product_call) &&
      length(product_call) == 3L &&
      identical(product_call[[1L]], as.name("*")) &&
      is.symbol(product_call[[2L]]) &&
      is.symbol(product_call[[3L]])

    if (is_two_symbol_product) {
      literal_product <- c(
        as.character(product_call[[2L]]),
        as.character(product_call[[3L]])
      )
    }
  }

  # 3. Retain every referenced variable for general indicator detection, plus
  # the optional literal product for the special I(a * b) matching rule.
  return(list(
    variables = all.vars(parsed_expression),
    literal_product = literal_product
  ))
}

# Check whether an indicator occurs anywhere in a random-effect block.
has_block_indicator <- function(block, indicator) {
  sum_columns <- sort(split_indicator_sum(indicator), method = "radix")
  is_sum <- length(sum_columns) > 1L
  for (coefficient in block$coefficients) {
    parsed_coefficient <- parse_coefficient_name(coefficient)
    if (indicator %in% all.vars(parsed_coefficient)) {
      return(TRUE)
    }
    # A sum such as I(a + b) is not a variable, so look for it in the parts of
    # the coefficient, in any order.
    if (is_sum && has_indicator_sum(parsed_coefficient, sum_columns)) {
      return(TRUE)
    }
  }
  return(FALSE)
}

# The columns of a symbol or a sum in parsed code, ignoring I() and grouping
# brackets: c("a", "b", "c") for (a + b) + c. NULL for anything else.
find_parsed_sum_columns <- function(x) {
  if (is.symbol(x)) {
    return(as.character(x))
  }
  if (rlang::is_call(x, c("I", "("), n = 1L, ns = "")) {
    return(find_parsed_sum_columns(x[[2L]]))
  }
  if (rlang::is_call(x, "+", n = 2L, ns = "")) {
    left <- find_parsed_sum_columns(x[[2L]])
    right <- find_parsed_sum_columns(x[[3L]])
    if (!is.null(left) && !is.null(right)) {
      return(c(left, right))
    }
  }
  return(NULL)
}

# TRUE when an expression has a sum of exactly these sorted columns in it.
# A larger sum such as a + b + c does not contain a + b, and a - b is no sum.
has_indicator_sum <- function(x, columns) {
  parsed_columns <- find_parsed_sum_columns(x)
  if (length(parsed_columns) > 1L) {
    return(identical(sort(parsed_columns, method = "radix"), columns))
  }
  if (!is.call(x)) {
    return(FALSE)
  }
  # Go through the arguments by position, because one can be empty, as in
  # m[, 1].
  for (i in seq_along(x)[-1L]) {
    if (is.call(x[[i]]) && has_indicator_sum(x[[i]], columns)) {
      return(TRUE)
    }
  }
  return(FALSE)
}

# Split only formula interactions. Backticked symbols are returned as their
# exact column names, while expressions such as `log(time)` remain intact.
split_exchangeable_interaction <- function(coefficient) {
  parsed_expression <- parse_coefficient_name(coefficient)
  if (is.null(parsed_expression)) {
    return(NULL)
  }

  flatten_interaction_parts <- function(x) {
    if (
      is.call(x) &&
        length(x) == 3L &&
        identical(x[[1L]], as.name(":"))
    ) {
      return(c(
        flatten_interaction_parts(x[[2L]]),
        flatten_interaction_parts(x[[3L]])
      ))
    }
    if (is.symbol(x)) {
      return(as.character(x))
    }
    return(sort_indicator_sum(deparse1(x)))
  }

  return(flatten_interaction_parts(parsed_expression))
}

# Find the shared indicators to try for a difference indicator, in order.
# prepare_dyad_data() makes a composition indicator, such as .is_female_x_male,
# only for an exchangeable composition. A distinguishable composition has only
# its two role indicators, so its shared block adds them up.
find_shared_indicators_to_try <- function(
  difference_indicator,
  contrast_prefix,
  indicator_pattern
) {
  # 1. Each composition enters a shared sum by its composition indicator or by
  # its role indicators. Start with an empty sum and add one composition at a
  # time, both ways.
  sums <- list(character())
  for (contrast in split_indicator_sum(difference_indicator)) {
    # .member_contrast_female_x_male_arbitrary belongs to female_x_male.
    composition <- sub(contrast_prefix, "", contrast, fixed = TRUE)
    composition <- sub("_arbitrary$", "", composition)
    composition_indicator <- sub(
      "{comp-role}",
      composition,
      indicator_pattern,
      fixed = TRUE
    )

    # A composition of two different roles, such as female_x_male, may use
    # its two role indicators.
    roles <- strsplit(composition, dyad_composition_sep, fixed = TRUE)[[1L]]
    role_indicators <- composition_indicator
    if (length(roles) == 2L && roles[[1L]] != roles[[2L]]) {
      role_indicators <- paste0(
        composition_indicator,
        dyad_composition_role_sep,
        roles
      )
    }
    # Composition indicators come first. They were the only shared indicators
    # before sums were supported, so models that use them keep their pairing.
    extended_sums <- list()
    for (indicators in list(composition_indicator, role_indicators)) {
      for (columns in sums) {
        extended_sums[[length(extended_sums) + 1L]] <- c(columns, indicators)
      }
    }
    sums <- unique(extended_sums)
  }

  # 2. Write each sum as matching compares it, with sorted columns.
  shared_indicators <- character()
  for (columns in sums) {
    shared_indicators <- c(
      shared_indicators,
      format_indicator_sum(sort(columns, method = "radix"))
    )
  }
  return(shared_indicators)
}

# Split every coefficient into its parts: the pieces of an interaction, such as
# I(c1 + c2) and time in I(c1 + c2):time, and the two factors of I(a * b). A
# sum stays one part, so matching can find a pooled indicator by its name.
split_exchangeable_terms <- function(coefficients) {
  parts <- character()
  for (coefficient in coefficients) {
    parts <- c(
      parts,
      split_exchangeable_interaction(coefficient),
      parse_exchangeable_coefficient(coefficient)$literal_product
    )
  }
  return(parts)
}

# One column stays as it is. Several become a sum as R prints it, I(a + b).
format_indicator_sum <- function(columns) {
  if (length(columns) == 1L) {
    return(columns)
  }
  return(paste0("I(", paste(columns, collapse = " + "), ")"))
}

# The columns of a sum as R prints it: c("a", "b") for I(a + b). A part
# without I() is one column. Any other I() term, such as I(a - b), gives NULL.
split_indicator_sum <- function(part) {
  if (!startsWith(part, "I(")) {
    return(part)
  }
  columns <- parse_exchangeable_coefficient(part)$variables
  if (!identical(part, format_indicator_sum(columns))) {
    return(NULL)
  }
  return(columns)
}

# Write a sum with its columns in sorted order, so that I(b + a) and I(a + b)
# are the same term. Any other part is returned as it is.
sort_indicator_sum <- function(part) {
  columns <- split_indicator_sum(part)
  if (length(columns) < 2L) {
    return(part)
  }
  # The radix method sorts the same way in every locale.
  return(format_indicator_sum(sort(columns, method = "radix")))
}

# TRUE for one generated member contrast, or for a sum of them as R prints it,
# such as I(c1 + c2). Other expressions, such as I(c1 - c2), give FALSE.
is_member_contrast_indicator <- function(part) {
  columns <- split_indicator_sum(part)
  return(
    length(columns) > 0L &&
      all(is_generated_exchangeable_difference_indicator(columns))
  )
}

# Remove the shared/difference indicator so both blocks use common term names.
exchangeable_underlying_terms <- function(coefficients, indicator = "1") {
  # Keep one normalized term per coefficient, preserving the covariance-matrix
  # row and column order. `NULL` means the coefficients could not all be mapped
  # under the requested indicator convention.
  terms <- character(length(coefficients))

  # 1. Interpret each coefficient as an ordinary shared term, a literal
  # I(indicator * term) product, or a formula interaction.
  for (i in seq_along(coefficients)) {
    coefficient <- coefficients[[i]]

    # `indicator = "1"` denotes an ordinary shared block, whose intercept is
    # `(Intercept)`. For example, c("(Intercept)", "time:support") is parsed
    # into character() and c("time", "support") before normalization below.
    if (identical(indicator, "1")) {
      term_parts <- if (identical(coefficient, "(Intercept)")) {
        character()
      } else {
        split_exchangeable_interaction(coefficient)
      }
    } else {
      parsed_coefficient <- parse_exchangeable_coefficient(coefficient)
      literal_product <- parsed_coefficient$literal_product

      if (!is.null(literal_product) &&
          sum(literal_product == indicator) == 1L) {
        # I(idiff * time) becomes c("idiff", "time").
        term_parts <- literal_product
      } else {
        # support:idiff:time becomes c("support", "idiff", "time"). A sum
        # such as I(a + b) stays one part, so it can be the indicator. Any
        # other indicator must be a variable, so `(Intercept)` can't be one.
        # Uses of the indicator inside any other expression are not
        # interpreted.
        term_parts <- split_exchangeable_interaction(coefficient)
        is_sum_or_variable <- length(split_indicator_sum(indicator)) > 1L ||
          indicator %in% parsed_coefficient$variables
        if (
          is.null(term_parts) ||
            !is_sum_or_variable ||
            sum(term_parts == indicator) != 1L
        ) {
          return(NULL)
        }
      }
      term_parts <- term_parts[term_parts != indicator]
    }

    if (is.null(term_parts)) {
      return(NULL)
    }

    # 2. Removing the indicator alone leaves the intercept. Sorting makes
    # idiff:time:support and support:idiff:time equivalent.
    terms[[i]] <- if (length(term_parts) == 0L) {
      "(Intercept)"
    } else {
      paste(sort(term_parts), collapse = ":")
    }
  }

  # 3. Reject coefficients that collapse to the same underlying term, such as
  # idiff:time and I(idiff * time) both becoming "time".
  if (anyDuplicated(terms)) {
    duplicated_terms <- unique(terms[duplicated(terms)])
    collisions <- character(length(duplicated_terms))
    for (i in seq_along(duplicated_terms)) {
      term <- duplicated_terms[[i]]
      coefficient_labels <- paste0("`", coefficients[terms == term], "`")
      separator <- if (length(coefficient_labels) == 2L) " and " else ", "
      collisions[[i]] <- paste0(
        paste(coefficient_labels, collapse = separator),
        if (length(coefficient_labels) == 2L) " both" else " all",
        " represent the underlying term `", term, "`."
      )
    }
    stop(
      paste(collisions, collapse = " "),
      " Keep only one representation of each term in this random-effect block.",
      call. = FALSE
    )
  }
  return(terms)
}

is_generated_exchangeable_difference_indicator <- function(column_names) {
  column_specs <- generated_column_spec_lookup()
  # Derive both supported forms from the shared specification so automatic
  # matching stays aligned with generated-column naming.
  short_member_contrast_name <- column_specs$short_column_pattern[
    column_specs$model_family == "composition" &
      column_specs$column_role == "member_contrast"
  ]
  qualified_member_contrast_pattern <- column_specs$column_pattern[
    column_specs$model_family == "composition" &
      column_specs$column_role == "member_contrast"
  ]
  qualified_member_contrast_prefix <- sub(
    "{comp}_arbitrary",
    "",
    qualified_member_contrast_pattern,
    fixed = TRUE
  )

  # The compact name is exact; a qualified name must contain a composition.
  column_names %in% short_member_contrast_name |
    (
      startsWith(column_names, qualified_member_contrast_prefix) &
        endsWith(column_names, "_arbitrary") &
        nchar(column_names) >
          nchar(paste0(qualified_member_contrast_prefix, "_arbitrary"))
    )
}

# Find the member contrast, or the sum of contrasts, that marks a difference
# block. NA when the block uses no generated member contrast.
find_exchangeable_difference_indicator <- function(block) {
  # 1. Find the generated member contrasts that the block uses anywhere.
  variables <- character()
  for (coefficient in block$coefficients) {
    variables <- c(
      variables,
      parse_exchangeable_coefficient(coefficient)$variables
    )
  }
  contrasts <- unique(
    variables[is_generated_exchangeable_difference_indicator(variables)]
  )
  if (length(contrasts) == 0L) {
    return(NA_character_)
  }

  # 2. Find the one term part that is a contrast or a sum of contrasts.
  indicators <- character()
  for (part in unique(split_exchangeable_terms(block$coefficients))) {
    if (is_member_contrast_indicator(part)) {
      indicators <- c(indicators, part)
    }
  }
  if (length(indicators) != 1L) {
    indicator <- format_indicator_sum(contrasts)
    if (length(contrasts) == 1L) {
      stop(
        "Automatic matching can't read the member contrast in difference ",
        "block `", block$term, "`. Use `0 + ", indicator, "` for the intercept ",
        "and `", indicator, ":term` for slopes.",
        call. = FALSE
      )
    }
    stop(
      "Automatic matching can't find one contrast or one sum of contrasts in ",
      "difference block `", block$term, "`. Use one difference block per ",
      "contrast. To pool compositions, use `0 + ", indicator, "` for the ",
      "intercept and `", indicator, ":term` for slopes.",
      call. = FALSE
    )
  }
  return(indicators)
}

# Validate -1/+1 difference coding on rows designated by `shared_indicator`.
validate_exchangeable_coding <- function(
  model_frame,
  idiff,
  shared_indicator,
  pair_label = NULL,
  group_ids = NULL,
  group_name = NULL
) {
  pair_context <- if (is.null(pair_label)) "" else paste0(pair_label, ": ")

  # 1. Matching helpers can be tested without fitted data. There is then no
  # coding to validate.
  if (is.null(model_frame)) {
    return(invisible(NULL))
  }

  # 2. Obtain the difference values. The fitted frame may not retain the source
  # column, so warn when validation is impossible. Wholly omitted difference
  # blocks never call this validator. recover_exchangeable_covariance() has
  # sorted the sums in the frame's names, as matching writes them.
  if (!idiff %in% names(model_frame)) {
    warning(
      pair_context, "`", idiff,
      "` was not retained in the fitted model frame, so its coding could not ",
      "be verified. Before interpreting the result, verify that the fitted ",
      "model used unnormalised -1/+1 coding on the supported rows and zero ",
      "elsewhere.",
      call. = FALSE
    )
    return(invisible(NULL))
  }

  difference_values <- model_frame[[idiff]]
  all_rows_supported <- identical(shared_indicator, "1")

  # 3. Obtain the support values. `shared_indicator = "1"` supports every row;
  # a named indicator marks one composition in a mixed-dyad model.
  if (all_rows_supported) {
    support_values <- rep(1, nrow(model_frame))
  } else if (shared_indicator %in% names(model_frame)) {
    support_values <- model_frame[[shared_indicator]]
  } else {
    # Infer support from idiff if the fitted frame omitted the named indicator,
    # but warn because the two columns can no longer be checked independently.
    warning(
      pair_context, "`", shared_indicator,
      "` was not retained in the fitted model frame, so its support could not ",
      "be checked. Verify that it was coded 1 exactly where `abs(", idiff,
      ") == 1` and 0 elsewhere.",
      call. = FALSE
    )
    support_values <- if (is.numeric(difference_values)) {
      abs(difference_values)
    } else {
      difference_values
    }
  }
  if (is.logical(support_values)) {
    support_values <- as.numeric(support_values)
  }

  # 4. Require complete numeric columns before checking their allowed values
  # and whether both components refer to exactly the same fitted rows.
  if (!is.numeric(difference_values) || !is.numeric(support_values) ||
      anyNA(difference_values) || anyNA(support_values)) {
    column_names <- paste0("`", idiff, "`")
    coding_requirement <- paste0(
      "Code `", idiff, "` as -1/+1 before fitting."
    )
    if (!all_rows_supported) {
      column_names <- paste0(column_names, " and `", shared_indicator, "`")
      coding_requirement <- paste0(
        "Code `", idiff, "` as -1/0/+1 and `", shared_indicator,
        "` as 0/1 before fitting."
      )
    }
    stop(
      pair_context, column_names,
      " must be complete numeric columns in the fitted data. ",
      coding_requirement,
      call. = FALSE
    )
  }

  # Valid mixed-composition coding looks like shared = c(1, 1, 0, 0) and
  # difference = c(-1, 1, 0, 0). The absolute difference must equal the shared
  # indicator so that the selected shared and difference blocks refer to the
  # same rows and therefore the same dyad composition.
  valid_difference_values <- all(difference_values %in% c(-1, 0, 1))
  valid_support_values <- all(support_values %in% c(0, 1))
  matching_support <- all(abs(difference_values) == support_values)
  valid_coding <- valid_difference_values &&
    valid_support_values &&
    matching_support
  if (!valid_coding) {
    if (all_rows_supported) {
      stop(
        pair_context, "`", idiff,
        "` must use -1/+1 coding on every fitted row because ",
        "`shared_indicator = \"1\"` means that every row is supported. ",
        "Correct the coding and refit the model.",
        call. = FALSE
      )
    }
    stop(
      pair_context, "`", idiff, "` and `", shared_indicator,
      "` have incompatible coding. `", shared_indicator,
      "` must be 0/1; `", idiff, "` must use -1/+1 coding where `",
      shared_indicator, "` is 1 and zero where it is 0. Correct the coding ",
      "and refit the model.",
      call. = FALSE
    )
  }

  # 5. Both arbitrary member positions must occur on supported rows; otherwise
  # the difference coordinate cannot represent both dyad members.
  supported_rows <- support_values == 1
  if (!any(difference_values[supported_rows] == -1) ||
      !any(difference_values[supported_rows] == 1)) {
    stop(
      pair_context, "`", idiff,
      "` must contain both -1 and +1 on its supported fitted ",
      "rows. Check the coding and whether fitted-row filtering removed one ",
      "member position, then refit the model.",
      call. = FALSE
    )
  }

  # 6. Both positions must also occur within the selected fitted groups, for
  # example within couples rather than within persons.
  if (is.null(group_name)) {
    return(invisible(NULL))
  }
  if (is.null(group_ids) ||
      length(group_ids) != nrow(model_frame) ||
      anyNA(group_ids)) {
    warning(
      pair_context, "Grouping IDs for `", group_name,
      "` were unavailable, so `", idiff,
      "` could not be checked within fitted groups. Verify that both -1 and ",
      "+1 occur in every supported group and that each member keeps the same ",
      "position across repeated rows.",
      call. = FALSE
    )
    return(invisible(NULL))
  }

  signs_by_group <- split(
    difference_values[supported_rows],
    group_ids[supported_rows],
    drop = TRUE
  )
  has_both_positions <- vapply(
    signs_by_group,
    function(values) all(c(-1, 1) %in% values),
    logical(1L)
  )
  if (!any(has_both_positions)) {
    stop(
      pair_context, "No supported fitted `", group_name,
      "` group contains both -1 and +1 for `", idiff,
      "`. Check the coding and ",
      "whether fitted-row filtering removed one member position, then refit ",
      "the model.",
      call. = FALSE
    )
  }

  # 7. Generated indicators, alone or added up, code both members of every
  # dyad and keep each member's position by construction, so a one-sided group
  # only means a missing partner. A custom indicator can also give both members
  # the same code, so check it further.
  if (is_member_contrast_indicator(idiff)) {
    return(invisible(NULL))
  }
  if (any(!has_both_positions)) {
    warning(
      pair_context, sum(!has_both_positions), " of ",
      length(has_both_positions), " supported fitted `", group_name,
      "` groups do not contain both -1 and +1 for `", idiff,
      "`. This can result from fitted-row filtering; verify the coding before ",
      "interpreting the result.",
      call. = FALSE
    )
  }

  # 8. Without a member identifier, stable positions of a custom indicator
  # across repeated rows cannot be verified here.
  if (any(lengths(signs_by_group)[has_both_positions] > 2L)) {
    warning(
      pair_context, "At least one supported fitted `", group_name,
      "` group contains repeated rows with both positions, but stable ",
      "member-position coding for custom `", idiff,
      "` could not be verified. Verify that each member keeps the same -1/+1 ",
      "assignment across occasions.",
      call. = FALSE
    )
  }
  return(invisible(NULL))
}

# Pair construction and automatic matching -----------------------------------

# Describe one shared/difference pair in a common underlying term space.
build_exchangeable_pair <- function(
  blocks,
  shared_block_index,
  difference_block_index,
  idiff,
  shared_indicator
) {
  has_shared_block <- !is.na(shared_block_index)
  has_difference_block <- !is.na(difference_block_index)

  # 1. At least one component must be fitted. If both are present, they must
  # describe random effects at the same grouping level.
  if (!has_shared_block && !has_difference_block) {
    stop("A pair cannot omit both its shared and difference blocks.",
      call. = FALSE
    )
  }
  if (
    has_shared_block &&
      has_difference_block &&
      !identical(
        blocks[[shared_block_index]]$group,
        blocks[[difference_block_index]]$group
      )
  ) {
    shared_group <- blocks[[shared_block_index]]$group
    difference_group <- blocks[[difference_block_index]]$group
    stop(
      "The selected shared block groups by `", shared_group,
      "`, but the selected difference block groups by `", difference_group,
      "`; both blocks must use the same grouping factor. Select a shared and ",
      "difference block from the same grouping level.",
      call. = FALSE
    )
  }

  # 2. Map the shared block to underlying term names, removing a named shared
  # indicator when present.
  shared_terms <- character()
  if (has_shared_block) {
    shared_block <- blocks[[shared_block_index]]
    if (!is.null(idiff) && has_block_indicator(shared_block, idiff)) {
      stop(
        "The selected shared block contains the difference indicator `", idiff,
        "`. Select the block that represents shared random effects instead.",
        call. = FALSE
      )
    }
    shared_terms <- exchangeable_underlying_terms(
      shared_block$coefficients,
      shared_indicator
    )
    if (is.null(shared_terms)) {
      stop(
        "`shared_indicator = \"", shared_indicator,
        "\"` must identify every coefficient in the selected shared block. ",
        "Use `", shared_indicator, "` alone for its intercept and `",
        shared_indicator, ":term` for its slopes.",
        call. = FALSE
      )
    }
  }

  # 3. Map the difference block in the same way, removing its indicator.
  difference_terms <- character()
  if (has_difference_block) {
    difference_block <- blocks[[difference_block_index]]
    if (
      !identical(shared_indicator, "1") &&
        has_block_indicator(difference_block, shared_indicator)
    ) {
      stop(
        "The selected difference block contains the shared indicator `",
        shared_indicator, "`. ",
        "Select the block that represents difference random effects instead.",
        call. = FALSE
      )
    }
    difference_terms <- exchangeable_underlying_terms(
      difference_block$coefficients,
      idiff
    )
    if (is.null(difference_terms)) {
      unmatched <- find_unmatched_coefficients(
        difference_block$coefficients,
        idiff
      )
      stop(
        "Can't match `", paste(unmatched, collapse = "`, `"),
        "` in difference block `", difference_block$term,
        "` with the difference indicator `", idiff, "`. Check ",
        "`difference_indicator`. For example, use `0 + indicator` for the ",
        "intercept and `indicator:term` for slopes.",
        call. = FALSE
      )
    }
  }

  # 4. Form the common coefficient space. `NA` indices mark rows and columns
  # that must later be supplied as structural zeros for one component.
  underlying_terms <- unique(c(shared_terms, difference_terms))

  # 5. Find the terms fitted in only one of two fitted blocks. They are
  # treated as left out of the other block. A whole block left out (`NULL`)
  # has no such terms.
  shared_only_terms <- character()
  difference_only_terms <- character()
  if (has_shared_block && has_difference_block) {
    shared_only_terms <- setdiff(shared_terms, difference_terms)
    difference_only_terms <- setdiff(difference_terms, shared_terms)
  }

  return(list(
    shared_block_index = shared_block_index,
    difference_block_index = difference_block_index,
    difference_indicator = idiff,
    shared_indicator = shared_indicator,
    underlying_terms = underlying_terms,
    shared_term_indices = match(underlying_terms, shared_terms),
    difference_term_indices = match(underlying_terms, difference_terms),
    shared_only_terms = shared_only_terms,
    difference_only_terms = difference_only_terms
  ))
}

# Describe the terms that are in only one of the two fitted blocks of a pair,
# or return NULL. The block terms come last, because R cuts long warnings and
# pooled blocks can be long. `advice` goes before them.
describe_one_sided_terms <- function(blocks, pair, advice = NULL) {
  shared_only <- pair$shared_only_terms
  difference_only <- pair$difference_only_terms
  if (length(shared_only) == 0L && length(difference_only) == 0L) {
    return(NULL)
  }

  text <- "The paired blocks have different terms."
  if (length(shared_only) > 0L) {
    text <- c(
      text,
      paste0(
        "Only in the shared block: ",
        paste0("`", shared_only, "`", collapse = ", "),
        ". Both members get the same random effect for these terms."
      )
    )
  }
  if (length(difference_only) > 0L) {
    text <- c(
      text,
      paste0(
        "Only in the difference block: ",
        paste0("`", difference_only, "`", collapse = ", "),
        ". The two members get opposite random effects for these terms."
      )
    )
  }
  text <- c(
    text,
    advice,
    paste0(
      "Shared block: `", blocks[[pair$shared_block_index]]$term,
      "`. Difference block: `", blocks[[pair$difference_block_index]]$term,
      "`."
    )
  )
  return(paste(text, collapse = " "))
}

# Find the shared blocks, among `shared_block_indices`, that use
# `shared_indicator`, have the same group as the difference block, and have at
# least one term in common with it.
find_exchangeable_shared_candidates <- function(
  blocks,
  difference_block_index,
  difference_terms,
  shared_indicator,
  shared_block_indices
) {
  shared_candidate_indices <- integer()
  difference_group <- blocks[[difference_block_index]]$group

  for (i in shared_block_indices) {
    if (!identical(blocks[[i]]$group, difference_group)) {
      next
    }

    shared_terms <- exchangeable_underlying_terms(
      blocks[[i]]$coefficients,
      shared_indicator
    )
    if (
      !is.null(shared_terms) &&
        any(shared_terms %in% difference_terms)
    ) {
      shared_candidate_indices <- c(shared_candidate_indices, i)
    }
  }
  return(shared_candidate_indices)
}

# Find the coefficients that don't fit `indicator`, to name them in an error.
# Each one is checked on its own.
find_unmatched_coefficients <- function(coefficients, indicator) {
  unmatched <- character()
  for (coefficient in coefficients) {
    if (is.null(exchangeable_underlying_terms(coefficient, indicator))) {
      unmatched <- c(unmatched, coefficient)
    }
  }
  return(unmatched)
}

# Find the model-frame columns that add up two compact composition indicators
# and are 1 on every fitted row, such as I(.is_female + .is_male) in data with
# one distinguishable composition.
find_compact_role_sums <- function(model_frame, indicator_prefix) {
  role_sums <- character()
  for (column in unique(names(model_frame))) {
    summed_columns <- split_indicator_sum(column)
    # `%in%` also rejects missing values.
    is_role_sum <- length(summed_columns) == 2L &&
      all(startsWith(summed_columns, indicator_prefix)) &&
      all(model_frame[[column]] %in% 1)
    if (is_role_sum) {
      role_sums <- c(role_sums, column)
    }
  }
  return(role_sums)
}

# Match every difference block (a block that uses a generated member contrast)
# to exactly one shared block with the same group and at least one term in
# common.
match_exchangeable_residual_blocks <- function(
  blocks,
  model_frame = NULL,
  group_ids = NULL
) {
  inventory <- format_exchangeable_block_inventory(blocks)

  # 1. Find the difference indicator of each block. NA marks other blocks.
  difference_indicators <- rep(NA_character_, length(blocks))
  for (i in seq_along(blocks)) {
    difference_indicators[[i]] <- find_exchangeable_difference_indicator(
      blocks[[i]]
    )
  }
  difference_block_indices <- which(!is.na(difference_indicators))
  shared_block_indices <- which(is.na(difference_indicators))
  if (length(difference_block_indices) == 0L) {
    stop(
      "No supported `.member_contrast_arbitrary` ",
      "or `.member_contrast_*_arbitrary` difference block was found.",
      " Supply `block_pairings` explicitly if the model uses custom ",
      "difference-indicator names.",
      inventory,
      call. = FALSE
    )
  }
  # An ordinary shared intercept is a safe fallback when all difference blocks
  # use the same indicator. Step 3 also allows it for a contrast that covers
  # every fitted row.
  can_use_intercept <- length(unique(
    difference_indicators[difference_block_indices]
  )) == 1L

  # 2. Look up the names of the generated columns. Derive both naming forms
  # from the same specifications used for display.
  column_specs <- generated_column_spec_lookup()
  short_member_contrast_name <- column_specs$short_column_pattern[
    column_specs$model_family == "composition" &
      column_specs$column_role == "member_contrast"
  ]
  short_composition_indicator_pattern <- column_specs$short_column_pattern[
    column_specs$model_family == "composition" &
      column_specs$column_role == "composition_indicator"
  ]
  short_composition_indicator_prefix <- sub(
    "{role}",
    "",
    short_composition_indicator_pattern,
    fixed = TRUE
  )
  qualified_member_contrast_pattern <- column_specs$column_pattern[
    column_specs$model_family == "composition" &
      column_specs$column_role == "member_contrast"
  ]
  qualified_member_contrast_prefix <- sub(
    "{comp}_arbitrary",
    "",
    qualified_member_contrast_pattern,
    fixed = TRUE
  )
  qualified_composition_indicator_pattern <- column_specs$column_pattern[
    column_specs$model_family == "composition" &
      column_specs$column_role == "composition_indicator"
  ]

  # 3. Match each difference block on its own, in the fitted order.
  matched_pairs <- list()
  used_shared_indices <- integer()
  for (difference_block_index in difference_block_indices) {
    idiff <- difference_indicators[[difference_block_index]]
    difference_block <- blocks[[difference_block_index]]
    difference_terms <- exchangeable_underlying_terms(
      difference_block$coefficients,
      idiff
    )
    if (is.null(difference_terms)) {
      unmatched <- find_unmatched_coefficients(
        difference_block$coefficients,
        idiff
      )
      stop(
        "Can't match `", paste(unmatched, collapse = "`, `"),
        "` in difference block `", difference_block$term,
        "` with the member contrast `", idiff, "`. Use `0 + ", idiff,
        "` for the intercept and `", idiff, ":term` for slopes.",
        call. = FALSE
      )
    }

    is_compact_contrast <- identical(idiff, short_member_contrast_name)
    if (is_compact_contrast) {
      # Data with one composition get compact names. Its shared block is an
      # ordinary intercept, tried below, or the compact composition indicator
      # of an exchangeable composition.
      shared_indicators <- sub(
        "{role}",
        "exchangeable",
        short_composition_indicator_pattern,
        fixed = TRUE
      )
    } else {
      shared_indicators <- find_shared_indicators_to_try(
        idiff,
        qualified_member_contrast_prefix,
        qualified_composition_indicator_pattern
      )
    }
    # A contrast that is -1 or +1 on every fitted row belongs to every dyad, so
    # an ordinary intercept can be its shared block. A contrast for some
    # compositions only is 0 on the other rows.
    contrast_values <- model_frame[[idiff]]
    contrast_covers_every_row <- is.numeric(contrast_values) &&
      all(contrast_values %in% c(-1, 1))
    can_use_intercept_for_block <- can_use_intercept ||
      contrast_covers_every_row
    # Try a block without an indicator right after the composition
    # indicators and before any role sums, as before sums were supported, so a
    # model that has both keeps its earlier pairing. When the contrast is 0 on
    # some rows, such a block can only pass the coding check if no other block
    # fits, so try it last. A contrast that is only in a product, such as
    # I(contrast * day), has no column, so its rows are unknown.
    contrast_misses_rows <- is.numeric(contrast_values) &&
      !contrast_covers_every_row
    if (can_use_intercept_for_block && !contrast_misses_rows) {
      shared_indicators <- append(shared_indicators, "1", after = 1L)
    } else if (can_use_intercept_for_block) {
      shared_indicators <- c(shared_indicators, "1")
    }

    # Try the shared indicators in order and keep the first one that has a
    # matching shared block. After the loop, `selected_shared_indicator` holds
    # that indicator.
    for (selected_shared_indicator in shared_indicators) {
      shared_candidate_indices <- find_exchangeable_shared_candidates(
        blocks,
        difference_block_index,
        difference_terms,
        selected_shared_indicator,
        shared_block_indices
      )
      if (length(shared_candidate_indices) > 0L) {
        break
      }
    }

    # Data with one composition may instead add up its two compact role
    # indicators, such as I(.is_female + .is_male). Such a sum is 1 on every
    # row, so it is the intercept in another form. Search all such sums
    # together, so that two matching blocks are ambiguous.
    if (
      length(shared_candidate_indices) == 0L &&
        is_compact_contrast &&
        can_use_intercept_for_block
    ) {
      role_sums <- find_compact_role_sums(
        model_frame,
        short_composition_indicator_prefix
      )
      # Name the sums in the error below if none match.
      shared_indicators <- c(shared_indicators, role_sums)
      for (role_sum in role_sums) {
        role_sum_indices <- find_exchangeable_shared_candidates(
          blocks,
          difference_block_index,
          difference_terms,
          role_sum,
          shared_block_indices
        )
        if (length(role_sum_indices) > 0L) {
          selected_shared_indicator <- role_sum
          shared_candidate_indices <- c(
            shared_candidate_indices,
            role_sum_indices
          )
        }
      }
    }

    # Exactly one shared block must fit. Ambiguous structures require explicit
    # `block_pairings`.
    if (length(shared_candidate_indices) == 0L) {
      # Name the indicators tried. "1" is a block without an indicator.
      tried <- paste0("`", shared_indicators[shared_indicators != "1"], "`")
      tried_text <- paste(tried, collapse = " or ")
      if ("1" %in% shared_indicators) {
        tried_text <- paste0(tried_text, ", or with no indicator")
      }
      # The advice comes before the list, which can be long for pooled
      # compositions.
      stop(
        "No shared block matches difference block `", difference_block$term,
        "`. To pair blocks that use other indicators or have no term in ",
        "common, or if no shared block was fitted, use `block_pairings`. The ",
        "blocks must have the same group. Automatic matching looks for a ",
        "block with the group `", difference_block$group, "` and at least one ",
        "term in common, marked by ", tried_text, ".",
        inventory,
        call. = FALSE
      )
    }
    if (length(shared_candidate_indices) > 1L) {
      # A block with an indicator also needs `shared_indicator`, whose default
      # is a block without one.
      indicator_text <- ""
      if (!identical(selected_shared_indicator, "1")) {
        indicator_text <- paste0(
          ", and set `shared_indicator` to ",
          "the indicator it uses"
        )
      }
      stop(
        "Shared blocks ",
        paste0("[", sort(shared_candidate_indices), "]", collapse = ", "),
        " match difference block `", difference_block$term, "`. To choose ",
        "one, copy its term into `block_pairings`", indicator_text, ". If two ",
        "blocks have the same term, refit without the duplicate.",
        inventory,
        call. = FALSE
      )
    }

    pair <- build_exchangeable_pair(
      blocks,
      shared_candidate_indices[[1L]],
      difference_block_index,
      idiff,
      selected_shared_indicator
    )
    group <- difference_block$group
    validate_exchangeable_coding(
      model_frame,
      idiff,
      selected_shared_indicator,
      group_ids = group_ids[[group]],
      group_name = if (is.null(group_ids)) NULL else group
    )
    one_sided_terms <- describe_one_sided_terms(
      blocks,
      pair,
      advice = paste(
        "If you left these terms out on purpose, confirm this in",
        "`block_pairings` and list every pair you want returned.",
        "Otherwise, check the model formula."
      )
    )
    if (!is.null(one_sided_terms)) {
      warning(one_sided_terms, call. = FALSE)
    }
    matched_pairs[[length(matched_pairs) + 1L]] <- pair
    used_shared_indices <- c(used_shared_indices, pair$shared_block_index)
  }

  # 4. Ensure no shared block was assigned to more than one difference block.
  if (anyDuplicated(used_shared_indices)) {
    stop(
      "A shared block matched more than one difference block. Supply `block_pairings` ",
      "explicitly so that each shared block is assigned only once.",
      call. = FALSE
    )
  }
  return(matched_pairs)
}

# User-supplied pair matching -------------------------------------------------

# Convert equivalent backend/formula spellings to one lookup key. For example,
# `(1 + time | group)` and `us(time + 1 | group)` receive the same key.
canonicalize_exchangeable_block_term <- function(term) {
  if (
    !is.character(term) ||
      length(term) != 1L ||
      is.na(term) ||
      !nzchar(trimws(term))
  ) {
    return(NA_character_)
  }

  # 1. Unwrap backend-specific covariance syntax, or start with a plain bar
  # term. The covariance structure is inferred below when no wrapper is present.
  term <- trimws(term)
  covariance_structure <- NULL
  bar_term <- term

  wrapper_match <- regexec(
    "^([[:alnum:]_.]+)[[:space:]]*\\((.*)\\)[[:space:]]*$",
    term,
    perl = TRUE
  )
  wrapper_parts <- regmatches(term, wrapper_match)[[1L]]
  if (length(wrapper_parts) == 3L &&
      grepl("|", wrapper_parts[[3L]], fixed = TRUE)) {
    covariance_structure <- wrapper_parts[[2L]]
    bar_term <- wrapper_parts[[3L]]
  } else if (startsWith(bar_term, "(") && endsWith(bar_term, ")")) {
    bar_term <- substr(bar_term, 2L, nchar(bar_term) - 1L)
  }

  # 2. Normalize `||` to one bar for parsing and infer `diag` versus `us` when
  # the user supplied no explicit covariance-structure wrapper.
  uncorrelated <- grepl("||", bar_term, fixed = TRUE)
  bar_term <- gsub("||", "|", bar_term, fixed = TRUE)
  bar_parts <- strsplit(bar_term, "|", fixed = TRUE)[[1L]]
  if (length(bar_parts) != 2L) {
    return(NA_character_)
  }
  if (is.null(covariance_structure)) {
    covariance_structure <- if (uncorrelated) "diag" else "us"
  }

  # 3. Parse the coefficient and grouping sides as R expressions.
  coefficient_terms <- tryCatch(
    stats::terms(stats::as.formula(paste("~", trimws(bar_parts[[1L]])))),
    error = function(e) NULL
  )
  group_expression <- tryCatch(
    str2lang(trimws(bar_parts[[2L]])),
    error = function(e) NULL
  )
  if (is.null(coefficient_terms) || is.null(group_expression)) {
    return(NA_character_)
  }

  # 4. Canonicalize interaction order and literal products, then rebuild a
  # compact key whose coefficient order no longer matters.
  coefficient_labels <- attr(coefficient_terms, "term.labels")
  for (i in seq_along(coefficient_labels)) {
    coefficient_parts <- strsplit(
      coefficient_labels[[i]],
      ":",
      fixed = TRUE
    )[[1L]]
    for (j in seq_along(coefficient_parts)) {
      parsed_coefficient <- parse_exchangeable_coefficient(
        coefficient_parts[[j]]
      )
      if (!is.null(parsed_coefficient$literal_product)) {
        coefficient_parts[[j]] <- paste0(
          "I(",
          paste(sort(parsed_coefficient$literal_product), collapse = " * "),
          ")"
        )
        next
      }

      part_expression <- tryCatch(
        str2lang(coefficient_parts[[j]]),
        error = function(e) NULL
      )
      coefficient_parts[[j]] <- if (is.null(part_expression)) {
        trimws(coefficient_parts[[j]])
      } else {
        sort_indicator_sum(deparse1(part_expression))
      }
    }
    coefficient_labels[[i]] <- paste(
      sort(coefficient_parts),
      collapse = ":"
    )
  }

  canonical_lhs <- c(
    if (attr(coefficient_terms, "intercept") == 1L) "1" else "0",
    sort(coefficient_labels)
  )
  return(paste0(
    covariance_structure, "(", paste(canonical_lhs, collapse = "+"),
    "|", deparse1(group_expression), ")"
  ))
}

# Normalize the convenient single-pair form and the general list-of-pairs form
# to one validated internal representation.
normalize_supplied_exchangeable_pairs <- function(block_pairings) {
  required_names <- c("shared_block", "difference_block")
  allowed_names <- c(
    required_names,
    "difference_indicator",
    "shared_indicator"
  )
  is_nonempty_string <- function(x) {
    is.character(x) && length(x) == 1L && !is.na(x) && nzchar(x)
  }
  pair_field_reference <- function(pair_label, field) {
    paste0(substr(pair_label, 1L, nchar(pair_label) - 1L), "$", field, "`")
  }
  format_fields <- function(fields) {
    paste0("`", fields, "`", collapse = ", ")
  }

  if (!is.list(block_pairings) || length(block_pairings) == 0L) {
    stop(
      "`block_pairings` must be one named block pairing or a list of named block pairings.",
      call. = FALSE
    )
  }

  # 1. A top-level list of fields describes one pair; otherwise each top-level
  # element must itself describe one pair.
  pair_names <- names(block_pairings)
  has_top_level_names <- !is.null(pair_names) && any(nzchar(pair_names))
  all_values_are_lists <- all(vapply(block_pairings, is.list, logical(1L)))
  looks_like_single_pair <- has_top_level_names && !all_values_are_lists

  if (looks_like_single_pair) {
    pair_specs <- list(block_pairings)
    pair_labels <- "`block_pairings`"
  } else {
    pair_specs <- block_pairings
    pair_labels <- paste0("`block_pairings[[", seq_along(pair_specs), "]]`")
    if (!is.null(names(pair_specs))) {
      named <- !is.na(names(pair_specs)) & nzchar(names(pair_specs))
      pair_labels[named] <- paste0(
        "`block_pairings[[\"", names(pair_specs)[named], "\"]]`"
      )
    }
  }

  for (i in seq_along(pair_specs)) {
    pair <- pair_specs[[i]]
    pair_label <- pair_labels[[i]]

    # 2. Validate the pair's field names and required fields.
    if (!is.list(pair)) {
      stop(
        pair_label, " must be a named list describing one block pair.",
        call. = FALSE
      )
    }
    if (is.null(names(pair)) || any(!nzchar(names(pair)))) {
      stop(
        pair_label, " must be a named list with fields `shared_block` ",
        "and `difference_block`, plus `difference_indicator` when a difference ",
        "block is supplied. `shared_indicator` is optional.",
        call. = FALSE
      )
    }
    if (anyDuplicated(names(pair))) {
      duplicated_fields <- unique(names(pair)[duplicated(names(pair))])
      stop(
        pair_label, " contains duplicated field",
        if (length(duplicated_fields) > 1L) "s " else " ",
        format_fields(duplicated_fields), ".",
        call. = FALSE
      )
    }

    unknown_fields <- setdiff(names(pair), allowed_names)
    if (length(unknown_fields) > 0L) {
      stop(
        pair_label, " contains unknown field",
        if (length(unknown_fields) > 1L) "s " else " ",
        format_fields(unknown_fields), ". Allowed fields are ",
        format_fields(allowed_names), ".",
        call. = FALSE
      )
    }

    missing_fields <- setdiff(required_names, names(pair))
    if (length(missing_fields) > 0L) {
      stop(
        pair_label, " is missing required field",
        if (length(missing_fields) > 1L) "s " else " ",
        format_fields(missing_fields), ".",
        call. = FALSE
      )
    }

    # 3. Fill and validate indicator names. The ordinary shared intercept uses
    # the special default `shared_indicator = "1"`.
    if (
      !is.null(pair$difference_block) &&
        (
          !"difference_indicator" %in% names(pair) ||
            is.null(pair$difference_indicator)
        )
    ) {
      stop(
        pair_label, " is missing required field `difference_indicator`. ",
        "Set it to the exact name of the -1/+1 difference-indicator ",
        "column used in the selected difference block, for example ",
        "`difference_indicator = \"hallelujah\"`.",
        call. = FALSE
      )
    }

    if (!"shared_indicator" %in% names(pair)) {
      pair$shared_indicator <- "1"
    }

    if (
      !is.null(pair$difference_indicator) &&
        !is_nonempty_string(pair$difference_indicator)
    ) {
      stop(
        pair_field_reference(pair_label, "difference_indicator"),
        " must be one non-empty string giving an exact column name.",
        call. = FALSE
      )
    }
    if (!is_nonempty_string(pair$shared_indicator)) {
      stop(
        pair_field_reference(pair_label, "shared_indicator"),
        " must be one non-empty string giving an exact column name.",
        call. = FALSE
      )
    }

    # An indicator is a column name or a sum of columns, such as I(a + b).
    # Matching writes a sum with sorted columns, so it may come in any order.
    for (field in c("shared_indicator", "difference_indicator")) {
      indicator <- unname(pair[[field]])
      if (is.null(indicator)) {
        next
      }
      is_unsupported_i_term <- startsWith(indicator, "I(") &&
        length(split_indicator_sum(indicator)) < 2L
      if (is_unsupported_i_term) {
        stop(
          pair_field_reference(pair_label, field), " is `", indicator, "`. ",
          "Write one column by its name, or a sum as `I(a + b)`: different ",
          "columns whose names need no backticks, with single spaces around ",
          "`+` and no inner parentheses. If the fitted block uses an unsupported ",
          "indicator such as `I(a)`, correct it and refit the model.",
          call. = FALSE
        )
      }
      pair[[field]] <- sort_indicator_sum(indicator)
    }

    if (identical(pair$difference_indicator, "1")) {
      stop(
        pair_field_reference(pair_label, "difference_indicator"),
        " must name a difference-indicator column; ",
        "use `shared_indicator = \"1\"` for an ordinary shared intercept.",
        call. = FALSE
      )
    }
    if (
      !is.null(pair$difference_indicator) &&
        identical(pair$difference_indicator, pair$shared_indicator)
    ) {
      stop(
        pair_field_reference(pair_label, "difference_indicator"), " and ",
        pair_field_reference(pair_label, "shared_indicator"),
        " must name different columns.",
        call. = FALSE
      )
    }

    # 4. Validate the two block selectors and forbid an entirely empty pair.
    for (field in c("shared_block", "difference_block")) {
      selector <- pair[[field]]
      if (!is.null(selector) && !is_nonempty_string(selector)) {
        stop(
          pair_field_reference(pair_label, field),
          " must be one random-effect term selector copied from the model ",
          "formula, written in an equivalent syntax, or `NULL`.",
          call. = FALSE
        )
      }
    }
    if (is.null(pair$shared_block) && is.null(pair$difference_block)) {
      stop(pair_label,
        " cannot set both `shared_block` and `difference_block` to `NULL`; supply at ",
        "least one fitted random-effect block.",
        call. = FALSE
      )
    }
    pair_specs[[i]] <- pair
  }

  # Preserve supplied outer names and fill only unnamed positions with stable
  # positional labels. Validate the final access paths before model matching.
  final_names <- names(pair_specs)
  if (is.null(final_names)) {
    final_names <- rep("", length(pair_specs))
  }
  unnamed <- is.na(final_names) | !nzchar(final_names)
  final_names[unnamed] <- paste0("pair_", which(unnamed))
  if (anyDuplicated(final_names)) {
    duplicated_names <- unique(final_names[duplicated(final_names)])
    stop(
      "`block_pairings` must have unique final names. Duplicated name(s): ",
      paste(duplicated_names, collapse = ", "), ".",
      call. = FALSE
    )
  }
  names(pair_specs) <- final_names
  attr(pair_specs, "pair_labels") <- pair_labels
  return(pair_specs)
}

# Resolve an exact printed block label first, then try canonical-equivalent
# formula/backend syntax.
resolve_exchangeable_block_selector <- function(
  selector,
  selector_label,
  block_lookup
) {
  if (is.null(selector)) {
    return(NA_integer_)
  }

  matches <- which(block_lookup$term_labels == selector)
  if (length(matches) == 0L) {
    canonical_term <- canonicalize_exchangeable_block_term(selector)
    if (!is.na(canonical_term)) {
      matches <- which(
        block_lookup$canonical_term_labels == canonical_term
      )
    }
  }
  if (length(matches) == 0L) {
    stop(
      selector_label, " does not match an extracted random-effect block. Copy ",
      "the intended term from the available blocks below.",
      block_lookup$inventory,
      call. = FALSE
    )
  }
  if (length(matches) > 1L) {
    stop(
      selector_label,
      " matches more than one random-effect block and cannot be selected ",
      "uniquely. Refit without duplicate equivalent random-effect blocks.",
      block_lookup$inventory,
      call. = FALSE
    )
  }
  return(matches[[1L]])
}

# This guard finds blocks that could contradict an explicitly omitted (`NULL`)
# component. Ordinary block matching uses the exact selectors supplied above.
find_potential_exchangeable_blocks <- function(
  blocks,
  group,
  indicator,
  exclude_indicator = NULL,
  overlap_terms = NULL
) {
  potential_block_indices <- integer()
  for (i in seq_along(blocks)) {
    if (!identical(blocks[[i]]$group, group)) {
      next
    }
    if (
      !is.null(exclude_indicator) &&
        has_block_indicator(blocks[[i]], exclude_indicator)
    ) {
      next
    }

    block <- blocks[[i]]
    terms <- exchangeable_underlying_terms(block$coefficients, indicator)
    if (is.null(terms)) {
      # An unsupported partial block may still contradict `NULL`. If it uses
      # the declared indicator, require the user to select or revise it.
      if (
        !identical(indicator, "1") &&
          has_block_indicator(block, indicator)
      ) {
        potential_block_indices <- c(potential_block_indices, i)
      }
      next
    }
    if (
      !is.null(overlap_terms) &&
        !any(terms %in% overlap_terms)
    ) {
      next
    }
    potential_block_indices <- c(potential_block_indices, i)
  }
  return(potential_block_indices)
}

# Add the supplied pair label to lower-level parsing and matching errors.
with_exchangeable_pair_error_context <- function(code, pair_label) {
  tryCatch(
    force(code),
    error = function(error) {
      stop(
        pair_label, ": ", conditionMessage(error),
        call. = FALSE
      )
    }
  )
}

match_one_supplied_exchangeable_pair <- function(
  blocks,
  pair,
  pair_label,
  block_lookup,
  model_frame = NULL,
  group_ids = NULL
) {
  pair_reference <- substr(pair_label, 1L, nchar(pair_label) - 1L)
  shared_field_label <- paste0(pair_reference, "$shared_block`")
  difference_field_label <- paste0(pair_reference, "$difference_block`")

  # 1. Resolve the two user selectors to extracted block positions. `NULL`
  # becomes `NA`, so one fitted component is enough to define a pair.
  shared_block_index <- resolve_exchangeable_block_selector(
    pair$shared_block,
    shared_field_label,
    block_lookup
  )
  difference_block_index <- resolve_exchangeable_block_selector(
    pair$difference_block,
    difference_field_label,
    block_lookup
  )

  fitted_block_indices <- c(shared_block_index, difference_block_index)
  fitted_block_indices <- fitted_block_indices[
    !is.na(fitted_block_indices)
  ]

  # 2. Remove indicators and build the common underlying term map.
  matched_pair <- with_exchangeable_pair_error_context(
    build_exchangeable_pair(
      blocks,
      shared_block_index,
      difference_block_index,
      pair$difference_indicator,
      pair$shared_indicator
    ),
    pair_label
  )
  reference_block_index <- fitted_block_indices[[1L]]
  pair_group <- blocks[[reference_block_index]]$group

  # 3. `NULL` declares that a component was not fitted. Search for clear
  # contradictions before structural zeros are inserted.
  if (
    is.na(difference_block_index) &&
      !is.null(pair$difference_indicator)
  ) {
    potential_block_indices <- with_exchangeable_pair_error_context(
      find_potential_exchangeable_blocks(
        blocks,
        pair_group,
        pair$difference_indicator,
        overlap_terms = matched_pair$underlying_terms
      ),
      pair_label
    )
    potential_block_indices <- setdiff(
      potential_block_indices,
      fitted_block_indices
    )
    if (length(potential_block_indices) > 0L) {
      stop(
        difference_field_label,
        " is `NULL`, but a compatible fitted block exists: `",
        paste(
          block_lookup$term_labels[potential_block_indices],
          collapse = "`, `"
        ),
        "`. Supply that block instead of `NULL`.",
        call. = FALSE
      )
    }
  }

  if (is.na(shared_block_index)) {
    potential_block_indices <- with_exchangeable_pair_error_context(
      find_potential_exchangeable_blocks(
        blocks,
        pair_group,
        pair$shared_indicator,
        exclude_indicator = pair$difference_indicator,
        overlap_terms = matched_pair$underlying_terms
      ),
      pair_label
    )
    potential_block_indices <- setdiff(
      potential_block_indices,
      fitted_block_indices
    )
    if (length(potential_block_indices) > 0L) {
      stop(
        shared_field_label,
        " is `NULL`, but a compatible fitted block exists: `",
        paste(
          block_lookup$term_labels[potential_block_indices],
          collapse = "`, `"
        ),
        "`. Supply that block instead of `NULL`.",
        call. = FALSE
      )
    }
  }

  # 4. Check the difference coding whenever that block was actually fitted.
  if (!is.na(difference_block_index)) {
    selected_group_ids <- if (is.null(group_ids)) {
      NULL
    } else {
      group_ids[[pair_group]]
    }
    validate_exchangeable_coding(
      model_frame,
      pair$difference_indicator,
      pair$shared_indicator,
      pair_label,
      group_ids = selected_group_ids,
      group_name = if (is.null(group_ids)) NULL else pair_group
    )
  } else if (!identical(pair$shared_indicator, "1") && !is.null(model_frame)) {
    # Without a difference block, still check a named shared indicator, because
    # values other than 0 and 1 rescale the shared random effects.
    shared_values <- model_frame[[pair$shared_indicator]]
    if (!all(shared_values %in% c(0, 1))) {
      stop(
        pair_label, ": `", pair$shared_indicator,
        "` must be 1 on the rows of this composition and 0 on all other rows. ",
        "Other values change the scale of the ",
        "shared random effects, so the recovered covariances would be wrong. ",
        "Correct the coding and refit the model.",
        call. = FALSE
      )
    }
  }

  # 5. Report terms found in only one block, for example a misspelled term.
  one_sided_terms <- describe_one_sided_terms(blocks, matched_pair)
  if (!is.null(one_sided_terms)) {
    message(pair_label, ": ", one_sided_terms)
  }
  return(matched_pair)
}

match_supplied_exchangeable_residual_blocks <- function(
  blocks,
  block_pairings,
  model_frame = NULL,
  group_ids = NULL
) {
  # 1. Normalize pair specifications and prepare exact and canonical block
  # labels for selector lookup.
  pair_specs <- normalize_supplied_exchangeable_pairs(block_pairings)
  pair_labels <- attr(pair_specs, "pair_labels")
  term_labels <- vapply(blocks, `[[`, character(1L), "term")
  block_lookup <- list(
    term_labels = term_labels,
    canonical_term_labels = vapply(
      term_labels,
      canonicalize_exchangeable_block_term,
      character(1L)
    ),
    inventory = format_exchangeable_block_inventory(blocks)
  )

  # 2. Resolve and validate each supplied pair independently.
  matched_pairs <- vector("list", length(pair_specs))
  names(matched_pairs) <- names(pair_specs)
  for (i in seq_along(pair_specs)) {
    matched_pairs[[i]] <- match_one_supplied_exchangeable_pair(
      blocks,
      pair_specs[[i]],
      pair_labels[[i]],
      block_lookup,
      model_frame,
      group_ids
    )
  }

  # 3. A fitted block can belong to only one requested transformation.
  used_block_indices <- integer()
  for (pair in matched_pairs) {
    used_block_indices <- c(
      used_block_indices,
      pair$shared_block_index,
      pair$difference_block_index
    )
  }
  used_block_indices <- used_block_indices[!is.na(used_block_indices)]
  reused_block_indices <- unique(
    used_block_indices[duplicated(used_block_indices)]
  )
  if (length(reused_block_indices) > 0L) {
    reused_blocks <- paste0(
      "`", term_labels[reused_block_indices], "`",
      collapse = ", "
    )
    reused_pair_assignments <- vapply(
      reused_block_indices,
      function(block_index) {
        pair_indices <- which(vapply(
          matched_pairs,
          function(pair) {
            block_index %in% c(
              pair$shared_block_index,
              pair$difference_block_index
            )
          },
          logical(1L)
        ))
        paste0(
          "`", term_labels[[block_index]], "` in ",
          paste(pair_labels[pair_indices], collapse = ", ")
        )
      },
      character(1L)
    )
    stop(
      "Each random-effect block can occur in only one supplied pair. ",
      "Reused block", if (length(reused_block_indices) > 1L) "s" else "",
      ": ", reused_blocks, ". Remove each reused block from all but one pair.",
      " Pair assignments: ", paste(reused_pair_assignments, collapse = "; "),
      ".",
      call. = FALSE
    )
  }

  # 4. Warn when an omitted difference component cannot be checked against the
  # fitted blocks because no indicator name was supplied.
  for (i in seq_along(pair_specs)) {
    if (
      is.null(pair_specs[[i]]$difference_block) &&
        is.null(pair_specs[[i]]$difference_indicator)
    ) {
      warning(
        paste0(substr(pair_labels[[i]], 1L, nchar(pair_labels[[i]]) - 1L),
          "$difference_block`"),
        " is `NULL`, and no `difference_indicator` was supplied, so the ",
        "fitted model could not be checked for a corresponding difference ",
        "block. The block will be treated as omitted. Use `NULL` only if ",
        "that block was omitted from the fitted model; otherwise, the ",
        "back-transformed result is incorrect.",
        call. = FALSE
      )
    }
  }
  return(matched_pairs)
}

# Residual-level diagnostics --------------------------------------------------

# A grouping level may represent residual dependence when every fitted group
# contains at most two observations. This deliberately makes no claim that the
# two observations are different members; the warning language stays cautious.
may_be_exchangeable_residual_level <- function(extracted, pair) {
  block_indices <- c(
    pair$shared_block_index,
    pair$difference_block_index
  )
  block_index <- block_indices[!is.na(block_indices)][[1L]]
  group <- extracted$blocks[[block_index]]$group
  group_ids <- extracted$group_ids[[group]]
  if (is.null(group_ids) || length(group_ids) == 0L || anyNA(group_ids)) {
    return(FALSE)
  }
  return(all(table(group_ids) <= 2L))
}

# Warn cautiously when a grouping level could represent residual dependence.
# All applicable issues for one pair are combined into one warning.
warn_about_exchangeable_residual_level <- function(extracted, pairs) {
  format_terms <- function(terms) {
    paste0("`", terms, "`", collapse = ", ")
  }

  describe_omission <- function(
    component,
    terms,
    member_effects,
    correlation
  ) {
    paste0(
      "Terms absent from the ", component, " block: ",
      format_terms(terms), ". The fitted model fixes their ", component,
      " components at zero, implying ", member_effects, " (correlation ",
      correlation, " when variance > 0; undefined at zero) and singular ",
      "member covariance. If unintended, revise this block and refit."
    )
  }

  # Terms with a time structure, such as ar1() or ou(), belong to no pair.
  # Their variance is part of the same-occasion residual, but not of the
  # recovered covariance. glmmTMB terms start with their structure's name.
  time_structures <- c(
    "ar1", "hetar1", "ou", "exp", "gau", "mat", "toep", "homtoep"
  )
  paired_blocks <- integer()
  for (pair in pairs) {
    paired_blocks <- c(
      paired_blocks, pair$shared_block_index, pair$difference_block_index
    )
  }
  time_structured_terms <- character()
  for (j in seq_along(extracted$blocks)) {
    term <- extracted$blocks[[j]]$term
    structure <- sub("\\(.*$", "", term)
    if (!j %in% paired_blocks && structure %in% time_structures) {
      time_structured_terms <- c(time_structured_terms, term)
    }
  }

  for (i in seq_along(pairs)) {
    pair <- pairs[[i]]
    if (!may_be_exchangeable_residual_level(extracted, pair)) {
      next
    }

    block_indices <- c(
      pair$shared_block_index,
      pair$difference_block_index
    )
    block_index <- block_indices[!is.na(block_indices)][[1L]]
    group <- extracted$blocks[[block_index]]$group
    pair_name <- names(pairs)[[i]]
    pair_id <- if (!is.null(pair$difference_indicator)) {
      if (!is.null(pair_name) && nzchar(pair_name)) {
        paste0("Pair `", pair_name, "` for `", pair$difference_indicator, "`")
      } else {
        paste0("Pair for `", pair$difference_indicator, "`")
      }
    } else if (!is.null(pair_name) && nzchar(pair_name)) {
      paste0("Pair `", pair_name, "`")
    } else {
      paste0("Pair ", i)
    }
    pair_label <- paste0(pair_id, " (group `", group, "`)")
    details <- character()

    if (identical(extracted$backend, "brms")) {
      if (identical(pair$shared_indicator, "1") &&
          isTRUE(extracted$gaussian)) {
        details <- c(details, paste0(
          "For `brms`, a Gaussian model also estimates a residual variance ",
          "(sigma^2), which the recovered covariance does not include. To ",
          "get the whole residual covariance, refit with a direct ",
          "`unstr(time = member_position, gr = residual_group)` ",
          "structure. See `?recover_exchangeable_covariance`."
        ))
      } else if (!identical(pair$shared_indicator, "1")) {
        details <- c(details, paste0(
          "For `brms`, one response cannot contain separate composition-specific ",
          "`unstr()` structures. Use `glmmTMB` for Gaussian mixed-dyad ",
          "residual covariance. For non-Gaussian outcomes, these blocks ",
          "instead describe latent link-scale covariance. ",
          "See `?recover_exchangeable_covariance`."
        ))
      }
    }

    if (!is.null(extracted$residual_variance)) {
      details <- c(details, paste0(
        "The model also has a residual variance of ",
        format(signif(extracted$residual_variance, 3)),
        ". The recovered covariance does not include it, so member variances ",
        "are too small and partner correlations too far from zero. Refit the ",
        "model with `dispformula = ~ 0` to move this variance into the ",
        "random effects."
      ))
    }

    if (length(time_structured_terms) > 0L) {
      details <- c(details, paste0(
        "The model also has ", format_terms(time_structured_terms),
        ". The recovered covariance does not include the variance of such ",
        "terms, so it does not describe the whole same-occasion residual. ",
        "See 'Adding pooled residual AR(1)' in ",
        "`vignette(\"apim\", package = \"dyadMLM\")`."
      ))
    }

    omitted_shared <- pair$underlying_terms[
      is.na(pair$shared_term_indices)
    ]
    omitted_difference <- pair$underlying_terms[
      is.na(pair$difference_term_indices)
    ]
    if (length(omitted_difference) > 0L) {
      details <- c(
        details,
        describe_omission(
          "difference",
          omitted_difference,
          "identical member effects",
          "+1"
        )
      )
    }
    if (length(omitted_shared) > 0L) {
      details <- c(
        details,
        describe_omission(
          "shared",
          omitted_shared,
          "equal and opposite member effects",
          "-1"
        )
      )
    }

    slope_terms <- setdiff(pair$underlying_terms, "(Intercept)")
    if (length(slope_terms) > 0L) {
      details <- c(details, paste0(
        "Non-intercept terms: ", format_terms(slope_terms), ". At residual ",
        "level these make covariance covariate-dependent. For constant ",
        "covariance, consider removing them. For stable random slopes, use a ",
        "grouping level repeated across occasions."
      ))
    }

    if (length(details) > 0L) {
      warning(
        "Review possible residual-level structure:\n\n",
        pair_label, " may be residual-level (reason: at most two fitted rows per ",
        "group).",
        "\n\n- ", paste(details, collapse = "\n- "),
        call. = FALSE
      )
    }
  }
  return(invisible(NULL))
}

# Covariance alignment --------------------------------------------------------

# Align the shared and difference covariance arrays to one common term order.
# Terms absent from either fitted component are represented by structural zeros.
align_exchangeable_pair_covariances <- function(blocks, pair) {
  # 1. Identify the fitted shared and difference blocks. One of the two may
  # be absent because it was deliberately omitted from the fitted model.
  block_indices <- c(
    shared = pair$shared_block_index,
    difference = pair$difference_block_index
  )
  fitted_block_indices <- block_indices[!is.na(block_indices)]

  # All fitted blocks must contain the same number of covariance estimates:
  # one for glmmTMB or one per posterior draw for brms.
  n_estimates <- dim(
    blocks[[fitted_block_indices[[1L]]]]$covariance
  )[[1L]]

  for (block_index in fitted_block_indices) {
    if (dim(blocks[[block_index]]$covariance)[[1L]] != n_estimates) {
      stop(
        "Internal error: paired covariance blocks contain different numbers ",
        "of estimates or posterior draws.",
        call. = FALSE
      )
    }
  }

  # 2. The common term order is the union of terms from both blocks. It may be
  # larger than either fitted block when each one contains unique terms.
  terms <- pair$underlying_terms

  # 3. Start both aligned covariance arrays at zero. Positions that have no
  # fitted shared or difference term remain structural zeros.
  empty_covariance <- array(
    0,
    dim = c(n_estimates, length(terms), length(terms)),
    dimnames = list(NULL, terms, terms)
  )
  aligned <- list(
    shared = empty_covariance,
    difference = empty_covariance
  )

  # 4. Copy each fitted covariance block into its matching rows and columns in
  # the common term order.
  for (component in names(fitted_block_indices)) {
    source_term_indices <- pair[[paste0(component, "_term_indices")]]
    output_positions <- which(!is.na(source_term_indices))
    source_positions <- source_term_indices[output_positions]
    covariance <- blocks[[fitted_block_indices[[component]]]]$covariance

    aligned[[component]][, output_positions, output_positions] <-
      covariance[, source_positions, source_positions, drop = FALSE]
  }
  return(aligned)
}

# Convert aligned shared/difference covariance arrays to member-level arrays.
# For K terms, the input is estimate/draw x K x K and the output is
# estimate/draw x 2K x 2K: all member-1 terms, then all member-2 terms.
backtransform_exchangeable_covariances <- function(aligned, terms) {
  shared <- aligned$shared
  difference <- aligned$difference
  dimensions <- dim(shared)

  # The aligner should always supply two finite, equally sized square arrays.
  valid_dimensions <-
    length(dimensions) == 3L &&
      dimensions[[1L]] > 0L &&
      dimensions[[2L]] > 0L &&
      dimensions[[2L]] == dimensions[[3L]] &&
      identical(dimensions, dim(difference))
  if (
    !is.numeric(shared) ||
      !is.numeric(difference) ||
      !valid_dimensions ||
      any(!is.finite(shared)) ||
      any(!is.finite(difference)) ||
      length(terms) != dimensions[[2L]]
  ) {
    stop(
      "Internal error: aligned shared and difference covariances must be ",
      "finite arrays with identical draw and square term dimensions.",
      call. = FALSE
    )
  }

  # Validate symmetry before using the same between-member block in both
  # off-diagonal positions of the final covariance matrix. Fitted covariance
  # matrices can differ slightly from their transpose across optimizers and
  # platforms, so allow absolute differences up to 0.0001.
  symmetry_tolerance <- 1e-4
  for (component in c("shared", "difference")) {
    covariance <- aligned[[component]]
    transposed_covariance <- aperm(covariance, c(1L, 3L, 2L))
    maximum_asymmetry <- max(abs(covariance - transposed_covariance))
    is_symmetric <- isTRUE(maximum_asymmetry <= symmetry_tolerance)
    if (!is_symmetric) {
      stop(
        "Internal error: the aligned ", component,
        " covariance array must be symmetric in every estimate or draw.",
        call. = FALSE
      )
    }

    # Remove the accepted numerical noise so all subsequent covariance
    # matrices are exactly symmetric.
    aligned[[component]] <- (covariance + transposed_covariance) / 2
  }

  shared <- aligned$shared
  difference <- aligned$difference

  # If u1 = shared + difference and u2 = shared - difference, then:
  #   Var(u1) = Var(u2)    = shared + difference
  #   Cov(u1, u2)          = shared - difference
  within_member <- shared + difference
  between_members <- shared - difference

  n_estimates <- dimensions[[1L]]
  n_terms <- dimensions[[2L]]
  member_1_indices <- seq_len(n_terms)
  member_2_indices <- n_terms + member_1_indices
  member_terms <- c(
    paste0("member_1: ", terms),
    paste0("member_2: ", terms)
  )

  varcov <- array(
    0,
    dim = c(n_estimates, 2L * n_terms, 2L * n_terms),
    dimnames = list(dimnames(shared)[[1L]], member_terms, member_terms)
  )
  varcov[, member_1_indices, member_1_indices] <- within_member
  varcov[, member_2_indices, member_2_indices] <- within_member
  varcov[, member_1_indices, member_2_indices] <- between_members
  varcov[, member_2_indices, member_1_indices] <- between_members
  return(varcov)
}

# Replace the diagonal of each covariance matrix with standard deviations and
# standardize all off-diagonal covariances to correlations.
covariance_array_to_sdcor <- function(varcov) {
  dimensions <- dim(varcov)
  if (
    !is.numeric(varcov) ||
      length(dimensions) != 3L ||
      dimensions[[2L]] != dimensions[[3L]] ||
      any(!is.finite(varcov))
  ) {
    stop(
      "Internal error: `varcov` must be a finite draw by coefficient by ",
      "coefficient array.",
      call. = FALSE
    )
  }

  # Start with NA because correlations involving an exactly zero standard
  # deviation are undefined. The diagonal is always replaced by the SD itself.
  sdcor <- array(NA_real_, dim = dimensions, dimnames = dimnames(varcov))

  for (estimate in seq_len(dimensions[[1L]])) {
    covariance <- varcov[estimate, , , drop = TRUE]
    variances <- diag(covariance)

    # These diagonals are sums of fitted component variances, so cancellation
    # cannot create a legitimate negative value, even at a model boundary.
    if (any(variances < 0)) {
      stop(
        "Internal error: the back-transformed covariance matrix contains a ",
        "negative variance.",
        call. = FALSE
      )
    }
    standard_deviations <- sqrt(variances)
    nonzero_sd_indices <- which(standard_deviations > 0)

    # Correlations are defined only where both standard deviations are non-zero.
    if (length(nonzero_sd_indices) > 0L) {
      denominators <- outer(
        standard_deviations[nonzero_sd_indices],
        standard_deviations[nonzero_sd_indices]
      )
      sdcor[estimate, nonzero_sd_indices, nonzero_sd_indices] <-
        covariance[
          nonzero_sd_indices,
          nonzero_sd_indices,
          drop = FALSE
        ] / denominators
    }
    diag(sdcor[estimate, , ]) <- standard_deviations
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
      "); `recover_exchangeable_covariance()` only processes conditional-model random ",
      "effects. See 'Extension to exchangeable random slopes' in ",
      "`vignette(\"apim\", package = \"dyadMLM\")` for the manual calculation.",
      call. = FALSE
    )
  }

  re_terms <- model$modelInfo$reTrms$cond
  re_structure <- model$modelInfo$reStruc$condReStruc
  fitted_covariances <- glmmTMB::VarCorr(model)$cond

  # `flist` stores one grouping-level ID per fitted row, including
  # interaction groups such as `coupleID:diaryday` that are not retained as a
  # column in the ordinary glmmTMB model frame.
  group_ids <- lapply(
    re_terms$flist,
    function(values) match(values, unique(values))
  )

  # These stored objects use corresponding backend block order.
  groups <- names(re_terms$cnms)
  term_labels <- names(re_structure)
  n_blocks <- length(re_structure)

  if (
    length(re_terms$cnms) != n_blocks ||
      length(groups) != n_blocks ||
      length(term_labels) != n_blocks ||
      length(fitted_covariances) != n_blocks
  ) {
    stop(
      "Internal error: stored `glmmTMB` random-effect blocks could not be ",
      "aligned. This is unexpected for a supported model; please report an ",
      "issue with a reproducible model and the installed versions of ",
      "`dyadMLM` and `glmmTMB`.",
      call. = FALSE
    )
  }

  blocks <- vector("list", n_blocks)
  # Each iteration aligns stored coefficient names with one fitted covariance
  # matrix, restores coefficient order, and adds the leading estimate dimension.
  for (i in seq_len(n_blocks)) {
    coefficients <- unname(re_terms$cnms[[i]])
    covariance_matrix <- fitted_covariances[[i]]
    covariance_structure <- names(re_structure[[i]]$blockCode)

    if (
      length(covariance_structure) != 1L ||
        anyDuplicated(coefficients) ||
        !setequal(rownames(covariance_matrix), coefficients) ||
        !setequal(colnames(covariance_matrix), coefficients)
    ) {
      stop(
        "Internal error: a `glmmTMB` covariance block could not be aligned ",
        "with its coefficients. This is unexpected for a supported model; ",
        "please report an issue with a reproducible model and the installed ",
        "versions of `dyadMLM` and `glmmTMB`.",
        call. = FALSE
      )
    }

    covariance_matrix <- covariance_matrix[
      coefficients,
      coefficients,
      drop = FALSE
    ]
    covariance_array <- array(
      covariance_matrix,
      dim = c(1L, length(coefficients), length(coefficients)),
      dimnames = list(NULL, coefficients, coefficients)
    )

    blocks[[i]] <- list(
      group = groups[[i]],
      coefficients = coefficients,
      correlated = !covariance_structure %in% c("diag", "homdiag"),
      term = paste0(covariance_structure, "(", term_labels[[i]], ")"),
      covariance = covariance_array
    )
  }

  # A Gaussian model has a residual variance outside all random-effect blocks.
  # Keep it unless it is a negligible share of the outcome variance, as it is
  # when `dispformula = ~ 0` fixes it near zero. `sigma()` is NA when the
  # dispersion model has predictors.
  residual_variance <- NULL
  if (identical(stats::family(model)$family, "gaussian")) {
    outcome <- stats::model.response(stats::model.frame(model))
    if (isTRUE(stats::sigma(model)^2 > 0.001 * stats::var(outcome))) {
      residual_variance <- stats::sigma(model)^2
    }
  }

  return(list(
    backend = "glmmTMB",
    blocks = blocks,
    group_ids = group_ids,
    residual_variance = residual_variance
  ))
}

# Recover readable coefficient names while preserving brms' stored covariance
# order.
brms_readable_exchangeable_coefficients <- function(block, model_frame) {
  # `cn` records the coefficient order used by the stored covariance draws.
  block <- block[order(block$cn), , drop = FALSE]
  stored_names <- unname(block$coef)

  # model.matrix() restores names users recognize from their formula. Fall back
  # to the stored names if the formula cannot be reconstructed safely.
  readable_names <- tryCatch(
    colnames(stats::model.matrix(block$form[[1L]], data = model_frame)),
    error = function(e) NULL
  )
  if (is.null(readable_names) ||
      length(readable_names) != length(stored_names)) {
    readable_names <- stored_names
  }
  readable_names[readable_names == "Intercept"] <- "(Intercept)"
  return(list(stored_names = stored_names, readable_names = readable_names))
}

# Extract normalized random-effect blocks and posterior covariance draws from a
# fitted single-response brms model.
brms_extract_exchangeable_residual_blocks <- function(model) {
  if (!requireNamespace("brms", quietly = TRUE)) {
    stop(
      "Package `brms` must be installed to extract covariance parameters from a `brmsfit` model.",
      call. = FALSE
    )
  }
  if (inherits(model$formula, "mvbrmsformula")) {
    stop(
      "Multivariate `brms` models are not supported; `model` must contain one response.",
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
      "ignored; `recover_exchangeable_covariance()` only processes ordinary response-mean ",
      "random effects.",
      call. = FALSE
    )
  }
  re_terms <- re_terms[!unsupported_parameter_rows, , drop = FALSE]
  if (nrow(re_terms) == 0L) {
    return(list(backend = "brms", blocks = list(), group_ids = list()))
  }
  model_frame <- stats::model.frame(model)
  if (
    "by" %in% names(re_terms) &&
      any(!is.na(re_terms$by) & nzchar(re_terms$by))
  ) {
    stop(
      "Random-effect terms using `gr(..., by = ...)` are not supported. Refit ",
      "the exchangeable blocks without `by` before using ",
      "`recover_exchangeable_covariance()`.",
      call. = FALSE
    )
  }

  # `id` identifies one fitted covariance block; `group` identifies its
  # grouping factor. Several independent blocks may therefore share a group.
  re_blocks <- unname(split(re_terms, re_terms$id))
  for (block in re_blocks) {
    if (length(unique(block$gn)) != 1L) {
      stop(
        "Linked `brms` random-effect blocks containing more than one ",
        "formula term are not supported. Fit the shared and difference terms ",
        "as separate random-effect blocks, using different `| ID |` labels or ",
        "no shared ID.",
        call. = FALSE
      )
    }
  }

  fitted_covariances <- brms::VarCorr(model, summary = FALSE)
  blocks <- vector("list", length(re_blocks))

  # brms retains generated interaction groups in its fitted model frame. Store
  # one grouping-level ID per fitted row for each unique grouping factor.
  group_names <- unique(vapply(
    re_blocks,
    function(block) block$group[[1L]],
    character(1L)
  ))
  group_ids <- stats::setNames(
    vector("list", length(group_names)),
    group_names
  )
  for (group in group_names) {
    values <- model_frame[[group]]
    if (!is.null(values) && !anyNA(values)) {
      group_ids[[group]] <- match(values, unique(values))
    }
  }

  for (i in seq_along(re_blocks)) {
    block <- re_blocks[[i]]
    # Keep stored names for VarCorr lookup and readable formula names for
    # matching against user-supplied terms.
    coefficient_names <- brms_readable_exchangeable_coefficients(
      block,
      model_frame
    )
    stored_coefficients <- coefficient_names$stored_names
    coefficients <- coefficient_names$readable_names
    stored_coefficients[stored_coefficients == "Intercept"] <- "(Intercept)"

    group <- block$group[[1L]]
    group_covariance_draws <- fitted_covariances[[group]]
    if (is.null(group_covariance_draws) ||
        is.null(group_covariance_draws$sd)) {
      stop(
        "Internal error: `brms` covariance draws were not found for a ",
        "random-effect block. This is unexpected for a supported model; please ",
        "report an issue with a reproducible model and the installed versions ",
        "of `dyadMLM` and `brms`.",
        call. = FALSE
      )
    }

    covariance_names <- colnames(group_covariance_draws$sd)
    covariance_names[covariance_names == "Intercept"] <- "(Intercept)"
    if (anyDuplicated(covariance_names)) {
      stop(
        "Internal error: duplicated `brms` covariance names cannot be aligned ",
        "to separate blocks. This is unexpected for a supported model; please ",
        "report an issue with a reproducible model and the installed versions ",
        "of `dyadMLM` and `brms`.",
        call. = FALSE
      )
    }
    coefficient_index <- match(stored_coefficients, covariance_names)
    if (anyNA(coefficient_index)) {
      stop(
        "Internal error: `brms` covariance draws could not be aligned with ",
        "their coefficients. This is unexpected for a supported model; please ",
        "report an issue with a reproducible model and the installed versions ",
        "of `dyadMLM` and `brms`.",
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
      correlated = isTRUE(block$cor[[1L]]),
      term = paste0("(", formula_rhs, " ", bar, " ", group, ")"),
      covariance = covariance_array
    )
  }
  return(list(
    backend = "brms",
    blocks = blocks,
    group_ids = group_ids,
    gaussian = identical(stats::family(model)$family, "gaussian")
  ))
}
