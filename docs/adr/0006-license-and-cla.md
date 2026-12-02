# ADR 0006: GPL-3.0-only with a contributor license agreement

Status: Accepted (2026-12-02). The license model was decided by the
project owner in KICKOFF section 1; this ADR records it and its mechanics.

## Context

- The same app is open source and sold on the Mac App Store, where the
  paid copy buys convenience, signed builds and updates.
- The App Store terms of use are widely held, by the FSF among others, to
  add restrictions that GPL-3.0 does not allow. The maintainer can only
  ship the code there safely if they hold the rights to all of it, or a
  license to it under other terms.

## Decision

- The project is licensed **GPL-3.0-only** (SPDX `GPL-3.0-only`).
  `LICENSE` holds the verbatim license text, copied from the FSF text
  shipped with GNU coreutils, not retyped. Three independent copies on the
  build machine had the same checksum (MD5
  `1ebbd3e34237af26da5dc08a4e440464`).
- Every contribution requires acceptance of [`CLA.md`](../../CLA.md).
  Contributors keep their copyright and grant the maintainer a broad
  license, including the right to distribute the contribution under other
  terms, such as the App Store build. Acceptance is a statement in the pull
  request, as described in `CONTRIBUTING.md`.
- No third-party runtime dependencies. Build-time tools must be
  GPL-compatible (XcodeGen and SwiftLint are MIT; `swift format` is
  Apache-2.0 and ships with the toolchain).
- No per-file license headers. The root `LICENSE` and the README cover
  the repository.

## Consequences

- Anyone may build, change and share the app under GPL-3.0. The
  maintainer may also sell it on the App Store.
- Contributions without an accepted CLA cannot be merged. This raises the
  bar for drive-by fixes a little.
- The CLA text is not legal advice. Have it reviewed before the first
  outside contribution is merged.
