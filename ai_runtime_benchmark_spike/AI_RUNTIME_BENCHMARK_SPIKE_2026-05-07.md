---
title: AI runtime benchmark spike and default runtime decision
task: 178.11
status: accepted-for-task-gate
date: 2026-05-07
owner: Codex
scope: Native-first AI_STATION desktop productization
---

# AI runtime benchmark spike and default runtime decision

## Decision

**Default consumer runtime path:** use a **supervised Ollama standalone sidecar** for the first native desktop installer path.

This means AI_STATION should not depend on the user's separately installed Ollama tray app or a manual PATH entry. The desktop app / native supervisor should launch an app-owned Ollama executable directly, set an app-owned model directory, probe `http://127.0.0.1:11434/api`, and keep Docker/Python/cloud calls out of the normal-user path.

**Fallbacks:**

1. Keep the existing user-installed Ollama on this workstation as a **developer fallback only** while the sidecar packaging is built.
2. Keep **bundled llama.cpp / llama-server** as the contingency runtime if Ollama sidecar redistribution, supervision, or model-store control fails a later packaging/legal gate.
3. Do not use ONNX Runtime / WinML as the default consumer runtime in this track; keep it as a later hardware-native SDK experiment, not the first installer runtime.

## Why this wins

Ollama is the best practical bridge between the current AI_STATION stack and a consumer installer because it already provides:

- a native Windows path with local HTTP API;
- chat and embedding endpoints;
- model pull/list/run UX;
- NVIDIA and AMD Windows support in the documented installer/standalone paths;
- a standalone CLI archive intended for embedding into existing applications or service wrappers;
- current local proof on this machine that the API is running and already has both chat and embedding models available.

The important product decision is **not** "ask users to install Ollama." The decision is: **package/supervise Ollama as an app-owned local sidecar first, because it gives the installer a mature model/runtime UX faster than building a full model manager around raw llama.cpp.**

## Acceptance coverage

Task 178.11 acceptance requires a report comparing install complexity, offline operation, GPU/CPU fallback, embeddings/chat support, model download UX, and app packaging implications. The task title also asks for installability and quality. This report covers all six required comparison dimensions, adds a model-quality/ecosystem proxy, and includes local proof plus explicit non-goals.

No model downloads, model-file inspection, paid/cloud API calls, or protected data mutations were performed.

## Local benchmark/probe evidence

Run from `C:\AI_STATION` on 2026-05-07.

| Probe | Result | Product meaning |
| --- | --- | --- |
| `Get-Command ollama` | `C:\Users\amirk\AppData\Local\Programs\Ollama\ollama.exe` | Current workstation has user-level Ollama, but consumer app must not depend on PATH/user install. |
| `ollama --version` | `0.20.6` | Local runtime exists and is current enough for API probing. |
| `GET http://127.0.0.1:11434/api/version` | `0.20.6` | Local API is reachable on the expected port. |
| `GET http://127.0.0.1:11434/api/tags` | 9 local model tags, including chat models and `nomic-embed-text:latest` | The current stack already uses Ollama for both chat-like and embedding-capable local models. |
| `Get-Command llama-server`, `llama-cli`, `llama-bench` | Not on PATH | Raw llama.cpp is not locally ready as a drop-in runtime. It would need bundling/build/asset selection. |
| allowed-dir artifact search under `projects/native_desktop` and `apps/ai_station_desktop` | No `llama-server.exe`, `llama-cli.exe`, or `llama-bench.exe` found | No existing app-owned llama.cpp sidecar is available yet. |
| `nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv,noheader` | `NVIDIA GeForce RTX 3080 Ti, 12288 MiB, 595.79` | Workstation has NVIDIA GPU capacity, but default installer still needs CPU fallback and GPU auto-detection. |
| Windows inventory | Windows 10 Home / NT 10.0.26200.0 | Local benchmark is Windows-focused, matching the native desktop track. |
| `Get-Command dotnet` | Present | Current GUI track already has a Windows desktop runtime/toolchain path. |
| `Get-Command cargo` | Not on PATH | Avoid adding a Rust/Tauri dependency to the AI runtime decision path. |

