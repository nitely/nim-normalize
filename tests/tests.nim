import std/unittest, std/strutils, std/algorithm
import std/unicode except strip
import ../src/normalize

type
  testRecord = tuple
    source: string
    nfd: string
    nfc: string
    nfkc: string
    nfkd: string

proc parseCps(s: string): string =
  ## Parse space separated hex code points
  result = ""
  for c in s.split(' '):
    result.add(Rune(parseHexInt(c)))

proc parse(): seq[testRecord] =
  result = @[]
  for line in lines("./tests/NormalizationTest.txt"):
    if len(line.strip()) == 0:
      continue
    if line.startsWith('#'):
      continue
    if line.startsWith('@'):
      continue
    let parts = line.split(';', 5)
    result.add((
      source: parseCps(parts[0]),
      nfd: parseCps(parts[2]),
      nfc: parseCps(parts[1]),
      nfkc: parseCps(parts[3]),
      nfkd: parseCps(parts[4])))

proc parsePart1(): seq[int] =
  result = @[]
  var canParse = false
  for line in lines("./tests/NormalizationTest.txt"):
    if len(line.strip()) == 0:
      continue
    if line.startsWith('#'):
      continue
    if line.startsWith('@') and canParse:
      break
    if line.startsWith("@Part1 "):
      canParse = true
      continue
    if not canParse:
      continue
    let
      parts = line.split(';', 5)
      source = parts[0]
    result.add(parseHexInt("0x$#" % source))
  result.sort(system.cmp[int])

let
  testData = parse()
  testExcludeData = parsePart1()
  maxCP = 0x10FFFF

test "Sanity check":
  check testData.len > 1000
  check testExcludeData.len > 0
  check parseCps("0061 00E9") == "a\u00E9"

test "Test NFD":
  ##    NFD
  ##      c3 ==  toNFD(c1) ==  toNFD(c2) ==  toNFD(c3)
  ##      c5 ==  toNFD(c4) ==  toNFD(c5)
  var i = 0
  for record in testData:
    check record.nfd == toNFD(record.source)
    check record.nfd == toNFD(record.nfc)
    check record.nfd == toNFD(record.nfd)
    check record.nfkd == toNFD(record.nfkc)
    check record.nfkd == toNFD(record.nfkd)
    inc i
  echo "tested $# records" % $i

test "Test some NFD":
  check toNFD("\u1E0A") == "\u0044\u0307"
  check toNFD("\0") == "\0"
  check toNFD("") == ""

test "Test NFC":
  ##    NFC
  ##      c2 ==  toNFC(c1) ==  toNFC(c2) ==  toNFC(c3)
  ##      c4 ==  toNFC(c4) ==  toNFC(c5)
  var i = 0
  for record in testData:
    check record.nfc == toNFC(record.source)
    check record.nfc == toNFC(record.nfc)
    check record.nfc == toNFC(record.nfd)
    inc i
  echo "tested $# records" % $i

test "Test some NFC":
  check toNFC("\u1E0A\u0323") == "\u1E0C\u0307"
  check toNFC("\0") == "\0"
  check toNFC("") == ""

test "Test NFC with a blocked starter":
  # U+0334 does not combine with "a", so nothing after the next starter can
  for s in ["a\u0334\u1161\u0300", "a\u0334\u1161\u0301\u0323"]:
    check toNFC(s) == toNFD(s)
    check toNFKC(s) == toNFKD(s)
  # The blocked starter itself can combine
  for s in [
      toNFC("a\u0334\u{16D67}\u{16D67}"),
      toNFKC("a\u0334\u{16D67}\u{16D67}")]:
    check s == "a\u0334\u{16D68}"

test "Test NFKD":
  ##    NFKD
  ##      c5 == toNFKD(c1) == toNFKD(c2) == toNFKD(c3) == toNFKD(c4) == toNFKD(c5)
  var i = 0
  for record in testData:
    check record.nfkd == toNFKD(record.source)
    check record.nfkd == toNFKD(record.nfc)
    check record.nfkd == toNFKD(record.nfd)
    check record.nfkd == toNFKD(record.nfkc)
    check record.nfkd == toNFKD(record.nfkd)
    inc i
  echo "tested $# records" % $i

test "Test NFKC":
  ##    NFKC
  ##      c4 == toNFKC(c1) == toNFKC(c2) == toNFKC(c3) == toNFKC(c4) == toNFKC(c5)
  var i = 0
  for record in testData:
    check record.nfkc == toNFKC(record.source)
    check record.nfkc == toNFKC(record.nfc)
    check record.nfkc == toNFKC(record.nfd)
    check record.nfkc == toNFKC(record.nfkc)
    check record.nfkc == toNFKC(record.nfkd)
    inc i
  echo "tested $# records" % $i

test "Test missing CPs":
  ##      X == toNFC(X) == toNFD(X) == toNFKC(X) == toNFKD(X)
  var j = 0
  for i in 0 .. maxCP:
    if testExcludeData.binarySearch(i) != -1:
      continue
    # Surrogates are not valid UTF-8
    if i in 0xD800 .. 0xDFFF:
      continue
    let cps = Rune(i).toUTF8
    check cps == toNFC(cps)
    check cps == toNFD(cps)
    check cps == toNFKC(cps)
    check cps == toNFKD(cps)
    inc j
  echo "tested $# chars" % $j

test "Test it adds a grapheme joiner":
  let text = "a" & repeat("\u0300", 41)
  # Make sure it's just 1
  check toNFC(text).count("\u034F") == 1

