// What a ctxlang program over ui_sdl needs in a browser that SDL and Emscripten don't do as it wants
// (ui/tools/build_web.py links it):
//
//   - SDL_WaitEventTimeout waits for the page's next event, where SDL's looks at its queue every
//     few milliseconds; a page with nothing to do does nothing.
//   - SDL_GL_SwapWindow waits for the browser's next frame, where SDL's only lets it run.
//   - The canvas keeps the page's size, whatever size the program asks its window to have.
//   - The clipboard is the system's, where SDL's is the page's own.
//   - Files are picked, dropped and downloaded, and a page with unsaved work asks before it closes.
//   - A PDF goes to the browser's print dialog.
//   - The system's theme and time zone (ui/sdl/web/layer.ctx).
//   - Memory that costs nothing until it is used.
//   - Errors numbered as Linux numbers them.
//   - C's variadic functions std calls with fixed arguments. Linux's conventions pass both alike and
//     WASM's don't: build_web.py has the program call these in their place.
//
// The linker gives the program the __wrap_ ones. The waits suspend it with Asyncify.
#include <SDL2/SDL.h>
#include <emscripten.h>
#include <emscripten/html5.h>
#include <errno.h>
#include <fcntl.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

// ---- threads (threads.c), in a program that has them

#ifdef WEB_THREADS
int web_run_threads(void);
double web_get_thread_wait(void);
#else
static int web_run_threads(void) { return 0; }
static double web_get_thread_wait(void) { return -1; }
#endif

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
    }
    await new Promise((resolve) => {
        let timer = 0;
        web.wake = () => { web.wake = null; clearTimeout(timer); resolve(); };
        if (ms >= 0) timer = setTimeout(web.wake, ms);
    });
});

EM_ASYNC_JS(void, web_wait_frame, (void), { await new Promise((resolve) => requestAnimationFrame(resolve)); });

int __real_SDL_WaitEventTimeout(SDL_Event *event, int timeout);

// Files that were dropped, as SDL tells of them elsewhere.
static int push_dropped(void) {
    const int count = EM_ASM_INT({ return Module.uiWeb?.dropped?.length ?? 0; });
    if (!count) return 0;
    SDL_Event event = { .drop = { .type = SDL_DROPBEGIN, .windowID = 1 } };
    SDL_PushEvent(&event);
    for (int i = 0; i < count; i++) {
        char path[4096];
        EM_ASM({ stringToUTF8(Module.uiWeb.dropped.shift(), Number($0), $1); }, path, (int)sizeof path);
        event = (SDL_Event){ .drop = { .type = SDL_DROPFILE, .windowID = 1, .file = SDL_strdup(path) } };
        if (SDL_PushEvent(&event) <= 0) SDL_free(event.drop.file);
    }
    event = (SDL_Event){ .drop = { .type = SDL_DROPCOMPLETE, .windowID = 1 } };
    SDL_PushEvent(&event);
    return count;
}

// SDL_PollEvent is SDL_WaitEventTimeout with no time to wait, so it comes here too.
int __wrap_SDL_WaitEventTimeout(SDL_Event *event, int timeout) {
    // SDL's handler of a page that closes says nothing to it, and Emscripten can't read that with 64-bit
    // memory. web_wait has one.
    static int is_quiet;
    if (!is_quiet) {
        is_quiet = 1;
        emscripten_set_beforeunload_callback(NULL, NULL);
    }
    const Uint64 start = SDL_GetTicks64();
    for (;;) {
        push_dropped();
        if (__real_SDL_WaitEventTimeout(event, 0)) return 1;
        // A loop that only looks, a script's, never waits: this is its threads' turn.
        if (timeout == 0) return web_run_threads() ? __real_SDL_WaitEventTimeout(event, 0) : 0;
        int left = -1;
        if (timeout >= 0) {
            const Uint64 passed = SDL_GetTicks64() - start;
            if (passed >= (Uint64)timeout) return 0;
            left = timeout - (int)passed;
        }
        // The threads have their turn while the page has none.
        if (web_run_threads()) continue;
        const double until = web_get_thread_wait();
        if (until >= 0 && (left < 0 || until < left)) left = (int)until;
        web_wait(left);
        // The theme and the file picker aren't in SDL's queue: the host asks for them once this returns.
        if (EM_ASM_INT({ return Module.uiWeb.themeChanged || Module.uiWeb.picked !== undefined ? 1 : 0; })) return 0;
    }
}

