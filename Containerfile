ARG FEDORA_VERSION=45

# ============================================================================ 1. toolchain
# Kompilatory i H#/bit/hackerc - TYLKO do budowy, do obrazu koncowego nie trafiaja.
FROM quay.io/fedora/fedora:${FEDORA_VERSION} AS toolchain
RUN dnf -y install git curl ca-certificates findutils diffutils tar xz which make gcc gcc-c++ clang \
        rust cargo pkgconf-pkg-config openssl-devel lua squashfs-tools \
    && dnf clean all
ARG ZZC_URL=
ARG ZSI_URL=
COPY config.yml /src/config.yml
COPY scripts/ /src/scripts/
# Bootstrap: systemowa Lua (pakiet `lua`) uruchamia TYLKO ensure-lua55.lua, ktory buduje Lua 5.5 i std-legendaryos;
# wszystkie pozostale skrypty sa juz w Lua 5.5 + std-legendaryos.
RUN lua /src/scripts/ensure-lua55.lua --with-std /
RUN lua5.5 /src/scripts/install-toolchain.lua

# ============================================================================ 2. komponenty
# Lua 5.5, std-legendaryos, PxDE, Terminal i aplikacje LegendaryOS (klonowane z GitHuba) -> /out
FROM toolchain AS components
ARG EDITION=for-desktops
ARG BRANCH=classic
# 1 = komponent z kodem, ktory sie nie buduje, jest pomijany (z ostrzezeniem) zamiast przerywac budowe
ARG ALLOW_COMPONENT_FAILURE=0
# zmiana tej wartosci (np. data/sha) uniewaznia cache warstwy i wymusza ponowne pobranie komponentow z GitHuba
ARG COMPONENTS_REV=0
COPY branding/ /src/branding/
# zaleznosci budowy tylko dla komponentow tej edycji/galezi (np. Node.js + WebKitGTK dla Blue Environment)
RUN lua5.5 /src/scripts/ensure-lua55.lua /out \
    && lua5.5 /src/scripts/install-build-deps.lua "${EDITION}" "${BRANCH}"
RUN echo "components rev: ${COMPONENTS_REV}" \
    && lua5.5 /src/scripts/build-components.lua "${EDITION}" "${BRANCH}" /out \
    && lua5.5 /src/scripts/build-hackeros-tools.lua /out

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
COPY config.yml /tmp/legendaryos/config.yml
# interpreter Lua 5.5 + std-legendaryos z etapu 2 - potrzebne juz teraz, bo install-packages i finalize sa w Lua
COPY --from=components /out/usr/bin/lua5.5 /usr/bin/lua5.5
COPY --from=components /out/usr/share/lua/ /usr/share/lua/
COPY --from=components /out/usr/lib/lua/ /usr/lib/lua/
RUN lua5.5 /tmp/legendaryos/scripts/install-packages.lua "${EDITION}" "${BRANCH}"

# komponenty zbudowane w etapie 2 + pliki systemowe z repozytorium
COPY --from=components /out/ /
COPY rootfs/common/ /
COPY rootfs/bootc/ /

# zsh + Oh My Zsh (konfiguracja jak w HackerOS) - zamiast basha
RUN lua5.5 /tmp/legendaryos/scripts/install-zsh.lua

RUN BUILD_ID="${BUILD_ID}" lua5.5 /tmp/legendaryos/scripts/finalize.lua "${EDITION}" "${BRANCH}" \
    && rm -rf /tmp/legendaryos

RUN bootc container lint
