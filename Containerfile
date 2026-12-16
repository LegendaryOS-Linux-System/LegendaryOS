ARG FEDORA_VERSION=45

# ============================================================================ 1. toolchain
# Kompilatory i H#/bit/hackerc - TYLKO do budowy, do obrazu koncowego nie trafiaja.
FROM quay.io/fedora/fedora:${FEDORA_VERSION} AS toolchain
RUN dnf -y install git curl ca-certificates findutils tar xz which make gcc gcc-c++ clang \
        rust cargo pkgconf-pkg-config openssl-devel \
    && dnf clean all
ARG ZZC_URL=
ARG ZSI_URL=
COPY scripts/ /src/scripts/
RUN /src/scripts/install-toolchain.sh

# ============================================================================ 2. komponenty
# Lua 5.5, std-legendaryos, PxDE, Terminal i aplikacje LegendaryOS (klonowane z GitHuba) -> /out
FROM toolchain AS components
ARG EDITION=for-desktops
ARG BRANCH=classic
# 1 = komponent z kodem, ktory sie nie buduje, jest pomijany (z ostrzezeniem) zamiast przerywac budowe
ARG ALLOW_COMPONENT_FAILURE=0
# zmiana tej wartosci (np. data/sha) uniewaznia cache warstwy i wymusza ponowne pobranie komponentow z GitHuba
ARG COMPONENTS_REV=0
COPY components.conf /src/components.conf
COPY branding/ /src/branding/
RUN echo "components rev: ${COMPONENTS_REV}" \
    && /src/scripts/ensure-lua55.sh /out \
    && /src/scripts/build-components.sh "${EDITION}" "${BRANCH}" /out

# ============================================================================ 3. obraz koncowy
FROM quay.io/fedora/fedora-bootc:${FEDORA_VERSION}
ARG EDITION=for-desktops
ARG BRANCH=classic
ARG BUILD_ID=local

LABEL containers.bootc="1" \
      ostree.bootable="1" \
      org.opencontainers.image.title="LegendaryOS ${EDITION} (${BRANCH})" \
      org.opencontainers.image.description="LegendaryOS - atomic Fedora (bootc) with PxDE, Lua std-legendaryos and LegendaryOS apps" \
      org.opencontainers.image.licenses="MPL-2.0" \
      io.legendaryos.edition="${EDITION}" \
      io.legendaryos.branch="${BRANCH}"

# pakiety (RPM)
COPY packages/ /tmp/legendaryos/packages/
COPY scripts/ /tmp/legendaryos/scripts/
RUN /tmp/legendaryos/scripts/install-packages.sh "${EDITION}" "${BRANCH}"

# komponenty zbudowane w etapie 2 + pliki systemowe z repozytorium
COPY --from=components /out/ /
COPY rootfs/common/ /
COPY rootfs/bootc/ /

RUN BUILD_ID="${BUILD_ID}" /tmp/legendaryos/scripts/finalize.sh "${EDITION}" "${BRANCH}" \
    && rm -rf /tmp/legendaryos

RUN bootc container lint
