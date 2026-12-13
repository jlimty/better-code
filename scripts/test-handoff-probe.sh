#!/bin/sh
# Replay tests for scripts/handoff-probe.sh. Each case builds a small adopted
# repository whose check command is the real shared/templates/rule-coverage.sh
# over a file of test names, runs the probe and prints PASS or FAIL. No agent,
# no network. Exits 1 if any case failed. Run from anywhere:
#   sh scripts/test-handoff-probe.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
HP="$here/handoff-probe.sh"
RC="$here/../shared/templates/rule-coverage.sh"
work=$(mktemp -d "${TMPDIR:-/tmp}/test-handoff-probe.XXXXXX")
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() {
  echo "FAIL $1: $2"
  failures=$((failures + 1))
}

# mkadopted NAME [SPEC_PATH]: a repository in $d with three rules, a test name
# for each, and check.sh as its check command.
mkadopted() {
  d="$work/$1"
  specpath=${2:-docs/spec.md}
  mkdir -p "$d/tests" "$d/$(dirname "$specpath")"
  printf '# Spec\n\n- **BOOK-1** End after start.\n- **BOOK-2** No overlap.\n- **BOOK-10** A limit.\n' > "$d/$specpath"
  printf 'book_01 end after start\nBOOK-2: no overlap\nBook10 limit\n' > "$d/tests/names.txt"
  cp "$RC" "$d/rule-coverage.sh"
  printf '#!/bin/sh\nsh rule-coverage.sh %s < tests/names.txt\n' "$specpath" > "$d/check.sh"
}

# probe [ARGS]: runs the probe on $d; sets status, out, err.
probe() {
  status=0
  out=$(sh "$HP" "$@" "$d" "sh check.sh" 2> "$work/err") || status=$?
  err=$(cat "$work/err")
}

tree() { (cd "$1" && find . -type f -exec cksum {} + | sort); }

mkadopted caught
before=$(tree "$d")
probe
if [ "$status" -eq 0 ] && [ "$(printf '%s\n' "$out" | grep -c '^PASS  ')" -eq 3 ] \
  && printf '%s\n' "$out" | grep -q '^handoff-probe: 3 of 3 rules caught$'; then
  pass caught
else
  fail caught "exit $status; $out; $err"
fi
if [ "$(tree "$d")" = "$before" ]; then pass original-untouched; else fail original-untouched "the repository changed"; fi
if printf '%s\n' "$out" | grep -q '^PASS  BOOK-1$'; then pass leading-zero; else fail leading-zero "$out"; fi

# A check command that reads its input must not swallow the list of rules.
mkadopted reads-stdin
printf '#!/bin/sh\ncat > /dev/null\nsh rule-coverage.sh docs/spec.md < tests/names.txt\n' > "$d/check.sh"
probe
if [ "$status" -eq 0 ] && printf '%s\n' "$out" | grep -q '^handoff-probe: 3 of 3 rules caught$'; then
  pass reads-stdin
else
  fail reads-stdin "exit $status; $out; $err"
fi

# BOOK-1 is probed alone; the name that carries BOOK-10 must survive.
mkadopted no-collateral
printf '#!/bin/sh\ncat tests/names.txt >> "%s"\nsh rule-coverage.sh docs/spec.md < tests/names.txt\n' "$work/snap" > "$d/check.sh"
probe --count 1
if [ "$status" -eq 0 ] && grep -q '^xprobe end after start$' "$work/snap" && [ "$(grep -c '^Book10 limit$' "$work/snap")" -eq 2 ]; then
  pass no-collateral
else
  fail no-collateral "exit $status; $out; $(cat "$work/snap" 2> /dev/null)"
fi

mkadopted gate-missing
printf '#!/bin/sh\ntrue\n' > "$d/check.sh"
probe
if [ "$status" -eq 1 ] && printf '%s\n' "$out" | grep -q '^FAIL  BOOK-1: check still passes$'; then
  pass gate-missing
else
  fail gate-missing "exit $status; $out"
fi

mkadopted wrong-failure
printf '#!/bin/sh\nif grep -q xprobe tests/names.txt; then echo boom; exit 1; fi\nsh rule-coverage.sh docs/spec.md < tests/names.txt\n' > "$d/check.sh"
probe --count 1
kept=$(printf '%s\n' "$out" | sed -n 's/.*(output in \(.*\))$/\1/p')
if [ "$status" -eq 1 ] && printf '%s\n' "$out" | grep -q 'failed without naming the rule' \
  && [ -f "$kept" ] && grep -q boom "$kept"; then
  pass wrong-failure
else
  fail wrong-failure "exit $status; $out"
fi
[ -z "$kept" ] || rm -f "$kept"

mkadopted baseline-fails
printf -- '- **BOOK-3** Has no test.\n' >> "$d/docs/spec.md"
probe
if [ "$status" -eq 2 ] && printf '%s' "$err" | grep -q 'not run'; then pass baseline-fails; else fail baseline-fails "exit $status; $out; $err"; fi

mkadopted no-rules
printf '# Spec\n\nNothing yet.\n' > "$d/docs/spec.md"
probe
if [ "$status" -eq 2 ] && printf '%s' "$err" | grep -q 'defines no rules'; then pass no-rules; else fail no-rules "exit $status; $err"; fi

