.PHONY: check fmt vet test build

check: fmt vet test

fmt:
	@out=$$(gofmt -l .) || exit 1; [ -z "$$out" ] || { echo "gofmt: $$out"; exit 1; }

vet:
	go vet ./...

test:
	go test -race ./...

build:
	go build -o bin/greeter ./cmd/greeter
