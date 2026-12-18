test_that("prepare_dyad_data has no outcome-selection argument", {
  expect_false("outcomes" %in% names(formals(prepare_dyad_data)))
  expect_identical(formals(prepare_dyad_data)$short_colnames, TRUE)
  expect_identical(
    formals(prepare_dyad_data)$include_arbitrary_member_contrast,
    TRUE
  )
})

test_that("prepare_dyad_data returns validated data with dyad composition metadata", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2, 3, 3),
    person_id = c("A", "B", "C", "D", "E", "F"),
    role = c("female", "male", "female", "female", "male", "male")
  )

  result <- prepare_dyad_data(
    data,
    dyad = dyad_id,
    member = person_id,
    role = role,
    seed = 123
  )

  expect_s3_class(result, "dyadMLM_data")
  expect_s3_class(result, "tbl_df")

  meta <- attr(result, "dyadMLM")
  expect_equal(meta$dyad, "dyad_id")
  expect_equal(meta$member, "person_id")
  expect_equal(meta$role, "role")
  expect_equal(meta$n_dyads, 3L)

  dyad_compositions <- meta$dyad_compositions
  dyad_compositions <- dyad_compositions[order(dyad_compositions$composition), ]

  expect_equal(
    dyad_compositions$composition,
    c("female_x_female", "female_x_male", "male_x_male")
  )
  expect_equal(
    dyad_compositions$dyad_type,
    c("exchangeable", "distinguishable", "exchangeable")
  )
  expect_equal(
    dyad_compositions$dyad_type_source,
    c("inferred", "inferred", "inferred")
  )
  expect_equal(
    dyad_compositions$pooled_from,
    c(NA_character_, NA_character_, NA_character_)
  )
  expect_equal(dyad_compositions$n_dyads, c(1L, 1L, 1L))
  expect_false(".dy_raw_composition" %in% names(result))
  expect_true(is.factor(result$.composition))
  expect_true(is.factor(result$.composition_role))
  indicator_names <- grep("^\\.is_", names(result), value = TRUE)
  expect_equal(rowSums(result[indicator_names]), rep(1, nrow(result)))
  expect_equal(
    as.character(result$.composition),
    c("female_x_male", "female_x_male", "female_x_female", "female_x_female",
      "male_x_male", "male_x_male")
  )
  expect_equal(
    as.character(result$.composition_role),
    c("female_x_male_female", "female_x_male_male",
      "female_x_female", "female_x_female",
      "male_x_male", "male_x_male")
  )
  expect_true(".member_contrast_female_x_female_arbitrary" %in% names(result))
  expect_true(".member_contrast_male_x_male_arbitrary" %in% names(result))
  expect_false(".member_contrast_female_x_female" %in% names(result))
  expect_false(".member_contrast_male_x_male" %in% names(result))
})

test_that("prepare_dyad_data stores predictor metadata", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2),
    person_id = c("A", "B", "C", "D"),
    role = c("female", "male", "female", "male"),
    x = 1:4,
    z = 5:8
  )

  result <- prepare_dyad_data(
    data,
    dyad = dyad_id,
    member = person_id,
    role = role,
    predictors = c(x, z),
    seed = 123
  )

  expect_equal(attr(result, "dyadMLM")$predictors, c("x", "z"))
})

test_that("prepare_dyad_data centers longitudinal predictors", {
  data <- data.frame(
    dyad_id = c(1, 1, 1, 1, 2, 2, 2, 2),
    person_id = c("A", "B", "A", "B", "C", "D", "C", "D"),
    time = c(1, 1, 2, 2, 1, 1, 2, 2),
    x = c(1, 3, 3, 5, 5, 7, 7, 9)
  )

  result <- prepare_dyad_data(
    data,
    dyad = dyad_id,
    member = person_id,
    time = time,
    predictors = x,
    seed = 123
  )

  expect_true(".x_cwp" %in% names(result))
  expect_true(".x_cbp" %in% names(result))
  expect_equal(result$.x_cwp, c(-1, -1, 1, 1, -1, -1, 1, 1))
  expect_equal(
    attr(result, "dyadMLM")$temporal_decompositions,
    tibble::tibble(
      predictor = c("x", "x", "x"),
      component = c("raw", "cwp", "cbp"),
      column = c("x", ".x_cwp", ".x_cbp"),
      temporal_decomposition = c("none", "2l", "2l"),
      lag = c(0L, 0L, 0L)
    )
  )
})

