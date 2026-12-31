// ctxcheck: memory checked while a program runs (spec §14, Checked memory), which only a
// program built with `--check-memory` links. What is freed is never handed out again at the
// same address, and its pages can't be read or written, so that using it stops the program
// where it is used, and says where the memory was made and freed.
//
// Three stretches of address space, each handed out upwards and never twice: heap blocks, each
// on pages of its own; what arenas hand out; and the locals whose address is taken, each
// thread's in a part of its own. They are reserved, and pages are given memory as they are
// reached and lose it when what is on them is freed. What shares a page with something live is
// filled with 0xDD instead.
//
// Unlike the rest of the runtime it calls the operating system, for pages and for what a
// program is told when it touches one it may not.

#include "ctxrt.h"
#include <string.h>

#if defined(__APPLE__) && defined(__aarch64__)
#define PAGE 16384u                             // what Apple's processors protect at a time
#else
#define PAGE 4096u
#endif
#define STEP (1u << 16)                         // what is given memory at a time, at least
#define DEAD 0xDD

// ---- the operating system

#ifdef _WIN32

__declspec(dllimport) void *__stdcall VirtualAlloc(void *at, uint64_t size, uint32_t kind, uint32_t protect);
__declspec(dllimport) int __stdcall VirtualFree(void *at, uint64_t size, uint32_t kind);
typedef struct { uint32_t code, flags; void *next, *at; uint32_t count; uintptr_t info[15]; } fault_record;
typedef struct { fault_record *record; void *context; } fault_info;
__declspec(dllimport) void *__stdcall AddVectoredExceptionHandler(uint32_t first, long (__stdcall *fn)(fault_info *));

static char *take_space(uint64_t size) { return VirtualAlloc(NULL, size, 0x2000, 1); }
static int give_memory(char *at, uint64_t size) { return VirtualAlloc(at, size, 0x1000, 4) != NULL; }
static void drop_memory(char *at, uint64_t size) { VirtualFree(at, size, 0x4000); }

#else

#include <signal.h>
#include <sys/mman.h>
#ifndef MAP_NORESERVE
#define MAP_NORESERVE 0
#endif
#ifndef MAP_ANONYMOUS
#define MAP_ANONYMOUS MAP_ANON
#endif

static char *take_space(uint64_t size) {
    void *p = mmap(NULL, size, PROT_NONE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0);
    return p == MAP_FAILED ? NULL : p;
}
static int give_memory(char *at, uint64_t size) { return mprotect(at, size, PROT_READ | PROT_WRITE) == 0; }
static void drop_memory(char *at, uint64_t size) {
    mmap(at, size, PROT_NONE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE | MAP_FIXED, -1, 0);
}

#endif

// ---- a lock, the runtime's own being ctxrt.c's

static int lock_word;
static void lock(void) {
    while (__atomic_exchange_n(&lock_word, 1, __ATOMIC_ACQUIRE)) {
        while (__atomic_load_n(&lock_word, __ATOMIC_RELAXED)) {}
    }
}
static void unlock(void) { __atomic_store_n(&lock_word, 0, __ATOMIC_RELEASE); }

// ---- where: a call path, as far as SITE frames

#define SITE 10
typedef struct { const ctx_where *in[SITE]; uint32_t at[SITE]; } site;

static void note(site *s) {
    int n = 0;
    for (ctx_frame *f = ctx_frames_now(); f && n < SITE; f = f->up) {
        if (f->in->kind == CTX_HIDDEN) continue;
        if (f->in->kind == CTX_ENDS) break;
        s->in[n] = f->in;
        s->at[n++] = f->at;
    }
    if (n < SITE) s->in[n] = NULL;
}

// A message, built where nothing is allocated.
static char text[8192];
static uint64_t text_len;
static void put(const char *s) { while (*s && text_len < sizeof text - 1) text[text_len++] = *s++; }
static void put_num(uint64_t n) {
    char b[21];
    int i = 20;
    b[i] = 0;
    do b[--i] = (char)('0' + n % 10); while (n /= 10);
    put(b + i);
}
static void put_site(const char *what, const site *s) {
    put("\n  ");
    put(what);
    for (int i = 0; i < SITE && s->in[i]; i++) {
        put("\n    at ");
        put(s->in[i]->name);
        put(" (");
        put(ctx_file_name(s->in[i]->file));
        put(":");
        put_num(s->at[i] & 0xFFFFF);
        put(":");
        put_num(s->at[i] >> 20);
        put(")");
    }
}
_Noreturn static void stop(void) {
    if (text_len == sizeof text - 1) text[text_len - 1] = '.';
    ctx_panic_msg((ctx_slice){ text, text_len });
}

