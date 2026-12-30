#!/bin/bash
#
# Builds MacDown/Resources/Portable/pmd.wasm from the source it comes from.
#
# The preview of a Portable Markdown document is drawn by the reference
# implementation of the format — pmd-rs, MIT, by Gianluca Esposito — built
# as a WebAssembly module. The built module is in the repository so that
# building MacDown needs nothing but Xcode; this script is how it is made
# again, from the revision pinned below.
#
#   Tools/build_pmd_wasm.sh              # the pinned revision
#   Tools/build_pmd_wasm.sh --latest     # whatever main says today
#
# It needs Rust (rustup) and the wasm32-unknown-unknown target, which it
# adds if it is missing. Nothing is installed into the system.

set -euo pipefail

cd "$(dirname "$0")/.."
root="$PWD"

# The revision this module was built from. Change it here, with a commit
# that `just check` passes on, and run this script again.
revision="19c7a36d85b435e87b32398a389c2f27dcedbf6c"
repository="https://github.com/portable-markdown/pmd-rs.git"
target="$root/MacDown/Resources/Portable/pmd.wasm"
licence="$root/MacDown/Resources/Portable/LICENSE-pmd-rs.txt"

if [[ "${1:-}" == "--latest" ]]; then
    revision=""
fi

if ! command -v cargo >/dev/null 2>&1; then
    echo "serve Rust: https://rustup.rs" >&2
    exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

echo "→ prendo pmd-rs${revision:+ a ${revision:0:12}}"
git clone --quiet "$repository" "$work/pmd-rs"
cd "$work/pmd-rs"
if [[ -n "$revision" ]]; then
    git checkout --quiet "$revision"
fi
built_from="$(git rev-parse HEAD)"

echo "→ compilo il modulo WebAssembly"
rustup target add wasm32-unknown-unknown >/dev/null 2>&1 || true
cargo build -p pmd-web --target wasm32-unknown-unknown --release --locked

module="target/wasm32-unknown-unknown/release/pmd_web.wasm"
if [[ ! -f "$module" ]]; then
    echo "non è stato prodotto $module" >&2
    exit 1
fi

cp "$module" "$target"
cp LICENSE "$licence"
chmod 644 "$target" "$licence"

cd "$root"
printf '%s\n' \
    "pmd.wasm: pmd-rs $built_from" \
    "$(ls -l "$target" | awk '{print $5}') byte"
