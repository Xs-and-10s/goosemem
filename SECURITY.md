# Security policy

## Supported versions

While `goosemem` is pre-1.0, only the latest tagged release and the default
branch receive fixes. Pin an exact tag and review release notes before updating.

## Reporting a vulnerability

Please use GitHub's private vulnerability reporting for this repository. If
that facility is unavailable, open an issue containing no exploit or sensitive
detail and ask the maintainers for a private contact channel.

Useful reports identify the affected API and version, the violated memory or
identity invariant, a minimal reproducer, and the expected impact. Examples
include bounds bypass, stale-handle resolution, forged authority accepted by a
supported constructor path, failure that partially mutates state, or a mismatch
between the documented contract and the Goose implementation.

The package provides deterministic policy checks, not an isolation boundary
against malicious in-process Goose code. Goose currently exposes struct fields;
callers that directly forge package values or mutate owners behind the API are
outside the supported threat model. Bend proves pure models, while independent
tests bridge those models to the implementation operationally; neither claim is
a formal proof of the compiled binary.
