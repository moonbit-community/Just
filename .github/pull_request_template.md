## Scope

- Issue/compatibility case:
- Upstream `just` behavior and source:
- Target/OS matrix:

## Change

- Design and alternatives:
- Binary behavior and compatibility impact:
- Dependency, security, and performance impact:

## Verification

- [ ] `moon fmt --check`
- [ ] `moon check --target wasm --deny-warn`
- [ ] `moon test --target wasm` and `moon test --target native` (test tools only)
- [ ] Release Wasm built and relevant [host and cache contracts](https://github.com/moonbit-community/Just/blob/main/CONTRIBUTING.md#local-checks) run
- [ ] Relevant differential tests
- [ ] `moon info` reviewed
- [ ] Relevant differential cases updated only when behavior is intentionally changed
