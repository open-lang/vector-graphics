//! A path as the engine's canvas operation (`gui`'s `"path"` with `d`):
//! lines and curves as they are, so the engine draws them smooth at any
//! zoom.

use lib.path { Seg, Move, Line, Quad, Cubic, Close }

/// The canvas operation that draws `path` with `style`: any of `fill`,
/// `stroke`, `width`, `rule` (`"nonzero"` or `"evenodd"`), `cap`, `join`
/// and `dash`, as the engine's `path` takes them.
share fn path_to_canvas_operation(path, style = #{}) = {
    let commands = path.segs |> map((segment) => match segment {
        Move(x, y) => ["M", x, y],
        Line(x, y) => ["L", x, y],
        Quad(cx, cy, x, y) => ["Q", cx, cy, x, y],
        Cubic(ax, ay, bx, by, x, y) => ["C", ax, ay, bx, by, x, y],
        Close => ["Z"],
    })
    #{ ...style, "op": "path", "d": commands }
}
