# trixie, not stable: Debian 14 (forky) drops armel, the only Debian port
# that runs on ARMv6 (Raspberry Pi 1 and Zero). debian has no arm/v6 image:
# linux/arm/v6 builds use its arm/v5 (armel) one.
FROM docker.io/library/debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS build

ENV NTP_VERSION=ntp-4.2.8p18
ENV NTP_ARCHIVE=https://downloads.nwtime.org/ntp/4.2.8/${NTP_VERSION}.tar.gz
ENV NTP_SHA256=cf84c5f3fb1a295284942624d823fffa634144e096cfc4f9969ac98ef5f468e5

WORKDIR /tmp

RUN set -x \
  && apt update \
  && apt install -y --no-install-recommends \
    build-essential wget ca-certificates autoconf automake libtool

COPY fixes /tmp/fixes

# set by buildx: an arm/v5 or arm/v6 binary must not need ARMv7 (QEMU runs
# it anyway, a Raspberry Pi Zero would not)
ARG TARGETPLATFORM

# fixes/*.patch are applied in order. Some of them touch autoconf sources
# (*.m4), hence the autoreconf: the shipped ./configure would ignore them.
# Only libntp and tg2 are built: the rest of ntp (ntpd, sntp...) is not needed
# and does not build with recent compilers in --without-crypto mode.
RUN set -x \
  && wget "${NTP_ARCHIVE}" \
  && echo "${NTP_SHA256}  ${NTP_VERSION}.tar.gz" | sha256sum -c - \
  && tar xzf "${NTP_VERSION}.tar.gz" \
  && mv "${NTP_VERSION}" ntp \
  && cd ntp \
  && for p in /tmp/fixes/*.patch; do patch -N -p1 -i "$p" || exit 1; done \
  && autoreconf -fi \
  && ./configure --without-crypto \
  && make -C libntp -j"$(nproc)" \
  && make -C util tg2 \
  && chmod +x util/tg2 \
  && case "${TARGETPLATFORM}" in \
       linux/arm/v5|linux/arm/v6) \
         readelf -A util/tg2 | grep -E 'Tag_CPU_arch: v(4|5|6)' ;; \
     esac

FROM docker.io/library/debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979

WORKDIR /app

COPY --from=build /tmp/ntp/util/tg2 /app/tg2


ENTRYPOINT ["/app/tg2"]
