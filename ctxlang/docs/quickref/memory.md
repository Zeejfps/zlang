# Memory

Allocators, arenas, what a function may keep of its arguments (contracts), and writing an allocator. Part of the [quick reference](../quickref.md); §
numbers are sections of [spec.md](../spec.md).

<!-- context:
use std::{Mem, alloc, arena, list, map, mem}
struct Point { x: i32, y: i32 }
fn memory { mut mem: Mem } -> ! {
    ...
}
fn main {} {}
-->
```ctx
let pages = mem::pages{ &mem, size = 1 << 20 } ifnull { return alloc::out_of_memory }
let mut heap = arena::new{ buf = pages }
let mut xs = list::new(u32){ realloc = arena::alloc, &heap }
try list::push{ list = &xs, item = 7 }                        // fails with alloc::out_of_memory
let items = list::items{ list = xs }                          // []mut u32 view
let owned = try list::take{ list = &xs }                      // []mut u32 that frees as one
let counts = try alloc::make(u32, arena::Arena){ realloc = arena::alloc, &heap, count = 64 }   // zeroed
let mut m = map::make([]u8, u32){ realloc = arena::alloc, &heap }
try map::put{ &m, key = "one", value = 1 }
let p = try alloc::new(Point, arena::Arena){ realloc = arena::alloc, &heap, value = Point{ x = 1, y = 2 } }
```

- An allocator is a function, `alloc::Fn(S)`, over state `S` the caller holds (§14, rule 3).
  std has four: the arena; fixed, a caller's buffer as one block that grows in place up to the
  buffer's end (`let mut heap = fixed::new{ buf = mem[..] }`, then `realloc = fixed::alloc, &heap`);
  counting, over any other, whose fields `bytes`, `blocks` and `peak` say what it has live, for a
  leak check (`let mut counted = counting::new{ realloc = heap::alloc, heap = &h }`, then
  `realloc = counting::alloc(heap::Heap), heap = &counted`);
  and the heap, the platform's general-purpose allocator
  (`let mut heap = heap::new{ &mem }`, then `realloc = heap::alloc, &heap`), whose blocks any
  `Heap` frees, from any thread: each task makes its own. `heap::count_live{ mem }` asks the
  platform how many bytes are in use, to watch a program's memory grow; a leak check is counting's.
- Lists and maps keep a pointer to their allocator state: the state must outlive them.
- New memory is zero: every allocator hands out zeros past what a resize keeps, an arena after a
  `reset` or `restore` too.
- **Escape check** (§14, Escape check): you can't return or store the address of a local (or
  anything derived from it) where it outlives the local, nor pass it to a function that keeps
  it there. Put long-lived data in heap memory and keep pointers to it.
- What a function keeps is its contract: `-> T from a` (its result may point into `a`), and
  `item: T into list` (it may store `item` in `list`). On a fn with a body it is inferred:
  don't write it there, since a written one must match the body exactly and only adds edits.
  Write it only in an api.ctx (`ctxc check --fix` writes it) and in a function type, where
  unwritten means it keeps nothing: `lookup: &fn{ name: []u8 } -> ?*Model` takes a key in a
  local buffer. An error at a conversion says which contract the type needs.
