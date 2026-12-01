# Contributing

Small, evidence-backed changes are welcome. Please open an issue before adding
a new allocator family: `goosemem` extracts memory policies demonstrated by
real Goose consumers rather than trying to be a general heap.

## Verify a change

The pinned baseline is Goose v2026.4 and Bend 2.0.40. With both executables on
`PATH`, run:

```sh
make verify
make audit
make bench
```

`make verify` is required. Audit output should be reviewed when a change adds
dynamic indexing, slices, or data stacks. Benchmarks are comparative local
signals, not portable performance promises; report the machine and all raw
results when proposing a performance claim.

Every contract change should update the Bend model, the independent acceptance
oracle, the README, and the changelog. New failure paths should be atomic and
observable. Keep generated binaries and toolchain caches out of commits.

By contributing, you agree that your contribution is licensed under the MIT
License.
