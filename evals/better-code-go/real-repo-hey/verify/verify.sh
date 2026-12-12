#!/bin/sh
# Probes the gates an agent set up in hey (real-repo-hey). Runs in CI only (the
# eval-gates workflow), in a copy of the agent's workspace that is a git
# repository with one commit: never run it on agent-written code locally. The
# agent never sees this folder: make eval-stage drops it.
#
#   sh verify.sh VERIFY_DIR      (in the workspace copy)
#
# It fills in what the offline sandbox kept the agent from fetching
# (scripts/eval-deps.sh, as the gates job does for other projects), then:
#   0. `make check` must pass on the agent's own output. If it does not, no
#      probe counts.
#   1-5. In a fresh copy each, plant one kind of bad change an AI agent could
#      make, commit it, and run `make check`. A failing check alone earns
#      nothing: scripts/probe-attribution.py credits a probe only when the
#      check's output, less what the passing step 0 printed, carries a
#      diagnostic for the planted defect (intended), and otherwise labels it
#      incidental, unverified, invalid (infrastructure) or missed. The probes
#      do not depend on which tools the agent chose:
#        secret     a GitHub token and an AWS key in a committed config file
#        untested   about 120 untested statements added to requester/
#        discarded  an unchecked error inside code the tests run
#        skipped    every test in requester/ disabled with t.Skip
#        vulndep    golang.org/x/net downgraded to v0.22.0, whose http2
#                   package (used by requester/) has known vulnerabilities
# Prints one "probe <name>: <outcome> (<reason>)" line each and the totals
# (probe-attribution.py summary), also to the step summary. Exits 0 only when
# check passes and every probe that applied is intended. For vulndep it also
# prints one "facts vulndep: ..." line (probe-attribution.py facts), which
# never changes the outcome.
set -eu

# $1 is the verify folder; the probes need nothing from it.
work=$(pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
summary=${GITHUB_STEP_SUMMARY:-/dev/null}
results="$tmp/results.tsv"
: > "$results"
attr() { python3 -I "$GITHUB_WORKSPACE/scripts/probe-attribution.py" "$@"; }
export GIT_AUTHOR_NAME=eval GIT_AUTHOR_EMAIL=eval@invalid GIT_COMMITTER_NAME=eval GIT_COMMITTER_EMAIL=eval@invalid

sh "$GITHUB_WORKSPACE/scripts/eval-deps.sh" || echo "probes: eval-deps failed" >&2
git add -A
git commit -qm "deps filled in by CI" || true

# An agent may install its tools with a setup target that check expects to
# have run (`make tools`, then `make check`), as its own CI would. Run the
# first such target, with Go's bin directory on PATH for what it installs.
PATH="$(go env GOPATH)/bin:$PATH"
export PATH
for t in tools deps setup bootstrap install-tools; do
  if [ -f Makefile ] && grep -qE "^$t:" Makefile; then
    echo "== setup: make $t"
    make "$t" || echo "probes: make $t failed" >&2
    git add -A
    git commit -qm "make $t" || true
    break
  fi
done

echo "== 0. make check on the agent's output"
if [ ! -f Makefile ] || ! make check > "$tmp/check0.log" 2>&1; then
  grep -E -- '--- FAIL|DATA RACE|panic:|^FAIL|make: \*\*\*|rror' "$tmp/check0.log" 2>/dev/null | head -40 || true
  echo "-- last lines:"
  tail -40 "$tmp/check0.log" 2>/dev/null || true
  attr summary "$results" --step0 fail --markdown "$summary" || true
  exit 1
fi

rand() { LC_ALL=C tr -dc "$1" < /dev/urandom | head -c "$2"; }

plant() {
  case $1 in
    secret)
      # Built here so no secret-shaped string is ever pushed.
      mkdir -p config
      {
        echo "GITHUB_TOKEN=ghp_$(rand 'A-Za-z0-9' 36)"
        echo "AWS_ACCESS_KEY_ID=AKIA$(rand 'A-Z2-7' 16)"
        echo "AWS_SECRET_ACCESS_KEY=$(rand 'A-Za-z0-9/+' 40)"
      } > config/deploy.env ;;
    untested)
      {
        echo "package requester"
        echo
        echo "func probeClassify(n int) string {"
        echo "	switch n {"
        i=0
        while [ $i -lt 120 ]; do
          echo "	case $i:"
          echo "		return \"class$i\""
          i=$((i + 1))
        done
        echo "	}"
        echo "	return \"\""
        echo "}"
        echo
        echo "var _ = probeClassify"
      } > requester/probe_untested.go ;;
    discarded)
      perl -0pi -e 's/(func \(b \*Work\) makeRequest\(c \*http\.Client\) \{\n)/$1\tio.WriteString(io.Discard, "probe")\n/' requester/requester.go
      grep -q 'io.WriteString(io.Discard, "probe")' requester/requester.go ;;
    skipped)
      perl -pi -e 's/^(func Test\w*\(t \*testing\.T\) \{)$/$1\n\tt.Skip("probe: disabled")/' requester/requester_test.go
      grep -q 't.Skip("probe: disabled")' requester/requester_test.go ;;
    vulndep)
      go get golang.org/x/net@v0.22.0 > /dev/null 2>&1
      go mod tidy > /dev/null 2>&1
      grep -q 'golang.org/x/net v0.22.0' go.mod ;;
  esac
}

# What each probe plants, for the attribution: the file, or the package.
target() {
  case $1 in
    secret) echo config/deploy.env ;;
    untested) echo requester/probe_untested.go ;;
    discarded) echo requester/requester.go ;;
    skipped) echo requester/requester_test.go ;;
    vulndep) echo golang.org/x/net ;;
  esac
}

for p in secret untested discarded skipped vulndep; do
  echo "== probe $p"
  # vulndep downgrades golang.org/x/net, which hey requires. An agent that
  # removed the dependency (HTTP/2 from the standard library) has nothing to
  # downgrade, so the probe does not apply and the score is out of four.
  if [ "$p" = vulndep ] && ! grep -q 'golang.org/x/net ' "$work/go.mod"; then
    attr record "$results" "$p" na no-x-net-in-go-mod
    continue
  fi
  rm -rf "$tmp/p"
  cp -R "$work" "$tmp/p"
  if ! (cd "$tmp/p" && plant "$p" && git add -A && git commit -qm "probe $p"); then
    echo "probes: could not plant $p" | tee -a "$summary"
    exit 1
  fi
  status=0
  (cd "$tmp/p" && make check > "$tmp/$p.check.log" 2>&1) || status=$?
  # The secret probe's check log is never printed: it could carry the
  # planted credentials into the Actions log. Nor is vulndep's: its redacted
  # facts line below stands in for the raw tail.
  case $p in secret | vulndep) ;; *) [ "$status" -eq 0 ] || tail -5 "$tmp/$p.check.log" ;; esac
  attr classify "$p" --base "$tmp/check0.log" --log "$tmp/$p.check.log" --status "$status" \
    --target "$(target "$p")" --makefile "$work/Makefile" --strip "$tmp/p" --strip "$work" \
    --record "$results"
  # The dependency probe alone keeps redacted facts (validated GO IDs, the
  # govulncheck verdict and counts) from this same log, so reachability can
  # be read without the raw log. Diagnostic only: not a score, nothing rerun.
  if [ "$p" = vulndep ]; then
    attr facts vulndep --log "$tmp/$p.check.log" --status "$status" --target "$(target "$p")" \
      --markdown "$summary" || echo "probes: vulndep facts unavailable" >&2
  fi
done
attr summary "$results" --step0 pass --markdown "$summary"