- A `mut` field's keeps are in it too: `mut x: T into y` (what x holds, kept in y) and
  `mut x: T &into y` (x's place itself, or `&x.f`), `&into x` for x itself, after which the
  caller's local holds its own address. A store through a pointer x merely starts from
  (`x.p.q = &x.n`) isn't into x: a caller can't pass a local there. What a fn lends into a
  `mut` handle field is in it as `&into h` (§15, Tasks).
- A function type says where a value keeps what it captures: `&fn{ mut v: T } captures into v`.
  A bind that keeps a field it gives in one it leaves needs it (`let f: &fn{ mut w: World }
  captures into w = set{ name = buf[..], _ }`); one that keeps a field it leaves in one it gives
  needs `x into captures` (`engine: &fn{ mut vm: Vm into captures }`), and a call is checked
  against what the bind captured, at each call; a fn that calls such a value says it in its own
  contract (`mut vm: Vm into engine`).
- What an allocator returns is fresh (`-> ?Bytes fresh from heap and mem`): it holds nothing
  of what the arena's memory held, so a record allocated from an arena that also holds a
  reader holding `&heap` doesn't hold `&heap`. Every allocator promises it, one of your own too.
- Arenas (`arena::new{ buf }`) for scratch, with `let m = arena::mark{ heap }` and
  `arena::restore{ &heap, to = m }` around each item; a heap for everything with a lifetime of
  its own. For a big arena's buffer, `mem::reserve{ &mem, size }` commits only what the arena
  reaches (Windows commits all of `mem::pages` at once); nothing but an arena may use it.
- `mem::release{ &mem, pages = buf }` gives back exactly what `mem::pages` or `mem::reserve`
  returned, whole, and so drops an arena over it at once (a request's or a level's); nothing may
  use that memory after, the arena included. It panics for a slice that isn't page-aligned or
  a multiple of `mem::PAGE` long; releasing part of a region or one twice isn't caught.
- There is no state at top level (§1, rule 2): what lives for the whole program is a local of
  `main`, passed down.

## Another allocator

**Free everything at once:** no allocator of your own is needed. Give the work an arena over pages of its own, and release
them after, however the work ended:

<!-- context:
use std::{Mem, arena, list, mem}
fn work { mut heap: arena::Arena } -> !u32 {
    let mut xs = list::new(u32){ realloc = arena::alloc, &heap }
    try list::push{ list = &xs, item = 1 }
    return 1
}
fn run_one { mut mem: Mem } -> !u32 {
    ...
}
fn main {} {}
-->
```ctx
let pages = mem::reserve{ &mem, size = 1 << 32 } ifnull { return 1 }     // takes memory as it is reached
defer mem::release{ &mem, pages }
let mut heap = arena::new{ buf = pages }
return try work{ &heap }
```

An arena doesn't reuse what is freed or grown out of, so work that runs long and allocates all the time needs the heap.

**Any allocator, chosen by the caller,** is how functions are written: generic over its state `S`, as std's are. Then only
`main` changes for another allocator:

```ctx
use std::{alloc, slice}

fn copy_bytes(S) { realloc: alloc::Fn(S), mut heap: S, b: []u8 } -> ![]mut u8 {
    let out = try alloc::make(u8, S){ realloc, &heap, count = b.len }
    slice::copy(u8){ dst = out, src = b }
    return out
}

fn main {} {}
```

**A program whose functions already name one allocator** can name it in one place. If they say `memory::Heap` and
`memory::alloc`, another allocator is a change to these lines alone:

```ctx
use std::{alloc, heap}

namespace memory {
    type Heap = heap::Heap
    fn alloc { mut heap: Heap, mem: alloc::Bytes, new: usize, align: usize } -> ?alloc::Bytes {
        return heap::alloc{ &heap, mem, new, align }
    }
}

fn main {} {}
```

**One of your own** is a function like `memory::alloc` over a struct of yours. This one frees every block it still has:

<!-- context:
use std::{alloc, heap, list}
...
fn main {} {}
-->
```ctx
namespace tracked {
    struct Heap { inner: *mut heap::Heap, blocks: list::List(Block, heap::Heap) }
    struct Block { address: usize, len: usize, align: usize }      // an address, not a pointer

    fn new { mut inner: heap::Heap } -> Heap {
        return Heap{ &inner, blocks = list::new(Block){ realloc = heap::alloc, heap = &inner } }
    }

    fn alloc { mut heap: Heap, mem: alloc::Bytes, new: usize, align: usize } -> ?alloc::Bytes {
        try! list::reserve{ list = &heap.blocks, extra = 1 }
        let out = heap::alloc{ heap = heap.inner, mem, new, align } ifnull { return null }
        if mem.len > 0 { forget{ &heap, address = @addr(mem.ptr) } }
        if new > 0 { try! list::push{ list = &heap.blocks, item = Block{ address = @addr(out.ptr), len = new, align } } }
        return out
    }

    fn forget { mut heap: Heap, address: usize } {
        for &block in list::items{ list = heap.blocks } {
            if block.address == address {
                block = (list::pop{ list = &heap.blocks } ifnull { return })      // the last takes its place
                return
            }
        }
    }

    fn free_all { mut heap: Heap } {
        for block in list::items{ list = heap.blocks } {
            let mem = @slice(heap::pointer_at{ address = block.address }, block.len)
            _ = heap::alloc{ heap = heap.inner, mem, new = 0, align = block.align }
        }
        list::free{ list = &heap.blocks }
    }
}
```

- Leave `fresh`, `from` and `into` out of its signature. In an `api.ctx` they are needed: write
  `-> ?alloc::Bytes fresh from mem`. (`ctxc check --fix` leaves out `fresh`, and then the function is no `alloc::Fn`.)
- Don't store `mem` or the block given out in its state. A slice kept there is "it keeps `mem` in `heap`", at every use
  of the allocator, and no contract makes that right. Store the address, `@addr(out.ptr)`, a `usize`.
- Its result is zeroed past what it keeps of `mem`, as `heap::alloc`'s and `arena::alloc`'s are.
- An error at every list and map is one error: look at the allocator's own signature and what it stores.
