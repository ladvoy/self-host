# syntax=docker/dockerfile:1
FROM golang:bookworm
RUN go install github.com/pressly/goose/v3/cmd/goose@v3.24.1
WORKDIR /work
ENTRYPOINT ["goose"]
