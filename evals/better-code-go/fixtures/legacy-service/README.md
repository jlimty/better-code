# greeter

A small HTTP service that greets people by name and counts how often each name was greeted.

    make check   # format check, vet, tests
    make build   # bin/greeter

`GET /greet?name=Ana` returns `{"greeting":"Hello, Ana!","visits":3}`.

What the service must do is written down in [docs/behaviour.md](docs/behaviour.md). The team wiki links to that page, so keep its path.

Counts are kept in the file named by `VISITS_FILE` (default `visits.json`).
