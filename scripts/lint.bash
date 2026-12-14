#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "$0")/.." || exit

shellcheck --shell=bash --external-sources --source-path=SCRIPTDIR \
	bin/* \
	lib/utils.bash \
	scripts/*.bash

shfmt --language-dialect bash --diff \
	bin/* \
	lib/utils.bash \
	scripts/*.bash
