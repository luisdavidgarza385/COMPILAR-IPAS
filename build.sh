#!/usr/bin/env bash
# Compila Sensi Reyes y deja el .deb en ./packages
set -e

export THEOS="${THEOS:-$HOME/theos}"

if [ ! -d "$THEOS" ]; then
    echo "ERROR: Theos no encontrado en $THEOS"
    echo "Instalalo con:"
    echo '  bash -c "$(curl -fsSL https://raw.githubusercontent.com/theos/theos/master/bin/install-theos)"'
    echo "y despues: export THEOS=~/theos"
    exit 1
fi

cd "$(dirname "$0")"

make clean
make package "$@"

echo
echo "=================== LISTO ==================="
ls -la packages/
echo
echo "Instala con:  make install   (iPhone conectado por SSH)"
echo "o copia el .deb al iPhone y abrelo con Sileo / Filza."
