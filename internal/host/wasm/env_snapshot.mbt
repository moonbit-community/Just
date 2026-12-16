///|
/// RC2's core/env decodes Unix values lossily. Recover the original bytes
/// only for ambiguous values, using the same owned snapshot as core/env.
/// https://github.com/moonbitlang/moon/blob/454d7df/crates/moonrun/docs/dev/core-environment-abi.md
fn non_unicode_value(key : String, value : String) -> Bytes? {
  guard !(@async.platform is Windows) && value.contains("�") else {
    return None
  }
  let name = @utf8.encode(key)
  let snapshot = read_env_snapshot(name, name.length())
  guard !snapshot.is_null() else { return None }
  defer snapshot.free()
  let size = snapshot.length()
  guard size >= 0 else { abort("environment value too large") }
  let bytes = Bytes::make(size, 0)
  snapshot.copy(0, bytes, 0, size)
  ignore(@utf8.decode(bytes)) catch {
    _ => return Some(bytes)
  }
  None
}

///|
priv struct EnvSnapshot(UInt64)

///|
#unsafe_skip_stub_check
#borrow(name)
fn read_env_snapshot(name : Bytes, length : Int32) -> EnvSnapshot = "moonbitlang/core" "env/get_env_var"

///|
#unsafe_skip_stub_check
fn EnvSnapshot::is_null(self : EnvSnapshot) -> Bool = "moonbitlang/async" "c_buffer/is_null"

///|
#unsafe_skip_stub_check
fn EnvSnapshot::length(self : EnvSnapshot) -> Int32 = "moonbitlang/async" "c_buffer/length"

///|
#unsafe_skip_stub_check
#borrow(dst)
fn EnvSnapshot::copy(
  self : EnvSnapshot,
  offset : Int32,
  dst : Bytes,
  start : Int32,
  length : Int32,
) -> Unit = "moonbitlang/async" "c_buffer/blit_from_c"

///|
#unsafe_skip_stub_check
fn EnvSnapshot::free(self : EnvSnapshot) -> Unit = "moonbitlang/async" "c_buffer/free"
