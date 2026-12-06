#!/bin/bash
# Doble clic para compilar y abrir ClipEditor. El resultado queda también en build.log
cd "$(dirname "$0")"
bash ./build.sh 2>&1 | tee build.log
echo
echo "---- Fin. Puedes cerrar esta ventana. ----"
