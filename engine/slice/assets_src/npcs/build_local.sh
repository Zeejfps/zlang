export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
export PYTHONDONTWRITEBYTECODE=1
export TMPDIR="$PWD/engine/slice/assets_src/npcs/out/tmp"
export TEMP="$TMPDIR"
export TMP="$TMPDIR"
"/c/Program Files/Blender Foundation/Blender 5.2/blender.exe" --background --factory-startup --python engine/slice/assets_src/npcs/npcs.py -- --out engine/slice/assets_src/npcs/out > engine/slice/assets_src/npcs/out/build.log 2>&1