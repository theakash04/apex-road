class_name UiStyle
extends RefCounted
## Shared look of the game's UI: fonts, colours and small drawing helpers.
##
## Design notes (what the UI borrows from racing broadcasts and sim HUDs):
##  * Dark, slightly translucent panels with a thin coloured edge, so the 3D scene stays visible.
##  * One accent colour (signal red) for actions and warnings, amber for "attention", and the
##    same few status colours everywhere: green = good / personal best, purple = overall best,
##    yellow = caution, red = bad or penalty.
##  * Big tabular numbers in a condensed font for things you read at a glance (speed, gear, time);
##    small caps labels in a muted tone for everything else.
##  * Nothing in the middle of the screen except race-control messages, so the road stays clear.
##
## Fonts (SIL OFL, see assets/fonts/LICENSE.md): Rajdhani for text and numbers, Chakra Petch for titles.

const ACCENT := Color(1.0, 0.23, 0.19)
const AMBER := Color(1.0, 0.72, 0.1)
const GREEN := Color(0.25, 0.9, 0.45)
const PURPLE := Color(0.76, 0.42, 1.0)
const CYAN := Color(0.3, 0.8, 1.0)
const INK := Color(0.94, 0.95, 0.97)
const DIM := Color(0.94, 0.95, 0.97, 0.6)
const PANEL := Color(0.035, 0.04, 0.055, 0.78)
const PANEL_SOLID := Color(0.045, 0.05, 0.065, 0.94)
const EDGE := Color(1, 1, 1, 0.09)

static var _text: Font
static var _text_bold: Font
static var _title: Font
static var _title_semi: Font


static func text() -> Font:
	if _text == null:
		_text = _load("res://assets/fonts/Rajdhani-Medium.ttf")
	return _text


static func bold() -> Font:
	if _text_bold == null:
		_text_bold = _load("res://assets/fonts/Rajdhani-Bold.ttf")
	return _text_bold


static func title() -> Font:
	if _title == null:
		_title = _load("res://assets/fonts/ChakraPetch-Bold.ttf")
	return _title


static func title_semi() -> Font:
	if _title_semi == null:
		_title_semi = _load("res://assets/fonts/ChakraPetch-SemiBold.ttf")
	return _title_semi


static func _load(path: String) -> Font:
	var f := load(path) as Font
	return f if f != null else ThemeDB.fallback_font


## A flat rounded panel. `edge` is the border colour; `left` > 0 draws a coloured bar on the left.
static func box(bg: Color = PANEL, edge: Color = EDGE, radius: int = 10, border: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(border)
	sb.set_corner_radius_all(radius)
	return sb


## Green / purple / yellow like the timing screens: purple = best of everyone, green = your best.
static func delta_color(d: float) -> Color:
	return GREEN if d <= 0.0 else Color(1.0, 0.45, 0.35)


static func fmt_delta(d: float) -> String:
	return "%s%.3f" % ["+" if d > 0.0 else "-", absf(d)]


## "1:23.456" for times, "--:--.---" when there is none.
static func fmt_time(t: float) -> String:
	return LapTimer.fmt(t)


## Race time with an hour field when needed: 12:03.411.
static func fmt_total(t: float) -> String:
	return LapTimer.fmt(t)


## Three-letter driver code from the name, like a timing tower: "SKY", "J SMITH" -> "SMI".
static func driver_code(driver_name: String) -> String:
	var parts := driver_name.strip_edges().split(" ", false)
	var base := driver_name.strip_edges() if parts.size() <= 1 else parts[parts.size() - 1]
	var letters := ""
	for ch in base.to_upper():
		if ch >= "A" and ch <= "Z":
			letters += ch
	if letters.length() < 3:
		letters = (letters + "XXX").substr(0, 3) if letters.length() == 0 else letters + "-".repeat(3 - letters.length())
	return letters.substr(0, 3)
