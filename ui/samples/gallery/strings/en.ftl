### The gallery's words. ui/samples/gallery/strings.ctx is made from this file and its
### translations, and checked in, since several programs add the gallery (demo_gl, kotor's
### uispike, the engine's ui_demo):
###   kotor/tools/ctxc run l10n/tools/strings -- ui/samples/gallery/strings ui/samples/gallery/strings.ctx gallery::tr

## The frame around the pages.
# The window's title (demo_gl's).
gallery-window-title = ui gallery
gallery-title = Gallery
gallery-show-page = Show this page
gallery-dark = Dark
gallery-dark-tip = The dark palette
gallery-light = Light
gallery-light-tip = The light palette
gallery-system = System
gallery-system-tip = The palette the system chose, followed as it changes
# The last frame's counts, in the corner.
# @arg elements: i64
# @arg shapes: i64
# @arg dropped: i64
# @arg problems: i64
gallery-stats = { $elements } elements, { $shapes } shapes, { $dropped } dropped, { $problems } problems

## The pages' titles, in the page switcher.
page-basic = Basic
page-text = Text
page-windows = Windows
page-data = Data
page-frames = Frames
page-titles = Titles
page-motion = Motion
page-split = Split
page-dock = Dock
page-list = List
page-editor = Editor
page-markdown = Markdown
page-images = Images
page-notices = Notices
page-cells = Cells

## The basic page.
basic-buttons = Buttons
basic-save = Save
basic-save-tip = Counts a click
basic-cancel = Cancel
basic-disabled = Disabled
# @arg clicks: i64
basic-clicked = Clicked { $clicks } times; Cancel starts again
basic-grows = A button that grows
# The close button's tooltip; the button shows an `x`.
basic-close = Close
basic-choices = Checkboxes and radio buttons
basic-notifications = Enable notifications
basic-autosave = Save automatically
basic-autosave-tip = Saves every five minutes
basic-remember = Remember me (disabled)
basic-small = Small
basic-medium = Medium
basic-large = Large
basic-huge = Huge
basic-marks = Icons, from Lucide
basic-roles = Kinds, a diff and the marks
basic-passed = Passed
basic-waiting = Waiting
basic-note = Note
basic-failed = Failed
# After a diff's counts: the file it changed.
basic-diff-file = in theme.ctx
# A mark's name: one of the eight colours a program tells things apart by.
# @arg number: i64
basic-agent = Agent { $number }
basic-values = Sliders and progress
# @arg volume: f64
basic-volume = Volume { NUMBER($volume, minimumFractionDigits: 1, maximumFractionDigits: 1) } %
basic-volume-tip = Drag, or use the arrow keys
# @arg brightness: f64
basic-brightness = Brightness { NUMBER($brightness, minimumFractionDigits: 1, maximumFractionDigits: 1) }
basic-balance = Balance
basic-volume-level-tip = Follows the volume
basic-pictures = Pictures, separators and spacers
basic-picture-tip = Made by the program, drawn at its texel size
basic-spacer = A spacer pushes
basic-to-the-end = to the end

## The text page.
text-fields = Text fields
text-name = Name
text-name-hint = Your name
text-name-tip = Enter shows it below
text-email = Email
text-email-hint = name@example.com
text-email-tip = No spaces
text-password = Password
text-password-hint = Masked
text-pin = PIN
text-pin-hint = 4 digits
text-pin-tip = Digits only, four at most
text-read-only = Read only
# The read-only field's text.
text-read-only-text = Not enabled: no editing.
# The name field's starting text: a person's name.
text-start-name = Ada Lovelace
# The password field's starting text, shown masked.
text-start-secret = hunter2
# The long field's starting text, which runs past the field.
text-start-long = A line much longer than its field: click in it and press End, or drag past its edge, and it scrolls with the caret.
# @arg name: []u8
text-entered = Entered: { $name }
text-press-enter = Press Enter in the name field
text-long = A long text, scrolled with its caret
# @arg used: i64
# @arg size: i64
text-bytes-used = { $used } of { $size } bytes used
text-numbers = Numbers: drag sideways, or click and type
text-count = Count
text-count-tip = 0 to 100
text-price = Price
text-scale = Scale
# @arg count: f64
# @arg price: f64
text-count-price = Count { NUMBER($count, maximumFractionDigits: 0) }, price { NUMBER($price, minimumFractionDigits: 2, maximumFractionDigits: 2) }

