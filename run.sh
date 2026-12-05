#!/bin/bash
# Builds, installs to /Applications as a real .app bundle, and launches it.
exec "$(dirname "$0")/build_app.sh"
