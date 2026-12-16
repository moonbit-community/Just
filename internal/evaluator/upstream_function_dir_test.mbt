///|
test "upstream function::tests::dir_not_found" {
  try eval_upstream_context_function("runtime_directory()") catch {
    error => assert_eq(error.message(), "runtime directory not found")
  } noraise {
    _ => fail("expected a missing runtime directory")
  }
}

///|
test "upstream function::tests::dir_not_unicode" {
  let expression = @parser.parse_expression(
    @source.Source::from_text(
      @source.SourceId::new(709),
      "expr",
      "home_directory()",
    ),
  )
  let home = @path.PathValue::new("���", Unix)
  let context = @evaluator.EvaluationContext::new(home_directory=home)
  assert_eq(
    @evaluator.evaluate_with_context(expression, context).to_string(),
    "���",
  )
  context.non_unicode_directories.insert("home")
  try @evaluator.evaluate_with_context(expression, context) catch {
    error =>
      assert_eq(
        error.message(),
        "home directory is not valid unicode: `���`",
      )
  } noraise {
    _ => fail("expected a non-Unicode directory error")
  }
}