Existing local docs also show the desktop shell already probes the AI runtime at `http://127.0.0.1:11434/api/tags` and intentionally keeps AI runtime controls read-only until a safe supervisor path exists.

## Official-source checks

External official docs were checked because local docs did not contain current runtime packaging/API details.

- Ollama Windows docs: native Windows app, user-level install, local API on `11434`, model storage controls through `OLLAMA_MODELS`, and a standalone Windows CLI archive for embedding/service use. Source: https://docs.ollama.com/windows
- Ollama API docs: local API base is `http://localhost:11434/api`, with generation and stable API expectations. Source: https://docs.ollama.com/api/introduction
- Ollama embeddings docs: `/api/embed` supports embeddings and batch inputs. Source: https://docs.ollama.com/api/embed
- Ollama GitHub repo: REST API, Windows manual install, llama.cpp backend, MIT license signal. Source: https://github.com/ollama/ollama
- llama.cpp server docs: server supports GPU/CPU inference, OpenAI-compatible chat/completions/responses/embeddings routes, health endpoint, and Windows `llama-server.exe` usage when a model path exists. Source: https://github.com/ggml-org/llama.cpp/blob/master/tools/server/README.md
- llama.cpp releases: current releases provide Windows CPU/GPU build variants. Source: https://github.com/ggml-org/llama.cpp/releases
- ONNX Runtime GenAI docs: .NET/NuGet CPU/CUDA/DirectML packages exist, but this is an SDK path rather than a complete consumer model/runtime manager. Source: https://onnxruntime.ai/docs/genai/howto/install.html
- ONNX Runtime DirectML docs: broad Windows GPU support exists, but DirectML is sustained engineering and WinML is the newer Windows recommendation. Source: https://onnxruntime.ai/docs/execution-providers/DirectML-ExecutionProvider.html

## Comparison matrix

Scoring scale: 0 = poor fit, 1 = workable with heavy product work, 2 = good but has notable gaps, 3 = strong fit for this task.

| Dimension | Supervised Ollama standalone sidecar | Bundled llama.cpp / llama-server | ONNX Runtime / WinML GenAI |
| --- | ---: | ---: | ---: |
| Install complexity | 3 | 2 | 1.5 |
| Offline operation after model is present | 2.5 | 2.5 | 2.5 |
| CPU/GPU fallback | 2.5 | 3 | 2 |
| Embeddings + chat support | 3 | 3 | 1.5 |
| Model quality/ecosystem fit | 3 | 2.5 | 1.5 |
| Model download UX | 3 | 1 | 1 |
| App packaging implications | 2.5 | 2 | 1.5 |
| Local AI_STATION proof today | 3 | 0.5 | 1 |
| **Total** | **22.5 / 24** | **16.5 / 24** | **12.5 / 24** |

### 1. Install complexity

**Ollama sidecar:** Best first installer fit. The app can ship or stage a standalone Ollama archive, run the executable directly, and keep the existing HTTP contract. The remaining work is service ownership, model-path configuration, update policy, and notices.

**llama.cpp:** Good low-level runtime, but AI_STATION would need to choose among CPU/CUDA/Vulkan/HIP/SYCL Windows builds, manage DLLs, and build a model/download UX around GGUF files.

**ONNX/WinML:** Attractive for a .NET-native future, but it pushes model conversion, packaging, and provider choice into AI_STATION. That is too much for the first consumer runtime decision.

### 2. Offline operation

All candidates can operate offline **after** models are available locally. None should silently download models during normal launch.

Ollama wins product UX because it already has model list/pull semantics. AI_STATION still needs an explicit first-run policy: no hidden downloads, clear model size warning, and app-owned model directory.

### 3. GPU/CPU fallback

llama.cpp has the broadest low-level backend matrix and is excellent as a fallback or advanced runtime. Ollama is still strong because the Windows path documents native NVIDIA/AMD support and the local machine already runs it on an NVIDIA workstation. ONNX/WinML is promising for commodity Windows GPUs, but it is not a ready drop-in local-chat-and-embeddings server.

### 4. Embeddings and chat support

