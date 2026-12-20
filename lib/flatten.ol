//! Flattening: a path as polylines within a tolerance.
//!
//! Each curve is cut into as many straight pieces as Wang's formula says
//! keep it within the tolerance of the curve, so a tight bend gets more
//! pieces than a gentle one.

use lib.path { Seg, Move, Line, Quad, Cubic, Close }

type Polyline = { points: [(Float, Float)], closed: Bool }

/// The default tolerance, in the path's units (a quarter of a pixel).
share let DEFAULT_TOLERANCE = 0.25

/// The smallest tolerance flattening works to: a smaller one asked for is
/// raised to this.
let SMALLEST_TOLERANCE = 1e-6

/// The most straight pieces one curve is cut into.
let MOST_PIECES = 1000

// Wang's formula for a curve of degree n: it stays within the tolerance
// when cut into sqrt(n·(n − 1)/8 · second difference / tolerance) pieces.
// These are n·(n − 1)/8 for a quadratic (n = 2) and a cubic (n = 3).
let QUAD_WANG_FACTOR = 0.25
let CUBIC_WANG_FACTOR = 0.75

/// The path's subpaths as polylines, each within `tolerance` of the path.
share fn flatten_path(path, tolerance = DEFAULT_TOLERANCE) -> [Polyline] = {
    let within = math.max(to_float(tolerance), SMALLEST_TOLERANCE)
    let mut polylines = []
    let mut points = []
    let mut at = (0.0, 0.0)
    let mut start = (0.0, 0.0)
    for segment in path.segs {
        match segment {
            Move(x, y) => {
                if len(points) > 1 => { polylines = polylines + [{ points: points, closed: false }] }
                at = (x, y)
                start = at
                points = [at]
            },
            Line(x, y) => {
                if len(points) == 0 => { points = [at] }
                at = (x, y)
                points = points + [at]
            },
            Quad(cx, cy, x, y) => {
                if len(points) == 0 => { points = [at] }
                points = points + quad_points(at, (cx, cy), (x, y), within)
                at = (x, y)
            },
            Cubic(ax, ay, bx, by, x, y) => {
                if len(points) == 0 => { points = [at] }
                points = points + cubic_points(at, (ax, ay), (bx, by), (x, y), within)
                at = (x, y)
            },
            Close => {
                if len(points) > 0 => { polylines = polylines + [{ points: points, closed: true }] }
                at = start
                points = []
            },
        }
    }
    if len(points) > 1 => polylines + [{ points: points, closed: false }] else => polylines
}

// The pieces of a quadratic after its start, by Wang's formula.
fn quad_points(p0, p1, p2, tolerance) = {
    let bend = second_difference(p0, p1, p2)
    let count = piece_count(QUAD_WANG_FACTOR * bend, tolerance)
    range(1, count + 1) |> map((i) => {
        let t = to_float(i) / to_float(count)
        let u = 1.0 - t
        (u * u * p0[0] + 2.0 * u * t * p1[0] + t * t * p2[0],
         u * u * p0[1] + 2.0 * u * t * p1[1] + t * t * p2[1])
    })
}

// The pieces of a cubic after its start, by Wang's formula.
fn cubic_points(p0, p1, p2, p3, tolerance) = {
    let bend = math.max(second_difference(p0, p1, p2), second_difference(p1, p2, p3))
    let count = piece_count(CUBIC_WANG_FACTOR * bend, tolerance)
    range(1, count + 1) |> map((i) => cubic_at(p0, p1, p2, p3, to_float(i) / to_float(count)))
}

/// The point a cubic reaches at `t`.
share fn cubic_at(p0, p1, p2, p3, t) = {
    let u = 1.0 - t
    // the weight of each control point at `t`
    let (w0, w1, w2, w3) = (u * u * u, 3.0 * u * u * t, 3.0 * u * t * t, t * t * t)
    (w0 * p0[0] + w1 * p1[0] + w2 * p2[0] + w3 * p3[0], w0 * p0[1] + w1 * p1[1] + w2 * p2[1] + w3 * p3[1])
}

// How far three points in a row are from evenly spaced on a line: the
// length of their second difference.
fn second_difference(p0, p1, p2) = {
    let (x, y) = (p0[0] - 2.0 * p1[0] + p2[0], p0[1] - 2.0 * p1[1] + p2[1])
    math.sqrt(x * x + y * y)
}

// How many pieces Wang's formula asks for, between 1 and MOST_PIECES.
fn piece_count(scaled_bend, tolerance) =
    math.max(1, math.min(MOST_PIECES, to_int(math.ceil(math.sqrt(scaled_bend / tolerance)))))
