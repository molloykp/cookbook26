#!/usr/bin/env bash
set -euo pipefail

# Cookbook build script
# Usage:
#   ./build.sh                 # normal build
#   ./build.sh --clean         # latexmk clean before build
#   ./build.sh --deep-clean    # latexmk clean + remove stale aux/dependency files
#   ./build.sh --preview       # also create a smaller screen/preview PDF if Ghostscript exists
#   ./build.sh --no-app        # skip app JSON generation
#   ./build.sh --no-pdf        # skip PDF build
#   ./build.sh --help

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LATEX_DIR="$ROOT_DIR/latex"
MAIN_TEX="main.tex"
PYTHON_BIN="${PYTHON_BIN:-python3}"

DO_CLEAN=0
DO_DEEP_CLEAN=0
DO_PREVIEW=0
DO_APP=1
DO_PDF=1

usage() {
  sed -n '1,18p' "$0"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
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

require_file() {
  if [[ ! -f "$1" ]]; then
    echo "Missing required file: $1" >&2
    exit 1
  fi
}

require_dir() {
  if [[ ! -d "$1" ]]; then
    echo "Missing required directory: $1" >&2
    exit 1
  fi
}

require_dir "$LATEX_DIR"
require_file "$LATEX_DIR/$MAIN_TEX"

cd "$ROOT_DIR"

if [[ "$DO_APP" -eq 1 ]]; then
  if [[ -f scripts/generate_app_data.py ]]; then
    echo "Generating app recipe JSON..."
    "$PYTHON_BIN" scripts/generate_app_data.py --pretty
  else
    echo "Skipping app JSON generation: scripts/generate_app_data.py not found."
  fi
fi

if [[ -f scripts/generate_latex.py ]]; then
  echo "Generating LaTeX recipe files..."
  "$PYTHON_BIN" scripts/generate_latex.py
else
  echo "Skipping LaTeX generation: scripts/generate_latex.py not found."
fi

if [[ "$DO_PDF" -eq 1 ]]; then
  echo "Building PDF..."
  cd "$LATEX_DIR"

  if [[ "$DO_CLEAN" -eq 1 ]]; then
    echo "Running latexmk clean..."
    latexmk -C "$MAIN_TEX" || true
  fi

  if [[ "$DO_DEEP_CLEAN" -eq 1 ]]; then
    echo "Running deep LaTeX clean..."
    rm -f \
      main.aux main.bbl main.bcf main.blg main.fdb_latexmk main.fls \
      main.idx main.ilg main.ind main.lof main.log main.lot main.out \
      main.run.xml main.synctex.gz main.toc main.xdv
    rm -rf _minted-main
  fi

  latexmk -lualatex -interaction=nonstopmode -halt-on-error -use-make "$MAIN_TEX"

  echo "PDF written to: $LATEX_DIR/main.pdf"

  if [[ "$DO_PREVIEW" -eq 1 ]]; then
    if command -v gs >/dev/null 2>&1; then
      echo "Creating smaller preview PDF..."
      gs -sDEVICE=pdfwrite \
        -dCompatibilityLevel=1.7 \
        -dPDFSETTINGS=/ebook \
        -dNOPAUSE -dQUIET -dBATCH \
        -sOutputFile="$LATEX_DIR/main-preview.pdf" \
        "$LATEX_DIR/main.pdf"
      echo "Preview PDF written to: $LATEX_DIR/main-preview.pdf"
    else
      echo "Ghostscript not found; skipping preview PDF. Install ghostscript to enable --preview." >&2
    fi
  fi
fi
