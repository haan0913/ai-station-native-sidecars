# FileMind desktop sidecar spike

Task: `178.8` — package the FileMind backend so the desktop app can start a
backend process without requiring the end user to run Python manually.

## Current spike decision

- Primary path: **PyInstaller one-dir** for `filemind.sidecar`.
- Deferred path: **Nuitka standalone** only if PyInstaller cannot meet a later
  full semantic-indexer bundle gate.
- Runtime default: app-owned data under `%LOCALAPPDATA%\AI_STATION\FileMind`,
  or an explicit `--app-data` path.
- Safety default for verification: point Qdrant at an unavailable local port so
  `/api/health` proves graceful degraded startup without touching live Qdrant
  data.

## Build and verification

From `C:\AI_STATION`:

```powershell
powershell -ExecutionPolicy Bypass -File C:\AI_STATION\projects\native_desktop\filemind_sidecar_spike\build-filemind-sidecar.ps1
```

The script creates a temporary builder/output tree outside the repo, packages
`filemind-api-sidecar.exe`, launches it on `127.0.0.1:18072`, checks
`/api/health`, confirms the health payload reports the configured app-data
paths, confirms an app-owned log file exists, stops the sidecar, and writes:

```text
C:\AI_STATION\projects\native_desktop\filemind_sidecar_spike\filemind_sidecar_spike_report.json
```

An additional active-Qdrant proof was run against a temporary native Qdrant
sidecar on non-production storage/ports. That proof verifies the packaged API
returns HTTP `200` with `status=empty` when Qdrant is reachable, while
`/api/health` remains read-only and does not initialize FileMind collections as
a side effect:

```text
C:\AI_STATION\projects\native_desktop\filemind_sidecar_spike\filemind_sidecar_active_qdrant_check.json
```

## Known blockers after this spike

1. Full semantic indexing packaging still needs a locked-runtime decision for
   `torch`, `sentence-transformers`, and local model cache size.
2. Nuitka standalone was not attempted because PyInstaller one-dir satisfies
   this subtask's startup/health/app-data/logging gate.
3. Installer integration, service lifetime management, code signing, and GUI
   wiring remain later Task 178 work.
