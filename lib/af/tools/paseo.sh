# shellcheck shell=bash
# Paseo in the sandbox: the foundry-paseo kit runs a daemon at boot with its home in the data
# directory. The host side, registering the sandbox, is the orchestration adapter's job.

tool_paseo_kit() { printf 'foundry-paseo'; }

# The CLI in shells and SSH sessions reaches the kit's daemon through the same home.
tool_paseo_export() { printf 'PASEO_HOME=paseo'; }
