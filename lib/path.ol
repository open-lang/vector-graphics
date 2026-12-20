//! Paths: subpaths of lines, quadratic and cubic Béziers, built by
//! piping a builder, made from shapes, or read from SVG path data.
//!
//! A path is `{ segs: [Seg] }`. Every coordinate is a Float. An arc is
//! turned into cubics as it is added, so the segments are only these
//! five.

use lib.geom { new_point, add_points, subtract_points, scale_point, affine_apply }

share type Seg = enum {
    Move(Float, Float),
    Line(Float, Float),
    Quad(Float, Float, Float, Float),
    Cubic(Float, Float, Float, Float, Float, Float),
    Close,
}

type Path = { segs: [Seg] }

/// The constant for a quarter circle as one cubic: how long the cubic's
/// handles are, as a part of the radius.
let KAPPA = 0.5522847498307936

/// Angles in radians.
let FULL_TURN = 2.0 * math.PI
let QUARTER_TURN = math.PI / 2.0

/// The degrees in half a turn, for turning degrees into radians.
let HALF_TURN_DEGREES = 180.0

/// An arc this close (in quarter turns) over a whole number of quarter
/// turns is not given one more cubic for it.
let ARC_COUNT_SLACK = 1e-9

/// Path data is written to four decimal places: a number is rounded to
/// a whole count of these parts.
let DATA_NUMBER_PARTS = 10000.0

/// What path data is made of.
let COMMAND_LETTERS = "MmLlHhVvCcSsQqTtAaZz"
let NUMBER_START_CHARACTERS = "+-.0123456789"
let DIGITS = "0123456789"
let SEPARATORS = [" ", ",", "\n", "\t", "\r"]

/// A path with nothing in it.
share fn new_path() -> Path = { segs: [] }

/// A path of the segments given.
share fn path_from_segments(segments) -> Path = { segs: segments }

fn path_with_segment(path: Path, segment) -> Path = { segs: path.segs + [segment] }

share fn move_to(path: Path, x, y) -> Path = path_with_segment(path, Move(to_float(x), to_float(y)))
share fn line_to(path: Path, x, y) -> Path = path_with_segment(path, Line(to_float(x), to_float(y)))
share fn quad_to(path: Path, cx, cy, x, y) -> Path =
    path_with_segment(path, Quad(to_float(cx), to_float(cy), to_float(x), to_float(y)))
share fn cubic_to(path: Path, ax, ay, bx, by, x, y) -> Path =
    path_with_segment(path, Cubic(to_float(ax), to_float(ay), to_float(bx), to_float(by), to_float(x), to_float(y)))
share fn close_path(path: Path) -> Path = path_with_segment(path, Close)

/// An elliptical arc from the current point to `(x, y)`, as SVG's `A`
/// says it: radii, the ellipse's turn in degrees, which of the four arcs.
share fn arc_to(path: Path, rx, ry, turn_degrees, large, sweep, x, y) -> Path = {
    let from = current_point(path)
    let cubics = arc_cubics(from, to_float(rx), to_float(ry), to_float(turn_degrees), large, sweep, new_point(x, y))
    { segs: path.segs + cubics }
}

/// Where the next segment starts: the last point drawn, or the start of
/// the subpath just closed.
share fn current_point(path: Path) = {
    let mut at = (0.0, 0.0)
    let mut start = (0.0, 0.0)
    for segment in path.segs {
        match segment {
            Move(x, y) => { at = (x, y); start = at },
            Line(x, y) => { at = (x, y) },
            Quad(_cx, _cy, x, y) => { at = (x, y) },
            Cubic(_ax, _ay, _bx, _by, x, y) => { at = (x, y) },
            Close => { at = start },
        }
    }
    at
}

// ── shapes ───────────────────────────────────────────────────────────

share fn line_path(x1, y1, x2, y2) -> Path = new_path() |> move_to(x1, y1) |> line_to(x2, y2)

share fn rect_path(x, y, width, height) -> Path = new_path()
    |> move_to(x, y)
    |> line_to(x + width, y)
    |> line_to(x + width, y + height)
    |> line_to(x, y + height)
    |> close_path

