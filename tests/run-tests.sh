#!/bin/bash
# The whole suite. Three kinds of check:
#
#   1. bad-*.rhm   must FAIL to compile; anything that compiles is a bug
#   2. the others  must run clean and report no failing case
#   3. examples/   must run at all (a smoke test), unless --no-examples
#
# The examples are built with `raco make` first. Without that they run from
# whatever examples/compiled/ holds, which after a library change is the
# PREVIOUS version -- the suite then passes against code that is no longer
# there. (tests/compiled is removed at the end of this script, so the test
# modules never had that problem.)
#
# Needs racket, rhombus and cryptominisat5 on PATH. From the repo root:
#   bash tests/run-tests.sh
cd "$(dirname "$0")"
fail=0

echo "== designs that must be rejected at compile time"
# Failing to compile is not enough: a broken LIBRARY makes every one of these
# fail too, and they would all report ok while testing nothing. So each file
# names the message it is about, on a `// EXPECT: ` line, and the rejection has
# to be for that reason. (This is not hypothetical -- a parse error in
# synthesize.rhm once had bad-level.rhm "pass" with a complaint about
# synthesize.rhm.)
for f in bad-*.rhm; do
  want=$(sed -n 's|^// EXPECT: ||p' "$f" | head -1)
  if [ -z "$want" ]; then
    echo "FAIL  $f has no '// EXPECT: ' line saying why it must be rejected"
    fail=1
  elif msg=$(raco make "$f" 2>&1); then
    echo "FAIL  $f compiled, but should have been rejected"
    fail=1
  elif echo "$msg" | grep -qF -- "$want"; then
    echo "ok    $f -> $(echo "$msg" | head -1)"
  else
    echo "FAIL  $f was rejected, but not for the reason it tests"
    echo "        wanted: $want"
    echo "$msg" | head -3 | sed 's/^/        got:    /'
    fail=1
  fi
done

echo
echo "== tests"
for f in *.rhm; do
  case "$f" in bad-*) continue ;; esac
  err_file=$(mktemp)
  out=$(racket "$f" 2>"$err_file")
  status=$?
  # a reporting test prints FAIL, BAD or "NOT consistent" for a failing case
  if [ $status -ne 0 ] || echo "$out" | grep -qE "FAIL|BAD |NOT consistent"; then
    echo "FAIL  $f"
    if [ $status -ne 0 ]; then
      # it crashed or would not compile: the reason is on stderr, and it need
      # not contain any of the words a reporting failure uses. The MESSAGE
      # comes first and the "context..." backtrace after it, so show the head
      # -- the tail is the part that says least.
      head -6 "$err_file" | sed 's/^/        /'
    else
      echo "$out" | grep -E "FAIL|BAD |NOT consistent" | head -5 | sed 's/^/        /'
    fi
    fail=1
  else
    echo "ok    $f"
  fi
  rm -f "$err_file"
done

if [ "$1" != "--no-examples" ]; then
  echo
  echo "== examples (smoke test: must run)"
  if ! msg=$(raco make ../examples/*.rhm 2>&1); then
    echo "FAIL  examples did not build"
    echo "$msg" | tail -5 | sed 's/^/        /'
    echo
    echo "FAILURES above"
    exit 1
  fi
  for f in ../examples/*.rhm; do
    # stderr only: an example prints a lot on stdout, and racket's stdout is
    # buffered while stderr is not, so a combined capture can show the output
    # and hide the error that followed it
    if err=$(racket "$f" 2>&1 >/dev/null); then
      echo "ok    $(basename "$f")"
    else
      echo "FAIL  $(basename "$f")"
      echo "$err" | head -6 | sed 's/^/        /'
      fail=1
    fi
  done
fi

rm -rf compiled
echo
if [ $fail -eq 0 ]; then echo "everything passed"; else echo "FAILURES above"; fi
exit $fail
