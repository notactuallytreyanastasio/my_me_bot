# The Story So Far

## 2026-02-05 — Project Genesis

### The Idea

The project started with a simple idea: run a local LLM on an iPhone 17 Pro. The user wants to generate Bluesky posts in their own voice and style, trained on 1000+ of their existing posts via LoRA fine-tuning. Eventually, this should become a public app where anyone can point to their Twitter archive or Bluesky export and get an AI that writes like them.

### Model Selection

We evaluated five model families against the iPhone 17 Pro's estimated ~8GB RAM:

- **Qwen2.5 3B/7B** — the original suggestion, strong but superseded by Qwen3
- **Mistral 7B** — good reasoning but too large at ~4.4GB quantized
- **Phi-3 Mini 3.8B** — punches above its weight but biased toward STEM/reasoning, not creative writing
- **Gemma 2 2B** — too small to capture nuanced voice/style patterns
- **Qwen3-4B** (chosen) — matches Qwen2.5-7B benchmarks at ~2.5GB quantized, strong creative writing

We also discovered **SmolLM3-3B** (Hugging Face) and **Ministral 3-3B** (Mistral) as worthy alternatives, but Qwen3-4B offered the best quality/size ratio for voice mimicry via LoRA.

### Runtime Decision

**llama.cpp via Stanford BDHG Swift bindings** was chosen over Apple MLX. The decisive factors: proven iOS deployment, Metal GPU acceleration, and critically — runtime LoRA adapter loading. This means we can swap voice profiles without rebundling the base model.

### Architecture Philosophy

We committed to a strict architecture early:

- **Pure functions everywhere** — all business logic is `(Input) -> Output` with no side effects
- **MyMeBotCore** — a library target with zero UIKit imports, fully testable without a simulator
- **Protocol-oriented DI** — LLMEngine protocol with MockLLMEngine for tests
- **Struct-first** — value types over reference types

This isn't just academic niceness. When you're running AI inference on a phone with 8GB RAM, you need to understand exactly what your code is doing. Pure functions are predictable. Predictable code is debuggable. Debuggable code ships.

### Decision Graph Flow Rule

We established a critical rule for the deciduous decision graph that tracks all project decisions:

```
goal -> options -> decisions -> actions -> outcomes
```

Goals do NOT lead directly to decisions. You explore options first, THEN decide. This mirrors how good engineering actually works — you don't jump to a solution, you evaluate alternatives. The rule was codified in CLAUDE.md and propagated to the deciduous tool itself.

### Phase 0: Quality Infrastructure (Complete)

Built and committed on `feature/quality-infra`:

1. **Swift Package** with `MyMeBotCore` (pure logic) + `MyMeBotCoreTests`
2. **Core types**: InferenceConfig, RawPost, CleanedPost, TrainingPair, ProcessedPost, UserProfile, PostSettings
3. **Pure functions**: prompt formatting, post validation, truncation, data parsing (Bluesky + Twitter), post cleaning, training pair formatting, dataset splitting
4. **45 unit tests** across 13 test suites — all passing
5. **SwiftLint strict mode** — enforces immutability, function simplicity, no force unwrapping
6. **SwiftFormat** — consistent code style
7. **Pre-commit hooks** — SwiftLint + SwiftFormat run on every commit, blocking bad code

The test suite covers every pure function. Prompt formatting tests verify user context, recent posts, topic inclusion, and character limit mention. Post validation tests cover valid, empty, too-long, and whitespace-only posts. Data pipeline tests parse real-format Bluesky and Twitter JSON. The auto-post decision logic is tested against all settings combinations.

### Key Design Decisions & Why

**Why both review-before-post AND auto-post?** Review is the safe default — nobody wants their AI avatar posting embarrassing nonsense. But experienced users who've validated their LoRA adapter should be able to go hands-free. The `shouldAutoPost` pure function gates this: it checks both user settings and post validation before allowing auto-publish.

**Why parse both Bluesky AND Twitter?** The future vision (public app) means users will come from both platforms. Twitter archives are ZIP files with JSON inside; Bluesky exports are JSON via the AT Protocol. Both need to produce the same `RawPost` type so the rest of the pipeline is format-agnostic.

**Why a separate MyMeBotCore library?** Two reasons: (1) it enforces the pure function discipline — if you try to import UIKit, the build fails; (2) it enables testing without a simulator, which means tests run in milliseconds, not minutes.

