# syntax=docker/dockerfile:1

# Bitcoin Core container image built from the official release binaries.
#
# The release tarball is verified two ways before it is used:
#   1. its SHA256 must match the entry in SHA256SUMS, and
#   2. SHA256SUMS must carry at least MIN_SIGS valid GPG signatures from the
#      builder keys published in https://github.com/bitcoin-core/guix.sigs.

ARG BITCOIN_VERSION=32.1
ARG DEBIAN_VERSION=trixie-slim

# ---------------------------------------------------------------------------
# Stage 1: download + verify. Runs on the build host's native platform (no
# QEMU) and picks the tarball that matches the target architecture.
# ---------------------------------------------------------------------------
FROM --platform=$BUILDPLATFORM debian:${DEBIAN_VERSION} AS verify

ARG BITCOIN_VERSION
ARG TARGETARCH
ARG MIN_SIGS=3
ARG GUIX_SIGS_REF=main

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl git gnupg \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /tmp/bitcoin

RUN set -eux; \
    case "${TARGETARCH}" in \
      amd64)   ARCH=x86_64-linux-gnu ;; \
      arm64)   ARCH=aarch64-linux-gnu ;; \
      arm)     ARCH=arm-linux-gnueabihf ;; \
      riscv64) ARCH=riscv64-linux-gnu ;; \
      *) echo "unsupported TARGETARCH: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    TARBALL="bitcoin-${BITCOIN_VERSION}-${ARCH}.tar.gz"; \
    BASE_URL="https://bitcoincore.org/bin/bitcoin-core-${BITCOIN_VERSION}"; \
    curl -fsSLO "${BASE_URL}/${TARBALL}"; \
    curl -fsSLO "${BASE_URL}/SHA256SUMS"; \
    curl -fsSLO "${BASE_URL}/SHA256SUMS.asc"; \
    \
    # Import the builder keys from guix.sigs.
    export GNUPGHOME="$(mktemp -d)"; \
    git clone --depth 1 --branch "${GUIX_SIGS_REF}" \
      https://github.com/bitcoin-core/guix.sigs.git /tmp/guix.sigs; \
    gpg --batch --quiet --import /tmp/guix.sigs/builder-keys/*.gpg 2>/dev/null || true; \
    \
    # Count distinct valid signatures over SHA256SUMS. gpg exits non-zero if
    # any signature is from an unknown key, so do not rely on its exit code.
    gpg --batch --status-fd 1 --verify SHA256SUMS.asc SHA256SUMS > gpg.status 2>/dev/null || true; \
    GOOD="$(awk '$2 == "VALIDSIG" { print $3 }' gpg.status | sort -u | wc -l)"; \
    echo "Valid builder signatures on SHA256SUMS: ${GOOD} (need ${MIN_SIGS})"; \
    [ "${GOOD}" -ge "${MIN_SIGS}" ]; \
    \
    # Verify the tarball against the now-trusted SHA256SUMS.
    grep " ${TARBALL}\$" SHA256SUMS | sha256sum -c -; \
    \
    mkdir -p /opt/bitcoin; \
    tar -xzf "${TARBALL}" -C /opt/bitcoin --strip-components=1; \
    rm -rf /opt/bitcoin/share/man /opt/bitcoin/bin/bitcoin-qt /opt/bitcoin/bin/test_bitcoin* \
           /tmp/guix.sigs "${GNUPGHOME}"

# ---------------------------------------------------------------------------
# Stage 2: minimal runtime image.
# ---------------------------------------------------------------------------
FROM debian:${DEBIAN_VERSION}

ARG BITCOIN_VERSION

LABEL org.opencontainers.image.title="bitcoin-core" \
      org.opencontainers.image.description="Bitcoin Core ${BITCOIN_VERSION} built from verified official release binaries" \
      org.opencontainers.image.version="${BITCOIN_VERSION}" \
      org.opencontainers.image.licenses="MIT"

ENV BITCOIN_DATA=/home/bitcoin/.bitcoin \
    PATH=/opt/bitcoin/bin:$PATH

RUN apt-get update \
 && apt-get install -y --no-install-recommends gosu \
 && rm -rf /var/lib/apt/lists/* \
 && groupadd --system --gid 1000 bitcoin \
 && useradd --system --uid 1000 --gid bitcoin --create-home --home-dir /home/bitcoin bitcoin \
 && mkdir -p "${BITCOIN_DATA}" \
 && chown -R bitcoin:bitcoin /home/bitcoin

COPY --from=verify /opt/bitcoin /opt/bitcoin
COPY --chmod=0755 docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh

VOLUME ["/home/bitcoin/.bitcoin"]

# mainnet P2P/RPC, testnet3, testnet4, signet, regtest
EXPOSE 8332 8333 18332 18333 48332 48333 38332 38333 18443 18444

ENTRYPOINT ["docker-entrypoint.sh"]
CMD ["bitcoind"]