share fn ellipse_path(cx, cy, rx, ry) -> Path = {
    let (x, y) = (to_float(cx), to_float(cy))
    let (across, down) = (to_float(rx), to_float(ry))
    let (handle_across, handle_down) = (across * KAPPA, down * KAPPA)
    new_path()
        |> move_to(x + across, y)
        |> cubic_to(x + across, y + handle_down, x + handle_across, y + down, x, y + down)
        |> cubic_to(x - handle_across, y + down, x - across, y + handle_down, x - across, y)
        |> cubic_to(x - across, y - handle_down, x - handle_across, y - down, x, y - down)
        |> cubic_to(x + handle_across, y - down, x + across, y - handle_down, x + across, y)
        |> close_path
}

share fn circle_path(cx, cy, radius) -> Path = ellipse_path(cx, cy, radius, radius)

/// A rectangle with its corners rounded by `radius`: one radius for every
/// corner, or a tuple `(top_left, top_right, bottom_right, bottom_left)`.
/// Each is cut to half the shorter side.
share fn rounded_rect_path(x, y, width, height, radius) -> Path = {
    let (left, top) = (to_float(x), to_float(y))
    let (right, bottom) = (left + to_float(width), top + to_float(height))
    let largest = math.min(math.abs(to_float(width)), math.abs(to_float(height))) / 2.0
    let fitted = (asked) => math.max(0.0, math.min(to_float(asked), largest))
    let (top_left, top_right, bottom_right, bottom_left) =
        if typeof(radius) == "Tuple" => (fitted(radius[0]), fitted(radius[1]), fitted(radius[2]), fitted(radius[3]))
        else => (fitted(radius), fitted(radius), fitted(radius), fitted(radius))
    if top_left == 0.0 && top_right == 0.0 && bottom_right == 0.0 && bottom_left == 0.0 => return rect_path(left, top, width, height)
    // each corner a quarter circle as one cubic, its handles KAPPA of the
    // radius long: a handle ends this far from the rectangle's corner
    let gap = (corner_radius) => corner_radius * (1.0 - KAPPA)
    new_path()
        |> move_to(left + top_left, top)
        |> line_to(right - top_right, top)
        |> corner_to(right - gap(top_right), top, right, top + gap(top_right), right, top + top_right, top_right)
        |> line_to(right, bottom - bottom_right)
        |> corner_to(right, bottom - gap(bottom_right), right - gap(bottom_right), bottom, right - bottom_right, bottom, bottom_right)
        |> line_to(left + bottom_left, bottom)
        |> corner_to(left + gap(bottom_left), bottom, left, bottom - gap(bottom_left), left, bottom - bottom_left, bottom_left)
        |> line_to(left, top + top_left)
        |> corner_to(left, top + gap(top_left), left + gap(top_left), top, left + top_left, top, top_left)
        |> close_path
}

// A rounded corner's cubic, or nothing for a square one.
fn corner_to(path: Path, ax, ay, bx, by, x, y, corner_radius) -> Path =
    if corner_radius == 0.0 => path else => cubic_to(path, ax, ay, bx, by, x, y)

/// A closed polygon through the points given.
share fn polygon_path(points) -> Path = {
    if len(points) == 0 => return new_path()
    let first_point = points[0]
    let lines = points |> drop(1) |> map((point) => Line(to_float(point[0]), to_float(point[1])))
    { segs: [Move(to_float(first_point[0]), to_float(first_point[1]))] + lines + [Close] }
}

/// A regular polygon of `sides` sides around `(cx, cy)`, its first corner up.
share fn regular_polygon_path(cx, cy, radius, sides) -> Path =
    polygon_path(range(0, sides) |> map((i) => polygon_corner(cx, cy, radius, i, sides)))

/// A star of `points` points, its outer corners at `outer`, inner at `inner`.
share fn star_path(cx, cy, outer, inner, points) -> Path =
    polygon_path(range(0, points * 2) |> map((i) => polygon_corner(cx, cy, if i % 2 == 0 => outer else => inner, i, points * 2)))

// Corner `index` of `count` spread evenly around `(cx, cy)`, the first
// one straight up.
fn polygon_corner(cx, cy, radius, index, count) = {
    let angle = -QUARTER_TURN + FULL_TURN * to_float(index) / to_float(count)
    (to_float(cx) + to_float(radius) * math.cos(angle), to_float(cy) + to_float(radius) * math.sin(angle))
}

