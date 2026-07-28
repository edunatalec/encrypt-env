#!/bin/bash
set -e

VERSION=$(grep '^version:' pubspec.yaml | awk '{print $2}')

if [ -z "$VERSION" ]; then
  echo "No version found in pubspec.yaml" >&2
  exit 1
fi

cat > lib/src/version.dart <<EOF
// Generated code. Do not modify.

/// The version of the encrypt_env package, injected from pubspec.yaml.
const packageVersion = '$VERSION';
EOF

echo "lib/src/version.dart -> $VERSION"
