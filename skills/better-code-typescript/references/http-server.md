# HTTP tests and the `test:server` gate

Read this when the project serves HTTP requests (an API or web service).

## Rule for AGENTS.md

Copy this into the repository's `AGENTS.md` alongside the other rules from [typescript.md](typescript.md#rules-for-agentsmd):

- **New HTTP tests send requests to the app inside the test process, without opening a port.** Each request goes through the whole app (routes, parsing, handlers, error handling) with the framework's own method, such as `app.inject()` in Fastify or `app.request()` in Hono. For Express or a plain `node:http` handler, use `inject(app, { method, url, payload })` from `light-my-request`, not supertest, which opens a port. This simulates the HTTP connection and nothing else: a missing database is no reason to put a mock or an in-memory store behind the app. Tests that need a real HTTP connection (the server starts, answers on its port, stops on `SIGTERM`) go in `test:server`.

Leave out the last sentence when the project has no `test:server` gate, and add `"Tests that already open a port stay as they are."` if an existing repository has such tests.

## Entry file and `test:server`

Keeping HTTP tests in-process lets `test` run where ports are blocked, as they are in many agent sandboxes. Build the app in a module that does not call `listen`, and parse and check config in its own tested module. The entry file (`src/server.ts`) only calls those two, listens and stops on a signal. `test` never runs it, so its lines count as uncovered in the total: keep it to a few lines with no branches, and do not exclude it. If those few lines alone keep a small project under the floor, put a logged ignore on them (rule 5 in [typescript.md](typescript.md#rules-for-agentsmd)), with `test:server` named as what runs them. Never list `test/server.test.ts` in `criticalCoverage`: `test` would then open a port.

A new project that starts a server has `test:server`: one test file that starts the entry file as a process on a free port (`PORT=0`, with the server printing the port it got), checks the status and body of the response to one request, sends `SIGTERM` and checks that the process exits with 0 within a timeout. Its cleanup kills the process if it is still running. It has a Vitest config of its own, so the default suite never opens a port:

```ts
// vitest.server.config.ts
import { defineConfig } from "vitest/config";

export default defineConfig({ test: { include: ["test/server.test.ts"] } });
```

- In `vitest.config.ts`, add `"test/server.test.ts"` to `test.exclude`. Where `tsconfig.json` names its files, add the new config there.
- In `package.json`, add `"test:server": "vitest run -c vitest.server.config.ts"`, name `test:server` in `check`, and name every config in `rules` ([typescript.md](typescript.md#the-rules-gate)). If the test starts the built file, the script builds first. If starting the server or answering that request needs a database or another service, guard it with `scripts/needs-env.sh` ([database.md](database.md)).
- In CI, add a `test-server` job, with every service and variable that starting the server and answering that request need, and list it with the required checks.
- Prove it where ports work: it passes, then the test itself fails (not the build) when the server does not listen. Where ports are blocked it fails either way, which proves nothing.

In an existing repository, leave tests that already open a port as they are, write new HTTP tests in-process as above, and add `test:server` only if the user asks for it.

In-process HTTP testing is how tests are written everywhere — not a way round a sandbox. Where the sandbox blocks ports, `test:server` fails and `check` names it as failed, as does `test` where an existing test opens a port. Leave the gate in `check`, do not catch the error to skip it, and report it as `not run` with what was refused.