test_that("prepare_dyad_data constructs multiple requested model column families", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2),
    person_id = c("A", "B", "C", "D"),
    x = 1:4
  )

  result <- prepare_dyad_data(
    data,
    dyad = dyad_id,
    member = person_id,
    predictors = x,
    model_types = c("apim", "dim"),
    temporal_decomposition = "none",
    seed = 123
  )

  expect_equal(attr(result, "dyadMLM")$model_types, c("apim", "dim"))
  expect_true(".x_actor" %in% names(result))
  expect_true(".x_partner" %in% names(result))
  expect_true(".x_dyad_mean_gmc" %in% names(result))
  expect_true(".x_within_dyad_dev" %in% names(result))
  expect_s3_class(attr(result, "dyadMLM")$apim_predictors, "tbl_df")
  expect_s3_class(attr(result, "dyadMLM")$dim_predictors, "tbl_df")
})

test_that("prepare_dyad_data rejects unsupported model types", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2),
    person_id = c("A", "B", "C", "D")
  )

  expect_error(
    prepare_dyad_data(
      data,
      dyad = dyad_id,
      member = person_id,
      model_types = "asdkfjakdfj"
    ),
    'Invalid value(s): "asdkfjakdfj".',
    fixed = TRUE
  )
})

test_that("prepare_dyad_data explains a data frame supplied twice", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2),
    person_id = c("A", "B", "C", "D"),
    x = c(1, 2, 3, 4)
  )

  # The extra data frame fills the first free argument after `data`.
  expect_error(
    data |> prepare_dyad_data(data, dyad = dyad_id, member = person_id),
    "`role` received a data frame instead of column names.",
    fixed = TRUE
  )

  expect_error(
    dplyr::mutate(data, y = x) |>
      prepare_dyad_data(
        data = data,
        dyad = dyad_id,
        member = person_id,
        role = NULL,
        time = NULL,
        predictors = x
      ),
    "`lag1_predictors` received a data frame instead of column names.",
    fixed = TRUE
  )
})

test_that("prepare_dyad_data validates short_colnames", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2),
    person_id = c("A", "B", "C", "D")
  )

  for (short_colnames in list(NA, c(TRUE, FALSE), "yes")) {
    expect_error(
      prepare_dyad_data(
        data,
        dyad = dyad_id,
        member = person_id,
        short_colnames = short_colnames
      ),
      "`short_colnames` must be `TRUE` or `FALSE`.",
      fixed = TRUE
    )
  }
})

test_that("prepare_dyad_data validates include_arbitrary_member_contrast", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2),
    person_id = c("A", "B", "C", "D")
  )

  for (include_arbitrary_member_contrast in list(NA, c(TRUE, FALSE), "yes")) {
    expect_error(
      prepare_dyad_data(
        data,
        dyad = dyad_id,
        member = person_id,
        include_arbitrary_member_contrast = include_arbitrary_member_contrast
      ),
      "`include_arbitrary_member_contrast` must be `TRUE` or `FALSE`.",
      fixed = TRUE
    )
  }
})

