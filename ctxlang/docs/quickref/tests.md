# Tests

`#test` functions, checks, skipping, and files a test reads. Part of the [quick reference](../quickref.md); §
numbers are sections of [spec.md](../spec.md).

A test is a fn beside the code it tests, in a file of its own (`wav_test.ctx` next to
`wav.ctx`):

<!-- context:
use std::{Mem, Test, alloc, arena, mem}
const HEADER: []u8 = "RIFF\x24\x00\x00\x00WAVEfmt \x10\x00\x00\x00\x01\x00\x02\x00\x44\xAC\x00\x00"
namespace wav {
    error truncated{ at: usize }
    error not_wave
    struct Format { channels: u16, rate: u32, bits: u16 = 16 }
    fn u16_at { b: []u8, at: usize } -> !u16 {
        if at + 2 > b.len { return truncated{ at } }
        return @as(u16, b[at]) | (@as(u16, b[at + 1]) << 8)
    }
    fn read_format { b: []u8 } -> !Format {
        if b.len < 12 or b[0..4] != "RIFF" or b[8..12] != "WAVE" { return not_wave }
        let channels = try u16_at{ b, at = 22 }
        let lo = try u16_at{ b, at = 24 }
        let hi = try u16_at{ b, at = 26 }
        return Format{ channels, rate = @as(u32, lo) | (@as(u32, hi) << 16), .. }
    }
}
-->
```ctx
namespace wav_tests {
    #test
    fn a_short_header_is_truncated { mut t: Test, mut mem: Mem } -> ! {
        let pages = mem::pages{ &mem, size = 65536 } ifnull { return alloc::out_of_memory }
        let mut heap = arena::new{ buf = pages }
        let f = try wav::read_format{ b = HEADER }
        @require(&t, f.channels == 2)
        @expect(&t, f.rate == 44100)
        @expect(&t, wav::read_format{ b = HEADER[0..20] } is wav::truncated)
    }
}
```

- `ctxc test DIR` runs every `#test` fn of the program's files, its libraries' included;
  `ctxc test DIR wav` those whose names contain `wav`; `--list` lists them. `main` isn't run.
  A test takes `mut t: Test` and the capabilities it needs, as `main` does, and returns nothing
  or a `!`, so it can `try`.
- `@expect(&t, a == b)` checks and goes on; a failure is one line with both sides,
  `wav_test.ctx:40: fail: wav_tests::reads_the_rate: f.rate == 44100: 22050 == 44100`. Write the
  comparison inside it (`==`, `!=`, `<`, `<=`, `>`, `>=`) to get the values. `@require(&t, c)`
  ends the test there if `c` fails: put it before what needs `c`, as `@require(&t, rows.len > 0)`
  before `rows[0]`. Both are statements, with no value. After `@require(&t, row != null)` a
  `let row: ?Row` is its `Row`. No `defer` runs when `@require` ends a test.
- A test fails if it returns an error, panics, runs over 60 s, exits by itself or makes no
  check. `#test{ panics = "out of bounds" }` passes by panicking with that text.
- `test::skip{ &t, why = "..." }` ends a test as skipped where what it needs isn't on this
  machine (write `return` after it in an `ifnull` block: the checker doesn't know it never
  returns); `#test{ skip = "why" }` keeps one from running. Skips count in the summary, and fail
  the run only with `--no-skips`. Never filter tests with a `#test_main` of your own.
- A file a test reads lives beside it, found from `test::dir{ &t }`, the test's own directory
  (absolute, no `/` at the end): never a path from the repository's root. Data that isn't in the
  repository comes after `--` (`ctxc test DIR -- PATH`, read with `test::args{ &t }`), and the
  test skips without it; never from the environment or a hard-coded path.
- Pass `&t` down to helpers that check: a failure in one lists the calls that led to it
  (`  called from wav_tests::reads_rows (wav_test.ctx:31:5)`).
- Each test runs in its own process, several at once: don't rely on another test's state.
- A test that starts another program of the build (a stand-in for one the code runs) gets its
  path from `test::program{ &t, name = "fakeagent" }`, once the build program says
  `build::tests_need{ &b, exe, program = fake }` (§20, rule 6): `ctxc test` builds it then.
