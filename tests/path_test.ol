//! Paths: the builder, shapes, arcs, transforms, SVG path data both ways.
use lib.path { Move, Line, Quad, Cubic, Close, new_path, move_to, line_to, quad_to, cubic_to, arc_to, close_path, current_point,
    rect_path, rounded_rect_path, circle_path, star_path, regular_polygon_path, transform_path, path_data, parse_path_data }
use lib.geom { affine_translate }
use lib.measure { path_bounds }

fn near(a, b, eps = 1e-6) = math.abs(a - b) <= eps

test "the builder pipes segments in order; Close goes back to the subpath's start" {
    let p = new_path() |> move_to(0, 0) |> line_to(10, 0) |> quad_to(15, 5, 10, 10) |> cubic_to(5, 12, 2, 12, 0, 10) |> close_path
    assert_eq(p.segs, [Move(0.0, 0.0), Line(10.0, 0.0), Quad(15.0, 5.0, 10.0, 10.0), Cubic(5.0, 12.0, 2.0, 12.0, 0.0, 10.0), Close])
    assert_eq(current_point(p), (0.0, 0.0))
}

test "SVG path data is read: relative, implicit lines after M, H and V, S and T reflected, Z" {
    let p = unwrap(parse_path_data("m10 10 20 0v10h-20z M0,0 C1,2 3,4 5,6 S9,10 11,12 Q1 1 2 0 T4 0"))
    assert_eq(take(p.segs, 5), [Move(10.0, 10.0), Line(30.0, 10.0), Line(30.0, 20.0), Line(10.0, 20.0), Close])
    assert_eq(p.segs[7], Cubic(7.0, 8.0, 9.0, 10.0, 11.0, 12.0))
    assert_eq(p.segs[9], Quad(3.0, -1.0, 4.0, 0.0))
}

test "numbers run together as SVG writes them: signs, points and exponents" {
    let p = unwrap(parse_path_data("M-1-2L.5.5L1e1-2E0"))
    assert_eq(p.segs, [Move(-1.0, -2.0), Line(0.5, 0.5), Line(10.0, -2.0)])
}

test "bad path data says why" {
    assert(is_err(parse_path_data("10 10")))
    assert(is_err(parse_path_data("M10")))
    assert(is_err(parse_path_data("M10 10 X")))
}

test "path data written and read again is the same path" {
    let p = rounded_rect_path(1, 2, 30, 20, 4)
    let q = unwrap(parse_path_data(path_data(p)))
    assert_eq(len(q.segs), len(p.segs))
    assert_eq(path_data(q), path_data(p))
}

test "a half-turn arc ends where it was asked to and bulges by its radius" {
    let p = new_path() |> move_to(0, 0) |> arc_to(10, 10, 0, false, true, 20, 0)
    assert_eq(current_point(p), (20.0, 0.0))
    let b = path_bounds(p)
    assert(near(b.h, 10.0, 0.01) && near(b.y, -10.0, 0.01), show(b))
}

test "an arc too small for its ends grows to fit; one of no radius is a line" {
    let p = new_path() |> move_to(0, 0) |> arc_to(1, 1, 0, false, true, 20, 0)
    assert(near(path_bounds(p).h, 10.0, 0.01), show(path_bounds(p)))
    let q = new_path() |> move_to(0, 0) |> arc_to(0, 5, 0, false, true, 20, 0)
    assert_eq(q.segs[1], Line(20.0, 0.0))
}

test "shapes: a circle's bounds are its box, a star and a polygon close" {
    let b = path_bounds(circle_path(50, 50, 10))
    assert(near(b.x, 40.0) && near(b.w, 20.0) && near(b.h, 20.0), show(b))
    assert_eq(last(star_path(0, 0, 10, 4, 5).segs), Close)
    assert_eq(len(regular_polygon_path(0, 0, 10, 6).segs), 7)
    assert_eq(rect_path(0, 0, 4, 3).segs[2], Line(4.0, 3.0))
}

test "a path moved by a transform" {
    let p = transform_path(rect_path(0, 0, 4, 3), affine_translate(10, 20))
    assert_eq(path_bounds(p), { x: 10.0, y: 20.0, w: 4.0, h: 3.0 })
}

test "a rectangle rounded on its top corners only: square at the bottom" {
    let p = rounded_rect_path(0, 0, 20, 10, (4, 4, 0, 0))
    assert_eq(len(filter(p.segs, (s) => match s { Cubic(_a, _b, _c, _d, _e, _f) => true, _ => false })), 2)
    assert_eq(path_bounds(p), { x: 0.0, y: 0.0, w: 20.0, h: 10.0 })
    assert(contains(p.segs, Line(20.0, 10.0)) && contains(p.segs, Line(0.0, 10.0)))
}
