# MyMeBot

An iOS app that runs a fine-tuned LLM entirely on-device to generate social media posts in your own voice and style. No cloud APIs, no data leaving your phone. Your AI avatar lives in your pocket.

## What It Does

MyMeBot takes your existing social media posts (from Bluesky or Twitter), fine-tunes a language model to write like you, then runs that model locally on your iPhone to generate new posts on demand. The entire pipeline — from training data preparation to on-device inference — is designed to run without any server infrastructure.

**Current state**: Functional iOS app running **Gemma 4 E4B** (instruction-tuned, ~4.98GB Q4_K_M) on iPhone 17 Pro with full Metal GPU offload and a 16K context window. Chat, one-tap post generation, Markdown rendering, post validation, and history tracking via SwiftData are all working. The base model runs end-to-end on device; the user's **voice LoRA** is the next milestone (see [Roadmap](#roadmap)).

**Why Gemma 4 E4B**: The project previously shipped a fused Qwen3-8B model, but it only fit an 8GB iPhone by spilling 7 of 37 layers to memory-mapped CPU and capping context at 512 tokens. Gemma 4's edge variants (E2B / E4B) inherit Gemma 3n's MatFormer + Per-Layer-Embeddings architecture built specifically for on-device inference. E4B (~4B effective parameters) loads *fully* onto the Metal GPU with no layer split, which freed enough memory to raise the context window from 512 to 16,384 tokens.

---

## Architecture

### Functional Core, Imperative Shell

The project follows a strict separation between pure logic and side effects:

```
MyMeBotCore (SPM Library)          App Target (iOS)
┌──────────────────────────┐      ┌──────────────────────────┐
│  Pure functions only     │      │  SwiftUI views           │
│  No UIKit/SwiftUI        │      │  URLSession networking   │
│  No file I/O             │      │  llama.cpp inference     │
│  No network calls        │      │  SwiftData persistence   │
│  236 tests, <1s runtime  │      │  Metal GPU acceleration  │
└──────────────────────────┘      └──────────────────────────┘
```

**Why this matters**: Every piece of business logic — prompt formatting, post validation, training data preparation, scheduling constraints, AT Protocol request building — is a pure function that takes inputs and returns outputs. No mocks needed for 90% of the test suite. Tests run in milliseconds, not minutes.

### Module Structure

```
Sources/MyMeBotCore/           # Pure logic library (zero UIKit imports)
  ├── Models.swift             # Value types: InferenceConfig, ProcessedPost, UserProfile, etc.
  ├── LLMEngine.swift          # LLMEngine protocol + MockLLMEngine
  ├── PostGeneration.swift     # Prompt formatting, validation, cleaning, AT Protocol records
  ├── ChatFormatting.swift     # Gemma chat template, output cleaning, context windowing
  ├── MarkdownBlocks.swift     # Markdown block segmenter for chat rendering
  ├── DataPipeline.swift       # Bluesky/Twitter parsing, ChatML export, training pairs
  ├── BlueskyClient.swift      # BlueskyClient protocol + AT Protocol client
  ├── ATProtoRequests.swift    # Pure request builders + response parsers
  ├── Scheduling.swift         # Posting windows, rate limits, intent responses
  └── ModelDownload.swift      # Download state machine, model info, progress formatting

App/                           # iOS app target (imperative shell)
  ├── MyMeBotApp.swift         # @main entry point, SwiftData container
  ├── Models/
  │   └── SavedPost.swift      # SwiftData model for post history with ratings
  ├── Services/
  │   ├── LlamaCppEngine.swift # Real llama.cpp inference (Metal GPU, all layers, Gemma stops)
  │   ├── ModelManager.swift   # Inference coordination, serial dispatch queue
  │   └── ModelDownloadService.swift  # URLSessionDownloadTask for ~5GB model
  ├── ViewModels/
  │   ├── ChatViewModel.swift  # Conversation history, Gemma formatting, retry, windowing
  │   ├── PostGenerationViewModel.swift  # Post generation with voice training prompt
  │   └── ImportViewModel.swift         # Training data import
  └── Views/
      ├── ContentView.swift       # Tab-based navigation (Chat, Post, Import, Settings)
      ├── ChatView.swift          # Message bubbles, Markdown rendering, keyboard handling
      ├── MarkdownView.swift      # SwiftUI renderer for segmented Markdown blocks
      ├── GeneratePostView.swift  # One-tap post generation with save-to-history
      ├── PostHistoryView.swift   # Saved posts with good/not-good ratings
      ├── ModelDownloadView.swift # Download progress, retry logic
      ├── SettingsView.swift      # LoRA adapter toggle, preferences
      └── ImportDataView.swift    # JSONL/adapter file import

Tests/MyMeBotCoreTests/        # 236 tests
  ├── ModelsTests.swift
  ├── DataPipelineTests.swift
  ├── TrainingPipelineTests.swift
  ├── PostGenerationTests.swift
  ├── ChatFormattingTests.swift
  ├── MarkdownBlocksTests.swift
  ├── SchedulingTests.swift
  ├── IntentResponseTests.swift
  ├── ModelDownloadTests.swift
  ├── ATProtoParserTests.swift
  ├── ATProtoTests.swift
  └── IntegrationTests.swift
```

