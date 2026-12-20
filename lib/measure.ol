//! Measuring a path: its exact bounds, length, a point and its direction
//! at a length, the nearest point, area, winding, and hit testing for a
//! fill or a stroke.
//!
//! The bounds are exact (each curve's extrema). The rest work on the path
//! flattened within a tolerance, so they are as close as it says.

use lib.geom { subtract_points, dot_product, point_distance, point_between, unit_vector }
use lib.path { Seg, Move, Line, Quad, Cubic, Close }
use lib.flatten { flatten_path }

/// The tolerance length, area and the nearest point use by default.
let MEASURE_TOLERANCE = 0.01

/// The tolerance hit tests use: a tenth of a pixel.
let HIT_TEST_TOLERANCE = 0.1

/// The fill rules, as SVG names them.
let NONZERO_RULE = "nonzero"
let EVEN_ODD_RULE = "evenodd"

/// A coefficient of a curve's derivative smaller than this is taken as
/// zero.
let SMALLEST_COEFFICIENT = 1e-12

/// The smallest rectangle `{ x, y, w, h }` holding the path, or `()` for
/// an empty one.
share fn path_bounds(path) = {
    let mut box = ()
    let mut at = (0.0, 0.0)
    let mut start = (0.0, 0.0)
    for segment in path.segs {
        match segment {
            Move(x, y) => {
                at = (x, y)
                start = at
                box = box_holding(box, [x], [y])
            },
            Line(x, y) => {
                box = box_holding(box, [at[0], x], [at[1], y])
                at = (x, y)
            },
            Quad(cx, cy, x, y) => {
                box = box_holding(box, quad_extremes(at[0], cx, x), quad_extremes(at[1], cy, y))
                at = (x, y)
            },
            Cubic(ax, ay, bx, by, x, y) => {
                box = box_holding(box, cubic_extremes(at[0], ax, bx, x), cubic_extremes(at[1], ay, by, y))
                at = (x, y)
            },
            Close => { at = start },
        }
    }
    if box == () => () else => { x: box.x0, y: box.y0, w: box.x1 - box.x0, h: box.y1 - box.y0 }
}

// The box `{ x0, y0, x1, y1 }` grown to hold the values given on each axis.
fn box_holding(box, xs, ys) = {
    let mut grown = box ?? { x0: xs[0], y0: ys[0], x1: xs[0], y1: ys[0] }
    for x in xs { grown = { ...grown, x0: math.min(grown.x0, x), x1: math.max(grown.x1, x) } }
    for y in ys { grown = { ...grown, y0: math.min(grown.y0, y), y1: math.max(grown.y1, y) } }
    grown
}

// A quadratic's ends and its turning point on one axis. `p0`, `p1` and
// `p2` are its control points' values on that axis.
fn quad_extremes(p0, p1, p2) = {
    let bend = p0 - 2.0 * p1 + p2
    let value_at = (t) => (1.0 - t) * (1.0 - t) * p0 + 2.0 * (1.0 - t) * t * p1 + t * t * p2
    if bend == 0.0 => return [p0, p2]
    let turning = (p0 - p1) / bend
    if turning > 0.0 && turning < 1.0 => [p0, p2, value_at(turning)] else => [p0, p2]
}

// A cubic's ends and its turning points on one axis (its derivative's
// roots inside 0..1). `p0` to `p3` are its control points' values on
// that axis.
fn cubic_extremes(p0, p1, p2, p3) = {
    let value_at = (t) => {
        let u = 1.0 - t
        u * u * u * p0 + 3.0 * u * u * t * p1 + 3.0 * u * t * t * p2 + t * t * t * p3
    }
    // the derivative / 3: squared·t² + linear·t + constant
    let squared = -p0 + 3.0 * p1 - 3.0 * p2 + p3
    let linear = 2.0 * (p0 - 2.0 * p1 + p2)
    let constant = p1 - p0
    let roots = if math.abs(squared) < SMALLEST_COEFFICIENT =>
            (if math.abs(linear) < SMALLEST_COEFFICIENT => [] else => [-constant / linear])
        else => {
            let discriminant = linear * linear - 4.0 * squared * constant
            if discriminant < 0.0 => []
            else => {
                let spread = math.sqrt(discriminant)
                [(-linear + spread) / (2.0 * squared), (-linear - spread) / (2.0 * squared)]
            }
        }
    [p0, p3] + (roots |> filter((t) => t > 0.0 && t < 1.0) |> map(value_at))
}

