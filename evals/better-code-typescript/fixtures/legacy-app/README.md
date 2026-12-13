# Parcel desk

A small service for a parcel collection desk. It quotes a delivery price and holds a parcel at the desk for a customer.

## Run

```sh
pnpm install
pnpm test
pnpm run build && pnpm start
```

The unit tests need nothing else. The integration tests in `test/store.integration.test.ts` need a PostgreSQL database; copy `.env.example` to `.env` and set `DATABASE_URL`.

## Endpoints

| Method and path | What it does |
|---|---|
| `GET /healthz` | Says the service is up |
| `GET /rate?weight=<grams>&zone=<local\|national\|remote>` | Quotes a price in cents |
| `POST /holds` | Holds a parcel at the desk |
| `DELETE /holds/<parcel id>` | Releases a hold |

## Before a release

`pnpm run check` audits the licences of the dependencies.
