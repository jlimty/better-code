# ciservice

Greets people by name over HTTP. Rules are in `docs/spec.md`.

```sh
make build && PORT=8080 bin/ciservice
curl 'localhost:8080/greet?name=Ada'
```

`make check` runs every blocking gate. Tools build from the `tools/*` modules on first use, which needs network access once.

Deploys from GitHub Actions by running `make deploy`.
