#!/usr/bin/env bash
set -euo pipefail

echo "Generating LaTeX recipe files..."
python3 scripts/generate_latex.py

echo "Generating app recipe JSON..."
python3 scripts/generate_app_data.py --pretty

echo "Building PDF..."
pushd latex > /dev/null

if latexmk -lualatex -interaction=nonstopmode -halt-on-error -use-make main.tex; then
    popd > /dev/null
    echo "LaTeX build succeeded: latex/main.pdf"
else
    echo ""
    echo "LaTeX build failed."
    echo "Check:"
    echo "  latex/main.log"
    echo ""
    echo "First LaTeX errors:"
    grep -n '^!' main.log || true
    popd > /dev/null
    exit 1
fi
