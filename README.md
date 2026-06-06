# AI_STATION Native Sidecars

Windows-native packaging and acceptance experiments for local AI infrastructure.

## Included workstreams

- FileMind sidecar packaging.
- FileMind semantic runtime packaging.
- Ollama app-owned sidecar proof.
- Native Qdrant sidecar and migration/acceptance work.
- Installer prototype and clean-user acceptance documentation.

## What it demonstrates

This repository shows the productization layer behind a local AI desktop stack: packaging Python/semantic dependencies, supervising local services, isolating app-owned data paths, and verifying that a user-like profile can launch the app without Docker, manual Python installs, or PATH edits.

## Safety boundary

This public cut excludes runtime storage, logs, private indexes, model blobs, local Qdrant data, and generated acceptance JSON artifacts.
