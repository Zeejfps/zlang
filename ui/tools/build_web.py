#!/usr/bin/env python3
"""Builds a ctxlang program over ui_sdl for a browser: WebAssembly and WebGL 2, by Emscripten.

    python ui/tools/build_web.py [DIR] [--out OUT] [--title TITLE] [--emsdk EMSDK] [--args ARGS] [--keep NAME] [--names] [--quick]

DIR is the program's (ui/samples/demo_gl), OUT the folder the page is put in (out/web). Serve OUT over
HTTP (`python -m http.server -d OUT`): a browser runs no WebAssembly from a file. EMSDK is Emscripten's
SDK, $EMSDK or G:/Dev/emsdk.

ctxc has no web target, so this stands in for one: the program's files are those its build program
names on this system (`ctxc graph`), with this system's layers of std and ui_sdl swapped for Linux's
and ui/sdl/web's and the shaders for ui/gl_es's, and with ui/web's files, which are what a browser lacks
of Linux's C library and SDL; `ctxc build` makes one C file of them, for Emscripten.
"""
import argparse
import hashlib
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tarfile
import time
import urllib.request

UI = pathlib.Path(__file__).resolve().parent.parent
ROOT = UI.parent
STD = ROOT / "ctxlang" / "std"
RT = ROOT / "ctxlang" / "ctxc" / "rt"

# The faces a page has, where ui_fonts looks for a Linux system's.
FONTS_URL = "https://github.com/dejavu-fonts/dejavu-fonts/releases/download/version_2_37/dejavu-fonts-ttf-2.37.tar.bz2"
FONTS_SUM = "fa9ca4d13871dd122f61258a80d01751d603b4d3ee14095d65453b4e846e17d7"
FONTS = ["DejaVuSans", "DejaVuSans-Bold", "DejaVuSans-Oblique", "DejaVuSans-BoldOblique",
         "DejaVuSansMono", "DejaVuSansMono-Bold", "DejaVuSansMono-Oblique", "DejaVuSansMono-BoldOblique"]
FONTS_AT = "/usr/share/fonts/truetype/dejavu"

# What std calls of the C library that ui/web's files stand in for: their export web_NAME is called in NAME's
# place, and what they themselves call c_NAME is the library's own.
REPLACED = ["open", "fcntl", "prctl", "syscall", "mmap", "munmap", "__errno_location", "exit",
            "nanosleep", "sched_yield", "eventfd", "read", "write", "close", "poll"]
REPLACED += [f"pthread_{name}" for name in ["attr_init", "attr_setstacksize", "attr_destroy", "create", "detach", "join", "self", "setname_np",
                                            "mutex_lock", "mutex_trylock", "mutex_unlock", "mutex_destroy",
                                            "cond_wait", "cond_timedwait", "cond_signal", "cond_broadcast", "cond_destroy"]]
# What the program and SDL's own code call of SDL that ui/web/events.ctx stands in for.
WRAPPED = ["SDL_WaitEventTimeout", "SDL_GL_SwapWindow", "SDL_SetWindowSize", "SDL_SetWindowMinimumSize",
           "SDL_SetClipboardText", "SDL_GetClipboardText"]


def run(what, args, **more):
    began = time.monotonic()
    done = subprocess.run([str(a) for a in args], **more)
    print(f"build_web: {what}: {time.monotonic() - began:.0f} s", flush=True)
    if done.returncode != 0:
        raise SystemExit(f"build_web: {what} failed")


def run_ctxc(*args):
    # Git Bash's own path rules, whatever the caller has set: the wrapper relies on them.
    env = {k: v for k, v in os.environ.items() if k not in ("MSYS_NO_PATHCONV", "MSYS2_ARG_CONV_EXCL")}
    run(f"ctxc {args[0]}", [shutil.which("bash") or "bash", (ROOT / "kotor/tools/ctxc").as_posix(), *args], env=env)


def list_std():
    """std's files as ctxc's driver lists them for Linux (ctxlang/ctxc/drive.ctx, std_files)."""
    files = sorted(STD.glob("*.ctx"))
    for folder in sorted(p.parent for p in STD.glob("*/api.ctx")):
        files += sorted(folder.rglob("*.ctx"))
    return files + sorted((STD / "os/posix").glob("*.ctx")) + sorted((STD / "os/linux").glob("*.ctx"))


