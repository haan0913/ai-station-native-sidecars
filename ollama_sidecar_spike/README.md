# Ollama desktop sidecar spike

Task family: 178 native-first desktop productization. Follow-up to 178.11, which chose Ollama as the first consumer AI runtime path.

## Current spike decision

- Primary path: **app-owned supervised Ollama sidecar**.
- Verification source: local Ollama install copied into an app-owned temp runtime root, then launched from that copy.
- Model storage: isolated temp app-data path via OLLAMA_MODELS; live user model store is not used.
- Safety default: no pull, un, generate, chat, embedding, cloud, or paid calls. Only local /api/version and /api/tags probes.
- Installer note: latest official standalone Windows asset metadata is captured for the future clean-machine installer gate, but the multi-GB archive is not downloaded by this local smoke proof.

## Build/proof command

From C:\AI_STATION:

`powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\AI_STATION\projects\native_desktop\ollama_sidecar_spike\prove-ollama-sidecar.ps1 -CopyInstallDirectory
`

The command:

1. Finds the local Ollama executable.
2. Copies the local Ollama install tree into a temporary app-owned runtime directory.
3. Sets OLLAMA_HOST to a free local port starting at 127.0.0.1:11435.
4. Sets OLLAMA_MODELS to an isolated temp app-data directory.
5. Starts ollama serve from the copied runtime, not from PATH.
6. Probes /api/version and /api/tags.
7. Confirms the isolated model store is empty and no model files were created.
8. Stops the sidecar and confirms the port is free after cleanup.
9. Writes ollama_sidecar_spike_report.json.

## Latest proof result

