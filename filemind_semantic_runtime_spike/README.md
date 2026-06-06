# FileMind semantic runtime bundle spike

Task: `178.13` — prove the FileMind semantic indexing/search runtime can be
bundled for the desktop installer without requiring the end user to install
Python manually.

## Scope

This spike packages the existing `filemind.sidecar` entrypoint with the heavy
semantic dependencies enabled (`torch`, `sentence-transformers`, `transformers`,
`qdrant-client`, and `rank-bm25`). It verifies the packaged executable through a
non-network semantic runtime self-test that:

- runs from the bundled executable, not `python.exe`;
- imports the semantic stack;
- runs a tiny Torch CPU tensor operation;
- configures Hugging Face, sentence-transformers, and Torch caches under the
  app-owned FileMind app-data directory;
- reports the embedding model as `cached` or `setup_required` without
  downloading any model blobs;
- optionally launches `/api/health` against an unavailable local Qdrant URL to
  prove the packaged API still degrades cleanly.

The test intentionally uses temporary app-data/model-cache/index paths and does
not touch live Qdrant data, bookmark data, Mem0 data, production FileMind
indexes, or protected model directories.

## Build and verification

Run from `C:\AI_STATION`:

```powershell
powershell -ExecutionPolicy Bypass -File C:\AI_STATION\projects\native_desktop\filemind_semantic_runtime_spike\build-filemind-semantic-runtime.ps1
```

The script writes:

```text
C:\AI_STATION\projects\native_desktop\filemind_semantic_runtime_spike\filemind_semantic_runtime_spike_report.json
```

## Installer implication

Task `178.12` can treat this as the semantic-runtime packaging gate: the first
installer prototype may ship the full FileMind sidecar bundle and a documented
first-run model setup step, while clean-machine acceptance must still prove the
normal user path requires no Docker, no user-installed Python, and no manual
PATH edits.