test_that("prepare_dyad_data can contrast members without changing distinguishability", {
  data <- data.frame(
    dyad_id = rep(1:2, each = 8),
    person_id = rep(rep(c("A", "B"), each = 4), 2),
    role = rep(rep(c("female", "male"), each = 4), 2),
    time = rep(1:4, 4)
  )

  without <- prepare_dyad_data(
    data,
    dyad = dyad_id,
    member = person_id,
    role = role,
    time = time,
    model_types = "none",
    seed = 123,
    include_arbitrary_member_contrast = FALSE
  )
  result <- prepare_dyad_data(
    data,
    dyad = dyad_id,
    member = person_id,
    role = role,
    time = time,
    model_types = "none",
    seed = 123
  )

  expect_false(".member_contrast_arbitrary" %in% names(without))
  expect_true(".member_contrast_arbitrary" %in% names(result))
  expect_equal(
    as.character(result$.composition_role),
    as.character(without$.composition_role)
  )
  expect_equal(result$.is_female, without$.is_female)
  expect_equal(result$.is_male, without$.is_male)
  expect_false(".is_exchangeable" %in% names(result))
  expect_equal(
    attr(result, "dyadMLM")$dyad_compositions,
    attr(without, "dyadMLM")$dyad_compositions
  )
  expect_equal(
    attr(result, "dyadMLM")$dyad_compositions$dyad_type,
    "distinguishable"
  )

  member_contrasts <- result |>
    dplyr::distinct(
      .data$dyad_id,
      .data$person_id,
      .data$.member_contrast_arbitrary
    )

  expect_equal(nrow(member_contrasts), 4L)
  expect_equal(
    sort(member_contrasts$.member_contrast_arbitrary[
      member_contrasts$dyad_id == 1
    ]),
    c(-1, 1)
  )
  expect_equal(
    sort(member_contrasts$.member_contrast_arbitrary[
      member_contrasts$dyad_id == 2
    ]),
    c(-1, 1)
  )

  generated <- dyad_generated_columns(attr(result, "dyadMLM"))
  member_contrast <- generated[
    generated$column_role == "member_contrast",
  ]
  expect_equal(nrow(member_contrast), 1L)
  expect_equal(member_contrast$column, ".member_contrast_arbitrary")

  qualified <- prepare_dyad_data(
    data,
    dyad = dyad_id,
    member = person_id,
    role = role,
    time = time,
    model_types = "none",
    short_colnames = FALSE,
    seed = 123,
    include_arbitrary_member_contrast = TRUE
  )
  expect_true(
    ".member_contrast_female_x_male_arbitrary" %in% names(qualified)
  )
  expect_false(any(grepl("male_x_female", names(qualified), fixed = TRUE)))
})

test_that("optional member contrasts respect generated-column collisions", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2),
    person_id = c("A", "B", "C", "D"),
    role = c("female", "male", "female", "male"),
    .member_contrast_arbitrary = 0,
    check.names = FALSE
  )

  expect_no_error(
    prepare_dyad_data(
      data,
      dyad = dyad_id,
      member = person_id,
      role = role,
      model_types = "none",
      include_arbitrary_member_contrast = FALSE
    )
  )
  expect_error(
    prepare_dyad_data(
      data,
      dyad = dyad_id,
      member = person_id,
      role = role,
      model_types = "none"
    ),
    "Generated-column collision for `.member_contrast_arbitrary`",
    fixed = TRUE
  )
})

test_that("prepare_dyad_data can set a distinguishable composition exchangeable for DIM", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2),
    person_id = c("A", "B", "C", "D"),
    role = c("female", "male", "female", "male"),
    x = c(1, 2, 3, 4)
  )

  result <- prepare_dyad_data(
    data,
    dyad = dyad_id,
    member = person_id,
    role = role,
    predictors = x,
    model_types = "dim",
    temporal_decomposition = "none",
    set_exchangeable_compositions = "male-female",
    seed = 123
  )

  expect_equal(attr(result, "dyadMLM")$dyad_compositions$dyad_type, "exchangeable")
  expect_true(paste0(dyad_retained_prefix, "is_exchangeable") %in% names(result))
  expect_true(
    paste0(dyad_retained_prefix, "member_contrast_arbitrary") %in% names(result)
  )
  expect_false(".member_contrast_female_x_male_arbitrary" %in% names(result))
  expect_true(".x_dyad_mean_gmc" %in% names(result))
  expect_true(".x_within_dyad_dev" %in% names(result))
})

