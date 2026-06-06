---
status: ok
task: 178.4
created: 2026-05-06T23:18:35-04:00
---

# Qdrant snapshot migration drill - Task 178.4

## Result

- Status: `ok`
- Source Qdrant: `http://127.0.0.1:6333`
- Isolated Qdrant: `http://127.0.0.1:6337`
- Run directory: `C:\AI_STATION\projects\native_desktop\qdrant_migration_drill\20260506-231835-task1784-100pct`

## Official Qdrant basis

- Qdrant collection snapshots capture a collection's data and configuration; aliases are handled separately: https://qdrant.tech/documentation/operations/snapshots/
- Snapshot creation endpoint: https://api.qdrant.tech/api-reference/snapshots/create-snapshot
- Uploaded snapshot restore endpoint: https://api.qdrant.tech/api-reference/snapshots/recover-from-uploaded-snapshot/

## Live mutation boundary

- Live collections were not deleted, overwritten, or restored into.
- Live operations were limited to creating snapshots, downloading snapshots, and cleaning temporary remote snapshot files.
- Restore proof targeted only isolated native Qdrant storage on alternate ports.

## Collection and alias map

| Source collection | Restored collection | Source points | Restored points | Count match | Aliases to recreate |
| --- | --- | ---: | ---: | --- | --- |
| file_chunks | file_chunks | 25598 | 25598 | yes | (none) |
| bookmark_research_chunks | bookmark_research_chunks | 1528 | 1528 | yes | (none) |

Alias map JSON:

`C:\AI_STATION\projects\native_desktop\qdrant_migration_drill\20260506-231835-task1784-100pct\alias_collection_map.json`

## Rollback path

Because this drill restored only into isolated native Qdrant storage, no live collection rollback is required for this run.

If a future native cutover fails:

1. Stop the native sidecar process.
2. Keep or restart Docker-backed `qdrant-shared`.
3. Rerun `C:\AI_STATION\scripts\start_ai_station_session.cmd` or `context_ops.py supervisor-start --service qdrant-shared`.
4. Verify `C:\AI_STATION\scripts\check_ai_station_health.ps1 -Json -FailOnError`.
5. Do not restore into live collections without a fresh explicit task scope and snapshot evidence.

## Failures / warnings

- None.