// The browser shows what was drawn once the program lets it run.
void __wrap_SDL_GL_SwapWindow(SDL_Window *window) {
    (void)window;
    web_run_threads();
    web_wait_frame();
}

// ---- the canvas

// The page sizes the canvas, and SDL draws at the size it has. A size the program gives its window would
// only have the browser stretch what it draws.
void __wrap_SDL_SetWindowSize(SDL_Window *window, int w, int h) { (void)window; (void)w; (void)h; }
void __wrap_SDL_SetWindowMinimumSize(SDL_Window *window, int w, int h) { (void)window; (void)w; (void)h; }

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

// ---- files in and out

// The browser's picker, which it shows for a moment after a press of a button or a key.
void ui_web_ask_file(void) {
    EM_ASM({
        const web = Module.uiWeb;
        const input = document.createElement("input");
        input.type = "file";
        const answer = (path) => { web.picked = path; web.wake?.(); };
        input.onchange = async () => answer(input.files.length ? await web.takeIn(input.files[0]) : "");
        input.oncancel = () => answer("");
        web.picked = undefined;
        web.picker = input;                    // kept: one nobody holds may never answer
        input.click();
    });
}

int ui_web_take_picked(char *into, size_t size) {
    return EM_ASM_INT({
        const path = Module.uiWeb?.picked;
        if (path === undefined) return -1;
        Module.uiWeb.picked = undefined;
        return stringToUTF8(path, Number($0), Number($1));
    }, into, size);
}

int ui_web_give_file(const char *path, size_t len) {
    return EM_ASM_INT({
        try {
            const path = UTF8ToString(Number($0), Number($1));
            const link = document.createElement("a");
            link.href = URL.createObjectURL(new Blob([Module.FS.readFile(path)]));
            link.download = path.slice(path.lastIndexOf("/") + 1);
            Module.FS.unlink(path);
            link.click();
            setTimeout(() => URL.revokeObjectURL(link.href), 60000);
            return 0;
        } catch { return 1; }
    }, path, len);
}

void ui_web_note_unsaved(int is_unsaved) { EM_ASM({ (Module.uiWeb ||= {}).unsaved = $0 !== 0; }, is_unsaved); }

// ---- printing