test_that("prepare_dyad_data can pool exchangeable compositions for DIM", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2, 3, 3),
    person_id = c("A", "B", "C", "D", "E", "F"),
    role = c("female", "female", "male", "male", "female", "male"),
    x = c(1, 2, 3, 4, 5, 6)
  )

  result <- prepare_dyad_data(
    data,
    dyad = dyad_id,
    member = person_id,
    role = role,
    predictors = x,
    model_types = "dim",
    temporal_decomposition = "none",
    set_exchangeable_compositions = "female-male",
    pool_compositions = list(romantic_couples = c("female-female", "male-male", "female-male")),
    seed = 123
  )

  dyad_compositions <- attr(result, "dyadMLM")$dyad_compositions

  expect_equal(nrow(dyad_compositions), 1L)
  expect_equal(dyad_compositions$composition, "romantic_couples")
  expect_equal(dyad_compositions$dyad_type, "exchangeable")
  expect_equal(dyad_compositions$dyad_type_source, "mixed")
  expect_equal(
    dyad_compositions$pooled_from,
    "female_x_female, female_x_male, male_x_male"
  )
  expect_true(paste0(dyad_retained_prefix, "is_exchangeable") %in% names(result))
  expect_true(
    paste0(dyad_retained_prefix, "member_contrast_arbitrary") %in% names(result)
  )
  expect_false(".member_contrast_romantic_couples_arbitrary" %in% names(result))
  expect_true(".x_dyad_mean_gmc" %in% names(result))
  expect_true(".x_within_dyad_dev" %in% names(result))
})

test_that("prepare_dyad_data rejects pool names matching unpooled role labels", {
  data <- data.frame(
    dyad = rep(1:3, each = 2),
    member = rep(1:2, 3),
    role = c("A", "B", "C", "C", "D", "D"),
    x = 1:6
  )

  for (pool_name in c("A_x_B_A", "A_x_B_B", " A_x_B_A ")) {
    expect_error(
      prepare_dyad_data(
        data, dyad, member,
        role = role,
        predictors = x,
        pool_compositions = stats::setNames(
          list(c("C-C", "D-D")), pool_name
        ),
        seed = 1
      ),
      paste0(
        "Conflicting name(s): ", trimws(pool_name),
        ". Choose a different pool name."
      ),
      fixed = TRUE
    )
  }
})

test_that("prepare_dyad_data keeps pooled and unpooled role indicators separate", {
  data <- data.frame(
    dyad = rep(1:3, each = 2),
    member = rep(1:2, 3),
    role = c("A", "B", "C", "C", "D", "D"),
    x = 1:6
  )

  result <- prepare_dyad_data(
    data, dyad, member,
    role = role,
    predictors = x,
    pool_compositions = list(pooled = c("C-C", "D-D")),
    seed = 1
  )

  expect_equal(result$.is_A_x_B_A, c(1, 0, 0, 0, 0, 0))
  expect_equal(result$.is_A_x_B_B, c(0, 1, 0, 0, 0, 0))
  expect_equal(result$.is_pooled, c(0, 0, 1, 1, 1, 1))
})

test_that("prepare_dyad_data validates pool names against final role labels", {
  data <- data.frame(
    dyad = rep(1:3, each = 2),
    member = rep(1:2, 3),
    role = c("A", "B", "C", "C", "D", "D"),
    x = 1:6
  )

  filtered <- prepare_dyad_data(
    data, dyad, member,
    role = role,
    predictors = x,
    keep_compositions = c("C-C", "D-D"),
    pool_compositions = list(A_x_B_A = c("C-C", "D-D")),
    seed = 1
  )
  expect_equal(filtered$.is_exchangeable, rep(1, 4))

  exchangeable <- prepare_dyad_data(
    data, dyad, member,
    role = role,
    predictors = x,
    set_exchangeable_compositions = "A-B",
    pool_compositions = list(A_x_B_A = c("C-C", "D-D")),
    seed = 1
  )
  expect_equal(exchangeable$.is_A_x_B, c(1, 1, 0, 0, 0, 0))
  expect_equal(exchangeable$.is_A_x_B_A, c(0, 0, 1, 1, 1, 1))
})

