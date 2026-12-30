# Vector benchmarks

Run from the package root:

```sh
dart run benchmark/vector_benchmark.dart
dart run benchmark/vector_benchmark.dart --large
```

The normal run covers 100×384, 1,000×384, 1,000×768 and 1,000×1536.
`--large` additionally covers 10,000×384 and 10,000×1536. These benchmarks
are separate from normal tests and are not automatically run by CI.

Each case creates a temporary on-disk SQLite database with DELETE journal and
`synchronous=FULL`. Random vectors use seed 42, components in [-1, 1), and cosine
distance. Metadata contains category/ordinal. Individual inserts each commit a
transaction; the batch is one prepared-statement transaction. Input generation
is outside the measurements; validation, Float32 encoding, SQL and commits are
included. The table is cleared between individual and batch insertion.

Search uses one warm-up followed by five complete exact scans for each K; the
median is reported. This is a Dart JIT run, in case order shown by the JSON
output, without forced GC or cache flushing. Results include all candidates,
metadata and deterministic ranking; embeddings are omitted from hits. Files are
measured after closing, without VACUUM, so reported sizes include any reusable
pages from the insertion phase. No metadata-filter measurement exists because
candidate filtering is deferred.

`rssBytes` is a process RSS snapshot after each case; `processLifetimePeakRssBytes`
is the OS-reported high-water mark **for the entire benchmark process**. Neither
isolates search allocations: input datasets, JIT code, SQLite caches and retained
heap capacity contribute. This is not a measurement of O(K) heap space.

## Recorded run

See `results/macos-arm64.jsonl` and the table below. This section is populated
from actual benchmark output; timings are observational, not latency guarantees.

Recorded 2026-12-30 on Apple M1, 8 cores, 16 GiB RAM, macOS 27.2.1 ARM64,
Flutter 3.50.3, Dart 3.14.3 JIT, sqlite3 package 3.9.3 / SQLite 3.54.1.
SDK, dependencies and native SQLite were already built. No other verification
commands were intentionally run concurrently with this final benchmark, but
normal desktop applications remained open; power, scheduling and thermal state
were not controlled. Timing variability was substantial, so these figures are
not a stable throughput baseline. In particular, K=10 need not measure slower
than K=5. The complete final run is retained without selecting faster samples
or reducing candidate counts.

| Records | Dimensions | Individual inserts total (ms) | Batch insert (ms) | Top-5 median (ms) | Top-10 median (ms) | Database (MiB) | RSS snapshot (MiB) |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 100 | 384 | 257.33 | 11.81 | 6.38 | 3.00 | 0.22 | 250.70 |
| 1,000 | 384 | 1385.48 | 20.45 | 10.64 | 7.52 | 2.00 | 283.89 |
| 1,000 | 768 | 1150.11 | 28.75 | 14.66 | 14.57 | 3.96 | 288.84 |
| 1,000 | 1,536 | 1110.38 | 53.83 | 23.03 | 20.17 | 7.86 | 298.50 |
| 10,000 | 384 | 28737.48 | 419.44 | 133.20 | 519.04 | 19.77 | 152.09 |
| 10,000 | 1,536 | 20065.24 | 941.29 | 351.38 | 313.26 | 78.40 | 554.53 |

The process-lifetime peak RSS at the end was 577.06 MiB. Raw byte counts and per-case high-water readings are in the JSONL.
