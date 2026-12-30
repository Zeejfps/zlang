// What a ctxlang program over ui_sdl needs in a browser that SDL and Emscripten don't do as it wants
// (ui/tools/build_web.py links it):
//
//   - SDL_WaitEventTimeout waits for the page's next event, where SDL's looks at its queue every
//     few milliseconds; a page with nothing to do does nothing.
//   - SDL_GL_SwapWindow waits for the browser's next frame, where SDL's only lets it run.
//   - The clipboard is the system's, where SDL's is the page's own.
//   - The system's theme and time zone (ui/sdl/web/layer.ctx).
//   - C's variadic functions std calls with fixed arguments. Linux's conventions pass both alike and
//     WASM's don't: build_web.py has the program call these in their place.
//
// The linker gives the program the __wrap_ ones. The waits suspend it with Asyncify.
#include <SDL2/SDL.h>
#include <emscripten.h>
#include <errno.h>
#include <fcntl.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/syscall.h>

// ---- waiting

// Until an event of the page, or `ms` have passed (-1: only an event). The program goes on in a task of
// its own (setTimeout), after every listener of the event, SDL's among them, has had it.
EM_ASYNC_JS(void, web_wait, (int ms), {
    const web = Module.uiWeb ||= {};
    if (!web.listening) {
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
    }
    await new Promise((resolve) => {
        let timer = 0;
        web.wake = () => { web.wake = null; clearTimeout(timer); resolve(); };
        if (ms >= 0) timer = setTimeout(web.wake, ms);
    });
});

EM_ASYNC_JS(void, web_wait_frame, (void), { await new Promise((resolve) => requestAnimationFrame(resolve)); });

int __real_SDL_WaitEventTimeout(SDL_Event *event, int timeout);

// SDL_PollEvent is SDL_WaitEventTimeout with no time to wait, so it comes here too.
int __wrap_SDL_WaitEventTimeout(SDL_Event *event, int timeout) {
    const Uint64 start = SDL_GetTicks64();
    for (;;) {
        if (__real_SDL_WaitEventTimeout(event, 0)) return 1;
        if (timeout == 0) return 0;
        int left = -1;
        if (timeout >= 0) {
            const Uint64 passed = SDL_GetTicks64() - start;
            if (passed >= (Uint64)timeout) return 0;
            left = timeout - (int)passed;
        }
        web_wait(left);
        // The theme isn't in SDL's queue: the host asks for it once this returns.
        if (EM_ASM_INT({ return Module.uiWeb.themeChanged ? 1 : 0; })) return 0;
    }
}

// The browser shows what was drawn once the program lets it run.
void __wrap_SDL_GL_SwapWindow(SDL_Window *window) {
    (void)window;
    web_wait_frame();
}

// ---- the clipboard

int __real_SDL_SetClipboardText(const char *text);
char *__real_SDL_GetClipboardText(void);

// SDL's own copy is kept for a browser that refuses the system's.
int __wrap_SDL_SetClipboardText(const char *text) {
    EM_ASM({ navigator.clipboard?.writeText(UTF8ToString(Number($0))).catch(() => {}); }, text);
    return __real_SDL_SetClipboardText(text);
}

// The bytes of the clipboard's text, kept for web_take_clipboard; -1: the browser refused.
EM_ASYNC_JS(int, web_read_clipboard, (void), {
    try {
        const text = await navigator.clipboard.readText();
        (Module.uiWeb ||= {}).clip = text;
        return lengthBytesUTF8(text);
    } catch { return -1; }
});

char *__wrap_SDL_GetClipboardText(void) {
    const int len = web_read_clipboard();
    if (len < 0) return __real_SDL_GetClipboardText();
    char *text = SDL_malloc((size_t)len + 1);
    if (!text) return NULL;
    EM_ASM({ stringToUTF8(Module.uiWeb.clip, Number($0), $1); }, text, len + 1);
    return text;
}

// ---- the system's theme and time zone

int ui_web_is_dark(void) { return EM_ASM_INT({ return matchMedia("(prefers-color-scheme: dark)").matches ? 1 : 0; }); }

int ui_web_take_theme_change(void) {
    return EM_ASM_INT({
        const changed = Module.uiWeb?.themeChanged ? 1 : 0;
        if (changed) Module.uiWeb.themeChanged = false;
        return changed;
    });
}

// Minutes east of UTC at a time.
int ui_web_get_offset(double unix_ms) { return EM_ASM_INT({ return -new Date($0).getTimezoneOffset(); }, unix_ms); }

// ---- the program's end

// Emscripten forgets a main that was suspended when it returns: this one says so (Module.onExit).
// build_web.py names the program's own ctx_main.
int ctx_main(int argc, char **argv);
int main(int argc, char **argv) { exit(ctx_main(argc, argv)); }

// ---- C's variadic functions

int web_open(const char *path, int flags, unsigned mode) { return open(path, flags, mode); }
int web_fcntl(int fd, int cmd, int64_t arg) { return fcntl(fd, cmd, arg); }
int web_prctl(int option, uint64_t a, uint64_t b, uint64_t c, uint64_t d) {
    (void)option; (void)a; (void)b; (void)c; (void)d;
    errno = EINVAL;
    return -1;
}
int64_t web_syscall(int64_t number, int64_t a, int64_t b) {
    (void)number; (void)a; (void)b;
    errno = ENOSYS;
    return -1;
}
