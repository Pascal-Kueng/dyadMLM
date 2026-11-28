test_that("temporary completion adds and then removes only missing member rows", {
  data <- data.frame(
    row_id = 1:7,
    dyad_id = c(1, 1, 1, 2, 2, 2, 2),
    person_id = c("A", "B", "A", "C", "D", "C", "D"),
    role = factor(c("first", "second", "first", "first", "second", "first", "second")),
    time = c(1, 1, 3, 1, 1, 3, 3),
    x = c(10, 20, 12, 30, 40, 32, 42)
  )

  validated <- validate_dyad_data(
    data,
    dyad = dyad_id,
    member = person_id,
    role = role,
    time = time,
    predictors = x
  )

  completed <- temporarily_complete_dyad_occasions(validated)

  temporary_missing_member_rows <- completed |>
    dplyr::filter(is.na(.data$.dy_original_row))

  expect_equal(nrow(temporary_missing_member_rows), 1L)
  expect_equal(temporary_missing_member_rows$.dy_key_dyad, 1)
  expect_equal(temporary_missing_member_rows$.dy_key_member, "B")
  expect_equal(temporary_missing_member_rows$.dy_key_time, 3)
  expect_equal(
    as.character(temporary_missing_member_rows$.dy_key_role),
    "second"
  )
  expect_true(is.na(temporary_missing_member_rows$role))
  expect_true(is.na(temporary_missing_member_rows$time))
  expect_true(is.na(temporary_missing_member_rows$x))
  expect_false(2 %in% completed$.dy_key_time[completed$.dy_key_dyad == 1])

  restored <- restore_observed_dyad_rows(completed)

  expect_equal(restored$row_id, data$row_id)
  expect_identical(names(restored), names(validated))
  expect_identical(class(restored), class(validated))
  expect_identical(attr(restored, "dyadMLM"), attr(validated, "dyadMLM"))
})


test_that("temporary completion leaves complete data unchanged", {
  data <- data.frame(
    dyad_id = c(1, 1, 1, 1, 2, 2, 2, 2),
    person_id = c("A", "B", "A", "B", "C", "D", "C", "D"),
    time = c(1, 1, 2, 2, 1, 1, 2, 2),
    x = 1:8
  )
  # vctrs cannot bind zero rows to some classes, e.g. classes without vctrs
  # methods, or `hms` when the hms package is not loaded.
  data$note <- structure(1:8, class = "dyadMLM_test_class")

  validated <- validate_dyad_data(
    data,
    dyad = dyad_id,
    member = person_id,
    time = time,
    predictors = x
  )

  completed <- temporarily_complete_dyad_occasions(validated)

  expect_identical(completed$note, data$note)
})

test_that("temporary completion recovers APIM partner CBP and lagged values", {
  sparse <- data.frame(
    row_id = 1:10,
    dyad_id = c(rep(1, 4), rep(2, 6)),
    person_id = c("A", "B", "B", "A", "C", "D", "C", "D", "C", "D"),
    time = c(1, 1, 2, 3, 1, 1, 2, 2, 3, 3),
    x = c(10, 20, 21, 12, 30, 40, 31, 41, 32, 42)
  )

  explicitly_completed <- dplyr::bind_rows(
    sparse,
    data.frame(
      row_id = c(NA_integer_, NA_integer_),
      dyad_id = 1,
      person_id = c("A", "B"),
      time = c(2, 3),
      x = NA_real_
    )
  )

  sparse_result <- prepare_dyad_data(
    sparse,
    dyad = dyad_id,
    member = person_id,
    time = time,
    predictors = x,
    lag1_predictors = x,
    model_types = "apim",
    seed = 123
  )
  completed_result <- prepare_dyad_data(
    explicitly_completed,
    dyad = dyad_id,
    member = person_id,
    time = time,
    predictors = x,
    lag1_predictors = x,
    model_types = "apim",
    seed = 123
  ) |>
    dplyr::filter(!is.na(.data$row_id)) |>
    dplyr::arrange(.data$row_id)

  compared_columns <- c(
    ".x_partner",
    ".x_cwp_partner",
    ".x_cbp_partner",
    ".x_actor_lag1",
    ".x_partner_lag1",
    ".x_cwp_partner_lag1"
  )
  expect_equal(
    sparse_result[compared_columns],
    completed_result[compared_columns]
  )

  target_row <- sparse_result$dyad_id == 1 &
    sparse_result$person_id == "A" &
    sparse_result$time == 3

  expect_true(is.na(sparse_result$.x_partner[target_row]))
  expect_true(is.na(sparse_result$.x_cwp_partner[target_row]))
  expect_false(is.na(sparse_result$.x_cbp_partner[target_row]))
  expect_true(is.na(sparse_result$.x_actor_lag1[target_row]))
  expect_equal(sparse_result$.x_partner_lag1[target_row], 21)
  expect_equal(sparse_result$.x_cwp_partner_lag1[target_row], 0.5)

  expect_equal(sparse_result$row_id, sparse$row_id)
  expect_false(any(startsWith(names(sparse_result), ".dy_")))
})