### Phase 1: Model Setup + Base Inference (In Progress)

Working on `feature/model-setup`:

1. **llama.cpp integration** — Added mattt/llama.swift SPM dependency with C++/Swift interop enabled. The `MyMeBotInference` target wraps llama.cpp and depends on `MyMeBotCore` for the `LLMEngine` protocol and config types.

2. **LlamaCppEngine** — Real inference engine implementing `LLMEngine`. Handles model loading, context creation, tokenization, sampling chain (temperature + top-p + repeat penalty), and token-by-token generation. Also supports LoRA adapter loading via `llama_adapter_lora_init` + `llama_set_adapter_lora`.

3. **API wrangling** — The llama.cpp Swift API has some rough edges. We hit type mismatches (`OpaquePointer` vs `UnsafeMutablePointer<llama_sampler>`), deprecated APIs (`llama_token_eos` → `llama_vocab_eos`, `String(cString:)` → `String(bytes:encoding:)`), and removed APIs (`llama_kv_cache_clear`). Each was resolved by reading the actual C header signatures.

4. **SwiftLint compliance** — The initial `generate()` function was 79 lines (warning at 40, error at 80). Refactored into three helpers: `tokenize()`, `buildSampler()`, and `tokenToString()`. Each is small, focused, and independently understandable.

5. **Git author fix** — Discovered all previous commits had `--replace-all` as the author name/email (a git config corruption). Used `git filter-branch` to rewrite all 10 commits across all branches to the correct author: Robert Grayson <bobbbygrayson+github@gmail.com>.

6. **SwiftFormat config fixes** — Found two invalid option names: `--linebreak` (should be `--linebreaks`) and `--wrapternarytoperands` (should be `--wrapternary`). Fixed to pass pre-commit hooks.

### Project Rename: PocketMonster → MyMeBot

Renamed the entire project from PocketMonster to MyMeBot to avoid App Store trademark conflicts with Pokemon. All modules updated: MyMeBotCore, MyMeBotInference, MyMeBotCoreTests.

### Phase 1: Complete

Merged `feature/model-setup` to main. LlamaCppEngine compiles and integrates with llama.cpp via mattt/llama.swift.

### Phase 2: LoRA Training Pipeline (In Progress)

Working on `feature/lora-training`. Referenced the existing `twitter_finetune` project which has a complete, battle-tested pipeline: 50k training posts, Qwen3-8B-4bit, MLX LoRA training with 5 adapter versions, a Python Bluesky bot, and a full Elixir inference app (bobby_posts).

Key insights from `twitter_finetune`:
- **ChatML format with varied prompts** — 10 different instruction prompts cycled across training data, with `mask_prompt: true` to train only on completions
- **v5 hyperparameters** are the proven best: rank 8, scale 20.0, 25k iterations, 1e-5 learning rate, 16/36 layers
- **URL-heavy post filtering** — posts dominated by URLs are poor training data for voice mimicry
- **Training stays on Mac** — run `mlx_lm.lora` on Mac, copy adapters to iOS

Built and committed:
1. **ChatML export** — `toChatML()` and `chatMLToJSONLine()` produce JSONL matching mlx_lm.lora's expected format
2. **Varied training prompts** — 10 prompt variants to help the model generalize beyond a single instruction
3. **URL-heavy detection** — `isURLHeavy()` filters posts where >50% of content is URLs
4. **Enhanced cleaning** — `cleanPostForTraining()` chains basic cleaning + URL filtering
5. **BlueskyClient protocol** — `fetchPosts()` and `createPost()` with `MockBlueskyClient` for tests
6. **LoRAConfig** — Swift type mirroring the YAML config, defaults match proven v5 settings
7. **TrainingDataResult** — struct replacing tuple for pipeline output (SwiftLint large_tuple fix)
8. **Full pipeline** — `prepareTrainingData()` takes raw posts through cleaning, formatting, and splitting
9. **65 tests across 19 suites** — 20 new tests for Phase 2, split into TrainingPipelineTests.swift

### Phase 2: Complete

Merged `feature/lora-training` to main. Full training data pipeline with ChatML export.

### Phase 3: On-Device Integration (In Progress)

Working on `feature/device-integration`. Building the glue between inference, post processing, and the Bluesky API.

