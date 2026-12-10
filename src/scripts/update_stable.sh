#!/bin/sh

VERSION="$1"
sudo -u web ln -sfh "/usr/local/www/arturo/main/versions/$VERSION" /usr/local/www/arturo/main/versions/stable
echo "✅ Stable symlink updated to $VERSION"