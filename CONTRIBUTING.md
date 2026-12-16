# Contributing to MoonJust

MoonJust ships as [`cli/just`](https://mooncakes.io/docs/cli/just). The root
package builds the Wasm executable. Production packages live in `internal/`.
Native builds are used for the test and benchmark tools.

## Local checks

```sh
moon update
moon info
moon fmt
moon check --target wasm --deny-warn
moon check --target native --deny-warn
moon test --target wasm
moon test --target native
moon build --release --target wasm .
moonrun _build/wasm/release/build/just.wasm -- --version

# Run these on Linux or macOS after building the release Wasm
moon run tests/wasm_contract.mbtx
moon run tests/cache_contract.mbtx
```

Behavior changes require focused MoonBit tests. Cross-platform or compatibility
changes should be exercised with the runners in `tests`. Tests compare
observable output, status, filesystem effects, environment, stdin behavior,
and host policy; they do not assert package names, file layout, or source
implementation details.

For official compatibility, install `just 1.59.0` on PATH and run the
[local comparison](tests/compatibility/README.md#run-locally). Add a real fixture,
expected result, and upstream source anchor for each new upstream case. Do not
use a test name to synthesize an unrelated justfile, and do not use an
unbounded regex when a deterministic byte comparison is possible. Date/time
outputs must be normalized or regenerated deliberately; stale snapshots are
not compatibility evidence.

## Continuous integration

Two workflows run on pull requests, merge groups and pushes to `main`.

- **Check, build and test** checks formatting, interfaces, source boundaries
  and both build targets on Linux. It runs the native tool tests and the
  Wasm and cache contracts, including invalid Unix environment bytes.
  Direct host imports are confined to the
  [environment snapshot adapter](internal/host/wasm/env_snapshot.mbt).
- **Upstream differential** runs one release Wasm on Linux, macOS and Windows
  against just 1.59.0. The aggregate check retains the historical name
  `just 1.57 differential` for branch protection. See the
  [report schema](tests/compatibility/README.md#reading-a-coverage-report)
  for the difference between CLI comparisons, indexed assertions and smoke tests.

## Releases

Update `moon.mod`, the [CLI version](internal/application/version.mbt), the
version assertion, the stdout digest for `01-version` in
[`cases.toml`](tests/differential/cases.toml), the README and the changelog
together. Compute the digest from the release CLI's actual stdout, including
the trailing newline.

Run `moon publish --dry-run` with the publishing account before merging. Once
CI passes and the PR merges, check out the merged revision and run
`moon publish`. Use `moon view cli/just` to check the registered version and
repository. Then run the [published package checks](tests/compatibility/README.md#verify-a-published-package)
and dispatch [MoonX release verification](.github/workflows/moonx-release.yml)
on the revision declaring that version.

## Implementation notes

The [paired Wasm benchmarks](tests/benchmark/PR80_EVIDENCE.md#reproduction)
reproduce a historical measurement with their own toolchain and just version.

Keep the phase boundaries explicit: project loading returns a snapshot,
planning returns an execution plan, and runtime executes only that plan.
