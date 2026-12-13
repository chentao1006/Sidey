#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/storage-tests
xcrun swiftc -module-cache-path .build/ModuleCache.noindex \
  Sidey/Core/PromptPersistence.swift Sidey/Core/PromptStore.swift \
  Tests/PromptStorageTests.swift -o .build/storage-tests/PromptStorageTests
.build/storage-tests/PromptStorageTests
