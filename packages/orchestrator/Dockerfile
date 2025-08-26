# It has to match with the host OS version (Ubuntu 22.04 = bookworm)
FROM golang:1.24-bookworm AS builder

WORKDIR /build/shared

COPY .shared/go.mod .shared/go.sum ./
RUN go mod download

COPY .shared/pkg pkg

WORKDIR /build/db

COPY .db/go.mod .db/go.sum ./
RUN go mod download

COPY .db .

WORKDIR /build/orchestrator
COPY .clickhouse .clickhouse
COPY .shared .shared
COPY go.mod go.sum ./
RUN go mod download

COPY . ./

ARG COMMIT_SHA
RUN --mount=type=cache,target=/root/.cache/go-build make build-local COMMIT_SHA=${COMMIT_SHA}

FROM scratch

COPY --from=builder /build/orchestrator/bin/clean-nfs-cache .
COPY --from=builder /build/orchestrator/bin/orchestrator .