// ---- space handed out upwards

typedef struct { char *from, *at, *ready, *end; } space;     // [from, ready) has had memory

#define TB (1ull << 40)
static space heap_space, arena_space, local_space;
static int started;
static void watch_faults(void);

static void begin_space(space *s, uint64_t size) {
    // Less where the system won't reserve that much.
    char *p = NULL;
    while (!p && size >= TB / 64) {
        p = take_space(size);
        if (!p) size /= 2;
    }
    if (!p) ctx_panic_nopos("--check-memory: the system reserves no address space");
    s->from = s->at = s->ready = p;
    s->end = p + size;
}

static void begin(void) {
    if (started) return;
    started = 1;
    begin_space(&heap_space, 16 * TB);
    begin_space(&arena_space, 16 * TB);
    begin_space(&local_space, 32 * TB);
    watch_faults();
}

static char *up(char *p) { return (char *)(((uintptr_t)p + PAGE - 1) & ~(uintptr_t)(PAGE - 1)); }
static char *down(char *p) { return (char *)((uintptr_t)p & ~(uintptr_t)(PAGE - 1)); }

// size bytes on pages of their own, with no memory yet. Under the lock.
static char *take_pages(space *s, uint64_t size) {
    size = (size + PAGE - 1) & ~(uint64_t)(PAGE - 1);
    if ((uint64_t)(s->end - s->at) < size + PAGE) ctx_panic_nopos("--check-memory: the program has used all the address space it keeps for this");
    char *p = s->at;
    s->at = p + size + PAGE;                    // and one page that is never given memory
    return p;
}

static void end_arenas(const char *p, uint64_t size);       // those over memory that ends (arenas, below)

// ---- the heap: every block, in the order of their addresses

typedef struct { char *at; uint64_t len; uint32_t freed; site made, gone; } block;
static block *blocks;
static uint64_t nblocks, blocks_ready, live_bytes, live_blocks;
#define BLOCKS_SPACE (TB / 4)

static block *block_of(const char *p) {
    uint64_t lo = 0, hi = __atomic_load_n(&nblocks, __ATOMIC_ACQUIRE);
    while (lo < hi) {
        uint64_t mid = (lo + hi) / 2;
        if (blocks[mid].at <= p) lo = mid + 1; else hi = mid;
    }
    return lo ? &blocks[lo - 1] : NULL;
}

static void report_leaks(void);

void *ctx_check_allocate(uint64_t size, uint64_t align) {
    lock();
    begin();
    if (!blocks) {
        blocks = (block *)take_space(BLOCKS_SPACE);
        if (!blocks) ctx_panic_nopos("--check-memory: no address space for the list of blocks");
    }
    if ((nblocks + 1) * sizeof(block) > blocks_ready) {
        if (blocks_ready + (1 << 20) > BLOCKS_SPACE || !give_memory((char *)blocks + blocks_ready, 1 << 20)) { unlock(); return NULL; }
        blocks_ready += 1 << 20;
    }
    uint64_t room = align > PAGE ? size + align : size;
    char *p = take_pages(&heap_space, room);
    if (!give_memory(p, up((char *)room) - (char *)0)) { unlock(); return NULL; }
    if (align > PAGE) p = (char *)(((uintptr_t)p + align - 1) / align * align);
    block *b = &blocks[nblocks];
    b->at = p;
    b->len = size;
    b->freed = 0;
    note(&b->made);
    __atomic_store_n(&nblocks, nblocks + 1, __ATOMIC_RELEASE);
    live_bytes += size;
    live_blocks++;
    unlock();
    return p;
}

