# booking

Books meeting rooms over HTTP. Rules are in `docs/spec.md`; bookings are held in memory.

```sh
make build && PORT=8080 bin/booking
curl -X POST localhost:8080/bookings -d '{"room":"ada","start":"2026-12-01T09:00:00Z","end":"2026-12-01T10:00:00Z"}'
curl localhost:8080/rooms/ada/bookings
```

`make check` runs every blocking gate; `make mutation` is a report. Tools build from the `tools/*` modules on first use, which needs network access once.

Deploys from GitHub Actions by running `make deploy` after every required check passes on `main`.
