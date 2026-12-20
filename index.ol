//! vector_graphics: 2D vector graphics for olang: points and transforms
//! (`lib/geom.ol`), paths and shapes (`lib/path.ol`), flattening
//! (`lib/flatten.ol`), measuring and hit testing (`lib/measure.ol`), and
//! a path as the engine's canvas operation (`lib/render.ol`).

share use lib.version { VERSION }
share use lib.geom {
    new_point, add_points, subtract_points, scale_point, dot_product, cross_product, point_length, point_distance, point_between, unit_vector,
    affine_identity, affine_translate, affine_scale, affine_rotate, affine_then, affine_invert, affine_apply, affine_decompose, is_affine_near,
}
share use lib.path {
    Seg, Move, Line, Quad, Cubic, Close,
    new_path, path_from_segments, move_to, line_to, quad_to, cubic_to, arc_to, close_path, current_point,
    line_path, rect_path, rounded_rect_path, ellipse_path, circle_path, polygon_path, regular_polygon_path, star_path,
    transform_path, path_data, parse_path_data,
}
share use lib.flatten { DEFAULT_TOLERANCE, flatten_path, cubic_at }
share use lib.measure { path_bounds, path_length, point_at_length, nearest_point, path_area, winding_number, fill_contains, stroke_contains }
share use lib.render { path_to_canvas_operation }
