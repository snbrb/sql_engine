# SQL Engine 2.3.0 release checks

Release date: 2026-12-30. Previous published version: 2.2.0.

## Included

Optional persistent vector collections and exact nearest-neighbour search,
Float32 BLOBs and JSON metadata, three distance metrics, atomic batches,
real-embedding Flutter examples, benchmarks, upgrade fixtures and developer
and API guides. Existing public APIs remain available. No package dependency was
added for vector search; HTTP/Python inference requirements belong only to the
optional example tooling.

## Validation

- 244 package tests passed, including the existing million-row stress suite.
- 24 example tests passed, including the real-embedding UI and ranking checks.
- Root `dart analyze --fatal-infos` found no issues.
- Formatting of library, test, example, benchmark and tool Dart files passed.
- Both the handcrafted CLI and bundled real-embedding verifier ran successfully.
- Eight real-embedding sample questions matched independent NumPy rankings
  after an on-disk close/reopen. Fresh inference and a new browser question were
  verified during feature development; model/runtime provenance is recorded in
  the verification report.
- Categorized API docs generated with `dart doc --validate-links`, with zero
  warnings or errors, and all linked guide topics were checked in the output.
- Publication dry run checks the complete archive before upload. Generated
  builds, local caches, credentials and model weights are excluded.

Example analysis retains the existing Flutter Material import convention;
the installed Flutter 3.50 SDK reports informational deprecations for those
imports. No diagnostics are suppressed. macOS ARM64 VM and Chrome behavior were
verified; other device/browser environments and minimum SDK combinations were
not exercised. See the guides for calling-isolate/exact-scan limits and deferred
metadata filtering/native acceleration/ANN work.

Publication status is verified from pub.dev after upload, independently of this
pre-publication source record. Git pushes are separate from publishing the
package and were not requested by this release instruction.
