# AI_STATION installer prototype and clean-user acceptance

Task: `178.12` â€” produce the first installable desktop prototype and acceptance
checks proving another user can launch the app and the native sidecars without
an external container runtime, user-installed Python, or manual PATH setup.

## Prototype shape

The build script creates a portable installer-staging directory outside the repo:

```text
AI_STATION_Desktop_Prototype/
  app/                         # self-contained Windows desktop GUI publish
  sidecars/
    filemind/                  # PyInstaller FileMind semantic sidecar bundle
    qdrant/qdrant.exe          # native Qdrant sidecar binary
    ollama/                    # documented first-run Ollama standalone asset metadata
  docs/
    UPDATE_SIGNING_PLAN.md
    FIRST_RUN_DOWNLOADS.md
  acceptance/
    run-clean-user-acceptance.ps1
  installer-manifest.json
```

The current prototype is aligned with the native-only Qdrant path. Normal
desktop startup uses packaged or supervised native sidecars, and rollback uses
native snapshot/config evidence rather than a container fallback.

## Build and acceptance

Run from `C:\AI_STATION`:

```powershell
powershell -ExecutionPolicy Bypass -File C:\AI_STATION\projects\native_desktop\installer_acceptance\build-ai-station-installer-prototype.ps1
```

The build script:

1. Publishes the GUI as a self-contained Windows x64 app.
2. Stages the verified FileMind semantic sidecar from Task `178.13`.
3. Stages the native Qdrant sidecar.
4. Documents the Ollama first-run standalone asset URL/digest from the Task
   `178.11`/Ollama sidecar proof without downloading the multi-GB archive.
5. Runs the clean-user acceptance suite from the staged prototype.
6. Writes:

```text
C:\AI_STATION\projects\native_desktop\installer_acceptance\ai_station_installer_prototype_report.json
C:\AI_STATION\projects\native_desktop\installer_acceptance\clean_user_acceptance_report.json
```

## Acceptance gates

- GUI self-test passes from the staged self-contained executable.
- GUI smoke-launch exits cleanly.
- FileMind semantic sidecar self-test passes from the packaged executable.
- FileMind API starts with app-owned temp app-data/model-cache/index paths and
  degrades cleanly when Qdrant is intentionally unavailable.
- Native Qdrant sidecar starts from the staged binary against temp storage and
  responds to `/readyz`.
- The staged manifest declares no external container runtime, no user-installed
  Python, and no manual PATH requirement for the normal prototype path.
- First-run downloads/update/signing plan are documented.

---
Documentation Signature
Updated by: Codex (GPT-5.5)
Timestamp: 2026-05-18T15:08:12-04:00
Change summary: Updated installer acceptance wording for the native-only Qdrant cutover.
