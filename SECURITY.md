# Security Policy

MoonJust is distributed as a MoonBit executable. Security fixes are developed
on the repository's active branch and verified with the same behavior tests as
all other changes.

## Reporting a vulnerability

Do not open a public issue for a suspected command-injection, path-escape,
secret-disclosure, cache-poisoning, or process-isolation vulnerability. Use
GitHub's private vulnerability reporting for this repository. If that feature
is unavailable, contact a repository owner privately before disclosure.

Include the MoonJust commit, target, OS/architecture, minimal justfile, command,
and observed side effects. Remove credentials and unrelated environment data.

## Execution boundary

A justfile is executable code. MoonJust's Wasm target uses filesystem and
process capabilities provided by the host. A spawned process runs outside
the parent `moonrun` policy. Review unfamiliar justfiles and use an
operating-system or container sandbox when isolation is required.