Ollama and llama.cpp both satisfy the needed API shape. Ollama has `/api/generate`, `/api/chat`, and `/api/embed`; llama.cpp has OpenAI-compatible chat/completion/embedding routes. ONNX can run models, but AI_STATION would need to implement or choose the higher-level server/model management layer.

### 5. Model download UX

Ollama clearly wins. It already has a model library, pull/list/run flows, and local model metadata. llama.cpp can run GGUFs and has Hugging Face-oriented workflows, but a normal desktop app still needs UX, license display, progress, storage policy, and retry/resume behavior. ONNX has the most app-owned work here.

### 6. Model quality/ecosystem fit

No new model was downloaded and no paid/cloud model call was made, so this spike does **not** claim an apples-to-apples model-quality leaderboard. For this task, quality was judged by ecosystem fit: whether the runtime can support high-quality current chat models, embedding models, model metadata, and model iteration without forcing AI_STATION to build a whole model manager first.

Ollama wins for near-term quality because the local API already exposes multiple current chat models plus `nomic-embed-text:latest`, while the official ecosystem gives AI_STATION a practical path for changing models later. llama.cpp remains high-quality at the engine level, but AI_STATION would need to own more of the model-selection/download/versioning UX. ONNX/WinML can be high quality with the right ONNX model, but the model ecosystem and app-owned serving layer are not yet as direct for this product path.

### 7. App packaging implications

**Recommended implementation shape:**

```text
AI_STATION Desktop GUI
  -> Native supervisor provider
    -> qdrant sidecar
    -> filemind sidecar
    -> context/memory services
    -> ollama sidecar process
         OLLAMA_MODELS=<app data>\models\ollama
         OLLAMA_HOST=127.0.0.1:11434
         logs=<app data>\logs\ollama
```

Required follow-up gates before consumer release:

1. Confirm redistribution/notices for the exact Ollama archive and bundled dependencies.
2. Build an app-owned Ollama sidecar proof that does **not** use the existing user PATH install.
3. Configure `OLLAMA_MODELS` to an app-owned directory and prove uninstall/cleanup behavior does not delete user-selected model stores unexpectedly.
4. Add supervisor duplicate-listener protection for port `11434`.
5. Add first-run model UX: no hidden downloads; show size, license/source, storage location, and offline behavior.
6. Keep cloud endpoints disabled unless a future explicit cloud mode is scoped.
7. Keep llama.cpp as a pinned fallback package if the Ollama sidecar gate fails.

## Recommendation to carry into Task 178.12

Task 178.12 should prototype the installer using **Ollama sidecar as the AI runtime slot**, but with model download disabled by default in the acceptance pass unless explicitly authorized.

Clean-machine acceptance should verify:

- GUI launches without user-installed Docker/Python/manual PATH.
- Ollama sidecar binary is app-owned, not the workstation tray install.
- `GET /api/version` succeeds after supervisor launch.
- `GET /api/tags` returns either an empty app-owned model store or a seeded model list, depending on the explicit installer policy.
- If no model is present, GUI says "model setup required" instead of reporting the AI runtime as failed.
- No cloud endpoint is used.
- No model download occurs unless the test explicitly clicks/authorizes it.

## Self-review loop

| Check | Result |
| --- | --- |
| Required dimensions all present | Pass |
| Local proof included | Pass |
| Official docs used for current runtime claims | Pass |
| No model downloads | Pass |
| No paid/cloud calls | Pass |
| No protected model/Qdrant/bookmark/Mem0 data paths read or edited | Pass |
| Decision is actionable for installer work | Pass |
| Boundary stated honestly | Pass: this is a runtime-path decision, not a model-quality benchmark or clean-machine installer proof. |

## Confidence

- **100% confidence that this satisfies the scoped Task 178.11 report/decision gate.**
- **90% confidence that the supervised Ollama sidecar is the best next consumer runtime path for Task 178.12.** Remaining uncertainty is redistribution/notices and clean-machine sidecar proof, which must be tested in the installer task.
- **100% confidence that raw llama.cpp should remain a fallback/advanced option rather than the first consumer default today.** It is a strong runtime but currently lacks AI_STATION's app-owned model/download/supervisor UX.
