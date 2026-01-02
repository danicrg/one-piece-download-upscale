#!/usr/bin/env zsh
set -euo pipefail
setopt numeric_glob_sort null_glob

usage() {
  cat <<'EOF'
Usage:
  upscale_pdf.zsh [-s SCALE] [-n DENOISE] [-r DPI] [-t TILE] [-m MODEL_DIR] [-b WAIFU_BIN] input.pdf [output.pdf]

Defaults:
  SCALE=2
  DENOISE=1
  DPI=300        (only used if we render pages instead of extracting images)
  TILE=256
  MODEL_DIR=auto (tries to find models-* next to waifu2x binary)
  WAIFU_BIN=auto (tries: ./waifu2x-ncnn-vulkan then PATH)

Examples:
  ./upscale_pdf.zsh chapter_831.pdf
  ./upscale_pdf.zsh -b ./waifu2x-ncnn-vulkan-20250915-macos/waifu2x-ncnn-vulkan chapter_831.pdf
  ./upscale_pdf.zsh -b ./waifu2x-ncnn-vulkan-20250915-macos/waifu2x-ncnn-vulkan \
    -m ./waifu2x-ncnn-vulkan-20250915-macos/models-cunet chapter_831.pdf out.pdf

Notes:
  - All intermediate images are created in a temp dir and removed on exit.
  - We try to extract embedded images first; if count != page count, we render pages at DPI.
EOF
}

SCALE=2
DENOISE=1
DPI=300
TILE=256
MODEL_DIR=""
WAIFU_BIN=""

while getopts ":s:n:r:t:m:b:h" opt; do
  case "$opt" in
    s) SCALE="$OPTARG" ;;
    n) DENOISE="$OPTARG" ;;
    r) DPI="$OPTARG" ;;
    t) TILE="$OPTARG" ;;
    m) MODEL_DIR="$OPTARG" ;;     # IMPORTANT: this is a directory path, not "cunet"
    b) WAIFU_BIN="$OPTARG" ;;
    h) usage; exit 0 ;;
    \?) echo "Unknown option: -$OPTARG" >&2; usage; exit 2 ;;
    :) echo "Missing value for -$OPTARG" >&2; usage; exit 2 ;;
  esac
done
shift $((OPTIND - 1))

