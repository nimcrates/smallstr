# smallstr — port of Rust's `smallstr` crate (murarth/smallstr)

> Compiler: Nimony 6.0.0 (commit `a02d1c5c4`, 2026-12-29). Usage and API: [README.md](README.md).

`SmallString[N]`: a string that stores up to `N` bytes inline in the
object and spills to a heap string past `N`. Spill semantics follow the
crate (which wraps `smallvec`): crossing `N` spills once, and the string
stays spilled until `clear` or `shrinkToFit`.

## What is ported
- Core API: `initSmallString` (`new` / `from_str`), `add` (`push` /
  `push_str`), `len`, `isEmpty`, `isSpilled` (`spilled`), `inlineSize`
  (`inline_size`), `[]`/`[]=`/`byteAt`, `truncate`, `clear`,
  `shrinkToFit`, `asStr`/`$` (`as_str`), `==` (with strings and across
  SmallStrings of any inline size), `items` iteration.

## Deviations from the Rust crate
- Storage: the crate's `SmallString<[u8; N]>` wraps a `SmallVec<u8>`
  with a single data pointer aimed at the inline array or a heap block.
  This port keeps `array[N, char]` plus a separate heap `string` payload
  selected by a `spilled` flag (the crate world's inline/heap "shape
  A/B"). Because the heap payload is an ordinary managed `string` field,
  the default compiler hooks handle copy/sink/destroy — no custom
  lifetime-hook set is needed (unlike `smallvec`, which manages raw
  memory).
- Byte-oriented: `add(s, c)` appends one byte; UTF-8 multi-byte content
  goes through `add(s, str)` (the crate's `push` encodes runes; Nim
  strings are byte strings, so equality and indexing are byte-wise).
- Not ported: `insert`/`insert_str`, `remove`, `pop`, `drain`,
  `retain`, `with_capacity`/`reserve` (Nimony strings do not expose
  their capacity), `from_buf` (unsafe UTF-8 validation entry points),
  ffi/serde integration.
- Errors are `assert`-based (out-of-bounds indexing), not panics.

## Tests
`tests/test_smallstr.nim` ports the crate's `mod test` pieces that map to
this API (`test_eq`, `test_truncate`, `from_str`/`to_string` examples)
plus smallvec-style vectors: the spill boundary at exactly `N`,
stays-spilled-until-clear semantics, equality across spilled/inline and
different `N`s, deep copies, and a 100-element churn. Run with
`nimble test`.