// The live block at p of len bytes, or a panic that says what p is.
static block *live_block(const char *p, uint64_t len) {
    block *b = block_of(p);
    text_len = 0;
    if (!b || p >= b->at + (b->len ? b->len : 1)) {
        put("a block freed or resized that the heap didn't give out");
        stop();
    }
    if (b->freed) {
        put("a block of ");
        put_num(b->len);
        put(" bytes freed or resized after it was freed");
        put_site("it was freed", &b->gone);
        put_site("it was made", &b->made);
        stop();
    }
    if (p != b->at || len != b->len) {
        put("part of a block freed or resized: it has ");
        put_num(b->len);
        put(" bytes, and ");
        put_num(len);
        put(" were given");
        put_site("it was made", &b->made);
        stop();
    }
    return b;
}

void ctx_check_free(void *p, uint64_t len) {
    block *b = live_block(p, len);
    lock();
    b->freed = 1;
    note(&b->gone);
    live_bytes -= b->len;
    live_blocks--;
    end_arenas(b->at, b->len);
    unlock();
    drop_memory(down(b->at), up(b->at + (b->len ? b->len : 1)) - down(b->at));
}

void *ctx_check_resize(void *p, uint64_t old, uint64_t size, uint64_t align) {
    live_block(p, old);
    void *to = ctx_check_allocate(size, align);
    if (!to) return NULL;
    memcpy(to, p, old < size ? old : size);
    ctx_check_free(p, old);
    return to;
}

uint64_t ctx_check_live(void) { return live_bytes; }

// ---- arenas, each known by its buffer's address
//
// An arena has a stretch of space, and what it hands out is in runs along it: a run is as far
// from its start as the arena's offsets are from the run's. A restore cuts the runs and takes
// their memory, and what is handed out next begins another run past it.

typedef struct run { struct run *below; uint64_t from, to; char *at; int cut; } run;
typedef struct arena {
    struct arena *next;
    const char *buf;
    run *top;
    char *free, *ready, *end;                   // its stretch: handed out below free, with memory below ready
    uint64_t room;                              // the next stretch's bytes
    struct arena *under, *later, *earlier;
} arena;
static arena *arenas[4096];
static arena *free_arenas;
// The arenas over a heap block or over another arena's memory, which end with it, by the MiB
// their buffer starts in. One over a local's ends when its function returns, and is in its
// thread's list (`under`).
static arena *nested[4096];
static arena **nested_at(const char *p) { return &nested[((uintptr_t)p >> 20) * 11400714819323198485ull >> 52]; }

static int in_space(const space *s, const char *p) { return p >= s->from && p < s->end; }

// The last stretches that were dropped, to say where.
typedef struct { char *from, *to; site at; } drop;
#define DROPS 65536u
static drop *drops;
static uint64_t ndrops;

static void *small(uint64_t size) {             // for good, zeroed; under the lock
    static char *at, *end;
    size = (size + 15) & ~15ull;
    if ((uint64_t)(end - at) < size) {
        uint64_t n = size > (1 << 20) ? size : 1 << 20;
        n = (n + PAGE - 1) & ~(uint64_t)(PAGE - 1);
        at = take_space(n);
        if (!at || !give_memory(at, n)) ctx_panic_nopos("--check-memory: out of memory");
        end = at + n;
    }
    char *p = at;
    at += size;
    return p;
}

static run *free_runs;
static void note_local_arena(arena *a);

static arena **arena_at(const char *buf) {
    uint64_t h = (uintptr_t)buf * 11400714819323198485ull >> 52;
    arena **a = &arenas[h & 4095];
    while (*a && (*a)->buf != buf) a = &(*a)->next;
    return a;
}

// Offsets `to` and on of run r are freed: their memory goes.
static void drop_from(run *r, uint64_t to) {
    char *from = r->at + (to - r->from), *end = r->at + (r->to - r->from);
    if (from >= end) return;
    if (!drops) {
        drops = (drop *)take_space(DROPS * sizeof(drop));
        if (!drops || !give_memory((char *)drops, DROPS * sizeof(drop))) ctx_panic_nopos("--check-memory: out of memory");
    }
    drop *d = &drops[ndrops++ % DROPS];
    d->from = from;
    d->to = up(end);
    note(&d->at);
    end_arenas(from, end - from);
    char *whole = up(from), *last = up(end);
    if (from < whole) memset(from, DEAD, whole - from);
    if (whole < last) drop_memory(whole, last - whole);
}