if (( $# < 1 || $# > 2 )); then
  usage >&2
  exit 2
fi

INPUT_PDF="$1"
[[ -f "$INPUT_PDF" ]] || { echo "Input PDF not found: $INPUT_PDF" >&2; exit 1; }

if (( $# == 2 )); then
  OUTPUT_PDF="$2"
else
  in_dir="${INPUT_PDF:h}"
  in_base="${INPUT_PDF:t:r}"
  OUTPUT_PDF="${in_dir}/${in_base}_SR.pdf"
fi

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || { echo "Missing dependency: $1" >&2; exit 1; }
}
need_cmd pdfinfo
need_cmd pdfimages
need_cmd pdftoppm
need_cmd img2pdf

resolve_waifu_bin() {
  if [[ -n "$WAIFU_BIN" ]]; then
    echo "$WAIFU_BIN"
    return
  fi
  if [[ -x "./waifu2x-ncnn-vulkan" ]]; then
    echo "./waifu2x-ncnn-vulkan"
    return
  fi
  if command -v waifu2x-ncnn-vulkan >/dev/null 2>&1; then
    echo "$(command -v waifu2x-ncnn-vulkan)"
    return
  fi
  echo ""
}

WAIFU="$(resolve_waifu_bin)"
[[ -n "$WAIFU" && -x "$WAIFU" ]] || {
  echo "Could not find waifu2x-ncnn-vulkan binary." >&2
  echo "Pass it with: -b /path/to/waifu2x-ncnn-vulkan" >&2
  exit 1
}

# Auto-detect model dir if not provided
WAIFU_DIR="${WAIFU:h}"
if [[ -z "${MODEL_DIR:-}" ]]; then
  if [[ -d "$WAIFU_DIR/models-cunet" ]]; then
    MODEL_DIR="$WAIFU_DIR/models-cunet"
  elif [[ -d "$WAIFU_DIR/models-upconv_7_anime_style_art_rgb" ]]; then
    MODEL_DIR="$WAIFU_DIR/models-upconv_7_anime_style_art_rgb"
  elif [[ -d "$WAIFU_DIR/models-upconv_7_photo" ]]; then
    MODEL_DIR="$WAIFU_DIR/models-upconv_7_photo"
  else
    echo "No models-* folders found next to: $WAIFU" >&2
    echo "Pass one explicitly with: -m /path/to/models-cunet" >&2
    exit 1
  fi
fi
[[ -d "$MODEL_DIR" ]] || { echo "MODEL_DIR not found: $MODEL_DIR" >&2; exit 1; }

WORK="$(mktemp -d)"
PAGES_DIR="$WORK/pages"
UP_DIR="$WORK/up"
mkdir -p "$PAGES_DIR" "$UP_DIR"

cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT INT TERM

PAGES="$(pdfinfo "$INPUT_PDF" | awk -F: '/^Pages:/ {gsub(/ /,"",$2); print $2}')"
[[ -n "$PAGES" ]] || { echo "Failed to read page count via pdfinfo." >&2; exit 1; }

echo "Input:   $INPUT_PDF"
echo "Pages:   $PAGES"
echo "Output:  $OUTPUT_PDF"
echo "Waifu:   $WAIFU"
echo "Model:   $MODEL_DIR"
echo "Params:  scale=${SCALE} denoise=${DENOISE} tile=${TILE} dpi=${DPI}"
echo "Temp:    $WORK"
echo ""

extract_images() {
  pdfimages -png "$INPUT_PDF" "$PAGES_DIR/page" >/dev/null 2>&1 || return 1
  return 0
}

render_pages() {
  rm -f "$PAGES_DIR"/*.png 2>/dev/null || true
  pdftoppm -png -r "$DPI" "$INPUT_PDF" "$PAGES_DIR/page" >/dev/null 2>&1
}

echo "Step 1/3: Getting page images…"

if extract_images; then
  img_count=$(ls -1 "$PAGES_DIR"/*.png 2>/dev/null | wc -l | tr -d ' ')
  if [[ "$img_count" == "$PAGES" ]]; then
    echo "  Extracted embedded images: $img_count (matches pages)."
  else
    echo "  Extracted $img_count images but PDF has $PAGES pages."
    echo "  Falling back to rendering pages at ${DPI} DPI."
    render_pages
    img_count=$(ls -1 "$PAGES_DIR"/*.png 2>/dev/null | wc -l | tr -d ' ')
    [[ "$img_count" == "$PAGES" ]] || { echo "  Render produced $img_count images; expected $PAGES." >&2; exit 1; }
  fi
else
  echo "  Embedded extraction failed; rendering pages at ${DPI} DPI."
  render_pages
  img_count=$(ls -1 "$PAGES_DIR"/*.png 2>/dev/null | wc -l | tr -d ' ')
  [[ "$img_count" == "$PAGES" ]] || { echo "  Render produced $img_count images; expected $PAGES." >&2; exit 1; }
fi

echo "Step 2/3: Upscaling pages…"

i=0
for img in "$PAGES_DIR"/*.png; do
  (( ++i ))
  out="$UP_DIR/${img:t}"
  printf "  [%d/%d] %s\n" "$i" "$PAGES" "${img:t}"
  "$WAIFU" -i "$img" -o "$out" -s "$SCALE" -n "$DENOISE" -t "$TILE" -m "$MODEL_DIR"
done

echo "Step 3/3: Building output PDF…"
mkdir -p "${OUTPUT_PDF:h}"

JPEG_DIR="$WORK/jpg"
mkdir -p "$JPEG_DIR"
# High quality JPEG, keep detail; 92–95 is a good range
for p in "$UP_DIR"/*.png; do
  magick "$p" \
  -alpha remove -background white -flatten \
  -strip \
  -colorspace sRGB \
  -resize 2200x2200\> \
  -sampling-factor 4:2:0 \
  -interlace Plane \
  -quality 90 \
  "$JPEG_DIR/${p:t:r}.jpg"
done
img2pdf "$JPEG_DIR"/*.jpg -o "$OUTPUT_PDF"



echo ""
echo "Done: $OUTPUT_PDF"