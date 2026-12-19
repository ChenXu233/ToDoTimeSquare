# syntax=docker/dockerfile:1

# ---------- build stage (runs in CI / locally, never on the production server) ----------
FROM rust:1-slim-bookworm AS builder
WORKDIR /build
COPY Cargo.toml Cargo.lock ./
# Compile dependencies first so source-only changes reuse the cached layer.
RUN mkdir -p src && printf 'fn main() {}\n' > src/main.rs \
    && cargo build --release --bin todotime-server \
    && rm -rf src
COPY src ./src
COPY web_dist ./web_dist
RUN touch src/main.rs && cargo build --release --bin todotime-server

# ---------- runtime stage ----------
FROM gcr.io/distroless/cc-debian12:nonroot
ENV PORT=8080 \
    HOST=0.0.0.0 \
    DATABASE_PATH=/data/todo_time_square.db \
    MALLOC_ARENA_MAX=2 \
    SQLITE_TMPDIR=/data
COPY --from=builder /build/target/release/todotime-server /usr/local/bin/todotime-server
EXPOSE 8080
USER nonroot:nonroot
ENTRYPOINT ["/usr/local/bin/todotime-server"]

