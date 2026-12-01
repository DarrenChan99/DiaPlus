#!/bin/zsh
# Builds the agent and MLX's Metal kernels. Prints two lines: the binary path, then the metallib path.
# Usage: agent/build.sh
set -euo pipefail
cd "${0:A:h}"
# MLX is C++: a stale CommandLineTools/usr/include/c++/v1 can shadow the SDK libc++ headers.
export CPLUS_INCLUDE_PATH=$(xcrun --show-sdk-path)/usr/include/c++/v1
swift build -c release >&2
bin="$(swift build -c release --show-bin-path)/diaplus-agent"

# SwiftPM can't build .metal files and the CommandLineTools have no `metal` compiler, so borrow Xcode's.
out=build/mlx.metallib
src=.build/checkouts/mlx-swift/Source/Cmlx/mlx-generated/metal
stamp=$(git -C .build/checkouts/mlx-swift rev-parse HEAD)
if [[ ! -f $out || ! -f $out.rev || $(cat $out.rev) != $stamp ]]; then
  export DEVELOPER_DIR=${METAL_DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
  air=build/air && rm -rf $air && mkdir -p $air
  pids=()
  for f in $src/**/*.metal(N); do
    xcrun -sdk macosx metal -x metal -fno-fast-math -Wno-c++17-extensions -Wno-c++20-extensions -w \
      -c "$f" -I$src -o "$air/${${f#$src/}//\//_}.air" &
    pids+=($!)
  done
  (( ${#pids} )) || { echo "no .metal sources in $src" >&2; exit 1; }
  # A metallib missing kernels crashes MLX at model load, so any failed kernel fails the build.
  for p in $pids; do wait $p || { echo "metal compile failed" >&2; exit 1; }; done
  xcrun -sdk macosx metallib $air/*.air -o $out
  echo $stamp > $out.rev
fi
# MLX also finds mlx.metallib next to the binary (dev runs straight from .build).
cp $out "${bin:h}/mlx.metallib"
echo "$bin"
echo "$PWD/$out"