## The windows page.
windows-menus = A menu bar: click a title, or Tab to it and use the arrows
windows-file = File
windows-new = New
windows-open = Open...
windows-opened = Open
windows-open-recent = Open recent
windows-older = Older
windows-open-notes = Open notes.txt
windows-open-plan = Open plan.md
windows-open-2023 = Open 2023.txt
windows-autosave = Save automatically
windows-close-windows = Close windows
windows-edit = Edit
windows-undo = Undo
windows-nothing-to-undo = Nothing to undo
windows-cut = Cut
windows-copy = Copy
windows-paste = Paste
windows-view = View
windows-word-wrap = Word wrap
windows-show-grid = Show grid
windows-tasks-window = Tasks window
windows-notes-window = Notes window
# @arg last: []u8
windows-last-picked = Last picked: { $last }
# What the status line says before anything was picked.
windows-none-yet = none yet
windows-controls = Windows and a dialog
windows-tasks-tip = Drag its title, its corner; fold it with the arrow
windows-open-dialog = Open the dialog
windows-open-dialog-tip = A modal card: Escape closes it
windows-combos = Combo boxes
windows-fruit = Fruit
windows-fruit-tip = Sixteen items: the list scrolls
windows-size = Size
windows-disabled = Disabled
windows-small = Small
windows-medium = Medium
windows-large = Large
windows-context = A context menu
windows-right-click = Right-click here
windows-copy-context = Copy (context)
windows-paste-context = Paste (context)
windows-more = More
windows-rename = Rename
windows-rename-context = Rename (context)
windows-delete = Delete
windows-delete-context = Delete (context)
windows-drag = Drag and drop: fruit, vegetables
windows-basket = Basket (fruit)
windows-crate = Crate (vegetables)
windows-empty-bins = Empty the bins
windows-dropped-basket = Dropped into the basket
windows-dropped-crate = Dropped into the crate
windows-tasks = Tasks
windows-list = List
windows-check-all = Check all
windows-clear-all = Clear all
# @arg number: i64
windows-task-number = Task number { $number }
windows-notes = Notes
windows-fits = A window that fits its content.
windows-press-forward = Press in a window to bring it forward.
windows-confirm-something = Confirm something
windows-close-question = Close the windows?
windows-both-close = Both windows close; the View menu opens them again.
windows-cancel = Cancel
windows-close-them = Close them
windows-closed = Closed the windows

## The fruit and vegetables of the combo box and the chips.
fruit-apple = Apple
fruit-apricot = Apricot
fruit-banana = Banana
fruit-blueberry = Blueberry
fruit-cherry = Cherry
fruit-coconut = Coconut
fruit-fig = Fig
fruit-grape = Grape
fruit-kiwi = Kiwi
fruit-lemon = Lemon
fruit-mango = Mango
fruit-melon = Melon
fruit-orange = Orange
fruit-peach = Peach
fruit-pear = Pear
fruit-plum = Plum
veg-leek = Leek
veg-kale = Kale

## The data page.
data-list = A virtual list of 10,000 rows (click, arrows, PageUp/PageDown, Home/End, Enter)
# @arg number: i64
data-item = Item { $number }
# @arg size: i64
data-kb = { $size } KB
# @arg selected: i64
# @arg activated: i64
# @arg context: i64
data-selection = Selected { $selected }, activated { $activated }, menu asked on { $context }
data-tabs = Tabs and a tree (Left/Right on the tabs; arrows on the tree)
data-files = Files
data-notes = Notes
data-about = About this page
data-kept = The tree's open folders are kept while this tab is shown.
data-pinned = Its state is pinned with keep_state on the hidden tab's page.
data-by-path = Rows, tabs and nodes are found by path: views/Files/src.
data-table = A table of 1,000 rows: Time fixed, Source and Message grow
data-time = Time
data-source = Source
data-message = Message
data-renderer = renderer
data-audio = audio
data-scripts = scripts
data-long-message = A message long enough that its cell cuts it short with dots
# @arg number: i64
data-event = Event { $number } handled
data-plot = A line plot of 64 values, three of them NaN
data-history = 100,000 rows of a graph: drag the header's dividers; Ctrl, Shift, Ctrl+A to select
data-commit = Commit
data-author = Author
data-hash = Hash
data-age = Age
# @arg number: i64
data-change = Change { $number }
# @arg count: i64
# @arg number: i64
data-picked = { $count ->
    [one] { $count } row selected
   *[other] { $count } rows selected
}, last picked { $number }
data-colour = Colour: type hex and press Enter, or drag a channel

## The frames page.
frames-none = This program gave the gallery no frame picture.
frames-sizes = One frame at three sizes: the corners keep theirs
frames-small = Small
frames-larger = Larger
frames-fills = Edges and centre stretched, and tiled
frames-stretched = Stretched
frames-tiled = Tiled
frames-no-centre = No centre
frames-buttons = Framed buttons: a frame a state
frames-framed = Framed
frames-counts = Counts a click
frames-reset = Reset
frames-disabled = Disabled
# @arg clicks: i64
frames-clicked = Clicked { $clicks } times