test_that("prepare_dyad_data treats data without role as assumed exchangeable dyads", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2),
    person_id = c("A", "B", "C", "D")
  )

  result <- prepare_dyad_data(data, dyad = dyad_id, member = person_id, seed = 123)

  expect_false(".dy_raw_composition" %in% names(result))
  expect_true(is.factor(result$.composition))
  expect_true(is.factor(result$.composition_role))
  expect_true(paste0(dyad_retained_prefix, "is_exchangeable") %in% names(result))
  expect_false(".dy_diff" %in% names(result))
  expect_true(
    paste0(dyad_retained_prefix, "member_contrast_arbitrary") %in% names(result)
  )
  expect_false(".is_assumed_exchangeable" %in% names(result))
  expect_false(".member_contrast_assumed_exchangeable_arbitrary" %in% names(result))
  expect_equal(as.character(result$.composition), rep("assumed_exchangeable", 4))
  expect_equal(
    as.character(result$.composition_role),
    rep("assumed_exchangeable", 4)
  )
  expect_equal(
    attr(result, "dyadMLM")$dyad_compositions,
    tibble::tibble(
      composition = "assumed_exchangeable",
      dyad_type = "exchangeable",
      dyad_type_source = "assumed_no_role",
      pooled_from = NA_character_,
      n_dyads = 2L
    )
  )

  long_result <- prepare_dyad_data(
    data,
    dyad = dyad_id,
    member = person_id,
    short_colnames = FALSE,
    seed = 123
  )
  expect_true(".is_assumed_exchangeable" %in% names(long_result))
  expect_true(
    ".member_contrast_assumed_exchangeable_arbitrary" %in%
      names(long_result)
  )
  expect_false(
    paste0(dyad_retained_prefix, "is_exchangeable") %in% names(long_result)
  )
  expect_false(
    paste0(dyad_retained_prefix, "member_contrast_arbitrary") %in%
      names(long_result)
  )
})

test_that("prepare_dyad_data errors when setting compositions exchangeable without role", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2),
    person_id = c("A", "B", "C", "D")
  )

  expect_error(
    prepare_dyad_data(
      data,
      dyad = dyad_id,
      member = person_id,
      keep_compositions = "female-male",
      seed = 123
    ),
    "`keep_compositions` requires `role` to be supplied.",
    fixed = TRUE
  )

  expect_error(
    prepare_dyad_data(
      data,
      dyad = dyad_id,
      member = person_id,
      set_exchangeable_compositions = "female-male",
      seed = 123
    ),
    "`set_exchangeable_compositions` requires `role` to be supplied.",
    fixed = TRUE
  )
})

test_that("prepare_dyad_data errors when pooling compositions without role", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2),
    person_id = c("A", "B", "C", "D")
  )

  expect_error(
    prepare_dyad_data(
      data,
      dyad = dyad_id,
      member = person_id,
      pool_compositions = list(couples = "female-male"),
      seed = 123
    ),
    "`pool_compositions` requires `role` to be supplied.",
    fixed = TRUE
  )
})

test_that("prepare_dyad_data validates keep_compositions", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2),
    person_id = c("A", "B", "C", "D"),
    role = c("female", "male", "female", "male")
  )

  expect_error(
    prepare_dyad_data(
      data,
      dyad = dyad_id,
      member = person_id,
      role = role,
      keep_compositions = character()
    ),
    "`keep_compositions` must contain at least one dyad composition.",
    fixed = TRUE
  )

  expect_error(
    prepare_dyad_data(
      data,
      dyad = dyad_id,
      member = person_id,
      role = role,
      keep_compositions = list("female-male")
    ),
    "`keep_compositions` must be a character vector",
    fixed = TRUE
  )

  expect_error(
    prepare_dyad_data(
      data,
      dyad = dyad_id,
      member = person_id,
      role = role,
      keep_compositions = "female-female"
    ),
    "`keep_compositions` contains unknown dyad composition",
    fixed = TRUE
  )
})

