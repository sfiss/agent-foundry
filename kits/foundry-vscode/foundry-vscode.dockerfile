# The hardened base image ships without /etc/ld.so.cache. VS Code Server's
# prerequisite check reads `ldconfig -p` and rejects the host without it.
# Keep this digest in sync with the base image in bin/af. The tests compare them.
FROM docker.io/sbx/shell@sha256:897303c25b0eef2a4464a99efccb1d65bb3083d7180041c045aadeaa5022f0b2 AS cache
USER root
RUN ldconfig && ldconfig -p | grep -q 'libstdc++.so.6'

FROM scratch
COPY --from=cache /etc/ld.so.cache /etc/ld.so.cache