// ── arcs ─────────────────────────────────────────────────────────────

// An arc's flag as a Bool: `true`, or `1` as SVG writes it.
fn is_arc_flag_set(flag) = flag == true || flag == 1

// SVG's endpoint arc as cubics, a quarter turn at most each (the
// implementation notes of SVG 1.1, F.6.5 and F.6.6).
fn arc_cubics(from, rx_given, ry_given, turn_degrees, large_flag, sweep_flag, to) = {
    let large = is_arc_flag_set(large_flag)
    let sweep = is_arc_flag_set(sweep_flag)
    let (rx_asked, ry_asked) = (math.abs(rx_given), math.abs(ry_given))
    if from == to => return []
    if rx_asked == 0.0 || ry_asked == 0.0 => return [Line(to[0], to[1])]
    let turn = turn_degrees * math.PI / HALF_TURN_DEGREES
    let (sine, cosine) = (math.sin(turn), math.cos(turn))
    // `from` as the ellipse sees it: measured from the middle of the two
    // points, along the ellipse's own axes
    let (half_x, half_y) = ((from[0] - to[0]) / 2.0, (from[1] - to[1]) / 2.0)
    let from_x = cosine * half_x + sine * half_y
    let from_y = -sine * half_x + cosine * half_y
    // radii too small for the two points grow until they fit
    let shortfall = (from_x * from_x) / (rx_asked * rx_asked) + (from_y * from_y) / (ry_asked * ry_asked)
    let growth = if shortfall > 1.0 => math.sqrt(shortfall) else => 1.0
    let (rx, ry) = (rx_asked * growth, ry_asked * growth)
    // the centre, first along the ellipse's own axes, then in the path's
    let numerator = rx * rx * ry * ry - rx * rx * from_y * from_y - ry * ry * from_x * from_x
    let denominator = rx * rx * from_y * from_y + ry * ry * from_x * from_x
    let sign = if (large == true) == (sweep == true) => -1.0 else => 1.0
    let centre_factor = sign * math.sqrt(math.max(0.0, numerator / denominator))
    let (centre_x_own, centre_y_own) = (centre_factor * rx * from_y / ry, -centre_factor * ry * from_x / rx)
    let centre_x = cosine * centre_x_own - sine * centre_y_own + (from[0] + to[0]) / 2.0
    let centre_y = sine * centre_x_own + cosine * centre_y_own + (from[1] + to[1]) / 2.0
    let start_angle = math.atan2((from_y - centre_y_own) / ry, (from_x - centre_x_own) / rx)
    let end_angle = math.atan2((-from_y - centre_y_own) / ry, (-from_x - centre_x_own) / rx)
    let difference = end_angle - start_angle
    let swept = if sweep != true && difference > 0.0 => difference - FULL_TURN
        else if sweep == true && difference < 0.0 => difference + FULL_TURN
        else => difference
    let count = math.max(1, to_int(math.ceil(math.abs(swept) / QUARTER_TURN - ARC_COUNT_SLACK)))
    let step = swept / to_float(count)
    // how long a cubic's handles are for an arc of `step`, as a part of
    // the arc's direction there
    let handle_length = 4.0 / 3.0 * math.tan(step / 4.0)
    let point_on_arc = (angle) => {
        let (x_own, y_own) = (rx * math.cos(angle), ry * math.sin(angle))
        (cosine * x_own - sine * y_own + centre_x, sine * x_own + cosine * y_own + centre_y)
    }
    let direction_on_arc = (angle) => {
        let (x_own, y_own) = (-rx * math.sin(angle), ry * math.cos(angle))
        (cosine * x_own - sine * y_own, sine * x_own + cosine * y_own)
    }
    range(0, count) |> map((i) => {
        let (piece_start, piece_end) = (start_angle + step * to_float(i), start_angle + step * to_float(i + 1))
        let p0 = point_on_arc(piece_start)
        let p3 = if i == count - 1 => to else => point_on_arc(piece_end)
        let p1 = add_points(p0, scale_point(direction_on_arc(piece_start), handle_length))
        let p2 = subtract_points(p3, scale_point(direction_on_arc(piece_end), handle_length))
        Cubic(p1[0], p1[1], p2[0], p2[1], p3[0], p3[1])
    })
}

