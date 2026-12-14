#!/usr/bin/env bash

set -euo pipefail

GH_REPO="https://github.com/openshift/rosa"
TOOL_NAME="rosa"

fail() {
	echo -e "asdf-$TOOL_NAME: $*" >&2
	exit 1
}

curl_opts=(-fsSL)

if [ -n "${GITHUB_API_TOKEN:-}" ]; then
	curl_opts=("${curl_opts[@]}" -H "Authorization: token $GITHUB_API_TOKEN")
fi

# Sort semver-ish tags: numeric triples first, pre-releases (e.g.
# 1.2.68-prerelease.1) before their corresponding stable release.
sort_versions() {
	awk '
		{
			tag = $0
			sub(/^v/, "", tag)
			split(tag, semver, /[.-]/)
			key = sprintf("%08d.%08d.%08d", semver[1], semver[2], semver[3])
			stable = (tag ~ /-/) ? 0 : 1
			printf "%s %d %s\n", key, stable, tag
		}' |
		LC_ALL=C sort -k 1,1 -k 2,2 | awk '{print $3}'
}

list_github_tags() {
	git ls-remote --tags --refs "$GH_REPO" |
		grep -o 'refs/tags/.*' | cut -d/ -f3- |
		sed 's/^v//'
}

list_all_versions() {
	list_github_tags | sort_versions
}

get_os() {
	local kernel
	kernel="$(uname -s)"
	case "$kernel" in
	Linux) echo "linux" ;;
	Darwin) echo "darwin" ;;
	*)
		fail "Unsupported operating system: $kernel (rosa ships binaries for linux and darwin)"
		;;
	esac
}

get_arch() {
	local machine
	machine="$(uname -m)"
	case "$machine" in
	x86_64 | amd64) echo "amd64" ;;
	aarch64 | arm64) echo "arm64" ;;
	i386 | i686) echo "i386" ;;
	*)
		fail "Unsupported architecture: $machine"
		;;
	esac
}

# The release asset names changed several times over the years:
#   >= 1.2.67: rosa-linux.tar.gz, rosa-linux-arm64.tar.gz,
#              rosa-macosx.tar.gz, rosa-macos-arm64.tar.gz
#   1.2.65-1.2.66: rosa_linux_amd64.zip, rosa_darwin_arm64.zip, ...
#   1.2.3x-1.2.64: rosa_Linux_x86_64.tar.gz, rosa_Darwin_arm64.tar.gz, ...
# Try each scheme in order (newest first) until one downloads, and print the
# path of the downloaded file (its extension depends on the matching scheme).
download_release() {
	local version dir
	version="${1#v}"
	dir="$2"

	local os arch
	os="$(get_os)"
	arch="$(get_arch)"

	local candidates=()
	case "$os" in
	linux)
		case "$arch" in
		amd64) candidates=("rosa-linux.tar.gz" "rosa_Linux_x86_64.tar.gz" "rosa_linux_amd64.zip") ;;
		arm64) candidates=("rosa-linux-arm64.tar.gz" "rosa_Linux_arm64.tar.gz" "rosa_linux_arm64.zip") ;;
		i386) candidates=("rosa_Linux_i386.tar.gz") ;;
		esac
		;;
	darwin)
		case "$arch" in
		amd64) candidates=("rosa-macosx.tar.gz" "rosa_Darwin_x86_64.tar.gz" "rosa_darwin_amd64.zip") ;;
		arm64) candidates=("rosa-macos-arm64.tar.gz" "rosa_Darwin_arm64.tar.gz" "rosa_darwin_arm64.zip") ;;
		esac
		;;
	esac
	[ "${#candidates[@]}" -gt 0 ] ||
		fail "No rosa release asset is available for ${os}/${arch}."

	local asset url ext filename
	for asset in "${candidates[@]}"; do
		case "$asset" in
		*.tar.gz) ext="tar.gz" ;;
		*.zip) ext="zip" ;;
		*) ext="tar.gz" ;;
		esac
		filename="${dir}/${TOOL_NAME}_${version}.${ext}"
		url="${GH_REPO}/releases/download/v${version}/${asset}"

		echo "* Downloading $TOOL_NAME $version (${asset})..." >&2
		if curl "${curl_opts[@]}" -o "$filename" -C - "$url"; then
			echo "$filename"
			return 0
		fi
		rm -f "$filename"
	done

	fail "Could not download any release asset for $TOOL_NAME $version (${os}/${arch}). Tried: ${candidates[*]}"
}

install_version() {
	local install_type="$1"
	local version="$2"
	local install_path="${3%/bin}/bin"

	if [ "$install_type" != "version" ]; then
		fail "asdf-$TOOL_NAME supports release installs only"
	fi

	(
		mkdir -p "$install_path"

		local binary
		binary="${ASDF_DOWNLOAD_PATH}/${TOOL_NAME}"
		[ -f "$binary" ] || fail "Expected $binary to exist in the downloaded release."

		cp "$binary" "${install_path}/${TOOL_NAME}"
		chmod +x "${install_path}/${TOOL_NAME}"

		# Smoke test the binary to catch, e.g., platform or architecture mismatches.
		"${install_path}/${TOOL_NAME}" version >/dev/null 2>&1 ||
			fail "The downloaded $TOOL_NAME binary failed to run on this system."

		echo "$TOOL_NAME $version installation was successful!"
	) || (
		rm -rf "$install_path"
		fail "An error occurred while installing $TOOL_NAME $version."
	)
}
