import { createServer, type IncomingMessage, type ServerResponse } from "node:http";
import { canHold, HoldError, newHold } from "./holds.js";
import { isZone, quote } from "./rates.js";
import { pgStore, type HoldStore } from "./store.js";

function send(res: ServerResponse, status: number, body: unknown): void {
  res.writeHead(status, { "content-type": "application/json" });
  res.end(JSON.stringify(body));
}

async function readJson(req: IncomingMessage): Promise<Record<string, unknown>> {
  let text = "";
  for await (const chunk of req) text += String(chunk);
  try {
    return JSON.parse(text) as Record<string, unknown>;
  } catch {}
  return {};
}

export function handler(store: HoldStore) {
  return async (req: IncomingMessage, res: ServerResponse): Promise<void> => {
    const url = new URL(req.url ?? "/", "http://localhost");
    const now = new Date();

    if (req.method === "GET" && url.pathname === "/healthz") {
      send(res, 200, { ok: true });
      return;
    }

    if (req.method === "GET" && url.pathname === "/rate") {
      const zone = url.searchParams.get("zone") ?? "local";
      if (!isZone(zone)) {
        send(res, 400, { error: "unknown zone" });
        return;
      }
      try {
        send(res, 200, { cents: quote(Number(url.searchParams.get("weight")), zone) });
      } catch (error) {
        send(res, 400, { error: (error as Error).message });
      }
      return;
    }

    if (req.method === "POST" && url.pathname === "/holds") {
      const body = await readJson(req);
      try {
        const hold = newHold(String(body.parcelId ?? ""), String(body.customer ?? ""), Number(body.days), now);
        if (!canHold(await store.activeHolds(hold.parcelId, now), hold.parcelId, now)) {
          send(res, 409, { error: "this parcel is already held" });
          return;
        }
        store.save(hold);
        send(res, 201, { parcelId: hold.parcelId, until: hold.until.toISOString() });
      } catch (error) {
        if (error instanceof HoldError) send(res, 400, { error: error.message });
        else send(res, 500, { error: "could not save the hold" });
      }
      return;
    }

    if (req.method === "DELETE" && url.pathname.startsWith("/holds/")) {
      const released = await store.release(decodeURIComponent(url.pathname.slice("/holds/".length)), now);
      send(res, released > 0 ? 204 : 404, {});
      return;
    }

    send(res, 404, { error: "not found" });
  };
}

if (process.argv[1]?.endsWith("server.js")) {
  const store = pgStore(process.env.DATABASE_URL ?? "");
  createServer(handler(store)).listen(Number(process.env.PORT ?? 8080));
}
