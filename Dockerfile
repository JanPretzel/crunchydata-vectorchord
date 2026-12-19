ARG CRUNCHYDATA_VERSION
ARG VECTORCHORD_VERSION
ARG PG_MAJOR

FROM registry.developers.crunchydata.com/crunchydata/crunchy-postgres:${CRUNCHYDATA_VERSION:-ubi9-16.8-2516} AS base

FROM ubuntu:latest AS builder

RUN apt-get update && apt-get install -y curl binutils unzip

ARG VECTORCHORD_VERSION
ARG PG_MAJOR

RUN curl --fail -o vchord.zip -sSL https://github.com/pgsty/vchord/releases/download/${VECTORCHORD_VERSION}/postgresql-${PG_MAJOR}-vchord_${VECTORCHORD_VERSION}_x86_64-linux-gnu.zip \
  && unzip -d vchord_raw vchord.zip \
  && mkdir -p /vchord \
  && if [ -d "vchord_raw/pkglibdir" ]; then \
  cp vchord_raw/pkglibdir/vchord.so /vchord/ && \
  cp vchord_raw/sharedir/extension/vchord*.sql /vchord/ && \
  cp vchord_raw/sharedir/extension/vchord.control /vchord/ ; \
  else \
  cp vchord_raw/vchord.so /vchord/ && \
  cp vchord_raw/vchord*.sql /vchord/ && \
  cp vchord_raw/vchord.control /vchord/ ; \
  fi

# Prebuilt vchord is compiled against the newest PG minor at release time; fail if the base postgres lacks a symbol it needs.
# Versioned symbols (foo@GLIBC_x) come from system libs, so only unversioned ones are checked against postgres.
COPY --from=base /usr/pgsql-${PG_MAJOR}/bin/postgres /tmp/postgres
RUN nm -D --defined-only /tmp/postgres | awk '{print $3}' | sort -u > /tmp/provided \
  && nm -D --undefined-only /vchord/vchord.so | awk '$1 == "U" && $2 !~ /@/ {print $2}' | sort -u > /tmp/needed \
  && missing=$(comm -23 /tmp/needed /tmp/provided) \
  && if [ -n "$missing" ]; then echo "vchord.so needs symbols the base postgres does not export:" $missing; exit 1; fi

FROM base

ARG PG_MAJOR

COPY --chown=root:root --chmod=755 --from=builder /vchord/vchord.so /usr/pgsql-${PG_MAJOR}/lib/
COPY --chown=root:root --chmod=755 --from=builder /vchord/vchord*.sql /usr/pgsql-${PG_MAJOR}/share/extension/
COPY --chown=root:root --chmod=755 --from=builder /vchord/vchord.control /usr/pgsql-${PG_MAJOR}/share/extension/
