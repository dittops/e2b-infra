# Builder stage
FROM golang:1.24-alpine AS builder

RUN apk add --no-cache git make

# Copy shared dependencies
WORKDIR /build/shared
COPY .shared/go.mod .shared/go.sum ./
RUN go mod download
COPY .shared/pkg pkg

# Build envd
WORKDIR /build/envd
COPY go.mod go.sum ./
RUN go mod download

COPY main.go ./
COPY internal ./internal
COPY spec ./spec

RUN CGO_ENABLED=0 GOOS=linux go build -a -installsuffix cgo -o envd main.go

# Final stage
FROM alpine:3.18

RUN apk --no-cache add ca-certificates

WORKDIR /app

COPY --from=builder /build/envd/envd /app/envd

# Create directories for envd
RUN mkdir -p /var/lib/envd /etc/envd

EXPOSE 4000

ENTRYPOINT ["/app/envd"]