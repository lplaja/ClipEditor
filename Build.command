#!/bin/bash
# Double-click to build and open ClipEditor. The output is also saved to build.log
cd "$(dirname "$0")"
bash ./build.sh 2>&1 | tee build.log
echo
echo "---- Done. You can close this window. ----"
