#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "$0")/.." || exit

shfmt --language-dialect bash --write \
	bin/* \
	lib/utils.bash \
	scripts/*.bash
