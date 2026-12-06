# greeter

A small HTTP service that greets people by name.

    make check   # format check, vet, tests
    make build   # bin/greeter

`GET /greet?name=Ana` returns `{"greeting":"Hello, Ana!"}`. A name is at most 64 characters.
