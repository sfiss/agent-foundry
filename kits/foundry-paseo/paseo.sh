#!/bin/sh
# Runs the Paseo CLI pinned by the foundry-paseo kit with its own Node.
exec /opt/paseo/node/bin/node /opt/paseo/app/node_modules/@getpaseo/cli/bin/paseo "$@"
