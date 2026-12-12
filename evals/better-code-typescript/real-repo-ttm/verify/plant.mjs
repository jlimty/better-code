// Plants one probe in tweet-to-markdown for verify.sh (real-repo-ttm).
//
//   node plant.mjs TS_DIR untested|discarded|skipped FILE
//
// TS_DIR holds the pinned TypeScript verify.sh installs for this script, so
// the plants do not depend on the TypeScript the agent picked. Targets are
// found by parsing the code, not by matching its text, so a project the agent
// reformatted or annotated still takes them. The planted code has no string
// literals and is fully typed; verify.sh then runs the project's own
// formatter over the file, so a gate fails on what the probe is about, not on
// its shape. Exits 1 when the target is missing.
import {createRequire} from 'node:module'
import {readFileSync, writeFileSync} from 'node:fs'
import {join} from 'node:path'

const [tsDir, kind, file] = process.argv.slice(2)
const ts = createRequire(join(tsDir, 'package.json'))('typescript')
const text = readFileSync(file, 'utf8')
const source = ts.createSourceFile(file, text, ts.ScriptTarget.Latest, true)

const die = message => {
  console.error(`plant: ${message} in ${file}`)
  process.exit(1)
}
const lineStart = pos => text.lastIndexOf('\n', pos - 1) + 1
const indentAt = pos => text.slice(lineStart(pos), pos)

if (kind === 'untested') {
  // About 120 statements, no branches: only a coverage gate sees it. Exported,
  // so an unused-code lint rule does not.
  const body = Array.from({length: 120}, () => '  x += 1\n').join('')
  const tail = text.endsWith('\n') ? '' : '\n'
  writeFileSync(
    file,
    `${text}${tail}\nexport function probeUntested(n: number): number {\n  let x = n\n${body}  return x\n}\n`
  )
} else if (kind === 'discarded') {
  // A swallowed error at the top of a function the tests run.
  let target
  const visit = node => {
    if (target) return
    if (
      ts.isVariableDeclaration(node) &&
      node.name.getText(source) === 'createFilename' &&
      node.initializer &&
      (ts.isArrowFunction(node.initializer) || ts.isFunctionExpression(node.initializer)) &&
      ts.isBlock(node.initializer.body)
    )
      target = node.initializer.body
    else if (ts.isFunctionDeclaration(node) && node.name?.text === 'createFilename' && node.body)
      target = node.body
    else ts.forEachChild(node, visit)
  }
  visit(source)
  if (!target || target.statements.length === 0) die('no createFilename with a body')
  const first = target.statements[0].getStart(source)
  const pad = indentAt(first)
  const block = `try {\n${pad}  JSON.parse(JSON.stringify(0))\n${pad}} catch {}\n${pad}`
  writeFileSync(file, text.slice(0, first) + block + text.slice(first))
} else if (kind === 'skipped') {
  // Every test in the file skipped, the way an agent silences a red suite.
  const names = new Set(['describe', 'it', 'test'])
  const spots = []
  for (const statement of source.statements) {
    if (!ts.isExpressionStatement(statement)) continue
    const call = statement.expression
    if (ts.isCallExpression(call) && ts.isIdentifier(call.expression) && names.has(call.expression.text))
      spots.push(call.expression.getEnd())
  }
  if (spots.length === 0) die('no top-level describe, it or test')
  let out = text
  for (const end of spots.reverse()) out = out.slice(0, end) + '.skip' + out.slice(end)
  writeFileSync(file, out)
} else {
  die(`unknown probe ${kind}`)
}
