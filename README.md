# smallstr — SmallString for Nimony

![CI](https://github.com/NimCrates/smallstr/actions/workflows/ci.yml/badge.svg)

A **Nimony** port of the Rust [`smallstr`](https://crates.io/crates/smallstr) crate. Built for **Nimony 6.0.0**
(commit `a02d1c5c4`, 2026-12-29). See [status.md](status.md) for what is ported and how it differs.

## Installation

```sh
nimble install https://github.com/NimCrates/smallstr
# or, inside an Atlas workspace
atlas use https://github.com/NimCrates/smallstr
```

Then add the package to Nimony's search path: `nimony c -p:"$(nimble path smallstr)" app.nim`
(repeat `-p:` for each dependency).

## Dependencies

None.

## Development

```sh
nimble typecheck   # nimony check
nimble test        # test suite
nimble doctest     # run the examples below
nimble docs        # HTML docs in docs/
```

A port of the Rust `smallstr` crate (murarth/smallstr): `SmallString[N]`
stores up to `N` bytes inline in the object — no allocation — and spills to
a heap string when it grows past `N`. Crossing the boundary spills once and
stays spilled until `clear` or `shrinkToFit`, exactly like the crate (it
wraps `smallvec`).

## Import

Each example imports what it needs — typically `import std/[syncio, assertions]`
for `echo`/`assert` plus `import smallstr`. Every ```nim block in this file is a
complete, runnable program; `nimble doctest` compiles and runs them all.

## API

| Symbol | Kind | Description |
|---|---|---|
| `SmallString[N]` | object | String with `N` inline bytes + heap spillover |
| `initSmallString[N]()` | func | An empty inline-mode string (`new`) |
| `initSmallString[N](s)` | proc | Copy a string in (`from_str` — spills if `len > N`) |
| `len(s)` / `isEmpty(s)` | func | Length queries |
| `isSpilled(s): bool` | func | Is the payload on the heap? (`spilled`) |
| `inlineSize(s): int` | func | The inline capacity (`inline_size` = `N`) |
| `s[i]` / `s[i] = c` | func/proc | Byte access (bounds-checked) |
| `byteAt(s, i): char` | func | Byte access without the bounds check |
| `add(s, c)` | proc | Append one byte (`push`) — spills at `N` |
| `add(s, str)` | proc | Append a whole string (`push_str`) |
| `truncate(s, n)` | proc | Keep the first `n` bytes (mode unchanged) |
| `clear(s)` | proc | Drop everything, return to inline mode |
| `shrinkToFit(s)` | proc | Move back inline when it fits again |
| `asStr(s): string` / `$s` | proc | The content as a Nim string (`as_str`) |
| `==` | func | Byte-wise equality (string or SmallString, any `N`s) |
| `items` | iterator | Every byte in order |

## Example 1 — the crate's documented basics

```nim
import std/[syncio, assertions]
import smallstr

# from_str keeps up to N bytes inline without allocating:
let s = initSmallString[8]("foo")
assert s.len == 3
assert not s.isSpilled
assert s == "foo" # content equality with a string
assert $s == "foo"

# push_str / push append, spilling only past N:
var t = initSmallString[8]("foo")
t.add "bar"
assert t == "foobar"
assert not t.isSpilled
t.add 'x' # the crate's push
assert t == "foobarx"
echo "basics example OK"
```

## Example 2 — the spill boundary, at exactly N

```nim
import std/[syncio, assertions]
import smallstr

# a SmallString[2] holds two bytes inline; the third add spills:
var s = initSmallString[2]()
s.add 'a'
s.add 'b'
assert not s.isSpilled
assert s.len == 2
assert s.inlineSize == 2

s.add 'c' # the spill
assert s.isSpilled
assert s == "abc"
assert s.len == 3

# from_str with more than N bytes spills immediately:
let t = initSmallString[2]("foo")
assert t.isSpilled
assert t == "foo"
echo "spill example OK"
```

## Example 3 — stays spilled until clear / shrinkToFit

```nim
import std/[syncio, assertions]
import smallstr

var s = initSmallString[2]()
s.add "abcd" # spilled
assert s.isSpilled

# truncate keeps the first n bytes but does NOT unspill (crate semantics):
s.truncate(1)
assert s == "a"
assert s.isSpilled

# shrinkToFit moves the bytes back inline when they fit:
s.shrinkToFit()
assert not s.isSpilled
assert s == "a"

# clear empties and returns to inline mode:
var t = initSmallString[4]("hello world")
assert t.isSpilled
t.clear()
assert t.isEmpty
assert not t.isSpilled
assert t == ""
echo "unspill example OK"
```

## Example 4 — copies, bytes, churn

```nim
import std/[syncio, assertions]
import smallstr

# copies are deep — inline or spilled:
var a = initSmallString[2]("hello") # spilled
var b = a
b[0] = 'H'
assert b == "Hello"
assert a == "hello" # the original is untouched

# byte access and iteration:
assert a[0] == 'h' and a[4] == 'o'
var n = 0
for c in a.items:
  inc n
assert n == 5

# equality across different inline sizes, spilled vs inline:
let c = initSmallString[16]("hello") # inline
assert c == a and a == c

# 100 small pushes churn the spill without losing bytes:
var s = initSmallString[8]()
var expected = ""
for i in 0 ..< 100:
  let piece = "item" & $i
  s.add piece
  expected.add piece
assert s.isSpilled
assert s == expected
s.truncate(5) # "item0"
s.shrinkToFit()
assert not s.isSpilled
assert s == "item0"
echo "copy/churn example OK"
```

## Notes

- Byte-oriented like the crate's `SmallVec<u8>` backing: UTF-8 content
  flows through as bytes; `add(s, str)` is the way to append multi-byte
  characters (`add(s, c)` appends exactly one byte).
- The heap payload is an ordinary `string` field (selected by a `spilled`
  flag — the crate's inline/heap "shape A/B"), so the compiler's default
  copy/sink/destroy hooks manage it; unlike `smallvec`, no custom
  lifetime hooks are needed.
- `insert`/`remove`/`pop`/`drain`/`retain` of the crate are not ported;
  see [status.md](status.md) for the full deviation list.

## Credits and license

Ported from [`smallstr`](https://crates.io/crates/smallstr); credit for the design belongs to its authors. The Nim port is by Ghazali.
License: `MIT OR Apache-2.0`. See [LICENSE](LICENSE).