test_that("prepare_dyad_data filters included compositions before finalizing metadata", {
  data <- data.frame(
    dyad_id = rep(1:3, each = 4),
    person_id = rep(c("A", "B", "A", "B"), times = 3),
    time = rep(c(1, 1, 2, 2), times = 3),
    role = c(
      rep(c("female", "female"), times = 2),
      rep(c("male", "male"), times = 2),
      rep(c("female", "male"), times = 2)
    )
  )

  result <- prepare_dyad_data(
    data,
    dyad = dyad_id,
    member = person_id,
    role = role,
    time = time,
    keep_compositions = c("female-female", "male-male"),
    seed = 123
  )

  expect_equal(unique(result$dyad_id), c(1L, 2L))
  expect_equal(attr(result, "dyadMLM")$n_dyads, 2L)
  expect_equal(nrow(result), 8L)

  dyad_compositions <- attr(result, "dyadMLM")$dyad_compositions
  dyad_compositions <- dyad_compositions[order(dyad_compositions$composition), ]

  expect_equal(
    dyad_compositions$composition,
    c("female_x_female", "male_x_male")
  )
  expect_equal(dyad_compositions$n_dyads, c(1L, 1L))
  expect_equal(levels(result$.composition), c("female_x_female", "male_x_male"))
  expect_equal(levels(result$.composition_role), c("female_x_female", "male_x_male"))
  expect_true(".is_female_x_female" %in% names(result))
  expect_true(".is_male_x_male" %in% names(result))
  expect_true(".member_contrast_female_x_female_arbitrary" %in% names(result))
  expect_true(".member_contrast_male_x_male_arbitrary" %in% names(result))
  expect_false(any(paste0(
    dyad_retained_prefix,
    c("is_exchangeable", "member_contrast_arbitrary")
  ) %in% names(result)))
  expect_false(any(grepl("female_x_male", names(result), fixed = TRUE)))

  expect_error(
    prepare_dyad_data(
      data,
      dyad = dyad_id,
      member = person_id,
      role = role,
      time = time,
      keep_compositions = "female-female"
    ),
    "`keep_compositions` must leave at least two complete dyads after filtering.",
    fixed = TRUE
  )
})

test_that("prepare_dyad_data filters before DIM compatibility checks", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2, 3, 3),
    person_id = c("A", "B", "C", "D", "E", "F"),
    role = c("female", "female", "female", "female", "male", "male"),
    x = c(1, 2, 3, 4, 5, 6),
    y = c(6, 5, 4, 3, 2, 1)
  )

  result <- prepare_dyad_data(
    data,
    dyad = dyad_id,
    member = person_id,
    role = role,
    predictors = x,
    model_types = "dim",
    temporal_decomposition = "none",
    keep_compositions = "female-female",
    seed = 123
  )

  meta <- attr(result, "dyadMLM")

  expect_equal(unique(result$dyad_id), c(1, 2))
  expect_equal(nrow(result), 4L)
  expect_equal(meta$n_dyads, 2L)
  expect_equal(meta$dyad_compositions$composition, "female_x_female")
  expect_equal(meta$dyad_compositions$dyad_type, "exchangeable")
  expect_equal(meta$dyad_compositions$n_dyads, 2L)
  expect_equal(levels(result$.composition), "female_x_female")
  expect_true(paste0(dyad_retained_prefix, "is_exchangeable") %in% names(result))
  expect_true(
    paste0(dyad_retained_prefix, "member_contrast_arbitrary") %in% names(result)
  )
  expect_false(".is_female_x_female" %in% names(result))
  expect_false(".member_contrast_female_x_female_arbitrary" %in% names(result))
  expect_false(any(grepl("male_x_male", names(result), fixed = TRUE)))
  expect_true(".x_dyad_mean_gmc" %in% names(result))
  expect_true(".x_within_dyad_dev" %in% names(result))
  expect_false(any(startsWith(names(result), ".y_")))
  expect_equal(meta$dim_predictors$predictor, "x")
})

