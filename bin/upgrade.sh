#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
git pull --ff-only
sh bin/install.sh
