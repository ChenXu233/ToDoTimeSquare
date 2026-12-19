# syntax=docker/dockerfile:1

# ---------- build stage (runs in CI / locally, never on the production server) ----------
# Alpine's Rust toolchain targets x86_64-unknown-linux-musl, so the release binary is fully static.
FROM rust:1-alpine AS builder
RUN apk add --no-cache build-base
WORKDIR /build
COPY Cargo.toml Cargo.lock ./
# Compile dependencies first so source-only changes reuse the cached layer.
RUN mkdir -p src && printf 'fn main() {}\n' > src/main.rs \
    && cargo build --release --bin todotime-server \
    && rm -rf src
COPY src ./src
COPY web_dist ./web_dist
RUN touch src/main.rs && cargo build --release --bin todotime-server

# ---------- runtime stage: scratch + one static binary (tiny image, fast CI transfer) ----------
FROM scratch
ENV PORT=8080 \
    HOST=0.0.0.0 \
    DATABASE_PATH=/data/todo_time_square.db \
    MALLOC_ARENA_MAX=2 \
    SQLITE_TMPDIR=/data
COPY --from=builder /build/target/release/todotime-server /todotime-server
EXPOSE 8080
USER 65532:65532
ENTRYPOINT ["/todotime-server"]
