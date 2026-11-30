#!/bin/bash
# Install VS Code from Microsoft's .deb (Debian/Ubuntu). The package also adds
# Microsoft's apt source, so `upgrade` keeps it current afterwards.
set -euo pipefail

if command -v code &> /dev/null; then
    echo "VS Code is already installed: $(code --version | head -1)"
    exit 0
fi

arch="$(dpkg --print-architecture)"
case "$arch" in
    amd64) os=linux-deb-x64 ;;
    arm64) os=linux-deb-arm64 ;;
    armhf) os=linux-deb-armhf ;;
    *) echo "No VS Code .deb for architecture: $arch" >&2; exit 1 ;;
esac

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
chmod 755 "$tmp"  # let apt's _apt user read the file

echo -e "\033[1;36mDownloading VS Code ($os)\033[0m"
curl -fL "https://code.visualstudio.com/sha/download?build=stable&os=$os" -o "$tmp/code.deb"
chmod 644 "$tmp/code.deb"

# Answer the package's "add Microsoft's apt repository?" prompt ahead of time
echo "code code/add-microsoft-repo boolean true" | sudo debconf-set-selections
sudo apt install -y "$tmp/code.deb"

echo -e "\033[1;36mInstalled: $(code --version | head -1)\033[0m"