Built and committed:
1. **Qwen3 thinking tag stripper** — `stripThinkingTags()` removes `<think>...</think>` reasoning blocks from model output using NSRegularExpression
2. **GenerationRequest builder** — `buildGenerationRequest()` composes user profile, config, recent posts, and topic into a ready-to-fire inference request
3. **ATProtoRecord builder** — `buildPostRecord()` creates AT Protocol records with ISO 8601 timestamps
4. **End-to-end pipeline** — `processLLMOutput()` chains: strip thinking → clean → truncate → validate → build AT record → auto-post decision
5. **80 tests across 23 suites** — 15 new tests including full mock engine pipeline test

### Composition Testing (Functional Core Audit)

After Phase 3 implementation, we audited test coverage against the "functional core, imperative shell" principle. The question: are we testing how pure functions compose, not just how they work in isolation?

Gaps found and filled:
- **processGeneratedPost composition** — truncate→validate chain wasn't tested directly
- **selectTrainingPrompt** — deterministic prompt cycling wasn't tested
- **Full pipeline chain** — raw posts → ChatML JSONL never verified end-to-end
- **Edge cases** — empty pipeline input, special characters in JSONL, all-posts-filtered

The composition tests caught a real bug: `splitDataset` crashed on empty input. When all posts are filtered out, `max(1, 0)` forced `evalCount = 1`, making `trainCount = -1`, and `prefix(-1)` crashed with a fatal error. Fixed with an early return guard.

**92 tests across 26 suites** — all passing. The functional core is now thoroughly verified both in isolation and in composition.

### AT Protocol Integration

The final piece of Phase 3: a real Bluesky client backed by pure request builders and response parsers.

**Pure functions (functional core):**
- `buildCreateSessionRequest` / `buildCreatePostRequest` / `buildFetchPostsRequest` — construct URLRequests from value types
- `parseSessionResponse` / `parseCreatePostResponse` / `parseFetchPostsResponse` — parse AT Protocol JSON into domain types
- `adapterPath(for:in:)` — builds LoRA adapter file paths

**Types:**
- `ATProtoCredentials` — identifier + app password
- `ATProtoSession` — DID, handle, JWT tokens
- `ATProtoError` — typed errors for auth, requests, responses

**Imperative shell:**
- `ATProtoBlueskyClient` — real `BlueskyClient` implementation using URLSession. Delegates all request construction and response parsing to pure functions. Has a static `login()` factory that authenticates and returns a configured client.

**122 tests across 36 suites** — 30 new tests for AT Protocol request builders, response parsers, adapter paths, and error types.

### Phase 3: Complete

All Phase 3 goals met:
- LoRA adapter loading (via LlamaCppEngine.loadLoRAAdapter)
- Post generation pipeline (strip thinking → clean → truncate → validate → AT record → auto-post)
- Real AT Protocol client (login, fetch posts, create posts)
- Thorough testing including composition tests

### Phase 3 Merged to Main

Phase 3 merged from `feature/device-integration` to `main`. 122 tests pass.

### Phase 4: Scheduling (In Progress)

Working on `feature/scheduling`. The goal: enable automated post generation on a schedule, triggered via iOS Shortcuts + App Intents framework.

#### Architecture Decision: Where Does the Intent Live?

The App Intents framework (`AppIntent` protocol) requires an iOS/macOS app target — it can't live in an SPM library. But following our "functional core, imperative shell" pattern, all the interesting logic CAN live in `MyMeBotCore`:

- **Scheduling constraints** (pure functions) — when to post, rate limiting, time windows
- **Intent response building** (pure functions) — mapping generation results to user-facing responses
- **Notification content** (pure functions) — titles, bodies, categories for local notifications

The actual `GenerateBlueskyPostIntent: AppIntent` conformance will be thin glue in the app target, calling into these pure functions. This means we can test 100% of the scheduling brain without needing a simulator.

#### What We Built

**Scheduling constraints (all pure, composable):**
- `ScheduleConfig` — configurable: posts per day (default 3), earliest/latest hour (9–22), minimum interval (2 hours), jitter (30 min)
- `isWithinPostingWindow(date:config:)` — checks if current time is within the allowed posting hours
- `hasMinimumInterval(since:now:config:)` — enforces cooldown between posts (prevents spam)
- `isUnderDailyLimit(postsToday:config:)` — rate limits posts per day
- `shouldGenerateNow(date:lastPostDate:postsToday:config:)` — composes ALL constraints into a single go/no-go decision
- `nextPostTime(after:config:)` — calculates when the next post opportunity is (or nil if done for the day)