test_that("prepare_dyad_data can filter, constrain, and pool in one call", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2, 3, 3, 4, 4),
    person_id = c("A", "B", "C", "D", "E", "F", "G", "H"),
    role = c("female", "female", "male", "male", "female", "male", "nonbinary", "nonbinary"),
    x = c(1, 2, 3, 4, 5, 6, 7, 8)
  )

  result <- prepare_dyad_data(
    data,
    dyad = dyad_id,
    member = person_id,
    role = role,
    predictors = x,
    model_types = "dim",
    temporal_decomposition = "none",
    keep_compositions = c("female-female", "male-male", "female-male"),
    set_exchangeable_compositions = "female-male",
    pool_compositions = list(
      romantic_couples = c("female-female", "male-male", "female-male")
    ),
    seed = 123
  )

  dyad_compositions <- attr(result, "dyadMLM")$dyad_compositions

  expect_equal(unique(result$dyad_id), c(1, 2, 3))
  expect_equal(nrow(result), 6L)
  expect_equal(attr(result, "dyadMLM")$n_dyads, 3L)
  expect_equal(nrow(dyad_compositions), 1L)
  expect_equal(dyad_compositions$composition, "romantic_couples")
  expect_equal(dyad_compositions$dyad_type, "exchangeable")
  expect_equal(dyad_compositions$dyad_type_source, "mixed")
  expect_equal(dyad_compositions$pooled_from, "female_x_female, female_x_male, male_x_male")
  expect_equal(dyad_compositions$n_dyads, 3L)
  expect_equal(levels(result$.composition), "romantic_couples")
  expect_false(any(grepl("nonbinary", names(result), fixed = TRUE)))
  expect_true(paste0(dyad_retained_prefix, "is_exchangeable") %in% names(result))
  expect_true(
    paste0(dyad_retained_prefix, "member_contrast_arbitrary") %in% names(result)
  )
  expect_false(".member_contrast_romantic_couples_arbitrary" %in% names(result))
  expect_true(".x_dyad_mean_gmc" %in% names(result))
  expect_true(".x_within_dyad_dev" %in% names(result))
  expect_equal(attr(result, "dyadMLM")$dim_predictors$predictor, "x")
})

test_that("prepare_dyad_data applies keep_compositions before constraining and pooling", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2, 3, 3),
    person_id = c("A", "B", "C", "D", "E", "F"),
    role = c("female", "female", "male", "male", "female", "male")
  )

  expect_error(
    prepare_dyad_data(
      data,
      dyad = dyad_id,
      member = person_id,
      role = role,
      keep_compositions = c("female-female", "male-male"),
      set_exchangeable_compositions = "female-male",
      seed = 123
    ),
    "`keep_compositions` filters out composition(s) that are later referenced by `set_exchangeable_compositions` or `pool_compositions`: female_x_male. Add them to `keep_compositions` or remove them from the later argument.",
    fixed = TRUE
  )

  expect_error(
    prepare_dyad_data(
      data,
      dyad = dyad_id,
      member = person_id,
      role = role,
      keep_compositions = c("female-female", "male-male"),
      pool_compositions = list(couples = c("female-female", "female-male")),
      seed = 123
    ),
    "`keep_compositions` filters out composition(s) that are later referenced by `set_exchangeable_compositions` or `pool_compositions`: female_x_male. Add them to `keep_compositions` or remove them from the later argument.",
    fixed = TRUE
  )
})

test_that("prepare_dyad_data rejects reserved dyadMLM columns", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2),
    person_id = c("A", "B", "C", "D"),
    .dy_composition = c("x", "x", "y", "y")
  )

  expect_error(
    prepare_dyad_data(data, dyad = dyad_id, member = person_id),
    "columns starting with `.dy_`",
    fixed = TRUE
  )
})

test_that("prepare_dyad_data rejects data that is already prepared", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2),
    person_id = c("A", "B", "C", "D")
  )

  prepared <- prepare_dyad_data(data, dyad = dyad_id, member = person_id, seed = 123)

  expect_error(
    prepare_dyad_data(prepared, dyad = dyad_id, member = person_id, seed = 123),
    "`data` has already been prepared by dyadMLM.",
    fixed = TRUE
  )
})

test_that("prepare_dyad_data rejects role labels containing the internal separator", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2),
    person_id = c("A", "B", "C", "D"),
    role = c("female", "non_x_binary", "female", "male")
  )

  expect_error(
    prepare_dyad_data(data, dyad = dyad_id, member = person_id, role = role),
    "or contain `_x_`, because dyadMLM joins role labels with `_x_`",
    fixed = TRUE
  )
})