static void cut_runs(arena *a, uint64_t to) {
    while (a->top) {
        run *r = a->top;
        if (r->from >= to) {
            drop_from(r, r->from);
            a->top = r->below;
            r->below = free_runs;
            free_runs = r;
            continue;
        }
        if (r->to > to) {
            drop_from(r, to);
            r->to = to;
            r->cut = 1;
        }
        return;
    }
}

void ctx_check_arena_cut(const void *buf, uint64_t to) {
    lock();
    arena *a = *arena_at(buf);
    if (a) cut_runs(a, to);
    unlock();
}

void *ctx_check_arena_take(const void *buf, uint64_t from, uint64_t size) {
    lock();
    begin();
    arena **slot = arena_at(buf);
    if (!*slot) {
        arena *n = free_arenas;
        if (n) free_arenas = n->next; else n = small(sizeof(arena));
        n->next = NULL;
        n->buf = buf;
        n->top = NULL;
        n->free = n->ready = n->end = NULL;
        n->room = STEP;
        n->under = NULL;
        *slot = n;
        n->later = n->earlier = NULL;
        if (in_space(&heap_space, buf) || in_space(&arena_space, buf)) {
            arena **first = nested_at(buf);
            n->earlier = *first;
            if (*first) (*first)->later = n;
            *first = n;
        }
        if (in_space(&local_space, buf)) note_local_arena(n);
    }
    arena *a = *slot;
    run *r = a->top;
    char *p = r ? r->at + (from - r->from) : NULL;
    if (!r || r->cut || from < r->to || (uint64_t)(p - (char *)0) + size > (uint64_t)(a->end - (char *)0)) {
        // As aligned as the arena's own offset is.
        uint64_t skew = ((uintptr_t)buf + from) % PAGE;
        if ((uint64_t)(a->end - a->free) < size + skew) {
            // Each stretch of an arena's is twice the last, up to 1 GiB.
            uint64_t room = size + skew > a->room ? size + skew : a->room;
            room = (room + PAGE - 1) & ~(uint64_t)(PAGE - 1);
            if (a->room < (1ull << 30)) a->room *= 2;
            a->free = a->ready = take_pages(&arena_space, room);
            a->end = a->free + room;
        }
        run *n = free_runs;
        if (n) free_runs = n->below; else n = small(sizeof(run));
        n->below = r;
        n->from = from;
        n->at = p = a->free + skew;
        n->cut = 0;
        a->top = r = n;
    }
    r->to = from + size;
    a->free = up(p + size);
    if (a->free > a->ready) {
        uint64_t n = a->free - a->ready;
        // More than asked for, up to a sixteenth of what the run has: most arenas go on.
        uint64_t more = (uint64_t)(p - r->at) / 16 & ~(uint64_t)(PAGE - 1);
        if (more < STEP) more = STEP;
        if (n < more) n = more;
        if (n > (uint64_t)(a->end - a->ready)) n = a->end - a->ready;
        if (!give_memory(a->ready, n)) { unlock(); return NULL; }
        a->ready += n;
    }
    unlock();
    return p;
}

// The size bytes at p are over, and with them the arenas whose buffers are there. Under the lock.
static void end_arena(arena **a) {
    arena *x = *a;
    *a = x->next;
    arena **first = nested_at(x->buf);
    if (x == *first || x->later) {
        if (x->later) x->later->earlier = x->earlier; else *first = x->earlier;
        if (x->earlier) x->earlier->later = x->later;
        x->later = x->earlier = NULL;
    }
    cut_runs(x, 0);
    x->next = free_arenas;
    free_arenas = x;
}

static void end_arenas(const char *p, uint64_t size) {
    for (uintptr_t m = (uintptr_t)p >> 20; m <= (uintptr_t)(p + size - 1) >> 20 && size; m++) {
        arena **first = nested_at((const char *)(m << 20));
        for (arena *a = *first; a;) {
            if (a->buf >= p && a->buf < p + size) {
                end_arena(arena_at(a->buf));
                a = *first;                     // cutting it may have ended others
            } else {
                a = a->earlier;
            }
        }
    }
}