def list_program(folder, work):
    """What `ctxc build` takes of the program: its files, with the flags that go before one."""
    listing = work / "files.txt"
    run_ctxc("graph", pathlib.Path(folder).as_posix(), (work / "gen").as_posix(), listing.as_posix())
    layer = re.compile(r"(.*)/(windows|macos|linux|posix)/[^/]+\.ctx")
    layered = []
    shaders = (UI / "gl/glsl").as_posix() + "/"
    out, exe = [], None
    for line in listing.read_text(encoding="utf-8").splitlines():
        kind, _, value = line.partition("\t")
        value = value.replace("\\", "/")
        if kind == "status" and value != "ok":
            raise SystemExit(f"build_web: ctxc graph: {value}")
        if kind == "exe":
            if exe:
                break                       # the first executable is the program
            exe = value
        elif kind == "place":
            out.insert(len(out) - 1, "--place")
            out.insert(len(out) - 1, value)
        elif kind == "file" and (its := layer.match(value)):
            if its[1] not in layered:
                layered.append(its[1])
        elif kind == "file" and value.endswith("_test.ctx") and "/ui/test/" not in value:
            continue                        # what may run on this system alone
        elif kind == "file" and not value.startswith(shaders):
            out.append(value)
    # A package with a folder for each system: its own for a page, or else Linux's.
    for top in map(pathlib.Path, layered):
        for part in ["web"] if (top / "web").is_dir() else ["posix", "linux"]:
            out += sorted(p.as_posix() for p in (top / part).glob("*.ctx"))
    out += sorted(p.as_posix() for part in ["gl_es", "web"] for p in (UI / part).glob("*.ctx"))
    return exe, out


def fetch_fonts(work):
    into = work / "fonts"
    if all((into / f"{f}.ttf").exists() for f in FONTS):
        return into
    archive = work / "dejavu.tar.bz2"
    with urllib.request.urlopen(FONTS_URL, timeout=60) as got:
        data = got.read()
    if hashlib.sha256(data).hexdigest() != FONTS_SUM:
        raise SystemExit("build_web: the fonts fetched are not the ones expected")
    archive.write_bytes(data)
    into.mkdir(exist_ok=True)
    with tarfile.open(archive) as tar:
        for member in tar.getmembers():
            name = pathlib.PurePosixPath(member.name).name
            if member.isfile() and (name in [f"{f}.ttf" for f in FONTS] or name == "LICENSE"):
                (into / name).write_bytes(tar.extractfile(member).read())
    return into


