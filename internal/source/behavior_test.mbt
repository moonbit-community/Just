///|
test "source tracks utf8 positions and line spans" {
  let source = @source.Source::from_text(
    @source.SourceId::new(703),
    "fixture",
    "a\n猫\n",
  )
  assert_eq(source.line_count(), 3)
  assert_eq(source.line_text(2), "猫")
  let position = source.locate(2)
  assert_eq(position.line(), 2)
  assert_eq(position.byte_column(), 0)
  assert_eq(position.scalar_column(), 0)
}

///|
test "source reports the byte offset of the first invalid UTF-8 sequence" {
  let cases = [
    (b"\xff", 0),
    (b"\xc3\xa9\xc2!", 2),
    (b"a\xe7\x8c\xab\x80\xff", 4),
    (b"ab\xe2\x82", 2),
    (b"a\xf0\x9f\x98\x80\xed\xa0\x80", 5),
  ]
  for (bytes, expected) in cases {
    try
      @source.Source::from_bytes(@source.SourceId::new(704), "fixture", bytes)
    catch {
      InvalidUtf8(offset~) => assert_eq(offset, expected)
      error => fail("unexpected source error: \{Repr(error)}")
    } noraise {
      _ => fail("expected invalid utf8")
    }
  }
}
