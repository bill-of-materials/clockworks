FROM debian:stable-slim@sha256:a64d9dbf633e2a2503afac76be521dc25d9b5765150b30d31a3914d4ae969cab AS build

ENV NTP_VERSION=ntp-4.2.8p18
ENV NTP_ARCHIVE=https://downloads.nwtime.org/ntp/4.2.8/${NTP_VERSION}.tar.gz
ENV NTP_SHA256=cf84c5f3fb1a295284942624d823fffa634144e096cfc4f9969ac98ef5f468e5

WORKDIR /tmp

RUN set -x \
  && apt update \
  && apt install -y --no-install-recommends \
    build-essential wget ca-certificates autoconf automake libtool

COPY fixes /tmp/fixes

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
  && chmod +x util/tg2

FROM debian:stable-slim@sha256:a64d9dbf633e2a2503afac76be521dc25d9b5765150b30d31a3914d4ae969cab

WORKDIR /app

COPY --from=build /tmp/ntp/util/tg2 /app/tg2


ENTRYPOINT ["/app/tg2"]
