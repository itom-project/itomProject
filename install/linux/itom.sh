#!/bin/sh
# Launcher of itom (installed to /usr/bin/itom by the postinst script of the package).
# itom's own libraries are in its installation folder, not in a system library folder.
ITOM_DIR="$(dirname "$(readlink -f "$0")")"
export LD_LIBRARY_PATH="${ITOM_DIR}:${ITOM_DIR}/lib:${ITOM_DIR}/python3/lib${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}"
exec "${ITOM_DIR}/qitom" "$@"