**Intent response building:**
- `IntentResponse` — captures: text, wasAutoPosted flag, validation status, optional PostRef
- `buildIntentResponse(result:postRef:)` — maps a `GenerationResult` + optional `PostRef` to an intent response. Logic: only marks as auto-posted if `shouldPost` was true AND posting actually succeeded (postRef != nil)

**Notification content:**
- `NotificationContent` — title, body, category for local notifications
- `buildNotification(for:mode:)` — review mode: "New post ready for review" + preview. Auto mode: "Post published" + preview. Both truncate to 100 chars.
- `buildErrorNotification(error:)` — "Post generation failed" with error details

**Test coverage:**
- `ScheduleConfigTests` — default values, custom config
- `PostingWindowTests` — within window, before/after, exact boundaries
- `MinimumIntervalTests` — no previous, too recent, old enough, exact boundary
- `DailyLimitTests` — under, at, over limit
- `ShouldGenerateNowTests` — all constraints met, outside window, too recent, limit reached
- `NextPostTimeTests` — after interval, past window, would-be-past
- `IntentResponseBuilderTests` — auto-posted, review mode, failed auto-post, validation preservation
- `NotificationContentTests` — review/auto modes, truncation, error notifications

**151 tests across 44 suites** — 29 new tests for Phase 4.

### Phase 5: iOS App (In Progress)

Working on `feature/ios-app`. The goal: a functional iOS app where you can chat with the model, download it on first run, and eventually generate Bluesky posts.

#### Project Scaffolding

Used XcodeGen to generate an Xcode project (`MyMeBot.xcodeproj`) from a `project.yml` that references the existing Package.swift as a local package. The app target (`MyMeBotApp`) depends only on `MyMeBotCore` — not `MyMeBotInference` directly — because llama.swift's xcframework only has an `ios-arm64` slice (no simulator support). The inference engine is injected via the `LLMEngine` protocol.

Key insight: XcodeGen's `localPackages` feature lets us reference our existing SPM Package.swift, so the Xcode project and `swift test` share the same source of truth for dependencies.

#### ChatML Formatting (Pure Functions)

Added `ChatFormatting.swift` to `MyMeBotCore`:
- `ChatMessage` + `ChatRole` types for conversation modeling
- `formatChatMLMessage()` — single `<|im_start|>role\ncontent<|im_end|>`
- `formatChatMLConversation()` — full conversation with optional assistant prefix for prompting
- `appendNoThink()` — appends `/no_think` to disable Qwen3's chain-of-thought for faster chat responses
- `defaultSystemPrompt()` — "You are a helpful assistant."

#### Model Download (Pure Functions + Imperative Shell)

Pure functions in `MyMeBotCore`:
- `ModelDownloadState` enum tracking download lifecycle
- `ModelInfo` struct with Qwen3-4B Q4_K_M defaults (~2.5GB)
- `modelFilePath()`, `isModelDownloaded()` (with injected file-exists check), `formatDownloadProgress()`, `formatFileSize()`

Imperative shell in `App/`:
- `ModelDownloadService` — `URLSessionDownloadTask` with resume support, downloads to Documents directory
- `ModelDownloadView` — progress bar, download/cancel/retry buttons

#### Chat Interface

- `ModelManager` — wraps `LLMEngine` protocol, currently returns `MockLLMEngine` for development
- `ChatViewModel` — `@MainActor @Observable`, manages conversation history, formats ChatML, strips thinking tags
- `ChatView` — message bubbles (user = blue, assistant = gray), auto-scrolling, loading indicator
- `ContentView` — orchestrates: download → load model → show chat
- `MyMeBotApp` — `@main` entry point, initializes services

**183 tests across 51 suites** — 32 new tests for ChatML formatting and model download types.

### Model Conversion: MLX → GGUF (2026-02-06)

Discovered the LoRA adapters from `twitter_finetune` were trained on **Qwen3-8B** (hidden_size=4096), not Qwen3-4B (hidden_size=2560). The adapters are incompatible with the 4B model. However, `fused_model_v3` has the LoRA weights already **baked into** the 8B base — no runtime adapter loading needed.

**The conversion pipeline** (MLX 4-bit → GGUF Q4_K_M) required three steps because `convert_hf_to_gguf.py` doesn't support MLX's quantization format:

1. **Dequantize** MLX 4-bit → bf16 safetensors via `mlx_lm.convert --dequantize` (~15GB)
2. **Convert** bf16 safetensors → GGUF q8_0 via `convert_hf_to_gguf.py` (8.7GB)
3. **Quantize** GGUF q8_0 → Q4_K_M via `llama-quantize --allow-requantize` (4.7GB)

