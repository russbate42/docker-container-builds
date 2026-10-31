FROM ubuntu:24.04

RUN apt-get update && apt-get install -y --no-install-recommends \
        perl wget ca-certificates make xz-utils fontconfig \
    && rm -rf /var/lib/apt/lists/*

ARG TL_REPO=https://ftp.math.utah.edu/pub/tex/historic/systems/texlive/2025/tlnet-final
RUN wget -q $TL_REPO/install-tl-unx.tar.gz \
    && tar xzf install-tl-unx.tar.gz \
    && cd install-tl-2* \
    && perl install-tl --no-interaction --scheme=full \
         --no-doc-install --no-src-install --repository $TL_REPO \
    && cd / && rm -rf install-tl*

ENV PATH=/usr/local/texlive/2025/bin/x86_64-linux:$PATH
WORKDIR /work
