//! A path as the engine's canvas operation, its curves kept as curves.
use lib.path { new_path, move_to, quad_to, cubic_to, close_path, circle_path }
use lib.render { path_to_canvas_operation }

test "the operation carries the path's commands and the style given" {
    let p = new_path() |> move_to(0, 0) |> quad_to(5, 5, 10, 0) |> cubic_to(1, 2, 3, 4, 5, 6) |> close_path
    let op = path_to_canvas_operation(p, { fill: "accent", stroke: "fg", width: 2.0, rule: "evenodd" })
    assert_eq(op.op, "path")
    assert_eq(op.d, [["M", 0.0, 0.0], ["Q", 5.0, 5.0, 10.0, 0.0], ["C", 1.0, 2.0, 3.0, 4.0, 5.0, 6.0], ["Z"]])
    assert_eq((op.fill, op.width, op.rule), ("accent", 2.0, "evenodd"))
}

test "a circle is four cubics, never a polyline" {
    let op = path_to_canvas_operation(circle_path(10, 10, 5))
    assert_eq(len(filter(op.d, (c) => c[0] == "C")), 4)
}
