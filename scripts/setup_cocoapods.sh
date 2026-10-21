#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
ruby_bin="${COCOAPODS_RUBY:-/usr/local/opt/ruby/bin/ruby}"
if [[ ! -x "$ruby_bin" ]]; then ruby_bin="$(command -v ruby)"; fi
"$ruby_bin" "$(dirname "$ruby_bin")/gem" install cocoapods --version 1.16.2 --no-document --install-dir .release-tools/gems --bindir .release-tools/gem-bin
mkdir -p .release-tools/bin
cat > .release-tools/bin/pod <<POD
#!/bin/bash
set -euo pipefail
root="\$(cd "\$(dirname "\$0")/../.." && pwd)"
export GEM_HOME="\$root/.release-tools/gems"
export COCOAPODS_NO_BUNDLER=1
export GEM_PATH="\$GEM_HOME"
exec "$ruby_bin" "\$GEM_HOME/gems/cocoapods-1.16.2/bin/pod" "\$@"
POD
chmod +x .release-tools/bin/pod
.release-tools/bin/pod --version
