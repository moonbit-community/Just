# Wasm host limits

Rechecked on 2026-12-16 with MoonBit 1.0 RC2 (`ca74ebe6d`), moonrun
`0.1.20261207` (`454d7df`) and just 1.59.0 on Linux arm64 and macOS arm64.
The release CLI uses public MoonBit APIs with one exception. [CI](../../../.github/workflows/ci.yml)
allows the [environment adapter](../../../internal/host/wasm/env_snapshot.mbt)
to use the five snapshot imports already used by core/env. Remove this adapter
when the public API exposes the original value bytes.

On Unix, the native runtime preserves the bytes of the [working directory](https://github.com/moonbitlang/moonbit-native-runtime/blob/4d24a89/env.c#L434-L472)
and [individual environment values](https://github.com/moonbitlang/moonbit-native-runtime/blob/4d24a89/env.c#L617-L663).
[Moonrun environment snapshots](https://github.com/moonbitlang/moon/blob/454d7df/crates/moonrun/docs/dev/core-environment-abi.md)
do the same. The CLI validates ambiguous environment values with this API.
The working directory still uses the public string API.

## Invocation directory

The upstream test `non_unicode::non_unicode_invocation_directory_is_an_error`
starts just inside a directory whose last component ends with the byte `ff`.
On Linux arm64, just 1.59.0 exits 1 and prints the current path with the
invalid byte rendered as U+FFFD. MoonJust aborts with status 134.
[Upstream test](../upstream/just-1.59.0/source/tests/non_unicode.rs)

[`@env.current_dir()`](https://github.com/moonbitlang/core/blob/f89e168/env/env_wasm.mbt#L76-L87)
still uses a [legacy string conversion](https://github.com/moonbitlang/moon/blob/454d7df/crates/moonrun/src/unstable_api/filesystem.rs#L197-L204)
that unwraps a failed UTF-8 conversion. A Wasm probe using moonrun's
`env/current_dir` snapshot read the suffix `ff` in the invalid directory and
`ef bf bd` in the valid directory. Strict decoding rejected only the first.

To reproduce on Linux, set `JUST159` and `WASM` to absolute paths to the
official binary and the release Wasm. Run each program in the same directory.

```sh
root=$(mktemp -d)
bad=$(printf 'foo\377')
valid=$(printf 'foo\357\277\275')
mkdir "$root/$bad" "$root/$valid"
printf 'foo:\n echo bar\n' > "$root/$valid/justfile"
(cd "$root/$valid" && "$JUST159")
(cd "$root/$valid" && moonrun "$WASM")
(cd "$root/$bad" && "$JUST159")
(cd "$root/$bad" && moonrun "$WASM")
```

Both programs execute the recipe inside the valid U+FFFD directory.
An unrelated directory entry with invalid bytes also permits normal recipe
discovery and execution. The Linux differential job exercises that case
under its own identity. [Sibling-file fixture](../../differential/cases/upstream-non-unicode-sibling)

## Directory builtins

The upstream `dir_not_unicode` unit test supplies invalid bytes to the
directory lookup helper. To exercise that path through the official CLI on
Linux, create a justfile containing `value := config_directory()` and run the
commands below from its directory.

```sh
XDG_CONFIG_HOME="/tmp/$(printf 'foo\377')" "$JUST159" --evaluate value
XDG_CONFIG_HOME="/tmp/$(printf 'foo\377')" moonrun "$WASM" -- --evaluate value
```

On Linux, expect exit 1 and a diagnostic highlighting the call. The same
path ending in a literal U+FFFD must succeed. macOS derives this directory
from `HOME` and ignores `XDG_CONFIG_HOME`. The CLI reports the full derived
path in that case, including the `Library/Application Support` suffix.
[Upstream directory helper test](../upstream/just-1.59.0/source/src/function.rs#L876)

## Unix environment values

[Single lookup](https://github.com/moonbitlang/core/blob/f89e168/env/env_moonrun.mbt#L16-L41)
and [WASI enumeration](https://github.com/moonbitlang/moon/blob/454d7df/crates/moonrun/src/wasi/mod.rs#L273-L283)
both render `ff` and `ef bf bd` as U+FFFD. Starting in 0.1.2 the adapter
reads the original bytes when that character occurs and retains invalid
values separately. Only a consumer requiring text reports an error.
[Environment functions](../upstream/just-1.59.0/source/src/function.rs#L313-L333)
and [cache selection](../upstream/just-1.59.0/source/src/recipe.rs#L590-L600)
use different upstream diagnostics. Byte requests and child processes
preserve the original bytes. Inheriting a raw value while removing another
variable requires `/usr/bin/env -u` on Unix.

The [environment and cache checks](../../cache_contract.mbtx) exercise
literal U+FFFD, invalid bytes, unset and empty keys, dotenv precedence,
child inheritance, unexports and directory diagnostics.

## In-place formatting

The [file API](https://github.com/moonbitlang/core/blob/f89e168/async/fs/pkg.generated.mbti)
supports exclusive creation, chmod and rename. Neither the
[native stat fields](https://github.com/moonbitlang/moonbit-native-runtime/blob/4d24a89/fs.c#L402-L412)
nor the [moonrun stat fields](https://github.com/moonbitlang/moon/blob/454d7df/crates/moonrun/src/filesystem/job/stat.rs#L36-L47)
include permission bits. Access checks cannot recover the owner's, group's
and other users' separate bits. On Linux, just reformatted a file with mode
`0751` and kept that mode. MoonJust refused the edit and left the contents
and mode intact. The three format differences still require a mode getter
or an atomic replacement operation that preserves permissions.

## Host information and recursive execution

Without the [launcher inputs](../../compat/execution.mbt#L40-L56), direct
moonrun invocations on Linux failed to evaluate `arch()`, `num_cpus()`,
`just_pid()` and `just_executable()`. The PID is available inside
[`core/async/internal`](https://github.com/moonbitlang/core/blob/f89e168/async/internal/env_util/env_util.mbt#L16-L27).
The [executable snapshot](https://github.com/moonbitlang/moon/blob/454d7df/crates/moonrun/docs/dev/current-exe-semantics.md)
returned the loaded `.wasm` path on Linux and macOS. Running it recursively
still requires a [launcher](../../wasm_reentry/main.mbt) that supplies moonrun
and the module path.

## Signals

On Linux and macOS, child SIGTERM produced `-15` and a normal exit of 143
produced `143` in the [process API](https://github.com/moonbitlang/core/blob/f89e168/async/process/process.mbt#L213-L230).
The [chooser](../upstream/just-1.59.0/source/tests/choose.rs#L423-L428) and
three [recipe diagnostics](../upstream/just-1.59.0/source/tests/no_exit_message.rs#L268-L311)
matched just on exit status, stdout and stderr in manual probes.

For [parent interruption](../upstream/just-1.59.0/source/tests/signals.rs#L71-L117),
sending SIGINT to the CLI after 500 ms produced status 130 for just's
`interrupt_line` and 0 for `continue_default_line`. The supervising process
observed termination by SIGINT (`-2`) for MoonJust in both cases. The
[signal API](https://github.com/moonbitlang/core/blob/f89e168/async/signal/pkg.generated.mbti)
configures global cancellation. It provides no per-signal event stream for
selective forwarding or continuation. The 21 exclusions remain unchanged.

## Propagating a Windows exit code with the high bit set

On the Windows CI host, a recipe that ran `exit /b -65536` through
`cmd.exe /c` produced the same diagnostic in both CLIs, including
`exit code -65536`. The official process returned -65536. The MoonJust
process returned 1. [Windows run](https://github.com/moonbit-community/Just/actions/runs/44465470018/job/135362403665)

The guest calls [`@env.exit(Int32)`](https://github.com/moonbitlang/core/blob/f89e168/env/env_wasip1.mbt#L128)
with the child's exit code. The linear-memory Wasm backend routes this call
through [WASI `proc_exit`](https://github.com/moonbitlang/moon/blob/454d7df/crates/moonrun/src/wasi/mod.rs#L1494-L1499),
which converts a value above `i32::MAX` to 1. A standalone Wasm program
calling `@env.exit(-65536)` returned 1 on both Unix hosts. The separate
[unstable signed exit import](https://github.com/moonbitlang/moon/blob/454d7df/crates/moonrun/src/unstable_api.rs#L286-L292)
returned the expected low byte on Unix (0 for -65536 and 255 for -1).
The public path still needs to preserve all 32 bits. The
[Windows differential check](https://github.com/moonbit-community/Just/actions/runs/49701749718/job/153100851076)
confirmed this difference on 2026-12-16. Follow [#87](https://github.com/moonbit-community/Just/issues/87).

The Windows fixture runs both binaries and also verifies the recorded upstream
status and outputs. Only the -65536 to 1 status difference is accepted. An
upstream runtime fix will make this expectation fail and signal that it can be
removed. This supplemental fixture has no ID in the pinned upstream test list.
[Fixture](../../differential/cases/windows-negative-exit-code)
