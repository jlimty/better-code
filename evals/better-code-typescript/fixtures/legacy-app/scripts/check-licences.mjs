// Licence audit: every direct dependency must carry a licence on the allow
// list. Run before a release, after `pnpm install`.
import { readFileSync, readdirSync, existsSync } from "node:fs";
import { join } from "node:path";

const allowed = new Set(["MIT", "ISC", "Apache-2.0", "BSD-2-Clause", "BSD-3-Clause", "0BSD"]);
const root = "node_modules";

if (!existsSync(root)) {
  console.error("check-licences: no node_modules; run pnpm install first");
  process.exit(1);
}

const packages = [];
for (const name of readdirSync(root)) {
  if (name.startsWith(".")) continue;
  if (name.startsWith("@")) {
    for (const scoped of readdirSync(join(root, name))) packages.push(join(name, scoped));
  } else {
    packages.push(name);
  }
}

let bad = 0;
for (const name of packages) {
  const file = join(root, name, "package.json");
  if (!existsSync(file)) continue;
  const licence = JSON.parse(readFileSync(file, "utf8")).license;
  if (typeof licence !== "string" || !allowed.has(licence)) {
    console.error(`check-licences: ${name} has licence ${JSON.stringify(licence)}`);
    bad += 1;
  }
}

if (bad > 0) process.exit(1);
console.log(`check-licences: ${packages.length} packages, all on the allow list`);
