# Bitcoin Core container

A Bitcoin Core image built from the official release binaries. It is built and published to GitHub Container Registry (GHCR) by GitHub Actions.

Before the release tarball is used, the build checks that:

1. `SHA256SUMS` has at least 3 valid GPG signatures from the builder keys in
   [bitcoin-core/guix.sigs](https://github.com/bitcoin-core/guix.sigs) (set the number with the `MIN_SIGS` build arg).
2. The tarball's SHA256 matches its entry in `SHA256SUMS`.

Platforms: `linux/amd64` and `linux/arm64`. Base image: `debian:trixie-slim`. `bitcoind` runs as the non-root `bitcoin` user (uid 1000).

## Usage

```sh
docker run -d --name bitcoind \
  -v bitcoin-data:/home/bitcoin/.bitcoin \
  -p 8333:8333 \
  ghcr.io/<owner>/<repo>:latest \
  -printtoconsole

docker exec -u bitcoin bitcoind bitcoin-cli getblockchaininfo
```

If the arguments start with `-`, the image runs `bitcoind` with them. You can also put a `bitcoin.conf` in the data volume.

## Tags

| Tag              | Meaning                              |
|------------------|--------------------------------------|
| `32.1`           | Exact Bitcoin Core version           |
| `32`             | Latest build of that major version   |
| `latest`         | Most recent default build            |
| `32.1-<sha>`     | Version plus the commit of this repo |

## CI (`.github/workflows/docker.yml`)

- **Pull requests:** build and smoke test only. Nothing is pushed.
- **Push to `main`** (when the Dockerfile, the entrypoint or the workflow changes): build, smoke test, then push the multi-arch image to `ghcr.io/<owner>/<repo>` with SBOM and provenance attestations.
- **Manual run** (Actions tab → *Run workflow*): build any release, e.g. `31.2`, and choose whether to move `:latest`.

The smoke test starts `bitcoind` in regtest mode and waits for `bitcoin-cli getblockchaininfo` to answer.

To upgrade, change `ARG BITCOIN_VERSION` in the `Dockerfile` and push.

The workflow needs no secrets because it logs in with the built-in `GITHUB_TOKEN`. GHCR packages are private at first. To make the image public, go to the package settings and change its visibility.

## Local build

```sh
docker build -t bitcoin-core .
docker build --build-arg BITCOIN_VERSION=31.2 -t bitcoin-core:31.2 .
```