## The titles page.
titles-no-field = No distance-field face: the host registers one as the gallery's title font (demo_gl does).
titles-banner = A banner: outlined, its glow breathing (one field a glyph, any size)
titles-quest = Quest complete
titles-location = A location title: a soft shadow, and a cool glow
titles-place = Dantooine
titles-place-under = The Jedi Enclave
titles-sizes = Sizes: the same field at 16, 24, 40 and 64
titles-field = Field
titles-look = The banner's look, in logical units (an effect reaches no further than the field: 16 pixels at 64)
# @arg size: f64
titles-size = Size { NUMBER($size, maximumFractionDigits: 0) }
# @arg outline: f64
titles-outline = Outline { NUMBER($outline, minimumFractionDigits: 1, maximumFractionDigits: 1) }
# @arg glow: f64
titles-glow = Glow { NUMBER($glow, minimumFractionDigits: 1, maximumFractionDigits: 1) }

## The motion page.
motion-reduce = Reduce motion
motion-reduce-tip = Every tween at its end at once
motion-slide = A panel that slides and fades in when shown
motion-show-panel = Show the panel
motion-came-down = A message that came down into place.
motion-pulse-section = A button that pulses while the pointer is over it
motion-pulse = Pulse
motion-banner-section = A banner that scales in past its size and settles
motion-show-banner = Show banner
motion-quest = Quest complete
motion-colour = A colour that follows its target
motion-warm = Warm

## The split page.
split-intro = Drag a bar between two panels, double-click it to put it back, or reach it with Tab and move it with the arrow keys.
split-files = Files
split-files-note = Keeps its width when the window is resized; at least 120 wide.
split-editor = Editor
split-editor-note = Shares the height with the output; each at least 60 high.
split-output = Output
split-output-note = The rest of the height.
# The sizes the program keeps: the side panel's width in logical units, and the editor's share
# of the height in percent.
# @arg width: f64
# @arg share: f64
split-sizes = Side panel { NUMBER($width, maximumFractionDigits: 0) } units wide; editor { NUMBER($share, maximumFractionDigits: 0) } % of the height

## The dock page.
dock-intro = Drag a tab to reorder it, onto another group to join it, to a group's side to split it, or to the dock's edge; Escape puts it back. Right-click a tab, or use ⋮, for its menu. Ctrl+Tab and Ctrl+W work on the group last clicked.
dock-save = Save layout
dock-load = Load layout
dock-reset = Reset layout
# What the last button did: the layout saved as JSON, its size in bytes.
# @arg bytes: i64
dock-saved = Saved, { $bytes } bytes of JSON
dock-loaded = Loaded the saved layout
dock-nothing-saved = Nothing saved yet
dock-refused = The saved layout was refused; the default is kept
dock-files = Files
dock-search = Search
dock-outline = Outline
dock-output = Output
dock-problems = Problems
dock-empty = No file open
dock-files-note = Keeps its width when the window is resized. It cannot be closed.
dock-search-note = Tabs that do not fit the strip are listed under the arrow.
dock-outline-note = The panel of a tab keeps its state when the tab is hidden or moved.
dock-editor-note = A file. Its group stays when its last tab closes, with this page's empty content.
dock-output-note = Docked at the bottom edge: keeps its height.
dock-problems-note = The dot before a tab's name is the program's colour.

## The list page: a row list of a hundred thousand rows (ui/PLAN.md section 12.11).
list-intro = A hundred thousand rows of one line, of a few, of hundreds, and one of a megabyte: only the rows in view are recorded, and in the tall rows only the lines in view. Scrolled up, the view stays put while rows come; at the end it stays at the end.
list-append = Add a row every quarter second
list-append-tip = Rows come at the end, as a transcript's do
list-prepend = Add a thousand rows above
list-prepend-tip = Rows come before the first, as older turns do: the view does not move
list-to-end = Go to the end
list-to-huge = Go to the megabyte
list-pinned = Pinned to the end
list-unpinned = Scrolled up: stays put
# How many rows there are.
# @arg count: i64
list-count = { $count } rows
list-no-memory = This page keeps its rows in memory its program gives it, and this program gave none.
# A row's heading: its number among the rows (below zero for the rows added above).
# @arg number: i64
list-row = Row { $number }
list-short = A row of one line.
list-several = A row of a few lines: its note is long enough to wrap two or three times at the width of the list, so it is taller than a row of one line, and the list measures it when it is first drawn.
# One sentence of a tall row's text, which is this sentence many times over.
list-tall = A tall row of hundreds of lines draws only the lines in view.
# One sentence of the row of a megabyte, which is this sentence over and over.
list-huge = This row is a megabyte of text, broken into lines once and drawn a view at a time.

