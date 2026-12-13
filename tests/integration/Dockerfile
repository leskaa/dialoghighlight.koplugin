FROM --platform=$BUILDPLATFORM ubuntu:24.04 AS extract
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl squashfs-tools
WORKDIR /opt
ARG TARGETARCH
# Pin the SquashFS byte offset with each digest; never execute the target AppImage during cross-builds.
RUN set -eu; \
    case "$TARGETARCH" in \
        amd64) arch=x86_64; offset=442680; sha=e60ed106cf4e824d50394a259b3aa6c46fb1daee189df73a1734e5732b5dc245 ;; \
        arm64) arch=aarch64; offset=471248; sha=fff2394e2d896f4df61501d89c1ae7f53903c34433b5e587551ed2279f90ab10 ;; \
        *) echo "Unsupported architecture: $TARGETARCH" >&2; exit 1 ;; \
    esac; \
    curl -fsSL --retry 3 --max-time 120 -o koreader.AppImage \
        "https://github.com/koreader/koreader/releases/download/v2026.07.1/koreader-v2026.07.1-${arch}.AppImage"; \
    echo "$sha  koreader.AppImage" | sha256sum -c -; \
    unsquashfs -offset "$offset" koreader.AppImage

FROM ubuntu:24.04
RUN apt-get update && apt-get install -y --no-install-recommends python3 libsdl2-2.0-0 libgl1 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=extract /opt/squashfs-root /opt/koreader
ENV HOME=/tmp
WORKDIR /suite
COPY run.sh *.lua make_epub.py book.xhtml ./
ENTRYPOINT ["bash", "/suite/run.sh"]
