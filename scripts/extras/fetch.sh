# Download a pinned file into the build cache and check it.
# Sourced by scripts/fetch-extras.sh and scripts/el7/make-bundle.sh, which
# keep their own pins and unpacking.
#
# cv_fetch URL DST SHA256
#   DST already there with that SHA-256: used as it is (no network).
#   Otherwise downloaded to DST.part and checked; only a file that matches
#   becomes DST.  A failed download or a wrong checksum returns 1 with the
#   reason on stderr and leaves DST as it was.
cv_fetch() {
  local url=$1 dst=$2 sha=$3
  if [ -f "$dst" ] && echo "$sha  $dst" | sha256sum -c --status; then
    echo "  cached $(basename "$dst")"
    return 0
  fi
  echo "  download $(basename "$dst")"
  if ! curl -fsSL -m 600 -o "$dst.part" "$url"; then
    echo "download failed: $url" >&2
    return 1
  fi
  if ! echo "$sha  $dst.part" | sha256sum -c --status; then
    echo "sha256 mismatch: $(basename "$dst") from $url (expected $sha, got $(sha256sum "$dst.part" | cut -d' ' -f1))" >&2
    return 1
  fi
  mv -f "$dst.part" "$dst"
}
