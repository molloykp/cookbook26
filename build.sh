#!/usr/bin/env bash
set -euo pipefail

# Build the cookbook data, app JSON, and PDF.
#
# Defaults:
#   ./build.sh                 builds both English and French PDFs
#
# Language options:
#   ./build.sh --lang en       builds English PDF only
#   ./build.sh --lang fr       builds French PDF only
#   ./build.sh --lang both     builds both PDFs
#   ./build.sh --en            same as --lang en
#   ./build.sh --fr            same as --lang fr
#   ./build.sh --both          same as --lang both
#
# Other options:
#   ./build.sh --clean
#   ./build.sh --deep-clean
#   ./build.sh --preview
#   ./build.sh --no-app
#   ./build.sh --no-pdf

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LATEX_DIR="$ROOT_DIR/latex"
MAIN_TEX="main.tex"
PYTHON_BIN="${PYTHON_BIN:-python3}"

LANG_MODE="both"
DO_CLEAN=0
DO_DEEP_CLEAN=0
DO_PREVIEW=0
DO_APP=1
DO_PDF=1

usage() {
  sed -n '1,34p' "$0"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --lang)
      if [[ $# -lt 2 ]]; then
        echo "Missing value for --lang. Use en, fr, or both." >&2
        exit 2
      fi
      LANG_MODE="$2"
      shift
      ;;
    --en|--english)
      LANG_MODE="en"
      ;;
    --fr|--french)
      LANG_MODE="fr"
      ;;
    --both)
      LANG_MODE="both"
      ;;
    --clean)
      DO_CLEAN=1
      ;;
    --deep-clean)
      DO_CLEAN=1
      DO_DEEP_CLEAN=1
      ;;
    --preview|--screen-pdf)
      DO_PREVIEW=1
      ;;
    --no-app)
      DO_APP=0
      ;;
    --no-pdf)
      DO_PDF=0
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

case "$LANG_MODE" in
  en) LANGS=("en") ;;
  fr) LANGS=("fr") ;;
  both) LANGS=("en" "fr") ;;
  *)
    echo "Invalid language mode: $LANG_MODE. Use en, fr, or both." >&2
    exit 2
    ;;
esac

cd "$ROOT_DIR"

if [[ "$DO_APP" -eq 1 ]]; then
  echo "Generating app recipe JSON..."
  "$PYTHON_BIN" scripts/generate_app_data.py --pretty
fi

build_language() {
  local lang="$1"

  echo "Generating LaTeX recipe files for language: $lang"
  "$PYTHON_BIN" scripts/generate_latex.py --lang "$lang"

  if [[ "$DO_PDF" -eq 0 ]]; then
    return 0
  fi

  echo "Building PDF for language: $lang"
  pushd "$LATEX_DIR" > /dev/null

  if [[ "$DO_CLEAN" -eq 1 ]]; then
    latexmk -C "$MAIN_TEX" || true
  fi

  if [[ "$DO_DEEP_CLEAN" -eq 1 ]]; then
    rm -f \
      main.aux main.bbl main.bcf main.blg main.fdb_latexmk main.fls \
      main.idx main.ilg main.ind main.lof main.log main.lot main.out \
      main.run.xml main.synctex.gz main.toc main.xdv
    rm -rf _minted-main
  fi

  latexmk -lualatex -interaction=nonstopmode -halt-on-error -use-make "$MAIN_TEX"

  cp main.pdf "main-${lang}.pdf"
  echo "Wrote $LATEX_DIR/main-${lang}.pdf"

  if [[ "$DO_PREVIEW" -eq 1 ]]; then
    if command -v gs >/dev/null 2>&1; then
      gs -sDEVICE=pdfwrite \
        -dCompatibilityLevel=1.7 \
        -dPDFSETTINGS=/ebook \
        -dNOPAUSE -dQUIET -dBATCH \
        -sOutputFile="$LATEX_DIR/main-${lang}-preview.pdf" \
        "$LATEX_DIR/main-${lang}.pdf"
      echo "Wrote $LATEX_DIR/main-${lang}-preview.pdf"
    else
      echo "Ghostscript not found; skipping preview PDF." >&2
    fi
  fi

  popd > /dev/null
}

for lang in "${LANGS[@]}"; do
  build_language "$lang"
done
