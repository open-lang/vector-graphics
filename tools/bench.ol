// tools/bench.ol: the budgets, measured: flattening 10,000 cubics
// at tolerance 0.25 (budget 5 ms), and a 10,000-cubic path's bounds,
// length and a fill hit test.
//
//   olang tools/bench.ol
use index { path_from_segments, Move, Cubic, flatten_path, path_bounds, path_length, fill_contains }

/// How many cubics the measured path has.
let CUBIC_COUNT = 10000

/// How far across each cubic of the measured path goes.
let CUBIC_SPAN = 10.0

/// The tolerance the budgets are set at.
let BENCH_TOLERANCE = 0.25

/// How many timed runs each measure is the mean of.
let TIMED_RUNS = 5

fn path_of_cubics(count) = {
    let mut segments = [Move(0.0, 0.0)]
    for i in range(0, count) {
        let x = to_float(i) * CUBIC_SPAN
        segments = segments + [Cubic(x + 3.0, 40.0, x + 7.0, -40.0, x + CUBIC_SPAN, 0.0)]
    }
    path_from_segments(segments)
}

fn print_timing(label, budget_ms, work) = {
    let _warm = work()
    let started_ms = time.now_ms()
    for _i in range(0, TIMED_RUNS) { let _result = work() }
    let mean_ms = to_float(time.now_ms() - started_ms) / to_float(TIMED_RUNS)
    let budget_note = if budget_ms == () => ""
        else if mean_ms <= budget_ms => `  (budget ${budget_ms} ms: within)`
        else => `  (budget ${budget_ms} ms: OVER)`
    println(`${label}: ${mean_ms} ms${budget_note}`)
}

let cubics_path = path_of_cubics(CUBIC_COUNT)
print_timing("flatten 10,000 cubics at 0.25", 5.0, () => flatten_path(cubics_path, BENCH_TOLERANCE))
print_timing("bounds of 10,000 cubics", (), () => path_bounds(cubics_path))
print_timing("length of 10,000 cubics", (), () => path_length(cubics_path, BENCH_TOLERANCE))
print_timing("a fill hit test on 10,000 cubics", (), () => fill_contains(cubics_path, (5.0, 5.0), "nonzero", BENCH_TOLERANCE))
