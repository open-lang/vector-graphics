//! Measuring: flattening within its tolerance, exact bounds, length, a
//! point at a length, the nearest point, area, winding and hit testing.
use lib.path { new_path, move_to, line_to, cubic_to, close_path, rect_path, circle_path, ellipse_path, star_path, path_from_segments, Move, Line, Close }
use lib.flatten { flatten_path, cubic_at }
use lib.measure { path_bounds, path_length, point_at_length, nearest_point, path_area, winding_number, fill_contains, stroke_contains }
use lib.geom { point_distance }

fn near(a, b, eps = 1e-6) = math.abs(a - b) <= eps

test "a flattened circle stays within the tolerance of the circle" {
    for tol in [1.0, 0.25, 0.01] {
        let ls = flatten_path(circle_path(0, 0, 100), tol)
        assert_eq(len(ls), 1)
        assert(ls[0].closed)
        let ps = ls[0].points
        // every vertex on the circle (the cubics' own error is ~0.03% of r), each chord's middle within tol
        for i in range(0, len(ps) - 1) {
            let mid = ((ps[i][0] + ps[i + 1][0]) / 2.0, (ps[i][1] + ps[i + 1][1]) / 2.0)
            assert(100.0 - point_distance(mid, (0.0, 0.0)) <= tol + 0.03, show((tol, i)))
        }
    }
}

test "a tighter tolerance takes more pieces" {
    let c = new_path() |> move_to(0, 0) |> cubic_to(0, 100, 100, 100, 100, 0)
    assert(len(flatten_path(c, 0.01)[0].points) > len(flatten_path(c, 1.0)[0].points))
}

test "a cubic's bounds reach its bulge, not its control points" {
    let c = new_path() |> move_to(0, 0) |> cubic_to(0, 100, 100, 100, 100, 0)
    let b = path_bounds(c)
    assert(near(b.h, 75.0), show(b))
    assert_eq(path_bounds(new_path()), ())
}

test "lengths: a square's, a circle's" {
    assert(near(path_length(rect_path(0, 0, 10, 20)), 60.0))
    assert(near(path_length(circle_path(0, 0, 10)), 2.0 * math.PI * 10.0, 0.01))
}

test "the point at a length and its direction, clamped to the ends" {
    let p = new_path() |> move_to(0, 0) |> line_to(10, 0) |> line_to(10, 10)
    assert_eq(point_at_length(p, 15.0), { point: (10.0, 5.0), tangent: (0.0, 1.0) })
    assert_eq(point_at_length(p, -3.0).point, (0.0, 0.0))
    assert_eq(point_at_length(p, 99.0).point, (10.0, 10.0))
    assert_eq(point_at_length(new_path(), 1.0), ())
}

test "the nearest point, its distance and how far along it is" {
    let n = nearest_point(rect_path(0, 0, 10, 10), (5.0, -3.0))
    assert_eq(n, { point: (5.0, 0.0), distance: 3.0, at: 5.0 })
}

test "area: signed by its turn, a circle's within the tolerance" {
    assert(near(path_area(rect_path(0, 0, 10, 20)), 200.0))
    let back = path_from_segments([Move(0.0, 0.0), Line(0.0, 20.0), Line(10.0, 20.0), Line(10.0, 0.0), Close])
    assert(near(path_area(back), -200.0))
    // the flattened circle sits inside the circle: short by about ⅔ × its length × the tolerance
    assert(near(path_area(circle_path(0, 0, 10)), math.PI * 100.0, 0.5))
}

test "fills: non-zero and even-odd differ in a hole wound the same way" {
    let both = path_from_segments(rect_path(0, 0, 100, 100).segs + rect_path(25, 25, 50, 50).segs)
    assert_eq(winding_number(both, (50.0, 50.0)), 2)
    assert(fill_contains(both, (50.0, 50.0)))
    assert(!fill_contains(both, (50.0, 50.0), "evenodd"))
    assert(fill_contains(both, (10.0, 10.0), "evenodd"))
    assert(!fill_contains(both, (150.0, 50.0)))
}

test "an open subpath is filled as if closed; a star's point and centre" {
    let tri = new_path() |> move_to(0, 0) |> line_to(10, 0) |> line_to(0, 10)
    assert(fill_contains(tri, (2.0, 2.0)))
    let s = star_path(0, 0, 50, 20, 5)
    assert(fill_contains(s, (0.0, 0.0)))
    assert(fill_contains(s, (0.0, -45.0)))
    assert(!fill_contains(s, (30.0, -30.0)))
}

test "a stroke covers what is within half its width" {
    let l = new_path() |> move_to(0, 0) |> line_to(100, 0)
    assert(stroke_contains(l, (50.0, 2.0), 4.0))
    assert(!stroke_contains(l, (50.0, 3.0), 4.0))
}

test "degenerate paths never fail: a lone move, a zero-length line, a repeated point" {
    let dots = [new_path() |> move_to(5, 5), new_path() |> move_to(1, 1) |> line_to(1, 1), new_path() |> move_to(0, 0) |> cubic_to(0, 0, 0, 0, 0, 0) |> close_path]
    for p in dots {
        let _f = flatten_path(p)
        let _b = path_bounds(p)
        let _l = path_length(p)
        let _a = path_area(p)
        let _n = nearest_point(p, (3.0, 3.0))
        let _h = fill_contains(p, (0.0, 0.0))
        let _s = stroke_contains(p, (0.0, 0.0), 2.0)
        let _p = point_at_length(p, 1.0)
    }
}
