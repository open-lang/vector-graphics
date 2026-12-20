//! Points and affine transforms: composing, inverting, decomposing.
use lib.geom { affine_identity, affine_translate, affine_scale, affine_rotate, affine_then, affine_invert, affine_apply, affine_decompose, is_affine_near }

fn near(a, b, eps = 1e-9) = math.abs(a[0] - b[0]) <= eps && math.abs(a[1] - b[1]) <= eps

test "a transform then its inverse is the identity" {
    let t = affine_rotate(0.7, 3.0, 4.0) |> affine_then(affine_scale(2.0, 0.5)) |> affine_then(affine_translate(10, -4))
    let back = affine_then(t, affine_invert(t))
    assert(is_affine_near(back, affine_identity()), show(back))
    let p = (12.5, -3.25)
    assert(near(affine_apply(affine_invert(t), affine_apply(t, p)), p))
}

test "affine_then applies the first transform first" {
    let t = affine_then(affine_translate(10, 0), affine_scale(2))
    assert(near(affine_apply(t, (1.0, 1.0)), (22.0, 2.0)))
}

test "a quarter turn about a point keeps that point" {
    let t = affine_rotate(math.PI / 2.0, 5.0, 5.0)
    assert(near(affine_apply(t, (5.0, 5.0)), (5.0, 5.0)))
    assert(near(affine_apply(t, (6.0, 5.0)), (5.0, 6.0)))
}

test "a flat transform has no inverse" {
    assert_eq(affine_invert(affine_scale(0.0, 1.0)), ())
}

test "decompose says the parts a transform was made of" {
    let t = affine_then(affine_then(affine_scale(2.0, 3.0), affine_rotate(0.5)), affine_translate(7, 8))
    let d = affine_decompose(t)
    assert(math.abs(d.rotate - 0.5) < 1e-9 && math.abs(d.sx - 2.0) < 1e-9 && math.abs(d.sy - 3.0) < 1e-9, show(d))
    assert_eq((d.dx, d.dy), (7.0, 8.0))
}