def main():
    ask = argparse.ArgumentParser()
    ask.add_argument("dir", nargs="?", default=str(UI / "samples/demo_gl"))
    ask.add_argument("--out", default=str(ROOT / "out/web"))
    ask.add_argument("--title", default="ui gallery")
    ask.add_argument("--emsdk", default=os.environ.get("EMSDK", "G:/Dev/emsdk"))
    ask.add_argument("--args", default="", help="the program's arguments when the address has none, with spaces between")
    ask.add_argument("--keep", default="", metavar="NAME", help="keep the files of the program's home, /home/NAME, in the browser between visits")
    ask.add_argument("--names", action="store_true", help="keep the functions' names, for the browser's stack traces and profiler")
    ask.add_argument("--quick", action="store_true", help="optimize less: a slower, larger program, built sooner")
    opts = ask.parse_args()
    out = pathlib.Path(opts.out).resolve()
    work = out.parent / (out.name + "-work")
    work.mkdir(parents=True, exist_ok=True)
    out.mkdir(parents=True, exist_ok=True)

    exe, files = list_program(pathlib.Path(opts.dir).resolve(), work)
    made = work / f"{exe}.c"
    run_ctxc("build", made.as_posix(), *[p.as_posix() for p in list_std()], "--", *files)
    text = made.read_text(encoding="utf-8")
    has_threads = "ctx_thread_" in text     # as drive.ctx tells (uses_threads)
    for name in REPLACED:
        text = text.replace(f'CTX_SYMBOL("{name}")', f'CTX_SYMBOL("web_{name}")').replace(f'CTX_SYMBOL("c_{name}")', f'CTX_SYMBOL("{name}")')
    made.write_text(text, encoding="utf-8", newline="\n")

    fonts = fetch_fonts(work)
    emsdk = pathlib.Path(opts.emsdk)
    env = dict(os.environ, EM_CONFIG=str(emsdk / ".emscripten"))
    env.setdefault("EM_CACHE", str(out.parent / "emcache"))
    env.setdefault("EMCC_CORES", str(min(8, os.cpu_count() or 1)))
    emcc = [sys.executable, emsdk / "upstream/emscripten/emcc.py", "-sMEMORY64=1", "-O1" if opts.quick else "-O2"]
    ports = ["-sUSE_SDL=2", "-sUSE_FREETYPE=1", "-sUSE_HARFBUZZ=1"]
    ctx = ["-std=gnu11", "-w", "-fwrapv", "-fno-optimize-sibling-calls", "-fno-strict-aliasing", "-I", RT, f'-DCTX_PROGRAM_NAME="{exe}"']
    units = {"program": (made, [*ctx, "-Dmain=web_program"])}           # ui/web/system.ctx has C's main
    # A program without tasks is linked without the runtime's part of threads (drive.ctx, uses_threads).
    names = ["ctxrt", "ctxfloat"] + (["ctxthread"] if has_threads else [])
    threads = ["-DCTX_THREADS", '-D_Thread_local=__attribute__((section("web_locals")))'] if has_threads else []
    units |= {name: (RT / f"{name}.c", ctx) for name in names}
    jobs, sums = [], {}
    for name, (source, flags) in units.items():
        # Compiled again only when its text, the runtime's header or its flags changed.
        kept = work / f"{name}.o.sum"
        now = hashlib.sha256(b"".join([source.read_bytes(), (RT / "ctxrt.h").read_bytes(), repr([*map(str, emcc), *map(str, flags), threads]).encode()])).hexdigest()
        if (work / f"{name}.o").exists() and kept.exists() and kept.read_text() == now:
            continue
        kept.unlink(missing_ok=True)
        sums[name] = now
        jobs.append((name, subprocess.Popen([str(a) for a in [*emcc, *flags, *threads, "-c", source, "-o", work / f"{name}.o"]], env=env)))
    began = time.monotonic()
    failed = [name for name, job in jobs if job.wait() != 0]
    print(f"build_web: emcc: {time.monotonic() - began:.0f} s", flush=True)
    if failed:
        raise SystemExit(f"build_web: emcc failed: {', '.join(failed)}")

    for name, now in sums.items():
        (work / f"{name}.o.sum").write_text(now)

    run("the link", [
        *emcc, *[work / f"{name}.o" for name in units], *ports, "-o", out / f"{exe}.js", "--js-library", UI / "web/page.js",
        "-sASYNCIFY=1", "-sASYNCIFY_STACK_SIZE=1048576", "-sSTACK_SIZE=16MB",
        "-sINITIAL_MEMORY=64MB", "-sALLOW_MEMORY_GROWTH=1", "-sMAXIMUM_MEMORY=16GB",
        "-sMIN_WEBGL_VERSION=2", "-sMAX_WEBGL_VERSION=2", "-sGL_ENABLE_GET_PROC_ADDRESS=1",
        *(["--profiling-funcs"] if opts.names else []), "-sEXIT_RUNTIME=1", "-sFORCE_FILESYSTEM=1", "-sEXPORTED_RUNTIME_METHODS=FS,IDBFS,ENV,addRunDependency,removeRunDependency", "-lidbfs.js",
        *[f"-Wl,--wrap={name}" for name in WRAPPED],
        *([f"-Wl,--export=__{end}_web_locals" for end in ("start", "stop")] if has_threads else []),
        *[a for f in FONTS for a in ("--preload-file", f"{fonts / (f + '.ttf')}@{FONTS_AT}/{f}.ttf")],
        "--preload-file", f"{UI / 'icons/lucide/lucide.ttf'}@/ui/icons/lucide/lucide.ttf",
    ], env=env)
    page = (UI / "web/index.html").read_text(encoding="utf-8")
    (out / "index.html").write_text(page.replace("TITLE", opts.title, 1).replace("ARGUMENTS", json.dumps(opts.args.split())).replace("KEEP", json.dumps(opts.keep or None)).replace("PROGRAM", exe), encoding="utf-8", newline="\n")
    size = sum(p.stat().st_size for p in out.iterdir() if p.is_file())
    print(f"build_web: {exe} is in {out}, {size / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
