#!/bin/bash
#
# cleanup-moved-files.sh — one-time cleanup after the folder reorganisation.
#
# The Swift files now live in Kalima/App, Models, Scheduling, Services,
# Features and UI. The old top-level copies were replaced with one-line
# "moved to …" stubs so the project kept building; this removes them.
# Safe to run more than once.

set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

OLD_FILES=(
  AddWordView.swift AddWordViewModel.swift AuthManager.swift ContentView.swift
  CryptoHelpers.swift DashboardView.swift Deck.swift DictionaryResponse.swift
  DictionaryService.swift FirebaseService.swift FlashcardViewModel.swift
  GeminiService.swift GroqService.swift KalimaApp.swift LoginView.swift
  PronunciationService.swift ReviewResult.swift ReviewSessionView.swift
  SRSConfig.swift SRSEngine.swift SRSEngineTests.swift SettingsView.swift
  Word.swift WordDetailView.swift
)

for name in "${OLD_FILES[@]}"; do
  file="Kalima/$name"
  [[ -f "$file" ]] || continue
  if grep -q "MOVED-STUB" "$file"; then
    git rm -q --cached "$file" 2>/dev/null || true
    rm -f "$file"
    echo "removed $file"
  else
    echo "kept $file (not a stub — check it by hand)"
  fi
done
echo "Done. Commit with: git add -A && git commit -m 'Reorganise project folders'"
