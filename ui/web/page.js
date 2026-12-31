// What a ctxlang program over ui_sdl asks of the page it is in, as functions its extern fns call: a library
// of Emscripten's (ui/tools/build_web.py gives it to the linker). It holds only what the browser alone can do;
// what is decided is ctxlang's (system.ctx, events.ctx and threads.ctx here, ui/sdl/web/layer.ctx).
//
// NAME__sig is NAME's result and parameters: v nothing, i a 32-bit integer, d a double, p a pointer or a usize,
// which comes as a Number. One with NAME__async suspends the program until its promise is kept.
//
// What the page keeps for them is Module.uiWeb (index.html makes it).
addToLibrary({
  // ---- waiting

  // Until an event of the page, or `ms` have passed (-1: only an event). The program goes on in a task of
  // its own (setTimeout), after every listener of the event, SDL's among them, has had it.
  ui_web_wait__sig: "vi",
  ui_web_wait__async: true,
  ui_web_wait__deps: ["$listenToPage"],
  ui_web_wait: (ms) => Asyncify.handleAsync(async () => {
    const web = Module.uiWeb ||= {};
    listenToPage(web);
    await new Promise((resolve) => {
      let timer = 0;
      web.wake = () => { web.wake = null; clearTimeout(timer); resolve(); };
      if (ms >= 0) timer = setTimeout(web.wake, ms);
    });
  }),

  // Once.
  $listenToPage: (web) => {
    if (web.listening) return;
    web.listening = true;
    web.dark = matchMedia("(prefers-color-scheme: dark)");
    // One movement is several events: a late one wakes the wait there is then, if any, not the one it came in.
    const wake = () => setTimeout(() => web.wake?.(), 0);
    for (const name of ["pointermove", "mousemove", "mousedown", "mouseup", "mouseover", "mouseout", "wheel", "keydown", "keyup", "keypress",
      "touchstart", "touchmove", "touchend", "touchcancel", "focus", "blur", "resize", "dragenter", "dragover", "drop", "beforeunload"])
      window.addEventListener(name, wake, { capture: true, passive: true });
    document.addEventListener("visibilitychange", wake);
    document.addEventListener("pointerlockchange", wake);
    web.dark.addEventListener("change", () => { web.themeChanged = true; wake(); });
    // Files dropped on the page: a copy of each in a file of the page's own.
    window.addEventListener("dragover", (e) => e.preventDefault());
    window.addEventListener("drop", async (e) => {
      e.preventDefault();
      const paths = [];
      for (const file of e.dataTransfer?.files ?? []) paths.push(await web.takeIn(file));
      web.dropped = [...(web.dropped ?? []), ...paths];
      wake();
    });
    web.takeIn = async (file) => {
      const path = `/tmp/picked/${file.name}`;
      Module.FS.mkdirTree("/tmp/picked");
      Module.FS.writeFile(path, new Uint8Array(await file.arrayBuffer()));
      return path;
    };
    // Work that isn't saved, or that the browser hasn't yet put away (index.html).
    window.addEventListener("beforeunload", (e) => { if (web.unsaved || web.kept?.idbPersistState) e.preventDefault(); });
  },

  ui_web_wait_frame__sig: "v",
  ui_web_wait_frame__async: true,
  ui_web_wait_frame: () => Asyncify.handleAsync(() => new Promise((resolve) => requestAnimationFrame(resolve))),

  // Whether the host has something to ask for that isn't in SDL's queue: the theme or the file picker's answer.
  ui_web_has_answer__sig: "i",
  ui_web_has_answer: () => (Module.uiWeb?.themeChanged || Module.uiWeb?.picked !== undefined ? 1 : 0),

  // ---- files in and out

  ui_web_count_dropped__sig: "i",
  ui_web_count_dropped: () => Module.uiWeb?.dropped?.length ?? 0,

  // The path of the first file dropped that wasn't taken yet, into `into`.
  ui_web_take_dropped__sig: "vpp",
  ui_web_take_dropped__deps: ["$stringToUTF8"],
  ui_web_take_dropped: (into, size) => { stringToUTF8(Module.uiWeb.dropped.shift(), into, size); },

  // The browser's picker, which it shows for a moment after a press of a button or a key.
  ui_web_ask_file__sig: "v",
  ui_web_ask_file: () => {
    const web = Module.uiWeb;
    const input = document.createElement("input");
    input.type = "file";
    const answer = (path) => { web.picked = path; web.wake?.(); };
    input.onchange = async () => answer(input.files.length ? await web.takeIn(input.files[0]) : "");
    input.oncancel = () => answer("");
    web.picked = undefined;
    web.picker = input;                    // kept: one nobody holds may never answer
    input.click();
  },

  ui_web_take_picked__sig: "ipp",
  ui_web_take_picked__deps: ["$stringToUTF8"],
  ui_web_take_picked: (into, size) => {
    const path = Module.uiWeb?.picked;
    if (path === undefined) return -1;
    Module.uiWeb.picked = undefined;
    return stringToUTF8(path, into, size);
  },

  ui_web_give_file__sig: "ipp",
  ui_web_give_file__deps: ["$UTF8ToString"],
  ui_web_give_file: (at, len) => {
    try {
      const path = UTF8ToString(at, len);
      const link = document.createElement("a");
      link.href = URL.createObjectURL(new Blob([Module.FS.readFile(path)]));
      link.download = path.slice(path.lastIndexOf("/") + 1);
      Module.FS.unlink(path);
      link.click();
      setTimeout(() => URL.revokeObjectURL(link.href), 60000);
      return 0;
    } catch { return 1; }
  },

  ui_web_note_unsaved__sig: "vi",
  ui_web_note_unsaved: (isUnsaved) => { (Module.uiWeb ||= {}).unsaved = isUnsaved !== 0; },

  // ---- printing

  // The PDF in a frame of its own that isn't seen, whose print dialog is the browser's. The one before it
  // goes when the next comes: the dialog may still be reading it until then.
  ui_web_print_pdf__sig: "ipp",
  ui_web_print_pdf: (at, size) => {
    try {
      const web = Module.uiWeb ||= {};
      const url = URL.createObjectURL(new Blob([HEAPU8.slice(at, at + size)], { type: "application/pdf" }));
      web.printed?.remove();
      if (web.printedUrl) URL.revokeObjectURL(web.printedUrl);
      const frame = document.createElement("iframe");
      frame.style.cssText = "position:fixed;right:0;bottom:0;width:0;height:0;border:0";
      frame.onload = () => frame.contentWindow.print();
      frame.src = url;
      document.body.append(frame);
      web.printed = frame;
      web.printedUrl = url;
      return 0;
    } catch { return 1; }
  },

  // ---- the clipboard

  ui_web_write_clipboard__sig: "vp",
  ui_web_write_clipboard__deps: ["$UTF8ToString"],
  ui_web_write_clipboard: (text) => { navigator.clipboard?.writeText(UTF8ToString(text)).catch(() => {}); },

  // The bytes of the clipboard's text, kept for ui_web_take_clipboard; -1: the browser refused.
  ui_web_read_clipboard__sig: "i",
  ui_web_read_clipboard__async: true,
  ui_web_read_clipboard__deps: ["$lengthBytesUTF8"],
  ui_web_read_clipboard: () => Asyncify.handleAsync(async () => {
    try {
      const text = await navigator.clipboard.readText();
      (Module.uiWeb ||= {}).clip = text;
      return lengthBytesUTF8(text);
    } catch { return -1; }
  }),

  ui_web_take_clipboard__sig: "vpp",
  ui_web_take_clipboard__deps: ["$stringToUTF8"],
  ui_web_take_clipboard: (into, size) => { stringToUTF8(Module.uiWeb.clip, into, size); },

  // ---- the system's theme and time zone

  ui_web_is_dark__sig: "i",
  ui_web_is_dark: () => (matchMedia("(prefers-color-scheme: dark)").matches ? 1 : 0),

  ui_web_take_theme_change__sig: "i",
  ui_web_take_theme_change: () => {
    const changed = Module.uiWeb?.themeChanged ? 1 : 0;
    if (changed) Module.uiWeb.themeChanged = false;
    return changed;
  },

  // Minutes east of UTC at a time.
  ui_web_get_offset__sig: "id",
  ui_web_get_offset: (unixMs) => -new Date(unixMs).getTimezoneOffset(),

  // ---- threads (threads.ctx)

  // The thread-locals of the program and its runtime, which build_web.py has the compiler put in one section
  // and the linker export the ends of. A page has one real thread, so there is one of each: the running
  // thread's. A program without tasks has none.
  $getThreadLocals: () => {
    const start = wasmExports["__start_web_locals"], stop = wasmExports["__stop_web_locals"];
    return start ? HEAPU8.subarray(Number(start.value), Number(stop.value)) : HEAPU8.subarray(0, 0);
  },

  ui_web_count_locals__sig: "p",
  ui_web_count_locals__deps: ["$getThreadLocals"],
  ui_web_count_locals: () => getThreadLocals().length,

  // As a new thread finds them.
  ui_web_clear_locals__sig: "v",
  ui_web_clear_locals__deps: ["$getThreadLocals"],
  ui_web_clear_locals: () => { getThreadLocals().fill(0); },

  // From one fiber to another, until one switches back: the thread-locals are kept in `locals` meanwhile, and
  // the other finds them clear, or as it left them. It is one call since ctxlang notes in a thread-local which
  // frame calls C, each time it does: one between the two would be noted for the wrong thread.
  // Asyncify runs this again when the fiber goes on.
  ui_web_switch__sig: "vppp",
  ui_web_switch__async: true,
  ui_web_switch__deps: ["$Asyncify", "$getThreadLocals", "emscripten_fiber_swap"],
  ui_web_switch: (from, to, locals) => {
    const live = getThreadLocals();
    if (Asyncify.state === Asyncify.State.Normal) {
      HEAPU8.set(live, locals);
      live.fill(0);
    } else live.set(HEAPU8.subarray(locals, locals + live.length));
    _emscripten_fiber_swap(from, to);
  },
});