// ── transforms ───────────────────────────────────────────────────────

/// The path with every point taken through the affine transform given.
share fn transform_path(path: Path, transform) -> Path = {
    let moved = (x, y) => affine_apply(transform, (x, y))
    let segments = path.segs |> map((segment) => match segment {
        Move(x, y) => { let end = moved(x, y); Move(end[0], end[1]) },
        Line(x, y) => { let end = moved(x, y); Line(end[0], end[1]) },
        Quad(cx, cy, x, y) => {
            let (control, end) = (moved(cx, cy), moved(x, y))
            Quad(control[0], control[1], end[0], end[1])
        },
        Cubic(ax, ay, bx, by, x, y) => {
            let (control_a, control_b, end) = (moved(ax, ay), moved(bx, by), moved(x, y))
            Cubic(control_a[0], control_a[1], control_b[0], control_b[1], end[0], end[1])
        },
        Close => Close,
    })
    { segs: segments }
}

// ── SVG path data ────────────────────────────────────────────────────

/// The path as SVG path data: absolute commands, numbers rounded to four
/// decimal places and written without a point when they are whole.
share fn path_data(path: Path) = path.segs
    |> map((segment) => match segment {
        Move(x, y) => `M${format_number(x)} ${format_number(y)}`,
        Line(x, y) => `L${format_number(x)} ${format_number(y)}`,
        Quad(cx, cy, x, y) => `Q${format_number(cx)} ${format_number(cy)} ${format_number(x)} ${format_number(y)}`,
        Cubic(ax, ay, bx, by, x, y) =>
            `C${format_number(ax)} ${format_number(ay)} ${format_number(bx)} ${format_number(by)} ${format_number(x)} ${format_number(y)}`,
        Close => "Z",
    })
    |> join("")

fn format_number(value) = {
    let rounded = math.round(value * DATA_NUMBER_PARTS) / DATA_NUMBER_PARTS
    let whole = to_int(rounded)
    if to_float(whole) == rounded => to_string(whole) else => to_string(rounded)
}

fn is_close_command(command) = command == "Z" || command == "z"

fn wrong_number_count(command, number_count) = Err(`${command} takes ${number_count} numbers`)