test_that("prepare_dyad_data rejects role labels that could merge compositions", {
  # `a_x` with `b` and `a` with `x_b` would both be labelled `a_x_x_b`.
  data <- data.frame(
    dyad_id = rep(1:4, each = 2),
    person_id = 1:8,
    role = c("a_x", "b", "a_x", "b", "a", "x_b", "a", "x_b")
  )

  expect_error(
    prepare_dyad_data(data, dyad = dyad_id, member = person_id, role = role),
    "must not start with `x_`, end with `_x`, or contain `_x_`",
    fixed = TRUE
  )
  expect_error(
    prepare_dyad_data(data, dyad = dyad_id, member = person_id, role = role),
    "Offending value(s): a_x, x_b.",
    fixed = TRUE
  )

  # An `x` inside a label is fine.
  data$role <- rep(c("ex_wife", "taxi_driver"), 4)
  expect_no_error(suppressMessages(
    prepare_dyad_data(data, dyad = dyad_id, member = person_id, role = role)
  ))
})

test_that("prepare_dyad_data rejects empty role labels", {
  data <- data.frame(
    dyad_id = c(1, 1, 2, 2),
    person_id = c("A", "B", "C", "D")
  )

  for (roles in list(
    c("", "male", "female", "male"),
    c("female", "male", " \t", "male"),
    factor(c("", "male", "female", "male"))
  )) {
    data$role <- roles
    expect_error(
      prepare_dyad_data(data, dyad = dyad_id, member = person_id, role = role),
      "`role` values must not be empty or whitespace-only",
      fixed = TRUE
    )
  }
})

test_that("prepare_dyad_data infers compositions from sparse longitudinal roles", {
  data <- data.frame(
    dyad_id = c(1, 1, 1, 1, 2, 2, 2, 2),
    person_id = c("A", "B", "A", "B", "C", "D", "C", "D"),
    role = c("female", "male", NA, NA, "female", "male", NA, NA),
    time = c(1, 1, 2, 2, 1, 1, 2, 2)
  )

  result <- prepare_dyad_data(
    data,
    dyad = dyad_id,
    member = person_id,
    role = role,
    time = time
  )

  expect_equal(as.character(result$.composition), rep("female_x_male", 8))
  expect_equal(
    as.character(result$.composition_role),
    rep(c("female_x_male_female", "female_x_male_male"), 4)
  )
  expect_true(all(
    paste0(dyad_retained_prefix, c("is_female", "is_male")) %in% names(result)
  ))
  expect_false(any(c(
    ".is_female_x_male_female",
    ".is_female_x_male_male"
  ) %in% names(result)))
})

test_that("leading and trailing spaces in role values are removed", {
  data <- data.frame(
    dyad = rep(1:3, each = 2),
    member = rep(1:2, 3),
    role = c(" mother ", " father ", "mother", "father ", "mother", "mother "),
    x = 1:6
  )

  expect_message(
    prepared <- prepare_dyad_data(
      data, dyad, member,
      role = role, predictors = x
    ),
    "Removed leading and trailing spaces from `role` values.",
    fixed = TRUE
  )
  expect_equal(prepared$role, trimws(data$role))

  # Labels that differ only by such spaces are one role.
  expect_setequal(
    attr(prepared, "dyadMLM")$dyad_compositions$composition,
    c("father_x_mother", "mother_x_mother")
  )

  # The supplied values can still be used to name the roles.
  dsm <- suppressMessages(prepare_dyad_data(
    data, dyad, member,
    role = role, predictors = x, keep_compositions = "father_x_mother",
    model_types = "dsm", dsm_role_order = c(" mother ", " father ")
  ))
  expect_equal(attr(dsm, "dyadMLM")$dsm_role_order, c("mother", "father"))

  # Factor levels are trimmed and merged.
  factor_prepared <- suppressMessages(prepare_dyad_data(
    transform(data, role = factor(role)), dyad, member,
    role = role, predictors = x
  ))
  expect_equal(levels(factor_prepared$role), c("father", "mother"))

  # Clean role values give no such message.
  expect_no_message(
    prepare_dyad_data(
      transform(data, role = trimws(role)), dyad, member,
      role = role, predictors = x
    ),
    message = "leading and trailing spaces"
  )
})
