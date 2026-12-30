// Threads for a ctxlang program in a browser: the C functions std starts them by and waits with
// (std/os/posix/os.ctx, threads), as fibers that take turns on the page's own thread. A page may have
// real ones only where its server sends the headers that isolate it, and this needs none.
//
// Nothing runs at the same time: a thread goes on until it waits, sleeps, yields or ends. So one that
// computes for long holds the page up, as the program's own thread would, and no lock is ever
// contended but across a wait. The first thread, main, runs the others when it waits: for an event
// (web.c), for a frame, or here.
//
// ui/tools/build_web.py links this into a program that is threaded and has it call web_NAME for NAME.
#include <emscripten.h>
#include <emscripten/fiber.h>
#include <errno.h>
#include <math.h>
#include <poll.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define ASYNC_STACK (256 * 1024)               // what a thread's calls are kept in while it waits

typedef struct web_thread web_thread;
struct web_thread {
    emscripten_fiber_t fiber;
    web_thread *next;
    void *(*entry)(void *);
    void *arg;
    enum { READY, WAITING, ENDED } state;
    int woken, detached;
    const void *on;                            // what it waits for, or null for a time alone
    double until;                              // and at most until then, by emscripten_get_now
    void *stack, *async_stack;
    char *locals;                              // its thread-locals, kept here while it doesn't run
};

// The thread-locals of the program and its runtime, which build_web.py has the compiler put in one
// section. A page has one real thread, so there is one of each: the running thread's.
extern char __start_web_locals[] __attribute__((weak)), __stop_web_locals[] __attribute__((weak));    // none in a program without threads
#define LOCALS ((size_t)(__stop_web_locals - __start_web_locals))
static char *fresh;                            // as a new thread finds them

__attribute__((constructor)) static void keep_fresh(void) {
    fresh = malloc(LOCALS);
    memcpy(fresh, __start_web_locals, LOCALS);
}

static web_thread first;                       // main's
static web_thread *running = &first, *others;  // the others, oldest first

static void switch_to(web_thread *t) {
    web_thread *from = running;
    running = t;
    memcpy(from->locals, __start_web_locals, LOCALS);
    memcpy(__start_web_locals, t->locals, LOCALS);
    emscripten_fiber_swap(&from->fiber, &t->fiber);
}

static int can_run(const web_thread *t) { return t->state == READY || (t->state == WAITING && (t->woken || emscripten_get_now() >= t->until)); }

static void free_thread(web_thread *t) {
    for (web_thread **at = &others; *at; at = &(*at)->next) {
        if (*at != t) continue;
        *at = t->next;
        break;
    }
    free(t->stack);
    free(t->async_stack);
    free(t->locals);
    free(t);
}

// Main's: each other thread that can go on does, until it next waits. Whether any did.
int web_run_threads(void) {
    if (running != &first) return 0;
    int any = 0;
    for (web_thread *t = others, *next; t; t = next) {
        if (can_run(t)) {
            any = 1;
            t->state = READY;
            switch_to(t);
        }
        next = t->next;                        // after its turn, which may have started another
        if (t->state == ENDED && t->detached) free_thread(t);
    }
    return any;
}

// How long until a thread's time comes, in milliseconds; -1: none waits for a time.
double web_get_thread_wait(void) {
    double until = INFINITY;
    for (const web_thread *t = others; t; t = t->next)
        if (t->state != ENDED) until = fmin(until, can_run(t) ? 0 : t->until);
    return isinf(until) ? -1 : fmax(0, ceil(until - emscripten_get_now()));
}

// The running thread waits for `on` until a time: whether it was woken.
static int wait_for(const void *on, double until) {
    web_thread *me = running;
    me->on = on;
    me->until = until;
    me->woken = 0;
    me->state = WAITING;
    if (me != &first) {
        switch_to(&first);
    } else {
        while (!can_run(me)) {
            if (web_run_threads()) continue;
            const double others_wait = web_get_thread_wait();
            const double mine = until - emscripten_get_now();
            if (isinf(mine) && others_wait < 0) emscripten_run_script("throw new Error('every thread of the program waits for another')");
            emscripten_sleep((unsigned)fmax(0, others_wait < 0 ? ceil(mine) : fmin(others_wait, ceil(mine))));
        }
    }
    me->state = READY;
    me->on = NULL;
    return me->woken;
}

static void wake(const void *on, int all) {
    for (web_thread *t = &first; t; t = t == &first ? others : t->next) {
        if (t->state != WAITING || t->on != on || t->woken) continue;
        t->woken = 1;
        if (!all) return;
    }
}

int web_sched_yield(void) {
    if (running != &first) switch_to(&first);
    else web_run_threads();
    return 0;
}

// ---- starting and ending

// std's Attr is 64 bytes: the stack's size is all that is kept in it.
int web_pthread_attr_init(size_t *attr) { *attr = 1024 * 1024; return 0; }
int web_pthread_attr_setstacksize(size_t *attr, size_t size) { *attr = size; return 0; }
int web_pthread_attr_destroy(size_t *attr) { (void)attr; return 0; }

static void run_thread(void *arg) {
    web_thread *t = arg;
    t->entry(t->arg);
    t->state = ENDED;
    wake(t, 1);
    switch_to(&first);
}

