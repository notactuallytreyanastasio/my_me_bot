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
- **PocketMonsterCore** — a library target with zero UIKit imports, fully testable without a simulator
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

1. **Swift Package** with `PocketMonsterCore` (pure logic) + `PocketMonsterCoreTests`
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

**Why a separate PocketMonsterCore library?** Two reasons: (1) it enforces the pure function discipline — if you try to import UIKit, the build fails; (2) it enables testing without a simulator, which means tests run in milliseconds, not minutes.

### What's Next

Phase 1: Integrate llama.cpp, download Qwen3-4B GGUF, and verify base model inference on device. This will be done on the `feature/model-setup` branch.
