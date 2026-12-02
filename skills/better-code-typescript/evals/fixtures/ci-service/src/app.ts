import Fastify, { type FastifyInstance } from "fastify";
import { z } from "zod";
import { registerBookingRoutes } from "./bookings/routes.js";
import { type Db, isTransient } from "./db.js";
import { ApiError } from "./http.js";
import { registerRoomRoutes } from "./rooms/routes.js";

export interface AppOptions {
	db: Db;
	logLevel?: string;
}

// Fastify's own client errors (malformed JSON, body too large, unsupported media type).
const clientErrorSchema = z.object({ statusCode: z.number().int().min(400).max(499), message: z.string() });

export function buildApp({ db, logLevel = "silent" }: AppOptions): FastifyInstance {
	const app = Fastify({ logger: { level: logLevel }, bodyLimit: 16 * 1024 });

	app.setErrorHandler((error, request, reply) => {
		if (error instanceof ApiError) {
			return reply.code(error.statusCode).send({ error: { code: error.code, message: error.message } });
		}
		const clientError = clientErrorSchema.safeParse(error);
		if (clientError.success) {
			const { statusCode, message } = clientError.data;
			return reply.code(statusCode).send({ error: { code: "bad_request", message } });
		}
		if (isTransient(error)) {
			// BOOK-8: retries were exhausted. The client may simply try again.
			request.log.warn({ err: error }, "transient database error after retries");
			return reply
				.code(503)
				.header("retry-after", "1")
				.send({ error: { code: "try_again", message: "the service is busy; try again" } });
		}
		// API-2: the cause is logged with its stack and never sent to the client.
		request.log.error({ err: error }, "unhandled error");
		return reply.code(500).send({ error: { code: "internal_error", message: "internal error" } });
	});

	app.setNotFoundHandler((_request, reply) =>
		reply.code(404).send({ error: { code: "not_found", message: "no such route" } }),
	);

	// API-3: healthy only when the database answers.
	app.get("/healthz", async (request, reply) => {
		try {
			await db.query("SELECT 1");
		} catch (error) {
			request.log.error({ err: error }, "health check: database unreachable");
			return reply.code(503).send({ status: "unavailable" });
		}
		return { status: "ok" };
	});

	registerRoomRoutes(app, db);
	registerBookingRoutes(app, db);
	return app;
}