mkadopted custom-spec docs/design/a.md
probe --spec docs/design/a.md
if [ "$status" -eq 0 ]; then pass custom-spec; else fail custom-spec "exit $status; $out; $err"; fi

# A spec path written with ./ or .. is the same file. The spec is left alone
# in the copy, or the rule would leave the spec with its test and the check
# would pass.
mkadopted spec-dot-path spec.md
before=$(tree "$d")
probe --spec ./spec.md
if [ "$status" -eq 0 ] && printf '%s\n' "$out" | grep -q '^handoff-probe: 3 of 3 rules caught$'; then
  pass spec-dot-path
else
  fail spec-dot-path "exit $status; $out; $err"
fi
probe --spec tests/../spec.md
if [ "$status" -eq 0 ] && printf '%s\n' "$out" | grep -q '^handoff-probe: 3 of 3 rules caught$' \
  && [ "$(tree "$d")" = "$before" ]; then
  pass spec-dotdot-path
else
  fail spec-dotdot-path "exit $status; $out; $err"
fi

mkadopted spec-outside
printf '# Spec\n\n- **BOOK-1** End after start.\n' > "$work/outside-spec.md"
probe --spec ../outside-spec.md
if [ "$status" -eq 2 ] && printf '%s' "$err" | grep -q 'outside'; then pass spec-outside; else fail spec-outside "exit $status; $out; $err"; fi

# mkrules NAME N: an adopted repository with rules BOOK-1 to BOOK-N.
mkrules() {
  mkadopted "$1"
  printf '# Spec\n\n' > "$d/docs/spec.md"
  : > "$d/tests/names.txt"
  i=1
  while [ "$i" -le "$2" ]; do
    printf -- '- **BOOK-%s** Rule %s.\n' "$i" "$i" >> "$d/docs/spec.md"
    printf 'BOOK-%s rule\n' "$i" >> "$d/tests/names.txt"
    i=$((i + 1))
  done
}
# chose: the rules the last probe passed, on one line.
chose() { printf '%s\n' "$out" | sed -n 's/^PASS  //p' | paste -sd' ' -; }

# With more rules than probes: evenly spaced, the first and the last included.
mkrules choice-7 7
probe
if [ "$status" -eq 0 ] && [ "$(chose)" = "BOOK-1 BOOK-4 BOOK-7" ]; then pass choice-7; else fail choice-7 "exit $status; $out; $err"; fi
probe --count 2
if [ "$status" -eq 0 ] && [ "$(chose)" = "BOOK-1 BOOK-7" ]; then pass choice-count-2; else fail choice-count-2 "exit $status; $out; $err"; fi
probe --count 1
if [ "$status" -eq 0 ] && [ "$(chose)" = "BOOK-1" ]; then pass choice-count-1; else fail choice-count-1 "exit $status; $out; $err"; fi
probe --count 5
if [ "$status" -eq 0 ] && [ "$(chose)" = "BOOK-1 BOOK-3 BOOK-4 BOOK-6 BOOK-7" ]; then pass choice-count-5; else fail choice-count-5 "exit $status; $out; $err"; fi

mkrules choice-4 4
probe
if [ "$status" -eq 0 ] && [ "$(chose)" = "BOOK-1 BOOK-3 BOOK-4" ]; then pass choice-4; else fail choice-4 "exit $status; $out; $err"; fi
probe --count 9
if [ "$status" -eq 0 ] && [ "$(chose)" = "BOOK-1 BOOK-2 BOOK-3 BOOK-4" ]; then pass choice-more-than-rules; else fail choice-more-than-rules "exit $status; $out; $err"; fi

mkadopted no-spec
rm "$d/docs/spec.md"
probe
if [ "$status" -eq 2 ] && printf '%s' "$err" | grep -q 'no spec'; then pass no-spec; else fail no-spec "exit $status; $err"; fi

# A rule whose only mention is under docs/ has no test name to remove.
mkadopted names-in-docs
mv "$d/tests/names.txt" "$d/docs/names.txt"
printf '#!/bin/sh\nsh rule-coverage.sh docs/spec.md < docs/names.txt\n' > "$d/check.sh"
probe --count 1
if [ "$status" -eq 2 ] && printf '%s\n' "$out" | grep -q '^SKIP  BOOK-1'; then pass names-in-docs; else fail names-in-docs "exit $status; $out; $err"; fi

mkadopted symlink-repo
ln -s "$d" "$work/link"
status=0
sh "$HP" "$work/link" "sh check.sh" > /dev/null 2> "$work/err" || status=$?
if [ "$status" -eq 2 ]; then pass symlink-repo; else fail symlink-repo "exit $status"; fi

mkadopted usage
status=0
sh "$HP" "$d" > /dev/null 2> "$work/err" || status=$?
if [ "$status" -eq 2 ] && grep -q '^handoff-probe: usage' "$work/err"; then pass usage; else fail usage "exit $status"; fi

[ "$failures" -eq 0 ] || { echo "$failures failed"; exit 1; }