// Pages from the system were given back (std's mem::release), and any arena over them ends.
void ctx_check_released(const void *p, uint64_t size) {
    lock();
    for (int i = 0; i < 4096; i++) {
        for (arena **a = &arenas[i]; *a;) {
            if ((*a)->buf >= (const char *)p && (*a)->buf < (const char *)p + size) {
                end_arena(a);
                a = &arenas[i];
            } else {
                a = &(*a)->next;
            }
        }
    }
    unlock();
}

// ---- locals whose address is taken

#define PART (4ull << 30)                       // of the space, a thread's at a time
typedef struct { const ctx_where *in; char *from, *to; } dead;
#define DEADS 1024u
typedef struct locals {
    char *at, *ready, *end;                     // the thread's part: [.., at) was handed out
    char *live;                                 // what is above it is dead
    char *low, *high;                           // [low, high) lost its memory last
    uint64_t since;                             // bytes handed out since then
    struct locals *next;
    arena *arenas;                              // over its locals, the last made first
    uint64_t ndead;
    dead was[DEADS];                            // the last functions that returned
} locals;
static __thread locals *here;
static locals *all_locals;

static void note_local_arena(arena *a) {
    if (!here) return;
    a->under = here->arenas;
    here->arenas = a;
}

static void next_part(locals *t) {
    lock();
    begin();
    if (local_space.end - local_space.at < (int64_t)PART) local_space.at = local_space.from;     // all of it dead by now
    t->at = t->ready = t->live = t->low = t->high = local_space.at;
    t->end = local_space.at += PART;
    t->end -= PAGE;
    t->since = 0;
    unlock();
}

void ctx_locals_begin(ctx_locals *m, const ctx_where *in) {
    locals *t = here;
    if (!t) {
        lock();
        t = small(sizeof(locals));
        t->next = all_locals;
        all_locals = t;
        unlock();
        next_part(t);
        here = t;
    }
    m->in = in;
    m->live = t->live;
    m->from = t->at;
    m->part = t->end;
}

void *ctx_local(uint64_t size) {
    locals *t = here;
    size = (size + 15) & ~15ull;
    if ((uint64_t)(t->end - t->at) < size) next_part(t);
    char *p = t->at;
    t->at = p + size;
    if (t->at > t->ready) {
        uint64_t n = up(t->at) - t->ready;
        if (n < STEP) n = STEP;
        if (n > (uint64_t)(t->end - t->ready)) n = t->end - t->ready;
        if (!give_memory(t->ready, n)) ctx_panic_nopos("--check-memory: out of memory for locals");
        t->ready += n;
    }
    t->live = t->at;
    t->since += size;
    return p;
}

void ctx_locals_end(ctx_locals *m) {
    locals *t = here;
    if (m->part != t->end) {                    // it went on in another part
        t->live = t->at;
        return;
    }
    while (t->arenas && t->arenas->buf >= m->from && t->arenas->buf < t->at) {
        lock();
        arena *a = t->arenas;
        t->arenas = a->under;
        arena **slot = arena_at(a->buf);
        if (*slot == a) end_arena(slot);
        unlock();
    }
    char *own = t->live > m->from ? t->live : m->from;
    memset(m->from, DEAD, own - m->from);
    dead *d = &t->was[t->ndead++ % DEADS];
    d->in = m->in;
    d->from = m->from;
    d->to = t->at;
    t->live = m->live;
    char *lo = up(t->live), *hi = down(t->at);
    if (hi <= lo) return;
    if (lo >= t->low) {
        if (lo < t->high) lo = t->high;
        if (t->since < STEP || hi <= lo) return;
        drop_memory(lo, hi - lo);
        if (up(t->live) < t->high) lo = t->low;
        t->low = lo;
    } else {
        if (t->since < STEP && (uint64_t)(t->low - lo) < STEP) return;
        drop_memory(lo, t->low - lo);
        if (hi > t->high) drop_memory(t->high, hi - t->high);
        t->low = lo;
    }
    t->high = hi;
    t->since = 0;
}

uint64_t ctx_check_stack(void) { return (uint64_t)(uintptr_t)__builtin_frame_address(0); }

// ---- a page that may not be touched was

