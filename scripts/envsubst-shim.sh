#!/usr/bin/env bash
# envsubst-shim.sh
# Purpose: Provide an envsubst function when the gettext package is missing.
# The OpenShift web terminal may not ship envsubst. The lab commands use it.
#
# Usage (source it, do not run it):
#   source scripts/envsubst-shim.sh
#
# If a real envsubst exists, this file does nothing.
# The fallback replaces ${NAME} with the value of the exported variable NAME.
# Unset variables become empty, like the real envsubst.
# It does not support the $NAME form without braces. The lab files do not use it.

if ! command -v envsubst >/dev/null 2>&1; then
  envsubst() {
    local line name out
    local re='\$\{([A-Za-z_][A-Za-z0-9_]*)\}'
    while IFS= read -r line || [[ -n "${line}" ]]; do
      out=""
      while [[ "${line}" =~ ${re} ]]; do
        name="${BASH_REMATCH[1]}"
        out+="${line%%"${BASH_REMATCH[0]}"*}${!name-}"
        line="${line#*"${BASH_REMATCH[0]}"}"
      done
      printf '%s\n' "${out}${line}"
    done
  }
  export -f envsubst 2>/dev/null || true
fi
