## smallstr — a port of the Rust `smallstr` crate (murarth/smallstr) to
## Nimony.
##
## `SmallString[N]` is a string that stores up to `N` bytes inline in the
## object (no allocation) and spills to a heap string when it grows past
## `N` — the crate's `SmallString<[u8; N]>`, which is a `SmallVec<u8>`.
##
## Storage model (the crate's inline/heap "shape A/B"): one `array[N, char]`
## for the inline mode plus a separate heap `string` payload, selected by a
## `spilled` flag. Both fields are ordinary, compiler-managed values, so
## unlike the raw-pointer design of `smallvec` no custom lifetime hooks are
## needed — copy/sink/destroy of the object just handle the string field.
##
## Spill semantics, exactly like the crate (it wraps `smallvec`): crossing
## `N` spills once and the string STAYS spilled until `clear` (which
## releases the heap) or `shrinkToFit` (which moves the bytes back inline
## when they fit again). `truncate` does not change the storage mode.
import std/assertions

type
  SmallString*[N: static int] = object
    ## A string storing up to `N` bytes inline, spilling to the heap past
    ## `N` (the crate's `SmallString<[u8; N]>`). Byte-oriented: `add`
    ## appends chars/strings; UTF-8 content simply flows through as bytes.
    len: int              ## Number of live bytes.
    spilled: bool         ## True once the payload lives in `heap`.
    heap: string          ## Heap payload while spilled; "" while inline.
    inlineData: array[N, char] ## Inline payload while not spilled.

# ---------------------------------------------------------------------------
# Construction
# ---------------------------------------------------------------------------

func initSmallString*[N: static int](): SmallString[N] =
  ## The crate's `SmallString::new` — an empty inline-mode string.
  SmallString[N](len: 0, spilled: false, heap: "",
                 inlineData: default(array[N, char]))

proc initSmallString*[N: static int](s: string): SmallString[N] =
  ## The crate's `SmallString::from_str`: copy `s` in — inline if it has at
  ## most `N` bytes, spilled immediately otherwise.
  result = initSmallString[N]()
  if s.len > N:
    result.spilled = true
    result.heap = s
    result.len = s.len
  else:
    for i in 0 ..< s.len:
      result.inlineData[i] = s[i]
    result.len = s.len

# ---------------------------------------------------------------------------
# Queries
# ---------------------------------------------------------------------------

func len*[N: static int](s: SmallString[N]): int {.inline.} = s.len
func isEmpty*[N: static int](s: SmallString[N]): bool {.inline.} = s.len == 0

func isSpilled*[N: static int](s: SmallString[N]): bool {.inline.} =
  ## The crate's `spilled`: is the payload on the heap?
  s.spilled

func inlineSize*[N: static int](s: SmallString[N]): int {.inline.} =
  ## The crate's `inline_size`: the maximum number of inline bytes (`N`).
  N

func byteAt*[N: static int](s: SmallString[N]; i: int): char {.inline.} =
  ## The byte at `i` without a bounds check.
  if s.spilled: s.heap[i] else: s.inlineData[i]

func `[]`*[N: static int](s: SmallString[N]; i: int): char =
  ## The byte at `i` (the crate indexes bytes of the string).
  assert i >= 0 and i < s.len, "index out of bounds"
  if s.spilled: s.heap[i] else: s.inlineData[i]

# ---------------------------------------------------------------------------
# Growth
# ---------------------------------------------------------------------------

proc spillToHeap[N: static int](s: var SmallString[N]) =
  ## Move the inline bytes into a fresh heap string; `s.len` is unchanged.
  assert not s.spilled
  var h = newString(s.len)
  for i in 0 ..< s.len:
    h[i] = s.inlineData[i]
  s.heap = h
  s.spilled = true

proc add*[N: static int](s: var SmallString[N]; c: char) =
  ## The crate's `push`: append one byte. Crossing `N` bytes spills to the
  ## heap (and stays spilled, like the crate).
  if not s.spilled and s.len >= N:
    spillToHeap(s)
  if s.spilled:
    s.heap.add c
  else:
    s.inlineData[s.len] = c
  inc s.len

proc add*[N: static int](s: var SmallString[N]; str: string) =
  ## The crate's `push_str`: append every byte of `str` (multi-byte UTF-8
  ## characters go through here).
  for i in 0 ..< str.len:
    s.add str[i]

# ---------------------------------------------------------------------------
# Shrinking
# ---------------------------------------------------------------------------

proc truncate*[N: static int](s: var SmallString[N]; n: int) =
  ## The crate's `truncate`: keep the first `n` bytes only. The storage
  ## mode is unchanged (a spilled string stays spilled).
  assert n >= 0, "negative truncate length"
  if n >= s.len:
    return
  if s.spilled:
    s.heap.setLen(n)
  s.len = n

proc clear*[N: static int](s: var SmallString[N]) =
  ## The crate's `clear`: drop every byte — back in inline mode, the heap
  ## payload released (smallvec's `clear` releases its heap block too).
  s.len = 0
  s.spilled = false
  s.heap = ""

proc shrinkToFit*[N: static int](s: var SmallString[N]) =
  ## The crate's `shrink_to_fit`: move the bytes back inline when they fit
  ## again (the heap block is released, like smallvec's `shrink_to_fit`).
  if not s.spilled:
    return
  if s.len <= N:
    for i in 0 ..< s.len:
      s.inlineData[i] = s.heap[i]
    s.heap = ""
    s.spilled = false

# ---------------------------------------------------------------------------
# Mutation
# ---------------------------------------------------------------------------

proc `[]=`*[N: static int](s: var SmallString[N]; i: int; c: char) =
  ## Overwrite the byte at `i`.
  assert i >= 0 and i < s.len, "index out of bounds"
  if s.spilled:
    s.heap[i] = c
  else:
    s.inlineData[i] = c

# ---------------------------------------------------------------------------
# Conversion and comparison
# ---------------------------------------------------------------------------

proc asStr*[N: static int](s: SmallString[N]): string =
  ## The crate's `as_str`: the content as a Nim string (a copy).
  if s.spilled:
    result = s.heap
  else:
    result = newString(s.len)
    for i in 0 ..< s.len:
      result[i] = s.inlineData[i]

proc `$`*[N: static int](s: SmallString[N]): string =
  ## The content as a Nim string.
  s.asStr

func `==`*[N1: static int; N2: static int](
    a: SmallString[N1]; b: SmallString[N2]): bool =
  ## Byte-wise content equality (the crate's `PartialEq<str>`): works
  ## across different inline sizes, spilled or not.
  if a.len != b.len:
    return false
  for i in 0 ..< a.len:
    if a.byteAt(i) != b.byteAt(i):
      return false
  result = true

func `==`*[N: static int](a: SmallString[N]; b: string): bool =
  if a.len != b.len:
    return false
  for i in 0 ..< a.len:
    if a.byteAt(i) != b[i]:
      return false
  result = true

func `==`*[N: static int](a: string; b: SmallString[N]): bool =
  b == a

# ---------------------------------------------------------------------------
# Iteration
# ---------------------------------------------------------------------------

iterator items*[N: static int](s: SmallString[N]): char =
  ## Every byte, in order.
  var i = 0
  while i < s.len:
    if s.spilled:
      yield s.heap[i]
    else:
      yield s.inlineData[i]
    inc i