## The editor page: the multi-line editor (ui/PLAN.md section 12.13).
editor-document = A long document: a hundred kilobytes, drawn a view at a time
# The document's length and its lines as drawn.
# @arg bytes: i64
# @arg lines: i64
editor-document-size = { $bytes } bytes in { $lines } lines
# One paragraph of the long document, which is this paragraph over and over, numbered.
# @arg number: i64
editor-paragraph = Paragraph { $number }. An editor keeps its text in memory the program gives, breaks it into lines once and again only where it changes, and draws the lines in view, so typing in a long document costs what it does in a short one. It is as high as its lines up to its most, then it scrolls with the caret.
editor-composer = The composer: Enter sends, Shift+Enter starts a new line
editor-composer-hint = Message
editor-composer-tip = Enter sends it, Shift+Enter starts a new line
editor-composer-help = Two lines high while empty, it grows to twelve, then scrolls.
editor-send = Send
# Above the last message sent: how many have been sent.
# @arg count: i64
editor-sent = Sent ({ $count }), the last:
editor-read-only = Read only
# The read-only editor's text.
editor-note-text = A read-only editor: the caret moves, its text is selected and copied, and nothing changes it. Its lines wrap as any editor's do.
editor-no-memory = This page keeps its texts in memory its program gives it, and this program gave none.

## The markdown page: markdown as ui/markdown shows it (ui/PLAN.md sections 12.14 and 12.15).
# The five documents to pick from: the sample, a code block in every language, the two streaming
# in, a megabyte of the sample, a megabyte of code.
markdown-sample = Sample
markdown-code = Code
markdown-stream = Streaming
markdown-megabyte = A megabyte
markdown-big-code = A megabyte of code
# Starts the stream again from nothing.
markdown-stream-again = Stream again
# The document shown: its size, its lines as laid out, and how many times it was laid out.
markdown-size = { NUMBER($bytes) } bytes, { NUMBER($lines) } lines, laid out { NUMBER($layouts) } times
# A link clicked: the gallery opens nothing, it says what a program would be asked.
markdown-link = A link asked to open { $url }
markdown-no-memory = This page keeps its documents in memory its program gives it, and this program gave none.

## The images page: pictures dropped or pasted (ui/PLAN.md section 12.16).
images-hint = Drop picture files on this page (PNG, JPEG, GIF, BMP, WebP), or paste one. Click a picture to see it whole.
images-paste = Paste a picture
images-paste-tip = The clipboard's picture; its text when it holds none is left
images-pasted = Pasted
images-no-picture = the clipboard holds no picture
images-view-tip = See it whole
images-remove = Remove
# A picture's kind (a format's name), its size in pixels and its file's size.
# @arg kind: []u8
# @arg width: i64
# @arg height: i64
# @arg kilobytes: i64
images-info = { $kind } · { $width } × { $height } · { $kilobytes } KB
# A picture made in code: its size in pixels.
# @arg width: i64
# @arg height: i64
images-info-made = Made in code · { $width } × { $height }
images-no-memory = This page keeps its pictures in memory its program gives it, and this program gave none.

## The notices page: desktop notifications (ui/PLAN.md section 12.17).
notices-hint = A notification appears only while no window of the program has the focus: press a button, then switch to another window within three seconds. A click on the notification brings the gallery back, and is listed below.
notices-new = Notify in 3 s
notices-replace = Replace the last in 3 s
# The notification is asked for, and shows three seconds after the press.
notices-waiting = Showing it three seconds after the press…
notices-shown = Shown.
notices-kept = Kept, not shown: a run without a window shows none.
notices-focused = Not shown: a window of the gallery had the focus.
notices-refused = Refused: this host shows no notifications, or the system's settings turned them off for the gallery.
# The notification's body (its title is the window's).
# @arg number: i64
notices-body = Notification { $number }, from the Notices page.
# @arg number: i64
notices-body-replace = Notification { $number }, in place of the last.
notices-clicks = Clicks received
notices-no-clicks = None yet.
# A click on the notification of tag $tag.
# @arg tag: []u8
notices-click = Clicked: { $tag }

## The cells page: text on a grid, as a terminal draws it (ui/PLAN.md section 2.7).
cells-no-font = No monospace font was found.
cells-smaller = Smaller
cells-larger = Larger
# @arg width: i64
# @arg height: i64
# @arg row: i64
# @arg column: i64
cells-at = Cells of { $width } by { $height } pixels. The pointer is on row { $row }, column { $column }. Drag to select.
