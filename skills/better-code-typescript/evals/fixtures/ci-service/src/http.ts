import type { z } from "zod";

/** An error the API reports to the client as `{ error: { code, message } }`. */
export class ApiError extends Error {
	readonly statusCode: number;
	readonly code: string;

	constructor(statusCode: number, code: string, message: string) {
		super(message);
		this.name = "ApiError";
		this.statusCode = statusCode;
		this.code = code;
	}
}

/** API-1: anything from the client goes through a schema; a mismatch is a 400. */
export function parseInput<S extends z.ZodType>(schema: S, input: unknown): z.output<S> {
	const parsed = schema.safeParse(input);
	if (!parsed.success) {
		const problems = parsed.error.issues.map((issue) => {
			const path = issue.path.join(".");
			return path === "" ? issue.message : `${path}: ${issue.message}`;
		});
		throw new ApiError(400, "validation_error", problems.join("; "));
	}
	return parsed.data;
}