/// SVG path data read into a path: every command, absolute and
/// relative (M L H V C S Q T A Z), or why it could not be read.
share fn parse_path_data(data) = {
    let tokens = path_data_tokens(data)?
    let mut segments = []
    let mut position = 0
    let mut command = ""
    let mut at = (0.0, 0.0)
    let mut start = (0.0, 0.0)
    // the last control point, for S and T's reflection
    let mut last_cubic_control = ()
    let mut last_quad_control = ()
    while position < len(tokens) {
        let token = tokens[position]
        if typeof(token) == "String" => {
            command = token
            position = position + 1
            if is_close_command(command) => {
                segments = segments + [Close]
                at = start
                last_cubic_control = ()
                last_quad_control = ()
                continue
            }
        } else if command == "" => {
            return Err("path data starts with a number, not a command")
        } else if is_close_command(command) => {
            return Err("a number after Z: " + show(token))
        }
        let is_relative = command == str.to_lower(command)
        let letter = str.to_upper(command)
        // how many numbers the command takes
        let number_count = match letter { "H" => 1, "V" => 1, "M" => 2, "L" => 2, "T" => 2, "S" => 4, "Q" => 4, "C" => 6, "A" => 7, _ => 0 }
        if number_count == 0 => return Err("an unknown command: " + command)
        if position + number_count > len(tokens) => return wrong_number_count(command, number_count)
        let numbers = take(drop(tokens, position), number_count)
        if any(numbers, (number) => typeof(number) == "String") => return wrong_number_count(command, number_count)
        position = position + number_count
        let origin = if is_relative => at else => (0.0, 0.0)
        // the point whose x is the command's number at `first`
        let point_from = (first) => (numbers[first] + origin[0], numbers[first + 1] + origin[1])
        match letter {
            "M" => {
                at = point_from(0)
                start = at
                segments = segments + [Move(at[0], at[1])]
                // numbers after an M's first pair are lines
                command = if is_relative => "l" else => "L"
                last_cubic_control = ()
                last_quad_control = ()
            },
            "L" => {
                at = point_from(0)
                segments = segments + [Line(at[0], at[1])]
                last_cubic_control = ()
                last_quad_control = ()
            },
            "H" => {
                at = (numbers[0] + origin[0], at[1])
                segments = segments + [Line(at[0], at[1])]
                last_cubic_control = ()
                last_quad_control = ()
            },
            "V" => {
                at = (at[0], numbers[0] + origin[1])
                segments = segments + [Line(at[0], at[1])]
                last_cubic_control = ()
                last_quad_control = ()
            },
            "C" => {
                let (control_a, control_b, end) = (point_from(0), point_from(2), point_from(4))
                segments = segments + [Cubic(control_a[0], control_a[1], control_b[0], control_b[1], end[0], end[1])]
                at = end
                last_cubic_control = control_b
                last_quad_control = ()
            },
            "S" => {
                let control_a = if last_cubic_control == () => at else => subtract_points(scale_point(at, 2.0), last_cubic_control)
                let (control_b, end) = (point_from(0), point_from(2))
                segments = segments + [Cubic(control_a[0], control_a[1], control_b[0], control_b[1], end[0], end[1])]
                at = end
                last_cubic_control = control_b
                last_quad_control = ()
            },
            "Q" => {
                let (control, end) = (point_from(0), point_from(2))
                segments = segments + [Quad(control[0], control[1], end[0], end[1])]
                at = end
                last_quad_control = control
                last_cubic_control = ()
            },
            "T" => {
                let control = if last_quad_control == () => at else => subtract_points(scale_point(at, 2.0), last_quad_control)
                let end = point_from(0)
                segments = segments + [Quad(control[0], control[1], end[0], end[1])]
                at = end
                last_quad_control = control
                last_cubic_control = ()
            },
            _ => {
                // A's numbers: rx, ry, the turn in degrees, the large and sweep flags, x, y
                let end = point_from(5)
                segments = segments + arc_cubics(at, numbers[0], numbers[1], numbers[2], numbers[3] != 0.0, numbers[4] != 0.0, end)
                at = end
                last_cubic_control = ()
                last_quad_control = ()
            },
        }
    }
    Ok({ segs: segments })
}

// The path data's commands (Strings) and numbers (Floats), in order.
fn path_data_tokens(data) = {
    let characters = str.chars(data)
    let count = len(characters)
    let mut tokens = []
    let mut position = 0
    while position < count {
        let character = characters[position]
        if contains(SEPARATORS, character) => {
            position = position + 1
        } else if str.contains(COMMAND_LETTERS, character) => {
            tokens = tokens + [character]
            position = position + 1
        } else if str.contains(NUMBER_START_CHARACTERS, character) => {
            let end = number_end(characters, position)
            let text = str.substring(data, position, end)
            match str.parse_float(text) {
                Ok(number) => { tokens = tokens + [number] },
                Err(_) => return Err("not a number: " + text),
            }
            position = end
        } else => {
            return Err("an unexpected character in path data: " + show(character))
        }
    }
    Ok(tokens)
}

// Where the number starting at `start` ends: a sign, digits, one point, an
// exponent (so "1.5.5" is two numbers and "-1-2" two as well).
fn number_end(characters, start) = {
    let count = len(characters)
    let mut end = start
    if end < count && (characters[end] == "+" || characters[end] == "-") => { end = end + 1 }
    let mut has_point = false
    while end < count && (str.contains(DIGITS, characters[end]) || (characters[end] == "." && !has_point)) {
        if characters[end] == "." => { has_point = true }
        end = end + 1
    }
    if end < count && (characters[end] == "e" || characters[end] == "E") => {
        let mut exponent_end = end + 1
        if exponent_end < count && (characters[exponent_end] == "+" || characters[exponent_end] == "-") => { exponent_end = exponent_end + 1 }
        if exponent_end < count && str.contains(DIGITS, characters[exponent_end]) => {
            while exponent_end < count && str.contains(DIGITS, characters[exponent_end]) { exponent_end = exponent_end + 1 }
            end = exponent_end
        }
    }
    end
}