test "Test expansion factor":
  # from http://unicode.org/faq/normalization.html
  check len(toNfc("\u{1D160}")) == len("\u{1D160}") * 3
  check runeLen(toNfc("\uFB2C")) == 3
  check len(toNfd("\u0390")) == len("\u0390") * 3
  check runeLen(toNfd("\u1F82")) == 4
  check len(toNfkc("\uFDFA")) == len("\uFDFA") * 11
  check runeLen(toNfkc("\uFDFA")) == 18
  check len(toNfkd("\uFDFA")) == len("\uFDFA") * 11
  check runeLen(toNfkd("\uFDFA")) == 18

test "Test it does not add a grapheme joiner":
  check "\u034F" notin toNFC(repeat("a", 42))

test "Test is NFC":
  check(not isNFC("\u1E0A\u0323"))
  check(not isNFC(toNFC("\u1E0C\u0307")))  # Maybe
  check isNFC("abc")

test "Test is NFD":
  check(not isNFD("\u1E0A"))
  check isNFD(toNFD("\u1E0A"))
  check isNFD("abc")

test "Test isNF checks the char after a private use plane char":
  # planes 15 and 16
  for pua in ["\u{F0000}", "\u{FFFFD}", "\u{100000}", "\u{10FFFD}"]:
    check isNFD(pua & "a")
    check isNFC(pua & "a")
    check isNFKD(pua & "a")
    check isNFKC(pua & "a")
    # U+0344 is not allowed in any form
    check(not isNFD(pua & "\u0344"))
    check(not isNFC(pua & "\u0344"))
    check(not isNFKD(pua & "\u0344"))
    check(not isNFKC(pua & "\u0344"))
    # Non-canonical order right after it
    check(not isNFD(pua & "\u0301\u0323"))
    check(not isNFC(pua & "\u0301\u0323"))
    check(not isNFKD(pua & "\u0301\u0323"))
    check(not isNFKC(pua & "\u0301\u0323"))

test "Test idempotency":
  for record in testData:
    check toNFD(record.source) == toNFD(toNFD(record.source))
    check toNFKD(record.source) == toNFKD(toNFKD(record.source))
    check toNFC(record.source) == toNFC(toNFC(record.source))
    check toNFKC(record.source) == toNFKC(toNFKC(record.source))

test "Test cmpNFD":
  var i = 0
  for record in testData:
    check cmpNFD(record.nfd, record.source)
    check cmpNFD(record.nfd, record.nfc)
    check cmpNFD(record.nfd, record.nfd)
    check cmpNFD(record.nfkd, record.nfkc)
    check cmpNFD(record.nfkd, record.nfkd)
    inc i
  echo "tested $# records" % $i

test "Test some cmpNFD":
  check cmpNfd("", "")
  check cmpNfd("a", "a")
  check cmpNfd(
    "Voulez-vous un caf\u00E9?",
    "Voulez-vous un caf\u0065\u0301?")
  check(not cmpNfd("\u0041", "\u0410"))
  check(not cmpNfd("a", "b"))
  check(not cmpNfd("abc", "abd"))
  check(not cmpNfd("cba", "dba"))
  check(not cmpNfd("a", ""))
  check(not cmpNfd("", "a"))
  check(not cmpNfd("a", "aa"))
  check(not cmpNfd("aa", "a"))
  check(not cmpNfd("\u00E9-a", "\u0065\u0301-b"))

when (NimMajor, NimMinor, NimPatch) >= (0, 19, 0):
  test "Test openArray cmpNFD":
    check cmpNfd("".toOpenArray(0, -1), "".toOpenArray(0, -1))
    check cmpNfd("a".toOpenArray(0, 0), "a".toOpenArray(0, 0))
    check cmpNfd("abc".toOpenArray(0, 2), "abc".toOpenArray(0, 2))
    check cmpNfd("abcd".toOpenArray(0, 2), "abcz".toOpenArray(0, 2))
    check(not cmpNfd("abcd".toOpenArray(0, 3), "abcz".toOpenArray(0, 3)))

when not defined(release) and compileOption("assertions"):
  test "Test malformed UTF-8 assertion":
    # invalid byte, lone continuation, bad continuation, truncated
    for s in ["\xFF", "a\x80", "\xC3a", "a\xC3", "\xE2\x82", "\xF0\x9F\x98"]:
      expect AssertionDefect:
        discard toNFD(s)
      expect AssertionDefect:
        discard toNFC(s)
      expect AssertionDefect:
        discard toNFKD(s)
      expect AssertionDefect:
        discard toNFKC(s)

  test "Test malformed UTF-8 assertion for iterators":
    for s in ["\xFF", "a\x80", "\xC3a", "a\xC3", "\xE2\x82", "\xF0\x9F\x98"]:
      expect AssertionDefect:
        for _ in toNFD(s): discard
      expect AssertionDefect:
        for _ in toNFC(s): discard
      expect AssertionDefect:
        for _ in toNFKD(s): discard
      expect AssertionDefect:
        for _ in toNFKC(s): discard

  test "Test malformed UTF-8 assertion for isNF":
    for s in ["\xFF", "a\x80", "\xC3a", "a\xC3", "\xE2\x82", "\xF0\x9F\x98"]:
      expect AssertionDefect:
        discard isNFD(s)
      expect AssertionDefect:
        discard isNFC(s)
      expect AssertionDefect:
        discard isNFKD(s)
      expect AssertionDefect:
        discard isNFKC(s)