int web_pthread_create(uint64_t *out, const size_t *attr, void *(*entry)(void *), void *arg) {
    static void *first_async;
    if (!first_async) {
        if (!first.locals) first.locals = malloc(LOCALS);
        first_async = malloc(ASYNC_STACK * 4);
        if (!first.locals || !first_async) return EAGAIN;
        emscripten_fiber_init_from_current_context(&first.fiber, first_async, ASYNC_STACK * 4);
    }
    web_thread *t = calloc(1, sizeof *t);
    if (!t) return EAGAIN;
    const size_t size = (*attr + 15) & ~(size_t)15;
    t->stack = aligned_alloc(16, size);
    t->async_stack = malloc(ASYNC_STACK);
    t->locals = malloc(LOCALS);
    if (t->locals) memcpy(t->locals, fresh, LOCALS);
    if (!t->stack || !t->async_stack || !t->locals) {
        free(t->stack);
        free(t->async_stack);
        free(t->locals);
        free(t);
        return EAGAIN;
    }
    t->entry = entry;
    t->arg = arg;
    emscripten_fiber_init(&t->fiber, run_thread, t, t->stack, size, t->async_stack, ASYNC_STACK);
    web_thread **at = &others;
    while (*at) at = &(*at)->next;
    *at = t;
    *out = (uint64_t)(uintptr_t)t;
    return 0;
}

int web_pthread_detach(uint64_t thread) { ((web_thread *)(uintptr_t)thread)->detached = 1; return 0; }

int web_pthread_join(uint64_t thread, void **result) {
    (void)result;                              // std takes none
    web_thread *t = (web_thread *)(uintptr_t)thread;
    while (t->state != ENDED) wait_for(t, INFINITY);
    free_thread(t);
    return 0;
}

uint64_t web_pthread_self(void) { return (uint64_t)(uintptr_t)running; }
int web_pthread_setname_np(uint64_t thread, const char *name) { (void)thread; (void)name; return 0; }

// ---- mutexes and conditions: std's are 64 bytes that start as zeros. A condition is its address alone.

typedef struct { int64_t sig; uint64_t held; } web_mutex;

int web_pthread_mutex_trylock(web_mutex *m) {
    if (m->held) return EBUSY;
    m->held = 1;
    return 0;
}
int web_pthread_mutex_lock(web_mutex *m) {
    while (m->held) wait_for(m, INFINITY);
    m->held = 1;
    return 0;
}
int web_pthread_mutex_unlock(web_mutex *m) {
    m->held = 0;
    wake(m, 0);
    return 0;
}
int web_pthread_mutex_destroy(web_mutex *m) { (void)m; return 0; }

static int wait_on(const void *cond, web_mutex *m, double until) {
    web_pthread_mutex_unlock(m);
    const int woken = wait_for(cond, until);
    web_pthread_mutex_lock(m);
    return woken ? 0 : ETIMEDOUT;
}
int web_pthread_cond_wait(void *cond, web_mutex *m) { return wait_on(cond, m, INFINITY); }
int web_pthread_cond_timedwait(void *cond, web_mutex *m, const struct timespec *at) {
    struct timespec now;
    clock_gettime(CLOCK_REALTIME, &now);
    const double left = (double)(at->tv_sec - now.tv_sec) * 1e3 + (double)(at->tv_nsec - now.tv_nsec) / 1e6;
    return wait_on(cond, m, emscripten_get_now() + left);
}
int web_pthread_cond_signal(void *cond) { wake(cond, 0); return 0; }
int web_pthread_cond_broadcast(void *cond) { wake(cond, 1); return 0; }
int web_pthread_cond_destroy(void *cond) { (void)cond; return 0; }

// ---- sleeping

int web_nanosleep(const struct timespec *time, struct timespec *left) {
    (void)left;
    wait_for(NULL, emscripten_get_now() + (double)time->tv_sec * 1e3 + (double)time->tv_nsec / 1e6);
    return 0;
}
int web_usleep(unsigned us) {
    wait_for(NULL, emscripten_get_now() + us / 1e3);
    return 0;
}

// ---- eventfds, which Emscripten has none of: a task's way to be told to stop. Their numbers are past
// any file's.

#define EVENTS 1024
#define FIRST_EVENT 0x40000000
static struct { int open; uint64_t count; } events[EVENTS];

static int is_event(int fd) { return fd >= FIRST_EVENT && fd < FIRST_EVENT + EVENTS; }

int web_eventfd(unsigned count, int flags) {
    (void)flags;                               // std's never block
    for (int i = 0; i < EVENTS; i++) {
        if (events[i].open) continue;
        events[i].open = 1;
        events[i].count = count;
        return FIRST_EVENT + i;
    }
    errno = EMFILE;
    return -1;
}

int64_t web_read(int fd, void *into, size_t size) {
    if (!is_event(fd)) return read(fd, into, size);
    uint64_t *count = &events[fd - FIRST_EVENT].count;
    if (*count == 0) { errno = EAGAIN; return -1; }
    *(uint64_t *)into = *count;
    *count = 0;
    return 8;
}
int64_t web_write(int fd, const void *from, size_t size) {
    if (!is_event(fd)) return write(fd, from, size);
    events[fd - FIRST_EVENT].count += *(const uint64_t *)from;
    wake(events, 1);
    return 8;
}
int web_close(int fd) {
    if (!is_event(fd)) return close(fd);
    events[fd - FIRST_EVENT].open = 0;
    return 0;
}

int web_poll(struct pollfd *fds, uint64_t count, int ms) {
    const double until = ms < 0 ? INFINITY : emscripten_get_now() + ms;
    int has_event = 0;
    for (;;) {
        int ready = 0;
        for (uint64_t i = 0; i < count; i++) {
            if (!is_event(fds[i].fd)) continue;
            has_event = 1;
            fds[i].revents = events[fds[i].fd - FIRST_EVENT].count > 0 ? fds[i].events & POLLIN : 0;
            if (fds[i].revents) ready++;
        }
        if (!has_event) return poll(fds, count, ms);
        if (ready || emscripten_get_now() >= until) return ready;
        wait_for(events, until);
    }
}
