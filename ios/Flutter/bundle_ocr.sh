#!/bin/sh
set -eu

# SwiftPM binary targets omit the model bundle. Match the plugin's pinned release.
archive="$DERIVED_FILE_DIR/LatinOCRResources-9.0.3.zip"
digest=c790283599f67708c06fd93de61d96823ce2ad984ad00bfda5922afda0861758
verify() {
  echo "$digest  $archive" | /usr/bin/shasum -a 256 -c -
}
if [ ! -f "$archive" ] || ! verify; then
  /usr/bin/curl --fail --silent --show-error --location --retry 2 \
    'https://github.com/d-date/google-mlkit-swiftpm/releases/download/9.0.3/LatinOCRResources.bundle.zip' \
    --output "$archive"
  verify
fi
/usr/bin/ditto -x -k "$archive" "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