test_that("temporary completion recovers lagged DIM and DSM scores", {
  sparse <- data.frame(
    row_id = 1:11,
    dyad_id = c(rep(1, 5), rep(2, 6)),
    person_id = c("A", "B", "A", "B", "A", "C", "D", "C", "D", "C", "D"),
    time = c(1, 1, 2, 2, 3, 1, 1, 2, 2, 3, 3),
    x = c(10, 20, 11, 21, 12, 30, 40, 31, 41, 32, 42)
  )
  explicitly_completed <- dplyr::bind_rows(
    sparse,
    data.frame(
      row_id = NA_integer_,
      dyad_id = 1,
      person_id = "B",
      time = 3,
      x = NA_real_
    )
  )

  dim_sparse <- prepare_dyad_data(
    sparse,
    dyad = dyad_id,
    member = person_id,
    time = time,
    predictors = x,
    lag1_predictors = x,
    model_types = "dim",
    seed = 123
  )
  dim_completed <- prepare_dyad_data(
    explicitly_completed,
    dyad = dyad_id,
    member = person_id,
    time = time,
    predictors = x,
    lag1_predictors = x,
    model_types = "dim",
    seed = 123
  ) |>
    dplyr::filter(!is.na(.data$row_id)) |>
    dplyr::arrange(.data$row_id)

  dim_lag_columns <- c(
    ".x_dyad_mean_gmc_lag1",
    ".x_within_dyad_dev_lag1",
    ".x_cwp_dyad_mean_lag1",
    ".x_cwp_within_dyad_dev_lag1"
  )
  expect_equal(dim_sparse[dim_lag_columns], dim_completed[dim_lag_columns])

  target_row <- dim_sparse$dyad_id == 1 &
    dim_sparse$person_id == "A" &
    dim_sparse$time == 3
  expect_false(any(is.na(dim_sparse[target_row, dim_lag_columns])))

  sparse$role <- ifelse(sparse$person_id %in% c("A", "C"), "first", "second")
  explicitly_completed$role <- ifelse(
    explicitly_completed$person_id %in% c("A", "C"),
    "first",
    "second"
  )

  dsm_sparse <- prepare_dyad_data(
    sparse,
    dyad = dyad_id,
    member = person_id,
    role = role,
    time = time,
    predictors = x,
    lag1_predictors = x,
    model_types = "dsm",
    dsm_role_order = c("first", "second"),
    seed = 123
  )
  dsm_completed <- prepare_dyad_data(
    explicitly_completed,
    dyad = dyad_id,
    member = person_id,
    role = role,
    time = time,
    predictors = x,
    lag1_predictors = x,
    model_types = "dsm",
    dsm_role_order = c("first", "second"),
    seed = 123
  ) |>
    dplyr::filter(!is.na(.data$row_id)) |>
    dplyr::arrange(.data$row_id)

  dsm_lag_columns <- c(
    ".x_dyad_mean_gmc_lag1",
    ".x_within_dyad_diff_lag1",
    ".x_cwp_dyad_mean_lag1",
    ".x_cwp_within_dyad_diff_lag1"
  )
  expect_equal(dsm_sparse[dsm_lag_columns], dsm_completed[dsm_lag_columns])

  target_row <- dsm_sparse$dyad_id == 1 &
    dsm_sparse$person_id == "A" &
    dsm_sparse$time == 3
  expect_false(any(is.na(dsm_sparse[target_row, dsm_lag_columns])))
})