---

## The Model

### Gemma 4 E4B (instruction-tuned, Q4_K_M)

The app runs Google's **Gemma 4 E4B** — an edge variant released 2026-04-02, built on the Gemma 3n MatFormer + Per-Layer-Embeddings (PLE) architecture designed for on-device inference:

| Property | Value |
|----------|-------|
| Architecture | Gemma 4 E4B (MatFormer + PLE, ~4B effective params) |
| Quantization | Q4_K_M (4-bit, mixed precision) |
| File size | ~4.98 GB |
| Context window | 16,384 tokens |
| GPU layers | All (`n_gpu_layers = 99`, clamped to the model's ~42) |
| CPU layers | None — fully GPU-resident |
| Native context | 128K (capped at 16K on-device for KV-cache budget) |
| Source | [unsloth/gemma-4-E4B-it-GGUF](https://huggingface.co/unsloth/gemma-4-E4B-it-GGUF) |

The model file is downloaded directly as a pre-quantized GGUF — no local conversion step is needed for the base model. (The fused voice model in Milestone 2 will reintroduce a conversion pipeline; see [Roadmap](#roadmap).)

### Why E4B and Not E2B

Voice mimicry needs a larger model. Our own Phase-0 evaluation rejected Gemma 2 2B as "too small to capture nuanced voice/style patterns," so the E2B variant (~2B effective) was ruled out for the same reason. E4B fits the 8GB iPhone 17 Pro as easily as the old Qwen3-8B did, but loads *fully* onto the Metal GPU instead of splitting layers to CPU.

### Why the Context Window Could Grow to 16K

Gemma 4 supports 128K tokens natively; on-device the real limit is KV-cache memory. A 16K window costs roughly 483 MB (F16) on top of the ~5GB weights — comfortable in the 8GB budget. It stays cheap because Gemma's 5:1 sliding-window attention caps 35 of 42 layers at a fixed 512-token window (~35 MB); only the 7 global layers scale with `n_ctx`. The old Qwen3-8B, by contrast, was stuck at a 512-token window because every layer's KV cache scaled with context.

---

## On-Device Inference

### Metal GPU Acceleration

The app uses [llama.cpp](https://github.com/ggml-org/llama.cpp) via the [llama.swift](https://github.com/mattt/llama.swift) xcframework for inference. Key configuration:

```swift
// Model loading
modelParams.use_mmap = true        // Memory-map weights from the GGUF file
modelParams.n_gpu_layers = 99      // Offload all layers to Metal (clamped to ~42)

// Context
ctxParams.n_ctx = 16384            // Context window (tokens)
ctxParams.n_batch = 512            // Batch size for prompt processing
ctxParams.flash_attn_type = LLAMA_FLASH_ATTN_TYPE_DISABLED  // Stability
```

### Memory Management

The iPhone 17 Pro has 8 GB of RAM. iOS typically allows 4-6 GB for foreground apps depending on system load. Because Gemma 4 E4B fits the GPU entirely, there's no layer split to balance — all ~42 layers run on Metal:

- **GPU (Metal)**: ~5 GB for model weights
- **KV cache**: ~483 MB (F16) for the 16K context, kept small by Gemma's 5:1 sliding-window attention
- **App overhead**: Swift runtime, SwiftUI, SwiftData

This is the key win over the previous Qwen3-8B setup, which had to spill 7 of 37 layers to memory-mapped CPU and cap context at 512 tokens to fit. Gemma's edge architecture trades nothing for the full GPU residency and the 32× larger window.

### Sampling Configuration

For post generation (trained voice):
```swift
InferenceConfig(
    temperature: 0.95,    // High creativity for varied posts
    topP: 0.9,            // Nucleus sampling
    maxTokens: 280,       // Bluesky's ~300 char limit
    repeatPenalty: 1.1     // Avoid repetitive phrasing
)
```

For general chat:
```swift
InferenceConfig(
    temperature: 0.7,     // More focused responses
    topP: 0.9,
    maxTokens: 512,
    repeatPenalty: 1.1
)
```

### KV Cache Management

Each generation starts by clearing the KV cache to prevent context leakage between independent requests:

```swift
guard let memory = llama_get_memory(context) else {
    throw LlamaCppError.generationFailed("Failed to get memory handle")
}
llama_memory_clear(memory, true)
```

The random sampling seed uses `UInt32.random(in: 0...UInt32.max)` instead of a timestamp-based seed to ensure different outputs on consecutive generations.

### Gemma Turn-Stop Handling

Gemma's chat template ends a turn with `<end_of_turn>`. The engine watches the decoded tail for the model's stop tokens and trims any partial Gemma control markup that leaks into the raw stream (`gemmaStopRange`), so generation halts cleanly at the turn boundary rather than running on into a hallucinated next turn.

---

## Post Generation Pipeline

Every generated post passes through a multi-stage processing pipeline, implemented entirely as composable pure functions:

```
User taps "Generate"
    │
    ▼
Format Gemma prompt (<start_of_turn>user … training prompt + topic)
    │
    ▼
LLM inference (Gemma 4 E4B on Metal GPU)
    │
    ▼
Clean Gemma output (truncate at turn boundary, strip control tokens,
                    drop echoed "model" role label)
    │
    ▼
Strip emoji (defense-in-depth, also instructed in prompt)
    │
    ▼
Strip hashtags (defense-in-depth, also instructed in prompt)
    │
    ▼
Trim whitespace
    │
    ▼
Validate (empty? too long? valid?)
    │
    ▼
Build AT Protocol record (ISO 8601 timestamp)
    │
    ▼
Auto-post decision (settings + validation)
    │
    ▼
Display to user with save-to-history option
```

Gemma 4 E4B is not a chain-of-thought model, so there is no `<think>` reasoning block to strip. The old Qwen `stripThinkingTags` step remains in the pipeline as a harmless no-op guard. The Gemma-specific cleaning — `cleanGemmaOutput` — composes turn-boundary truncation, control-token stripping (`<start_of_turn>`, `<end_of_turn>`, etc.), and a leading-`model`-label strip, and is idempotent.

### Post Constraints

The prompt explicitly instructs: "Never use emoji. Never use hashtags." As defense-in-depth, the pipeline also strips emoji and hashtags from the output programmatically. The emoji stripper uses Unicode scalar properties (`isEmoji` with ASCII exemption for basic punctuation). The hashtag stripper uses `NSRegularExpression` to remove `#word` patterns.

### Post Validation

```swift
public enum PostValidation: Equatable, Sendable {
    case valid                                          // Under 300 chars, non-empty
    case tooLong(characterCount: Int, limit: Int)       // Over limit (preserved, not truncated)
    case empty                                          // Whitespace-only or blank
    case containsProhibitedContent(reason: String)      // Future: content filtering
}
```

Posts that exceed Bluesky's 300-character limit are **preserved as-is** with a `.tooLong` validation status, rather than silently truncated. The user sees the full text with a warning badge and can choose to edit before posting.

---

## Post History & Ratings

Generated posts are persisted via SwiftData with a rating system for training data curation:

```swift
@Model
final class SavedPost {
    var text: String           // The generated post text
    var topic: String?         // Optional topic used for generation
    var generatedAt: Date      // When the LLM produced it
    var savedAt: Date          // When the user saved it
    var ratingValue: Int       // 0=unrated, 1=good, 2=notGood
}
```

The rating system (thumbs up / thumbs down) serves a dual purpose:
1. **Immediate feedback** — users can quickly curate which posts represent their voice well
2. **Future training data** — good-rated posts can be fed back into LoRA training to improve the model over time

---

## Training Data Pipeline

### From Social Media Export to Training JSONL

The pipeline converts raw social media posts into ChatML-formatted JSONL for LoRA fine-tuning:

```
Bluesky JSON export  ──┐
                       ├──▶ [RawPost] ──▶ clean ──▶ filter URLs ──▶ split train/eval
Twitter JSON archive ──┘                                                    │
                                                                           ▼
                                                              ChatML JSONL output
```

**Cleaning rules:**
- Minimum 10 characters
- Strip reposts
- Remove URL-heavy posts (>50% URL content)
- Trim whitespace

**ChatML format** (matching mlx_lm.lora's expected input):
```json
{"messages": [
  {"role": "user", "content": "Write a short social media post..."},
  {"role": "assistant", "content": "The actual post text"}
]}
```

### Training Configuration

The LoRA training runs on a Mac using MLX. These hyperparameters were proven out on the earlier Qwen models and carry forward to the Gemma 4 E4B voice LoRA (Milestone 2):

```swift
LoRAConfig(
    modelName: "google/gemma-4-E4B-it",  // base for the voice LoRA (Milestone 2)
    rank: 8,                      // LoRA rank
    scale: 20.0,                  // LoRA alpha/scaling
    dropout: 0.0,
    iterations: 25000,            // Long training for voice capture
    learningRate: 1e-5,           // Conservative for fine-tuning
    batchSize: 1,
    gradAccumulationSteps: 8,     // Effective batch size of 8
    maxSeqLength: 256,
    evalRatio: 0.05               // 5% held out for evaluation
)
```

> **Note:** The app currently runs the **base** instruction-tuned Gemma 4 E4B. The voice LoRA — training on the user's Bluesky/Twitter export, fusing, converting to GGUF, and redeploying — is the next milestone. Post generation today uses the base model with the voice training prompt format, which the LoRA will reinforce.

---

## AT Protocol / Bluesky Integration

The app includes a full AT Protocol client for posting to Bluesky:

### Pure Request Builders

All network request construction is done via pure functions that return `URLRequest` objects:

```swift
buildCreateSessionRequest(credentials:pdsURL:)  → URLRequest   // Login
buildCreatePostRequest(session:record:pdsURL:)   → URLRequest   // Create post
buildFetchPostsRequest(session:handle:...)        → URLRequest   // Fetch feed
```

### Pure Response Parsers

Similarly, response parsing is pure `Data → Result`:

```swift
parseSessionResponse(data:)     → ATProtoSession   // DID, handle, JWTs
parseCreatePostResponse(data:)  → PostRef           // URI, CID
parseFetchPostsResponse(data:)  → PostsPage         // Posts + cursor
```

### Protocol-Oriented Design

```swift
public protocol BlueskyClient: Sendable {
    func fetchPosts(handle: String, cursor: String?) async throws -> PostsPage
    func createPost(text: String) async throws -> PostRef
}
```

`ATProtoBlueskyClient` is the real implementation; `MockBlueskyClient` is used in tests. The real client delegates all request construction and response parsing to the pure functions above.

---

## Scheduling System

The scheduling system controls when posts are generated and published, designed for integration with iOS App Intents and Shortcuts:

### Constraints (All Composable Pure Functions)

```swift
// Time window: only post between 9 AM and 10 PM
isWithinPostingWindow(date:config:calendar:) → Bool

// Cooldown: at least 2 hours between posts
hasMinimumInterval(since:now:config:) → Bool

// Rate limit: max 3 posts per day
isUnderDailyLimit(postsToday:config:) → Bool

// Master decision: composes all constraints
shouldGenerateNow(date:lastPostDate:postsToday:config:calendar:) → Bool

// Next opportunity: when to try again
nextPostTime(after:config:calendar:) → Date?
```

### Configuration

```swift
ScheduleConfig(
    postsPerDay: 3,                // Daily limit
    earliestHour: 9,               // Don't post before 9 AM
    latestHour: 22,                // Don't post after 10 PM
    minimumIntervalMinutes: 120,   // 2-hour cooldown
    jitterMinutes: 30              // Randomize timing
)
```

---

## iOS App

### Tab-Based Interface

The app has four tabs:

1. **Chat** — Free-form conversation with the model. Messages are formatted with Gemma's `<start_of_turn>` chat template (no ChatML, no system role — system text folds into the first user turn). Replies render as Markdown via the Core block segmenter (see below). Long conversations are windowed to fit the 16K context, and a **Retry** affordance re-runs the last turn when the model returns empty output.

2. **Post** — One-tap post generation in the trained voice. Shows the generated text with validation status (character count, valid/too long/empty), a "Save to History" button, and a toolbar link to the post history view.

3. **Import** — Import training data (JSONL) or pre-trained LoRA adapters (GGUF) from the Files app.

4. **Settings** — LoRA adapter toggle, model info, preferences.

### Markdown Rendering in Chat

Gemma's instruction-tuned replies are Markdown-rich, so chat responses are rendered rather than shown as raw text. The parsing stays in the functional core: `segmentMarkdown()` in `MarkdownBlocks.swift` is a pure function that turns text into a `[MarkdownBlock]` array — headings, paragraphs, bullet lists, numbered lists, code blocks, and blockquotes. The imperative shell's `MarkdownView` maps those blocks to SwiftUI views. Because segmentation is pure, the entire Markdown parser is unit-tested without a simulator.

### Model Download

On first launch, the app downloads the GGUF model (~5 GB) to the Documents directory using `URLSessionDownloadTask`. The download supports resumption if interrupted and persists across app updates (Documents directory is preserved).

### Keyboard Handling

The chat interface includes three keyboard dismissal mechanisms:
- **Interactive scroll** — dragging the message list dismisses the keyboard progressively
- **Tap to dismiss** — tapping the message area dismisses the keyboard
- **Done button** — a toolbar button above the keyboard for explicit dismissal

This ensures the tab bar remains accessible even with the keyboard open.

---

## Development Setup

### Prerequisites

- Xcode 16+ with iOS 18 SDK
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- [SwiftLint](https://github.com/realm/SwiftLint) (`brew install swiftlint`)
- [SwiftFormat](https://github.com/nicklockwood/SwiftFormat) (`brew install swiftformat`)
- iPhone with arm64 (llama.swift xcframework has no simulator slice)
- The `llama.xcframework` in `Frameworks/` (not checked into git due to size)

### Building

```bash
# Generate Xcode project from project.yml
xcodegen generate

# Run tests (pure logic, no device needed)
swift test

# Build for device
xcodebuild -project MyMeBot.xcodeproj -scheme MyMeBotApp -destination 'generic/platform=iOS' build
```

### Code Quality

The project enforces strict code quality via pre-commit hooks:

- **SwiftLint** — strict mode with 36 opt-in rules. Enforces function body length (40 lines warning, 80 error), cyclomatic complexity (10/20), no force unwrapping, identifier naming (2-60 chars), and more.
- **SwiftFormat** — consistent formatting with 120-char line width, alphabetized imports, before-first wrapping for arguments/collections/parameters.
- **Pre-commit hooks** — both tools run automatically on `git commit`, blocking commits that don't pass.

### Deploying to Device

```bash
# Install to connected iPhone
xcrun devicectl device install app --device <DEVICE_UUID> path/to/MyMeBotApp.app

# Copy model file to app's Documents directory
xcrun devicectl device copy to \
  --device <DEVICE_UUID> \
  --domain-type appDataContainer \
  --domain-identifier com.mymebot.app \
  --source gemma-4-E4B-it-Q4_K_M.gguf \
  --destination Documents/gemma-4-E4B-it-Q4_K_M.gguf

# Launch with console output
xcrun devicectl device process launch --device <DEVICE_UUID> --console com.mymebot.app
```

> **Framework note:** `Frameworks/llama.xcframework` is not checked into git (too large). It must be built from a llama.cpp recent enough to know the Gemma 4 graph (verify `src/models/gemma4.cpp` exists) using llama.cpp's `build-xcframework.sh`.

### Getting the Model

The base model is a pre-quantized GGUF you download directly — no conversion needed:

```bash
# Base Gemma 4 E4B, instruction-tuned, Q4_K_M (~4.98 GB)
wget https://huggingface.co/unsloth/gemma-4-E4B-it-GGUF/resolve/main/gemma-4-E4B-it-Q4_K_M.gguf
```

The app also downloads this automatically on first launch. The text-only weights are used — the multimodal `mmproj` projector is not downloaded.

The **voice LoRA** (Milestone 2) will reintroduce a conversion pipeline: train with `mlx_lm.lora`, fuse into the base, then convert MLX → GGUF via [llama.cpp](https://github.com/ggml-org/llama.cpp)'s `convert_hf_to_gguf.py` and `llama-quantize` (with [MLX](https://github.com/ml-explore/mlx) for dequantization).

---

## Decision Tracking

The project uses [deciduous](https://github.com/bg-write/deciduous) to track every architectural decision, implementation choice, and outcome in a queryable graph:

```
Types: goals, options, decisions, actions, outcomes, observations
```

The decision graph enforces a strict flow rule:

```
goal → options → decisions → actions → outcomes
```

Goals lead to options (not decisions). You explore alternatives first, then decide. This mirrors how good engineering works — evaluate before committing. The graph is viewable via `deciduous tui` or the web viewer at the GitHub Pages deployment.

Every git commit is linked to its corresponding action/outcome node in the graph via `--commit HEAD`, creating a bidirectional mapping between code changes and the reasoning behind them.

---

## Test Coverage

**236 tests**, all passing in under 1 second:

| Area | What's Tested |
|------|---------------|
| Models & Types | InferenceConfig defaults, type equality, Codable conformance |
| Data Pipeline | Bluesky/Twitter parsing, post cleaning, ChatML serialization, dataset splitting |
| Post Generation | Prompt formatting, validation, truncation, emoji/hashtag stripping, auto-post logic |
| Chat Formatting | Gemma `<start_of_turn>` template, system-fold-into-first-user, output cleaning, context windowing (+ retained Qwen ChatML for rollback) |
| Markdown | Block segmentation: headings, paragraphs, bullet/numbered lists, code blocks, blockquotes |
| AT Protocol | Request builders, response parsers, session types, error handling |
| Scheduling | Posting windows, intervals, daily limits, intent responses, notifications |
| Model Download | File paths, progress formatting, file sizes, download state |
| Integration | End-to-end pipeline composition, mock engine tests |

### Testing Philosophy

The test suite focuses on **composition over isolation**. Individual function tests exist, but the valuable tests verify that functions compose correctly:

```swift
// This test verifies the FULL pipeline: strip thinking → clean → validate → build record → auto-post
@Test("Full pipeline with mock engine")
func fullPipelineWithMock() async throws {
    let engine = MockLLMEngine(response: "<think>hmm</think>Swift is awesome")
    let raw = try await engine.generate(prompt: "test", config: InferenceConfig())
    let result = processLLMOutput(raw: raw, settings: PostSettings(autoPostEnabled: true))
    #expect(result.post.text == "Swift is awesome")
    #expect(result.shouldPost == true)
    #expect(result.record.text == "Swift is awesome")
}
```

---

## Project History

The project was built incrementally across six phases, then migrated to Gemma 4 E4B:

| Phase | Name | Status | Tests |
|-------|------|--------|-------|
| 0 | Quality Infrastructure | Complete | 45 |
| 1 | Model Setup + Inference | Complete | 45 |
| 2 | LoRA Training Pipeline | Complete | 65 |
| 3 | Device Integration | Complete | 122 |
| 4 | Scheduling | Complete | 151 |
| 5 | iOS App | Complete | 183 |
| 6 | Gemma 4 E4B Migration | In Progress | 236 |

Phases 0–5 built the app on Qwen3 (4B base, then an 8B fused voice model). Phase 6 swapped the on-device model to Gemma 4 E4B for full GPU residency and a 16K context window, overhauled chat for Gemma's template, and added Markdown rendering. The Qwen formatting code is retained behind rollback functions.

See [THE_STORY_SO_FAR.md](THE_STORY_SO_FAR.md) for the full narrative, including all the dead ends, bugs caught, and architectural decisions made along the way.

---

## Roadmap

**Milestone 1 — Base Gemma 4 E4B on device** (in progress): prove the full inference path — framework, Gemma chat template, full GPU offload — with the base instruction-tuned model. The remaining step is dropping a freshly built `llama.xcframework` (from a llama.cpp recent enough to know the Gemma 4 graph, `src/models/gemma4.cpp`) into `Frameworks/`, then building and verifying on device.

**Milestone 2 — Voice LoRA on Gemma 4 E4B** (next): train the voice adapter on the user's Bluesky/Twitter data using the proven hyperparameters, fuse it into the base weights, convert to GGUF, and redeploy. This is when post generation moves from base model to trained voice.

**Beyond**: wire up live Bluesky posting via `ATProtoBlueskyClient`, activate the scheduling system through App Intents / Shortcuts, and turn the rating system into a feedback loop that curates future training data.

---

## Tech Stack

| Component | Technology |
|-----------|------------|
| Language | Swift 6.0 |
| Platforms | iOS 18+, macOS 15+ |
| UI Framework | SwiftUI |
| Persistence | SwiftData |
| Inference | llama.cpp via [llama.swift](https://github.com/mattt/llama.swift) |
| GPU | Metal (Apple A19 Pro) |
| Model | Gemma 4 E4B Q4_K_M (instruction-tuned; voice LoRA next) |
| Training | MLX LoRA (runs on Mac) |
| Social API | AT Protocol (Bluesky) |
| Project Gen | XcodeGen |
| Linting | SwiftLint (strict) + SwiftFormat |
| Decision Tracking | deciduous |
| Package Manager | Swift Package Manager |

---

## License

This project is not currently published under an open-source license. The codebase is public for educational and reference purposes.
