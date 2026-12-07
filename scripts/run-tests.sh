#!/bin/zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

INCS=(-Isrc -Isrc/model -Isrc/db -Isrc/util -Isrc/parser -Isrc/service)
xcrun clang -fno-objc-arc -Wall -Wno-deprecated-declarations -O2 "${INCS[@]}" \
    -framework Foundation -framework AppKit -lsqlite3 \
    src/model/SLModels.m \
    src/db/SLDatabase.m \
    src/util/SLAppPrefs.m \
    src/util/SLLocalize.m \
    src/util/SLDateUtils.m \
    src/util/SLTimeTableUtils.m \
    src/util/SLCourseColorUtil.m \
    src/util/SLUndoManager.m \
    src/util/SLConflictLayoutEngine.m \
    src/util/SLHolidayManager.m \
    src/util/SLVersionUtils.m \
    src/util/SLUpdateInfo.m \
    src/util/SLMarkdownBlocks.m \
    src/parser/SLScheduleParser.m \
    src/service/SLWebDAVService.m \
    tests/SLUnitTests.m \
    -o build/sl_unit_tests

./build/sl_unit_tests