// The PDF in a frame of its own that isn't seen, whose print dialog is the browser's. The one before it
// goes when the next comes: the dialog may still be reading it until then.
int ui_web_print_pdf(const void *pdf, size_t size) {
    return EM_ASM_INT({
        try {
            const web = Module.uiWeb ||= {};
            const at = Number($0);
            const url = URL.createObjectURL(new Blob([HEAPU8.slice(at, at + Number($1))], { type: "application/pdf" }));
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
    }, pdf, size);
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

// ---- memory

// std's pages come from mmap, and an arena is given far more than it will use (mem::reserve): elsewhere a
// page costs nothing until it is touched, but Emscripten's mmap writes zeros over all of it. These are
// taken from the end of the heap, which is zero and untouched. What is given back is kept for the next.
#define WEB_PAGE 65536
static struct { char *at; size_t size; } web_free[64];

static size_t web_round(size_t size) { return (size + WEB_PAGE - 1) & ~(size_t)(WEB_PAGE - 1); }

void *web_mmap(void *at, size_t size, int prot, int flags, int fd, int64_t offset) {
    if (!(flags & MAP_ANONYMOUS)) return mmap(at, size, prot, flags, fd, offset);
    size = web_round(size);
    for (int i = 0; i < 64; i++) {
        if (web_free[i].size != size) continue;
        web_free[i].size = 0;
        return memset(web_free[i].at, 0, size);
    }
    const uintptr_t end = (uintptr_t)sbrk(0);
    const size_t skip = web_round(end) - end;
    if (size > PTRDIFF_MAX - skip || sbrk((intptr_t)(skip + size)) == (void *)-1) {
        errno = ENOMEM;
        return MAP_FAILED;
    }
    return (void *)(end + skip);
}

// Past 64 kept regions of different sizes one is lost, not freed.
int web_munmap(void *at, size_t size) {
    if ((uintptr_t)at % WEB_PAGE != 0) return munmap(at, size);
    for (int i = 0; i < 64; i++) {
        if (web_free[i].size) continue;
        web_free[i].at = at;
        web_free[i].size = web_round(size);
        break;
    }
    return 0;
}

// ---- the program's end

// Emscripten forgets a main that was suspended when it returns: this one says so (Module.onExit).
// build_web.py names the program's own ctx_main.
int ctx_main(int argc, char **argv);
int main(int argc, char **argv) {
    const int code = ctx_main(argc, argv);
    // Forced: a thread that began (threads.c) counts as work the page still has.
    emscripten_force_exit(code);
}

// ---- errors' numbers

#define EIO_LINUX 5

// std reads errno as Linux numbers it (std/os/posix/os.ctx), and Emscripten numbers it as WASI does.
static const unsigned char LINUX[256] = {
    [E2BIG] = 7, [EACCES] = 13, [EADDRINUSE] = 98, [EADDRNOTAVAIL] = 99, [EAFNOSUPPORT] = 97, [EAGAIN] = 11, [EALREADY] = 114,
    [EBADF] = 9, [EBUSY] = 16, [ECANCELED] = 125, [ECHILD] = 10, [ECONNABORTED] = 103, [ECONNREFUSED] = 111, [ECONNRESET] = 104,
    [EDEADLK] = 35, [EDESTADDRREQ] = 89, [EDOM] = 33, [EDQUOT] = 122, [EEXIST] = 17, [EFAULT] = 14, [EFBIG] = 27,
    [EHOSTUNREACH] = 113, [EILSEQ] = 84, [EINPROGRESS] = 115, [EINTR] = 4, [EINVAL] = 22, [EIO] = 5, [EISCONN] = 106,
    [EISDIR] = 21, [ELOOP] = 40, [EMFILE] = 24, [EMLINK] = 31, [EMSGSIZE] = 90, [ENAMETOOLONG] = 36, [ENETDOWN] = 100,
    [ENETUNREACH] = 101, [ENFILE] = 23, [ENODEV] = 19, [ENOENT] = 2, [ENOEXEC] = 8, [ENOLCK] = 37, [ENOMEM] = 12,
    [ENOPROTOOPT] = 92, [ENOSPC] = 28, [ENOSYS] = 38, [ENOTCONN] = 107, [ENOTDIR] = 20, [ENOTEMPTY] = 39, [ENOTSOCK] = 88,
    [ENOTSUP] = 95, [ENOTTY] = 25, [ENXIO] = 6, [EOVERFLOW] = 75, [EPERM] = 1, [EPIPE] = 32, [EPROTO] = 71,
    [EPROTONOSUPPORT] = 93, [EPROTOTYPE] = 91, [ERANGE] = 34, [EROFS] = 30, [ESPIPE] = 29, [ESRCH] = 3, [ESTALE] = 116,
    [ETIMEDOUT] = 110, [ETXTBSY] = 26, [EXDEV] = 18,
};

// std's own errno. C's is taken from and cleared, so that one std clears stays clear until a call fails.
int *web___errno_location(void) {
    static int own;
    if (errno) {
        own = errno < 256 && LINUX[errno] ? LINUX[errno] : EIO_LINUX;
        errno = 0;
    }
    return &own;
}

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
