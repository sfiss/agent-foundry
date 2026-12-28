# Runs the af tests under bash 3.2, the version macOS ships as /bin/bash.
FROM bash:3.2@sha256:cf0cad9724a4ef6abc3a94e83bb3b7622770ed3063f4a4827339c0ab62d2b643
RUN apk add --no-cache git jq python3
ADD --checksum=sha256:bb537b70b15b732f6d8827dd6578e3d8ce166636ce1f18ea9a074184fcce9177 \
    https://github.com/bats-core/bats-core/archive/refs/tags/v1.14.0.tar.gz /tmp/bats.tar.gz
RUN set -eu; \
    tar -xzf /tmp/bats.tar.gz -C /tmp; \
    /tmp/bats-core-1.14.0/install.sh /usr/local; \
    rm -rf /tmp/bats.tar.gz /tmp/bats-core-1.14.0; \
    ln -sf /usr/local/bin/bash /bin/bash; \
    test "$(/bin/bash -c 'echo "${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}"')" = 3.2
