class_name Icons
## The game's own icons in the Bubble Pop style (chunky shapes, a dark teal outline, candy fills), the same 24x24 SVGs
## as the web game's src/ui/icons.ts, drawn into textures at the size they're shown.

const INK := "#0e5f73"
const O := "stroke=\"#0e5f73\" stroke-width=\"1.6\" stroke-linejoin=\"round\" stroke-linecap=\"round\""
const SHAPES := {
	"cash": "<g transform=\"rotate(-14 12 12)\"><rect x=\"2.5\" y=\"6\" width=\"19\" height=\"11.5\" rx=\"2.4\" fill=\"#3fb865\" %O%/></g><rect x=\"2\" y=\"7.5\" width=\"20\" height=\"11.5\" rx=\"2.4\" fill=\"#6fd98a\" %O%/><rect x=\"4.3\" y=\"9.6\" width=\"15.4\" height=\"7.3\" rx=\"1.4\" fill=\"none\" stroke=\"#2f9e57\" stroke-width=\"1.2\"/><circle cx=\"12\" cy=\"13.25\" r=\"2.6\" fill=\"#d9f8df\" stroke=\"#2f9e57\" stroke-width=\"1.2\"/><circle cx=\"6.6\" cy=\"13.25\" r=\"0.95\" fill=\"#2f9e57\"/><circle cx=\"17.4\" cy=\"13.25\" r=\"0.95\" fill=\"#2f9e57\"/>",
	"star": "<path d=\"M12 2.5l2.9 6 6.6.9-4.8 4.6 1.2 6.5L12 17.4l-5.9 3.1 1.2-6.5L2.5 9.4l6.6-.9z\" fill=\"#ffc21a\" %O%/>",
	"gift": "<rect x=\"3\" y=\"10\" width=\"18\" height=\"11\" rx=\"2\" fill=\"#ff5fa8\" %O%/><rect x=\"2\" y=\"7\" width=\"20\" height=\"4.5\" rx=\"1.5\" fill=\"#ff8fc8\" %O%/><path d=\"M12 7v14\" stroke=\"#ffd24a\" stroke-width=\"3\"/><path d=\"M12 7c-2-4-6-4-6-1.6S10 7 12 7c2 0 6 .8 6-1.6S14 3 12 7z\" fill=\"#ffd24a\" stroke=\"#0e5f73\" stroke-width=\"1.2\"/>",
	"clipboard": "<rect x=\"5\" y=\"4\" width=\"14\" height=\"18\" rx=\"2.5\" fill=\"#ffffff\" %O%/><rect x=\"9\" y=\"2\" width=\"6\" height=\"4\" rx=\"1.2\" fill=\"#ff5fa8\" stroke=\"#0e5f73\" stroke-width=\"1.2\"/><path d=\"M8 11.5l2 2 4.5-4.5M8 17.5h8\" fill=\"none\" stroke=\"#22c3c9\" stroke-width=\"2\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/>",
	"gem": "<path d=\"M6 3.5h12l4 5.5-10 12-10-12z\" fill=\"#5ad8ff\" %O%/><path d=\"M2 9h20M9 3.5L12 21l3-17.5\" fill=\"none\" stroke=\"#0e5f73\" stroke-width=\"1.1\"/><path d=\"M6.5 4.5L4 8.5h4z\" fill=\"#c8f4ff\"/>",
	"check": "<path d=\"M4.5 12.5l5 5 10-11\" fill=\"none\" stroke=\"#ffffff\" stroke-width=\"3.6\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/>",
	"flag": "<path d=\"M5 21.5V3\" stroke=\"#0e5f73\" stroke-width=\"2.4\" stroke-linecap=\"round\"/><path d=\"M6 4h13l-3.2 4 3.2 4H6z\" fill=\"#ffd24a\" %O%/>",
	"crown": "<path d=\"M3.5 18.5h17l1.5-11-5 4L12 4.5 7 11.5l-5-4z\" fill=\"#ffd24a\" %O%/><circle cx=\"12\" cy=\"14.5\" r=\"1.6\" fill=\"#ff5fa8\"/>",
	"trophy": "<path d=\"M7 6H3.5c0 4 1.5 6 4.5 6.5M17 6h3.5c0 4-1.5 6-4.5 6.5\" fill=\"none\" stroke=\"#0e5f73\" stroke-width=\"1.8\" stroke-linecap=\"round\"/><path d=\"M6.5 3h11v6.5a5.5 5.5 0 01-11 0z\" fill=\"#ffd24a\" %O%/><path d=\"M12 15v3.5\" stroke=\"#0e5f73\" stroke-width=\"2.4\"/><rect x=\"7\" y=\"18\" width=\"10\" height=\"3.5\" rx=\"1.4\" fill=\"#ff5fa8\" %O%/><path d=\"M9.5 5.5v3.5\" stroke=\"#fff3c4\" stroke-width=\"1.6\" stroke-linecap=\"round\"/>",
	"down": "<path d=\"M9 3h6v9h5l-8 9.5L4 12h5z\" fill=\"#ff5fa8\" stroke=\"#ffffff\" stroke-width=\"2\" stroke-linejoin=\"round\"/>",
	"gear": "<path d=\"M10.2 2.5h3.6l.5 2.6 1.9.8 2.2-1.5 2.5 2.5-1.5 2.2.8 1.9 2.6.5v3.6l-2.6.5-.8 1.9 1.5 2.2-2.5 2.5-2.2-1.5-1.9.8-.5 2.6h-3.6l-.5-2.6-1.9-.8-2.2 1.5-2.5-2.5 1.5-2.2-.8-1.9-2.6-.5v-3.6l2.6-.5.8-1.9-1.5-2.2 2.5-2.5 2.2 1.5 1.9-.8z\" fill=\"#c9d6dc\" %O%/><circle cx=\"12\" cy=\"12\" r=\"3.4\" fill=\"#ffffff\" %O%/>",
}

static var _cache := {}


## The icon `name` as a texture `px` pixels square.
static func texture(name: String, px: int) -> Texture2D:
	var key := "%s@%d" % [name, px]
	if _cache.has(key):
		return _cache[key]
	var svg := "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\" width=\"24\" height=\"24\">%s</svg>" % SHAPES[name].replace("%O%", O)
	var img := Image.new()
	img.load_svg_from_string(svg, px / 24.0)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


## The icon as a control `css` CSS pixels square (UiTheme.PX screen units each).
static func rect(name: String, css: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = texture(name, int(css * UiTheme.PX * 1.5))
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2.ONE * css * UiTheme.PX
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
