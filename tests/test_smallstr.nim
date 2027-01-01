## Tests for smallstr, ported from the Rust `smallstr` crate's test suite
## (src/string.rs `mod test`: test_eq, test_truncate, test_from_str,
## test_into_string, test_to_string and the documented push/push_str
## examples), plus this port's spill-boundary, stays-spilled and churn
## vectors (mirroring smallvec's test style).
import std/[syncio, assertions]
import smallstr

proc main =

  # ---- from_str / eq (the crate's test_eq) ----------------------------------
  block:
    let s = initSmallString[4]("foo")
    assert s.len == 3
    assert not s.isSpilled
    assert s == "foo"
    assert "foo" == s
    assert s.asStr == "foo"
    assert $s == "foo"
    assert s == initSmallString[4]("foo")
    assert not (s == "bar")
    assert not (s == initSmallString[4]("bar"))

  # ---- push / push_str (the crate's documented examples) ---------------------
  block:
    # `let mut s: SmallString<[u8; 8]> = SmallString::from("foo"); s.push_str("bar")`
    var s = initSmallString[8]("foo")
    s.add "bar"
    assert s == "foobar"
    assert not s.isSpilled
    # push a single char
    s.add 'x'
    assert s == "foobarx"
    assert s.len == 7

  # ---- spill boundary at exactly N -------------------------------------------
  block:
    # a SmallString[2] holds two bytes inline; the third add spills
    var s = initSmallString[2]()
    s.add 'a'
    s.add 'b'
    assert not s.isSpilled
    assert s.len == 2
    assert s.inlineSize == 2
    s.add 'c' # the spill
    assert s.isSpilled
    assert s.len == 3
    assert s == "abc"
    # more pushes keep it spilled, content grows
    s.add "de"
    assert s == "abcde"
    assert s.len == 5

  # ---- from_str longer than N spills immediately -----------------------------
  block:
    let s = initSmallString[2]("foo")
    assert s.isSpilled
    assert s.len == 3
    assert s == "foo"
    let t = initSmallString[8]("foo")
    assert not t.isSpilled
    assert t == "foo"

  # ---- truncate (the crate's test_truncate) -----------------------------------
  block:
    var s = initSmallString[2]("foobar")
    assert s.isSpilled
    s.truncate(6)
    assert s == "foobar" # >= len is a no-op
    s.truncate(3)
    assert s == "foo"
    assert s.len == 3
    # truncate does NOT unspill (the crate stays on the heap)
    assert s.isSpilled

  # ---- stays-heap until clear / shrinkToFit ----------------------------------
  block:
    var s = initSmallString[2]()
    s.add "abcd" # spilled
    assert s.isSpilled
    s.truncate(1) # "a", still spilled
    assert s.isSpilled
    assert s == "a"
    # shrinkToFit moves the bytes back inline when they fit
    s.shrinkToFit()
    assert not s.isSpilled
    assert s == "a"
    assert s.len == 1
    # clear drops everything and returns to inline mode
    var t = initSmallString[4]("hello world")
    assert t.isSpilled
    t.clear()
    assert t.isEmpty
    assert not t.isSpilled
    assert t == ""

  # ---- equality across spilled/inline ----------------------------------------
  block:
    let a = initSmallString[2]("foo") # spilled
    let b = initSmallString[4]("foo") # inline
    assert a.isSpilled
    assert not b.isSpilled
    assert a == b
    assert a == "foo" and b == "foo"

  # ---- copies are deep, byte access and iteration ----------------------------
  block:
    var a = initSmallString[2]("hello") # spilled
    var b = a
    assert b == "hello"
    assert b.isSpilled
    b[0] = 'H'
    assert b == "Hello"
    assert a == "hello" # the original is untouched
    # byte read access and iteration
    assert a[0] == 'h' and a[4] == 'o'
    var bytes: seq[char] = @[]
    for c in a.items:
      bytes.add c
    assert bytes.len == 5
    assert bytes[0] == 'h' and bytes[1] == 'e' and bytes[2] == 'l'
    # mutation of an inline string
    var c = initSmallString[8]("inline")
    assert not c.isSpilled
    c[0] = 'I'
    assert c == "Inline"

  # ---- UTF-8 content flows through as bytes ----------------------------------
  block:
    # 12 bytes of UTF-8 spill a SmallString[4]
    var s = initSmallString[4]("测试文本")
    assert s.isSpilled
    assert s.len == 12
    assert s == "测试文本"
    assert s.asStr == "测试文本"
    var short = initSmallString[16]("α")
    assert not short.isSpilled
    assert short.len == 2
    assert short == "α"

  # ---- 100-element churn (smallvec-style) --------------------------------------
  block:
    var s = initSmallString[8]()
    var expected = ""
    for i in 0 ..< 100:
      let piece = "item" & $i
      s.add piece
      expected.add piece
    assert s.len == expected.len
    assert s.isSpilled
    assert s == expected
    # the first and last pieces are intact
    assert s[0] == 'i' and s[1] == 't'
    assert s == expected
    # truncate to the first item (5 bytes), compact back inline
    s.truncate(5)
    assert s == "item0"
    s.shrinkToFit()
    assert not s.isSpilled
    assert s == "item0"
    s.clear()
    assert s.isEmpty

  echo "smallstr: all tests passed"

main()
