# vector-graphics

2D vector geometry for [olang](https://github.com/open-lang/olang): paths,
shapes, transforms, measuring and hit testing. Paths read and write SVG
path data.

```olang
use vector_graphics { new_path, move_to, cubic_to, close_path, rounded_rect_path, path_bounds, path_data, parse_path_data, fill_contains }

let leaf = new_path() |> move_to(0, 0) |> cubic_to(40, 0, 60, 40, 100, 40) |> close_path

println(path_bounds(leaf))                    // x 0, y 0, w 100, h 40
println(fill_contains(leaf, (68.0, 30.0)))    // true
println(path_data(rounded_rect_path(0, 0, 80, 30, (6, 6, 0, 0))))

let triangle = parse_path_data("M0 0 L10 0 L5 8 Z")
```

## Install

```bash
otc add open-lang/vector-graphics
```

The package is `vector_graphics`, with an underscore, and needs olang
1.2.2 or newer.

## What it has

| module | does |
|---|---|
| `lib/geom.ol` | points, vectors and affine transforms |
| `lib/path.ol` | paths, shapes, arcs, and SVG path data in and out |
| `lib/flatten.ol` | curves turned into line segments within a tolerance |
| `lib/measure.ol` | bounds, length, area, nearest point, fill and stroke hit tests |
| `lib/render.ol` | a path as a canvas operation for olang's `gui` |

## Status

Version 0.0.2, an early release. The API will change. Stroking to an
outline, boolean operations, and SVG, PDF and PNG files are not built yet.
Large paths are slow: flattening 10,000 curves takes about 0.2 seconds on
an M-series Mac.

## Development

```bash
olang check .
olang test tests/*_test.ol
olang tools/bench.ol
```

## License

MIT. See [LICENSE](LICENSE).
