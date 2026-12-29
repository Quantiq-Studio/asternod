# Performance verification

Use disposable repositories when profiling Git operations. Do not fetch, scan real repositories, or run the optional assistant on real code during benchmarks.

## Offline model

Run `python3 scripts/benchmark-local-ai.py --runs 3` on macOS, with the optional Asternod model and llama.cpp already installed. This opt-in benchmark verifies the pinned model hash, uses one synthetic diff, alternates baseline and adaptive settings, and reports the median of peak RSS, physical footprint, elapsed time and summed user/system CPU time. No download, API or repository access occurs. Model mmap pages and macOS memory accounting differ, so RSS and peak footprint are reported separately.

Example measurement, Apple Silicon (10 logical CPUs), Qwen2.5-Coder 1.5B Q4_K_M with llama.cpp 1.2.0, three runs per setting:

| Configuration | Peak RSS (MiB) | Peak footprint (MiB) | Elapsed (s) | CPU (s) |
| --- | ---: | ---: | ---: | ---: |
| 32768 context, automatic threads | 2135.62 | 994.06 | 1.12 | 0.67 |
| Adaptive 2048 context, four threads | 1295.75 | 155.99 | 1.04 | 0.57 |

The generated messages were identical in this seeded synthetic case. Larger inputs receive a larger context; maximum-context generations will not realize the same reduction. These are measurements of the engine child process, not total system RAM, and are not universal timing guarantees. Normal settings never download or run model inference without an explicit user action.
