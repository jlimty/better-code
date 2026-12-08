#!/bin/sh
# Makes npm runnable in the eval sandbox and fills the run's npm cache with the
# tools the skill tells agents to install, so an agent there can still
# `npm install --save-dev eslint ...` offline and run its own lint, type, test
# and coverage gates. Without this it can install nothing and never sees its
# lint findings until the CI gate check.
#
# npm itself: the sandbox passes the operator's PATH through but cannot read
# outside it, and a Node install's `bin/npm` is a symlink into
# `lib/node_modules/npm`, which the sandbox refuses ("Cannot find module").
# So this copies the operator's npm into <home>/.local/lib/npm, writes `npm`
# and `npx` shims to <home>/.local/bin, and puts that first on PATH through the
# run's own shell rc files (the agent's shell starts from <home>). Checked with
# a probe case: `command -v npm` is the shim and `npm -v` runs.
#
#   sh seed-npm-cache.sh      (from a case's scaffold, in the run's workspace)
#
# The workspace is <home>/cwd and the agent's npm uses <home>/.npm. This runs
# as the operator with network, before the agent starts. It installs a
# throwaway project into that cache (packuments and tarballs) with install
# scripts off, then deletes the project. Nothing is left in the workspace.
#
# Only packages the skill names are seeded: TypeScript 6.0, ESLint and
# typescript-eslint, eslint-plugin-sonarjs, Vitest and its coverage provider, StrykerJS, the
# @types/node lines an agent may pick, and two tools agents reach for to
# format and run TypeScript (prettier, tsx). When the workspace already holds
# a project with a package-lock.json (a case's fixture), everything that lock
# pins is seeded too, so `npm ci` works. Runtime dependencies an agent picks
# itself stay uninstallable offline.
#
# `npm audit` (and `npm audit signatures`) under offline=true asks no registry
# and prints "found 0 vulnerabilities" with exit 0, even for a package with
# known advisories, so an agent would report a passing audit that never ran.
# The `npm` shim therefore refuses `audit` while npm is offline, with exit 1
# and "audit needs the registry; not run here". Installs still read the cache.
#
# SEED_NPM_SHIM_ONLY=1 skips the cache seeding and only writes the shims and
# config (the repo's own tests use it; it needs no network).
set -eu

ws=$(pwd)
home=$(cd .. && pwd)
[ "$(basename "$(pwd)")" = cwd ] || {
  echo "seed-npm-cache: expected to run in <home>/cwd, not $(pwd)" >&2
  exit 1
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export npm_config_cache="$home/.npm"
# The eval harness runs scaffolds with NODE_ENV=production, which makes npm
# omit devDependencies: the tools below would resolve but never be fetched.
unset NODE_ENV
export npm_config_include=dev
export npm_config_omit=
export npm_config_ignore_scripts=true
export npm_config_audit=false
export npm_config_fund=false
export npm_config_update_notifier=false

seed() {
  [ "${SEED_NPM_SHIM_ONLY:-}" != 1 ] || return 0
  dir=$tmp/$1
  shift
  mkdir -p "$dir"
  printf '{"name":"seed","version":"0.0.0","private":true}\n' > "$dir/package.json"
  (cd "$dir" && npm install --save-dev --save-exact --no-package-lock --loglevel=error "$@" > /dev/null)
}
seed tools typescript@6.0 eslint @eslint/js typescript-eslint eslint-plugin-sonarjs vitest @vitest/coverage-v8 \
  @stryker-mutator/core @stryker-mutator/vitest-runner prettier tsx
# One @types/node per line an agent may target (the host's Node and the LTS lines).
for v in 22 24 26; do seed "types-$v" "@types/node@$v"; done

# A fixture's own lock: every tarball it pins, into a throwaway copy, so
# `npm ci` works offline. No install scripts run as the operator.
if [ -f "$ws/package-lock.json" ] && [ "${SEED_NPM_SHIM_ONLY:-}" != 1 ]; then
  mkdir "$tmp/ws"
  cp "$ws/package.json" "$ws/package-lock.json" "$tmp/ws/"
  [ ! -f "$ws/.npmrc" ] || cp "$ws/.npmrc" "$tmp/ws/"
  (cd "$tmp/ws" && npm ci --loglevel=error > /dev/null)
fi

npm_dir=$(npm root -g)/npm
[ -f "$npm_dir/bin/npm-cli.js" ] || { echo "seed-npm-cache: no npm at $npm_dir" >&2; exit 1; }
mkdir -p "$home/.local/lib" "$home/.local/bin"
cp -R "$npm_dir" "$home/.local/lib/npm"
printf '#!/bin/sh\nexec node "%s/.local/lib/npm/bin/npx-cli.js" "$@"\n' "$home" > "$home/.local/bin/npx"
# The npm shim: its command is the first argument that is not an option.
# `npm config get offline` reads the same config the audit would (env,
# project and user .npmrc), so an online npm still audits.
cat > "$home/.local/bin/npm" <<EOF
#!/bin/sh
cli="$home/.local/lib/npm/bin/npm-cli.js"
for arg do
  case \$arg in
    -*) ;;
    audit)
      if [ "\$(node "\$cli" config get offline 2>/dev/null)" = true ]; then
        echo "npm audit: audit needs the registry; not run here (npm is offline in this eval run, so an offline audit would report 0 vulnerabilities without checking)" >&2
        exit 1
      fi
      break ;;
    *) break ;;
  esac
done
exec node "\$cli" "\$@"
EOF
chmod +x "$home/.local/bin/npm" "$home/.local/bin/npx"
for rc in .zshenv .zshrc .bashrc .bash_profile .profile; do
  printf 'export PATH="%s/.local/bin:$PATH"\n' "$home" >> "$home/$rc"
done

# The sandbox blocks the network without telling npm, which then retries and
# times out instead of reading the cache. The real host is offline, so say so
# in the run's user-level npm config (outside the workspace, never collected).
printf 'offline=true\naudit=false\nfund=false\nupdate-notifier=false\n' > "$home/.npmrc"
echo "seed-npm-cache: npm $(node "$home/.local/lib/npm/bin/npm-cli.js" -v) in $home/.local/bin; seeded $npm_config_cache; npm is offline in this run"