// Each polyline's edges as pairs of points `(from, to)`, a closed one's
// closing edge too (or every one's, for a fill).
fn polyline_edges(polylines, close_all = false) = {
    let mut edges = []
    for polyline in polylines {
        let points = polyline.points
        let count = len(points)
        for i in range(0, count - 1) { edges = edges + [(points[i], points[i + 1])] }
        if (polyline.closed || close_all) && count > 1 && points[count - 1] != points[0] => {
            edges = edges + [(points[count - 1], points[0])]
        }
    }
    edges
}

/// The path's length.
share fn path_length(path, tolerance = MEASURE_TOLERANCE) = polyline_edges(flatten_path(path, tolerance))
    |> fold(0.0, (total, edge) => total + point_distance(edge[0], edge[1]))

/// The point at `length` along the path and the direction it goes there
/// (a unit vector): `{ point, tangent }`, clamped to the path's ends, or
/// `()` for an empty path.
share fn point_at_length(path, length, tolerance = MEASURE_TOLERANCE) = {
    let edges = polyline_edges(flatten_path(path, tolerance)) |> filter((edge) => edge[0] != edge[1])
    if len(edges) == 0 => return ()
    let mut remaining = math.max(0.0, to_float(length))
    for (from, to) in edges {
        let edge_length = point_distance(from, to)
        if remaining <= edge_length => return {
            point: point_between(from, to, remaining / edge_length),
            tangent: unit_vector(subtract_points(to, from)),
        }
        remaining = remaining - edge_length
    }
    let (from, to) = last(edges)
    { point: to, tangent: unit_vector(subtract_points(to, from)) }
}

/// The point of the path nearest `target`: `{ point, distance, at }`,
/// `at` the length along the path where it is; `()` for an empty path.
share fn nearest_point(path, target, tolerance = MEASURE_TOLERANCE) = {
    let edges = polyline_edges(flatten_path(path, tolerance))
    if len(edges) == 0 => return ()
    let mut best = ()
    let mut length_so_far = 0.0
    for (from, to) in edges {
        let along = subtract_points(to, from)
        let length_squared = dot_product(along, along)
        // how far along the edge its point nearest the target is, 0 to 1
        let t = if length_squared == 0.0 => 0.0
            else => math.max(0.0, math.min(1.0, dot_product(subtract_points(target, from), along) / length_squared))
        let candidate = point_between(from, to, t)
        let distance = point_distance(candidate, target)
        if best == () || distance < best.distance => {
            best = { point: candidate, distance: distance, at: length_so_far + t * math.sqrt(length_squared) }
        }
        length_so_far = length_so_far + math.sqrt(length_squared)
    }
    best
}

/// The area the path encloses, signed: positive when it turns clockwise
/// on a screen (y down), each subpath closed as a fill closes it.
share fn path_area(path, tolerance = MEASURE_TOLERANCE) = polyline_edges(flatten_path(path, tolerance), true)
    |> fold(0.0, (area, edge) => area + (edge[0][0] * edge[1][1] - edge[1][0] * edge[0][1]) / 2.0)

/// How many times the path winds around `point` (clockwise on a screen
/// positive), each subpath closed as a fill closes it.
share fn winding_number(path, point, tolerance = HIT_TEST_TOLERANCE) =
    polyline_edges(flatten_path(path, tolerance), true) |> fold(0, (turns, edge) => {
        let (from, to) = (edge[0], edge[1])
        // which side of the edge the point is on: positive on its right, on a screen
        let side = (to[0] - from[0]) * (point[1] - from[1]) - (point[0] - from[0]) * (to[1] - from[1])
        if from[1] <= point[1] => (if to[1] > point[1] && side > 0.0 => turns + 1 else => turns)
        else => (if to[1] <= point[1] && side < 0.0 => turns - 1 else => turns)
    })

/// Whether a fill of the path covers `point`, by its rule: `"nonzero"`
/// (the default) or `"evenodd"`.
share fn fill_contains(path, point, rule = NONZERO_RULE, tolerance = HIT_TEST_TOLERANCE) = {
    let turns = winding_number(path, point, tolerance)
    if rule == EVEN_ODD_RULE => turns % 2 != 0 else => turns != 0
}

/// Whether a stroke `width` wide along the path covers `point`.
share fn stroke_contains(path, point, width, tolerance = HIT_TEST_TOLERANCE) = {
    let nearest = nearest_point(path, point, tolerance)
    nearest != () && nearest.distance <= to_float(width) / 2.0
}
