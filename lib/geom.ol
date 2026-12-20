//! Points and affine transforms.
//!
//! A point is a tuple `(x, y)` of Floats. A transform is the affine map
//! `{ a, b, c, d, e, f }`, as SVG and PDF write it: a point goes to
//! `(a·x + c·y + e, b·x + d·y + f)`.

/// A determinant smaller than this is taken as zero: the transform
/// flattens the plane and has no inverse.
let SMALLEST_DETERMINANT = 1e-12

/// How far apart two transforms' parts may be and still agree, by default.
let AFFINE_NEAR_TOLERANCE = 1e-9

/// A point's coordinates as Floats.
share fn new_point(x, y) = (to_float(x), to_float(y))

share fn add_points(point, other) = (point[0] + other[0], point[1] + other[1])
share fn subtract_points(point, other) = (point[0] - other[0], point[1] - other[1])
share fn scale_point(point, factor) = (point[0] * factor, point[1] * factor)
share fn dot_product(point, other) = point[0] * other[0] + point[1] * other[1]
share fn cross_product(point, other) = point[0] * other[1] - point[1] * other[0]
share fn point_length(point) = math.sqrt(point[0] * point[0] + point[1] * point[1])
share fn point_distance(point, other) = point_length(subtract_points(point, other))

/// The point a fraction `t` of the way from `from` to `to`.
share fn point_between(from, to, t) = (from[0] + (to[0] - from[0]) * t, from[1] + (to[1] - from[1]) * t)

/// `point` at length 1, or `(0, 0)` when it has none.
share fn unit_vector(point) = {
    let length = point_length(point)
    if length == 0.0 => (0.0, 0.0) else => (point[0] / length, point[1] / length)
}

type Affine = { a: Float, b: Float, c: Float, d: Float, e: Float, f: Float }

/// The transform that leaves every point where it is.
share fn affine_identity() -> Affine = { a: 1.0, b: 0.0, c: 0.0, d: 1.0, e: 0.0, f: 0.0 }

share fn affine_translate(dx, dy) -> Affine = { ...affine_identity(), e: to_float(dx), f: to_float(dy) }

/// A scale by `sx` across and `sy` down, or by `sx` both ways when `sy`
/// is left out.
share fn affine_scale(sx, sy = ()) -> Affine = {
    let across = to_float(sx)
    { ...affine_identity(), a: across, d: to_float(sy ?? across) }
}

/// A turn by `radians` (clockwise on a screen, whose y points down),
/// about the origin or about `(cx, cy)`.
share fn affine_rotate(radians, cx = 0.0, cy = 0.0) -> Affine = {
    let (sine, cosine) = (math.sin(to_float(radians)), math.cos(to_float(radians)))
    let turn = { a: cosine, b: sine, c: -sine, d: cosine, e: 0.0, f: 0.0 }
    if cx == 0.0 && cy == 0.0 => return turn
    affine_translate(-cx, -cy)
        |> affine_then(turn)
        |> affine_then(affine_translate(cx, cy))
}

/// `first` then `second`: the transform that applies `first` first.
share fn affine_then(first: Affine, second: Affine) -> Affine = {
    a: second.a * first.a + second.c * first.b,
    b: second.b * first.a + second.d * first.b,
    c: second.a * first.c + second.c * first.d,
    d: second.b * first.c + second.d * first.d,
    e: second.a * first.e + second.c * first.f + second.e,
    f: second.b * first.e + second.d * first.f + second.f,
}

/// The transform that undoes `transform`, or `()` when it flattens the
/// plane.
share fn affine_invert(transform: Affine) = {
    let determinant = transform.a * transform.d - transform.b * transform.c
    if math.abs(determinant) < SMALLEST_DETERMINANT => return ()
    {
        a: transform.d / determinant,
        b: -transform.b / determinant,
        c: -transform.c / determinant,
        d: transform.a / determinant,
        e: (transform.c * transform.f - transform.d * transform.e) / determinant,
        f: (transform.b * transform.e - transform.a * transform.f) / determinant,
    }
}

/// Where `transform` takes `point`.
share fn affine_apply(transform: Affine, point) = (
    transform.a * point[0] + transform.c * point[1] + transform.e,
    transform.b * point[0] + transform.d * point[1] + transform.f
)

/// `transform` as its parts: translation, rotation (radians), scale and
/// skew.
share fn affine_decompose(transform: Affine) = {
    let scale_x = math.sqrt(transform.a * transform.a + transform.b * transform.b)
    let rotation = math.atan2(transform.b, transform.a)
    let determinant = transform.a * transform.d - transform.b * transform.c
    let scale_y = if scale_x == 0.0 => 0.0 else => determinant / scale_x
    let skew = if scale_x == 0.0 => 0.0 else => (transform.a * transform.c + transform.b * transform.d) / (scale_x * scale_x)
    { dx: transform.e, dy: transform.f, rotate: rotation, sx: scale_x, sy: scale_y, skew: skew }
}

/// Whether two transforms agree within `tolerance`.
share fn is_affine_near(first: Affine, second: Affine, tolerance = AFFINE_NEAR_TOLERANCE) = [
    first.a - second.a, first.b - second.b, first.c - second.c,
    first.d - second.d, first.e - second.e, first.f - second.f,
] |> all((difference) => math.abs(difference) <= tolerance)