test_that("temporary completion treats structural predictors like a copy", {
  data <- expand.grid(day = 1:4, member = 1:2, couple = 1:2)
  data$day_copy <- data$day
  data$member_copy <- data$member
  data$couple_copy <- data$couple
  # Member 2 of couple 1 misses day 2.
  data <- data[!(data$couple == 1 & data$member == 2 & data$day == 2), ]

  result <- prepare_dyad_data(
    data,
    dyad = couple,
    member = member,
    time = day,
    predictors = c(day, day_copy, member, member_copy, couple, couple_copy),
    lag1_predictors = c(day, day_copy, member, member_copy),
    model_types = c("apim", "dim"),
    seed = 123
  )

  generated <- attr(result, "dyadMLM")$generated_columns
  for (column in c("day", "member", "couple")) {
    columns <- generated$column[generated$variable %in% column]
    copies <- sub(column, paste0(column, "_copy"), columns, fixed = TRUE)
    expect_equal(result[columns], result[copies], ignore_attr = TRUE)
  }

  target_row <- result$couple == 1 & result$member == 2 & result$day == 3
  expect_true(is.na(result$.day_lag1[target_row]))
  expect_equal(result$day, data$day)

  metadata <- attr(result, "dyadMLM")
  expect_identical(
    c(metadata$dyad, metadata$member, metadata$time),
    c("couple", "member", "day")
  )
  expect_null(metadata$supplied_keys)
  expect_false(any(startsWith(names(result), ".dy_")))
})

test_that("temporary completion treats a role predictor like a copy", {
  data <- expand.grid(day = 1:4, member = 1:2, couple = 1:2)
  data$position <- data$member
  data$position_copy <- data$position
  # Member 2 of couple 1 misses day 2.
  data <- data[!(data$couple == 1 & data$member == 2 & data$day == 2), ]

  result <- prepare_dyad_data(
    data,
    dyad = couple,
    member = member,
    time = day,
    role = position,
    predictors = c(position, position_copy),
    lag1_predictors = c(position, position_copy),
    model_types = c("apim", "dsm"),
    dsm_role_order = c("1", "2"),
    seed = 123
  )

  metadata <- attr(result, "dyadMLM")
  generated <- metadata$generated_columns
  columns <- generated$column[
    generated$variable %in% "position" &
      grepl("position", generated$column, fixed = TRUE)
  ]
  copies <- sub("position", "position_copy", columns, fixed = TRUE)
  expect_gt(length(columns), 0L)
  expect_equal(result[columns], result[copies], ignore_attr = TRUE)

  # The partner of the missed occasion has no partner value.
  target_row <- result$couple == 1 & result$member == 1 & result$day == 2
  expect_true(is.na(result$.position_partner[target_row]))
  expect_equal(result$position, data$position)

  # The metadata names the supplied role column again, and no internal
  # column name is left anywhere in it.
  expect_identical(metadata$role, "position")
  expect_identical(
    generated$source_column[generated$column_role == "role_contrast"],
    "position"
  )
  expect_false(any(grepl(".dy_", unlist(metadata), fixed = TRUE)))
  expect_false(any(startsWith(names(result), ".dy_")))
})