Disk space was tight (32GB free on a 460GB drive) — had to delete each intermediate before proceeding to the next step.

**Result**: `bobby-qwen3-8b-fused-q4km.gguf` — 4.7GB, Qwen3-8B architecture with fine-tuned voice baked in.

**App updates**:
- `ModelDownload.swift`: model name → "Bobby-Qwen3-8B-Fused", filename → `bobby-qwen3-8b-fused-q4km.gguf`, size → ~5GB
- `LlamaCppEngine.swift`: n_ctx reduced from 2048 to 1024 (8B model needs more memory per layer)
- Tests updated, 183 passing

### What's Next

1. Transfer `bobby-qwen3-8b-fused-q4km.gguf` to iPhone Documents directory
2. Test fused 8B model on device (4.7GB + KV cache should fit in 8GB GPU budget)
3. Verify post generation produces output in trained voice
4. Wire up actual Bluesky posting via `ATProtoBlueskyClient`

## 2026-06-04 — Migrating to Gemma 4 E4B

### Why Switch Models

The Qwen3-8B fused model works, but it's the constrained option: 4.7GB Q4_K_M
that only fits an 8GB iPhone by spilling 7 of 37 layers to mmap'd CPU, with
n_ctx capped at 512. Google shipped **Gemma 4** on 2026-04-02, whose edge
variants (E2B / E4B) inherit Gemma 3n's MatFormer + Per-Layer-Embeddings
architecture built specifically for on-device. We chose **E4B** (effective
~4B params, ~4.98GB Q4_K_M) over E2B because voice mimicry needs the larger
model — our own Phase-0 notes rejected Gemma 2 2B as "too small to capture
nuanced voice." E4B fits the phone as easily as Qwen did but loads *fully*
onto the Metal GPU (no layer split), freeing room to raise context length.

### Approach: Base First, Voice Second

We split the work to de-risk it (decision graph node 64):

- **Milestone 1 (this session)**: get the *base* Gemma 4 E4B running on device.
  Proves the whole inference path — framework, chat template, GPU offload —
  before investing in a multi-hour LoRA train.
- **Milestone 2 (next)**: train the voice LoRA on Gemma 4 E4B with the existing
  Bluesky/Twitter data, fuse, convert to GGUF, redeploy.

### What Changed in Code (Milestone 1)

Gemma does not use ChatML. Its template is `<start_of_turn>user … <end_of_turn>`
/ `<start_of_turn>model`, with **no system role** — system text folds into the
first user turn. So:

- `ChatFormatting.swift`: added `formatGemmaConversation` + `foldSystemIntoFirstUser`
  alongside the existing Qwen ChatML functions (kept for rollback).
- `ModelDownload.swift`: `defaultModelInfo()` now returns `gemmaE4BModelInfo()`
  (unsloth `gemma-4-E4B-it-Q4_K_M.gguf`). Old Qwen info kept as
  `qwenFusedModelInfo()` for rollback. Text-only — mmproj is not downloaded.
- `LlamaCppEngine.swift`: `n_gpu_layers` 30 → 99 (offload all; E4B fits the GPU).
- `ChatViewModel` / `PostGenerationViewModel`: swapped to `formatGemmaConversation`
  and dropped Qwen's `/no_think` (Gemma 4 E4B is not a chain-of-thought model;
  the `<think>` stripping stays as a harmless no-op guard).
- Tests: +13 (Gemma formatter suite + Qwen rollback). 196 passing.

### The Long Pole: the xcframework

`Frameworks/llama.xcframework` is not in git (too big) and was absent from the
working copy. It must be rebuilt from a llama.cpp recent enough to know the
Gemma 4 graph — confirmed present: current llama.cpp ships `src/models/gemma4.cpp`.
Building fresh via `build-xcframework.sh` and the 4.98GB GGUF download were both
kicked off in parallel while the Swift changes landed.

### What's Next (Milestone 1 finish)

1. Drop the freshly built `llama.xcframework` into `Frameworks/`.
2. `xcodegen generate`, build for device, install to iPhone 17 Pro (`bobdawg`).
3. Copy `gemma-4-E4B-it-Q4_K_M.gguf` into the app's Documents dir; launch & verify.
4. Then Milestone 2: the voice LoRA.
