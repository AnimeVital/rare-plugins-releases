#!/usr/bin/env bash
set -euo pipefail

ROOT="$(pwd)"
UNPACK_ROOT="$ROOT/unpacked-mac"
OUT_DIR="$ROOT/dist-installers-macos"
WORK_DIR="$ROOT/pkg-work"
COMP_DIR="$WORK_DIR/components"
RES_DIR="$WORK_DIR/resources"

rm -rf "$UNPACK_ROOT" "$OUT_DIR" "$WORK_DIR"
mkdir -p "$UNPACK_ROOT" "$OUT_DIR" "$COMP_DIR" "$RES_DIR"

PLUGINS=(
  "raremeter|rare-meter|Rare-Meter|Rare Meter|All-in-one ITU-R BS.1770-4 / EBU R128 loudness, stereo field, FFT spectrum, streaming preview, and playhead-synced Reference A/B."
  "rarevinyl|rare-vinyl|Rare-Vinyl|Rare Vinyl|Lo-fi vinyl noise (crackle, hiss, rumble) and wow/flutter with deterministic seeded renders."
  "raretape|rare-tape|Rare-Tape|Rare Tape|Multi-character tape saturator (Studio 15, Studio 30, Cassette, Worn) with oversampling."
  "rarecrunch|rare-crunch|Rare-Crunch|Rare Crunch|Sampler-style bit and sample-rate crusher with Clean, Old Sampler, and Console converter modes."
  "rarestop|rare-stop|Rare-Stop|Rare Stop|Tempo-synced tape stop, spin-up, rewind, backspin, and vinyl scratch performance effect."
  "rareduck|rare-duck|Rare-Duck|Rare Duck|Tempo-synced sidechain / ducker with drawable pump curve, external sidechain, and internal low-end detect."
  "raredrive|rare-drive|Rare-Drive|Rare Drive|Fast, punchy FET-style character compressor with 4/8/12/20/All ratios and original Rare UI."
  "rareeq|rare-eq|Rare-EQ|Rare EQ|Up to 24-band parametric EQ with live pre/post spectrum, per-band M/S/L/R routing, and original Rare UI."
  "rarewobble|rare-wobble|Rare-Wobble|Rare Wobble|Pitch drift and tape wobble with stereo spread and randomness for keys, samples, and beats."
)

write_readme() {
  local file="$1"
  local title="$2"
  local desc="$3"
  cat > "$file" <<EOF
$title — Rare Music / 8 Bit Engineering
$desc

INSTALLED LOCATIONS (macOS)
- VST3:        /Library/Audio/Plug-Ins/VST3/
- CLAP:        /Library/Audio/Plug-Ins/CLAP/
- AU:          /Library/Audio/Plug-Ins/Components/
- Standalone:  /Applications/

RESCAN IN YOUR DAW
- FL Studio: Options > Manage Plugins > Find installed plugins
- Ableton:   Settings > Plug-Ins > Rescan

UNSIGNED BUILD NOTE
These are new, unsigned builds. On macOS, right-click the .pkg installer > Open,
or allow it in System Settings > Privacy & Security > Open Anyway.
EOF
}

for entry in "${PLUGINS[@]}"; do
  IFS='|' read -r pid slug prefix name desc <<< "$entry"
  zip_path="$ROOT/$slug/$prefix-macOS-Universal.zip"
  if [ ! -f "$zip_path" ]; then
    echo "ERROR: Missing $zip_path" >&2
    exit 1
  fi

  unpack="$UNPACK_ROOT/$slug"
  mkdir -p "$unpack"
  unzip -q -o "$zip_path" -d "$unpack"

  for item in "$unpack/$name.vst3" "$unpack/$name.clap" "$unpack/$name.component" "$unpack/$name.app"; do
    if [ ! -e "$item" ]; then
      echo "ERROR: Missing $item in $zip_path" >&2
      exit 1
    fi
  done

  payload="$WORK_DIR/payload-$pid"
  mkdir -p \
    "$payload/Library/Audio/Plug-Ins/VST3" \
    "$payload/Library/Audio/Plug-Ins/CLAP" \
    "$payload/Library/Audio/Plug-Ins/Components" \
    "$payload/Applications"

  cp -R "$unpack/$name.vst3"      "$payload/Library/Audio/Plug-Ins/VST3/"
  cp -R "$unpack/$name.clap"      "$payload/Library/Audio/Plug-Ins/CLAP/"
  cp -R "$unpack/$name.component" "$payload/Library/Audio/Plug-Ins/Components/"
  cp -R "$unpack/$name.app"       "$payload/Applications/"

  comp_pkg="$COMP_DIR/$prefix-component.pkg"
  pkgbuild \
    --root "$payload" \
    --identifier "com.raremusic.$pid" \
    --version "0.1.0" \
    --install-location "/" \
    --min-os-version "12.0" \
    --compression latest \
    "$comp_pkg"

  readme_file="$RES_DIR/$prefix-README.txt"
  write_readme "$readme_file" "$name" "$desc"

  dist_xml="$WORK_DIR/$prefix-dist.xml"
  cat > "$dist_xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
  <title>$name</title>
  <readme file="$prefix-README.txt" mime-type="text/plain"/>
  <options customize="never" require-scripts="false"/>
  <domains enable_localSystem="true"/>
  <choices-outline>
    <line choice="choice_$pid"/>
  </choices-outline>
  <choice id="choice_$pid" title="$name" description="$desc">
    <pkg-ref id="com.raremusic.$pid"/>
  </choice>
  <pkg-ref id="com.raremusic.$pid" version="0.1.0">$prefix-component.pkg</pkg-ref>
</installer-gui-script>
EOF

  productbuild \
    --distribution "$dist_xml" \
    --resources "$RES_DIR" \
    --package-path "$COMP_DIR" \
    "$OUT_DIR/$prefix-macOS.pkg"
done

echo "=== macOS Per-Plugin Installers Built (Bundle skipped per 100MB cap) ==="
for f in "$OUT_DIR"/*.pkg; do
  bytes=$(stat -f%z "$f")
  mb=$(awk "BEGIN {printf \"%.2f\", $bytes / 1048576}")
  sha=$(shasum -a 256 "$f" | awk '{print $1}')
  echo "$(basename "$f")  ${mb}MB  ($bytes bytes)  $sha"
done