- Status: $(@{status=ok; created_at=2026-05-07T11:09:50.0102962-04:00; task=178.ollama-sidecar; work_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937; runtime_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\runtime\ollama; app_data=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data; models_dir=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data\models\ollama; source=; official_release_metadata=; sidecar=; verification=; safety=; acceptance=; boundaries=System.Object[]}.status)
- Created: $(@{status=ok; created_at=2026-05-07T11:09:50.0102962-04:00; task=178.ollama-sidecar; work_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937; runtime_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\runtime\ollama; app_data=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data; models_dir=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data\models\ollama; source=; official_release_metadata=; sidecar=; verification=; safety=; acceptance=; boundaries=System.Object[]}.created_at)
- Copy mode: $(@{status=ok; created_at=2026-05-07T11:09:50.0102962-04:00; task=178.ollama-sidecar; work_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937; runtime_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\runtime\ollama; app_data=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data; models_dir=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data\models\ollama; source=; official_release_metadata=; sidecar=; verification=; safety=; acceptance=; boundaries=System.Object[]}.source.copy_mode)
- Runtime size copied for proof: $(@{status=ok; created_at=2026-05-07T11:09:50.0102962-04:00; task=178.ollama-sidecar; work_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937; runtime_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\runtime\ollama; app_data=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data; models_dir=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data\models\ollama; source=; official_release_metadata=; sidecar=; verification=; safety=; acceptance=; boundaries=System.Object[]}.sidecar.runtime_size_mb) MB
- Runtime launched from app-owned root: $(@{status=ok; created_at=2026-05-07T11:09:50.0102962-04:00; task=178.ollama-sidecar; work_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937; runtime_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\runtime\ollama; app_data=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data; models_dir=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data\models\ollama; source=; official_release_metadata=; sidecar=; verification=; safety=; acceptance=; boundaries=System.Object[]}.sidecar.starts_from_app_owned_runtime_root)
- Ollama API version observed: $(@{status=ok; created_at=2026-05-07T11:09:50.0102962-04:00; task=178.ollama-sidecar; work_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937; runtime_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\runtime\ollama; app_data=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data; models_dir=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data\models\ollama; source=; official_release_metadata=; sidecar=; verification=; safety=; acceptance=; boundaries=System.Object[]}.verification.version)
- Probe port: $(@{status=ok; created_at=2026-05-07T11:09:50.0102962-04:00; task=178.ollama-sidecar; work_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937; runtime_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\runtime\ollama; app_data=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data; models_dir=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data\models\ollama; source=; official_release_metadata=; sidecar=; verification=; safety=; acceptance=; boundaries=System.Object[]}.verification.port)
- Models returned by isolated /api/tags: $(@{status=ok; created_at=2026-05-07T11:09:50.0102962-04:00; task=178.ollama-sidecar; work_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937; runtime_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\runtime\ollama; app_data=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data; models_dir=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data\models\ollama; source=; official_release_metadata=; sidecar=; verification=; safety=; acceptance=; boundaries=System.Object[]}.verification.model_count)
- Model files created in isolated model store: $(@{status=ok; created_at=2026-05-07T11:09:50.0102962-04:00; task=178.ollama-sidecar; work_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937; runtime_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\runtime\ollama; app_data=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data; models_dir=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data\models\ollama; source=; official_release_metadata=; sidecar=; verification=; safety=; acceptance=; boundaries=System.Object[]}.verification.model_files_created_count)
- Process stopped and port freed: $(@{status=ok; created_at=2026-05-07T11:09:50.0102962-04:00; task=178.ollama-sidecar; work_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937; runtime_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\runtime\ollama; app_data=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data; models_dir=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data\models\ollama; source=; official_release_metadata=; sidecar=; verification=; safety=; acceptance=; boundaries=System.Object[]}.acceptance.stop_cleanup)
- Latest official Windows standalone asset identified: $(@{status=ok; created_at=2026-05-07T11:09:50.0102962-04:00; task=178.ollama-sidecar; work_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937; runtime_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\runtime\ollama; app_data=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data; models_dir=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data\models\ollama; source=; official_release_metadata=; sidecar=; verification=; safety=; acceptance=; boundaries=System.Object[]}.official_release_metadata.release_tag) / $(@{status=ok; created_at=2026-05-07T11:09:50.0102962-04:00; task=178.ollama-sidecar; work_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937; runtime_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\runtime\ollama; app_data=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data; models_dir=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data\models\ollama; source=; official_release_metadata=; sidecar=; verification=; safety=; acceptance=; boundaries=System.Object[]}.official_release_metadata.asset_name) / $(@{status=ok; created_at=2026-05-07T11:09:50.0102962-04:00; task=178.ollama-sidecar; work_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937; runtime_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\runtime\ollama; app_data=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data; models_dir=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data\models\ollama; source=; official_release_metadata=; sidecar=; verification=; safety=; acceptance=; boundaries=System.Object[]}.official_release_metadata.asset_size_gb) GB
- Official asset digest: $(@{status=ok; created_at=2026-05-07T11:09:50.0102962-04:00; task=178.ollama-sidecar; work_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937; runtime_root=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\runtime\ollama; app_data=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data; models_dir=C:\Users\amirk\AppData\Local\Temp\ai_station_ollama_sidecar_spike\20260507-110937\app-data\models\ollama; source=; official_release_metadata=; sidecar=; verification=; safety=; acceptance=; boundaries=System.Object[]}.official_release_metadata.digest)

## Acceptance status

| Gate | Status |
| --- | --- |
| App-owned binary launch | Pass |
| Local API /api/version probe | Pass |
| Local API /api/tags probe | Pass |
| Isolated app-owned model store | Pass |
| No hidden model downloads | Pass |
| No live user model store use | Pass |
| Duplicate-listener avoidance | Pass |
| Stop/cleanup | Pass |
| Official standalone asset identified | Pass |

## Remaining boundary

This spike gets the **Ollama sidecar proof** to 100% for local app-owned launch and safe isolated model storage. It does **not** replace Task 178.12 clean-machine installer acceptance: the installer still has to stage the official standalone archive, handle notices/signing/update policy, and prove first-run behavior on a user-like profile.

## References

- Ollama Windows standalone/service guidance: https://docs.ollama.com/windows
- Ollama API reference: https://docs.ollama.com/api/introduction
- Ollama releases: https://github.com/ollama/ollama/releases