_Noreturn static void fault(const char *p, int write) {
    text_len = 0;
    const char *use = write ? "written" : "read";
    if (started && p >= heap_space.from && p < heap_space.end) {
        block *b = block_of(p);
        if (b && b->freed && p < up(b->at + b->len)) {
            put("memory ");
            put(use);
            put(" after it was freed: byte ");
            put_num(p - b->at);
            put(" of a block of ");
            put_num(b->len);
            put_site("it was freed", &b->gone);
            put_site("it was made", &b->made);
            stop();
        }
        put("memory ");
        put(use);
        put(" past the end of a heap block");
        if (b) put_site("the block before it was made", &b->made);
        stop();
    }
    if (started && p >= arena_space.from && p < arena_space.end) {
        put("an arena's memory ");
        put(use);
        put(" after a reset, a restore or the arena's end freed it");
        for (uint64_t k = 0; k < DROPS && k < ndrops; k++) {
            drop *d = &drops[(ndrops - 1 - k) % DROPS];
            if (p >= d->from && p < d->to) {
                put_site("it was freed", &d->at);
                break;
            }
        }
        stop();
    }
    if (started && p >= local_space.from && p < local_space.end) {
        put("a local ");
        put(use);
        put(" after its function returned");
        const ctx_where *in = NULL;
        for (locals *t = all_locals; t && !in; t = t->next) {
            // The innermost call it was in: the first of them that returned.
            for (uint64_t k = t->ndead > DEADS ? t->ndead - DEADS : 0; k < t->ndead && !in; k++) {
                dead *d = &t->was[k % DEADS];
                if (p >= d->from && p < d->to) in = d->in;
            }
        }
        if (in) {
            put(": one of ");
            put(in->name);
        }
        stop();
    }
    put("memory ");
    put(use);
    put(p < (const char *)65536 ? " through a pointer to nothing" : " that isn't the program's");
    stop();
}

#ifdef _WIN32
static long __stdcall on_fault(fault_info *f) {
    if (f->record->code != 0xC0000005u || f->record->count < 2) return 0;
    fault((const char *)f->record->info[1], f->record->info[0] == 1);
}
static void watch_faults(void) { AddVectoredExceptionHandler(1, on_fault); }
#else
static void on_fault(int signal, siginfo_t *info, void *context) {
    (void)signal;
    (void)context;
    fault(info->si_addr, 0);
}
static void watch_faults(void) {
    struct sigaction a;
    memset(&a, 0, sizeof a);
    a.sa_sigaction = on_fault;
    a.sa_flags = SA_SIGINFO | SA_NODEFER;
    sigaction(SIGSEGV, &a, NULL);
    sigaction(SIGBUS, &a, NULL);
}
#endif

// ---- what is left at the end, for std's rt: a line for each place that made some of it, the
// most bytes first, at most LINES of them; empty if nothing is

#define LINES 10
ctx_slice ctx_check_left(void) {
    text_len = 0;
    if (!live_blocks) return (ctx_slice){ text, 0 };
    put("check-memory: ");
    put_num(live_blocks);
    put(live_blocks == 1 ? " heap block was" : " heap blocks were");
    put(" never freed, ");
    put_num(live_bytes);
    put(" bytes\n");
    static struct { const block *b; uint64_t blocks, bytes; } top[4096];
    uint32_t n = 0;
    for (uint64_t i = 0; i < nblocks; i++) {
        block *b = &blocks[i];
        if (b->freed) continue;
        uint32_t k = 0;
        while (k < n && memcmp(&top[k].b->made, &b->made, sizeof(site)) != 0) k++;
        if (k == 4096) continue;
        if (k == n) top[n++].b = b;
        top[k].blocks++;
        top[k].bytes += b->len;
    }
    for (int line = 0; line < LINES; line++) {
        uint32_t best = 0;
        for (uint32_t k = 1; k < n; k++) if (top[k].bytes > top[best].bytes) best = k;
        if (!n || !top[best].bytes) break;
        put("  ");
        put_num(top[best].blocks);
        put(top[best].blocks == 1 ? " block, " : " blocks, ");
        put_num(top[best].bytes);
        put(" bytes");
        put_site("  made", &top[best].b->made);
        put("\n");
        top[best].bytes = 0;
    }
    return (ctx_slice){ text, text_len };
}
