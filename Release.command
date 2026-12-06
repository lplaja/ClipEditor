#!/bin/bash
# Double-click to build the universal release and create ClipEditor-universal.zip
cd "$(dirname "$0")"
bash ./build.sh --universal 2>&1 | tee build.log
echo
echo "---- Done. Upload ClipEditor-universal.zip to the GitHub release. ----"
