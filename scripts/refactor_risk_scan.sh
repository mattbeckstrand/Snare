#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="${1:-.}"
cd "$ROOT_DIR"

echo "== Refactor Risk Scan =="

echo
echo "-- Protected file changes (working tree) --"
protected_files=(
  "Snare/Services/ProfileAndMedia/ArtworkService.swift"
  "Snare/Services/ProfileAndMedia/ItunesArtworkService.swift"
  "Snare/Services/ProfileAndMedia/ArtistArtworkService.swift"
  "Snare/Services/Music/AppleMusic/AppleMusicDeduplicationService.swift"
  "Snare/Services/DataAndState/ListeningHistoryService.swift"
  "Snare/Services/Music/UnifiedSongService.swift"
)

changed="$(git diff --name-only || true)"
violations=0
for file in "${protected_files[@]}"; do
  if echo "$changed" | rg -x "$file" >/dev/null 2>&1; then
    echo "VIOLATION: protected file changed -> $file"
    violations=1
  fi
done
if [[ $violations -eq 0 ]]; then
  echo "OK: no protected file modifications detected in working tree"
fi

echo
echo "-- Force unwrap hotspots in priority files --"
rg -n --pcre2 '\b[A-Za-z_][A-Za-z0-9_]*!' \
  Snare/Services/DataAndState/ScenarioService.swift \
  Snare/ViewModels/ProfileViewModel.swift \
  Snare/ViewModels/UserProfileViewModel.swift \
  Snare/Views/MediaDetailView.swift \
  Snare/ViewModels/HomeViewModel.swift \
  Snare/Services/SupabaseService.swift || true

echo
echo "-- Duplicate review filter patterns --"
rg -n "share_type|hasContent|hasReviewText|hasRating|rating != nil|review\\?\\.isEmpty" \
  Snare/Services/SupabaseService.swift Snare/ViewModels/HomeViewModel.swift || true

echo
echo "-- Large Swift files (>1500 LOC) --"
while IFS= read -r file; do
  lines="$(wc -l < "$file" | tr -d ' ')"
  if [[ "$lines" -gt 1500 ]]; then
    printf "%6s %s\n" "$lines" "$file"
  fi
done < <(rg --files Snare -g '*.swift' | sort)

echo
echo "Risk scan complete."
