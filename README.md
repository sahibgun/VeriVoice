# VeriVoice — Voice-Powered Enterprise Knowledge & Decision Agent

Full-stack implementation of the **VeriVoice** Master PRD (`v1.0` + `v1.1` refinement architecture) and Stitch visual design system (`VeriVoice Kinetic Precision`).

## Architecture Overview

- **`backend/` (Node.js + TypeScript + Express + WebSocket + `@google/genai`)**:
  - **Multi-Agent Gemini Orchestrator**:
    - **Intent Router & Two-Speed Latency Masker** (`src/services/voiceOrchestrator.ts`): Immediate `<750ms` acknowledgment + asynchronous deep tool execution + `<250ms` WebSocket barge-in cancellation (`/ws/voice`).
    - **Code-to-Business Verification Agent** (`src/services/auditEngine.ts`): Audits GitHub PR diffs & review comments against Jira acceptance criteria (`Verified`, `Partial`, `Mismatch`, `Unlinked`, `NeedsReview`), handles large-PR diff truncation (skipping generated/lockfiles), unlinked-PR keyword search, neutral non-accusatory wording, and mandatory PR-diff caveats.
    - **Institutional Memory & Citation Engine** (`src/services/memoryEngine.ts`): Cross-silo chronological timeline & Q&A across Jira, GitHub, Email, and MOMs with strict **No-Citation-No-Claim** post-processing and prompt-injection isolation (`src/services/promptGuard.ts`).
    - **Voice Note MOM & Action Extractor** (`src/services/momEngine.ts`): Converts unstructured voice/text dictation into structured Markdown MOMs + JSON-structured `PendingActionDraft` payloads with Project Glossary biasing (up to 100 terms).
    - **Human-in-the-Loop Write Executor** (`src/services/writeExecutor.ts`): Enforces explicit human confirmation, inline editing, UUID idempotency keys (preventing duplicate Jira tickets), Save-as-Draft-only email guardrail, and 5-second soft-discard Undo.
    - **Multi-Audience Report Generator** (`src/services/reportGenerator.ts`): Generates cited `Executive`, `Client`, and `Sprint` briefs.
  - **Enterprise Auth & Source-Level RBAC** (`src/middleware/auth.ts`, `src/middleware/rbac.ts`): Provisioned SSO personas (`PM`, `PgM`, `TPM`, `Executive`, `Admin`), zero-leak repository & mailbox ACL checks, and immediate WebSocket termination on SSO revocation.
  - *Note on Runtime*: Implemented in Node.js/TypeScript using the official Google `@google/genai` SDK so it compiles, runs, and passes automated tests directly in environments with Node.js + Flutter installed. Supports `GEMINI_API_KEY` for live Gemini 2.5 Flash/Pro calls and falls back cleanly to a grounded deterministic engine when offline or unconfigured.

- **`frontend/` (Flutter + Riverpod + Material 3 + `pdf`/`printing` + `web_socket_channel`)**:
  - **Responsive Desktop & Mobile Companion UI** matching the Stitch HTML designs and `design_system.md` tokens (`#1F108E` / `#3730A3` Indigo, `#F8F9FF` Surface, `Inter` + `JetBrains Mono`).
  - **Screens**:
    - `SC-01` Corporate SSO Login (`lib/screens/sso_login_screen.dart`)
    - `SC-02` Inherited Connector & Audio Privacy Onboarding (`lib/screens/onboarding_screen.dart`)
    - `SC-03` Voice Hub with Push-to-Talk, Web Speech API / TTS bridge, Barge-In interrupt, Auto-Mute without Headset privacy routing, & Silent Text fallback (`lib/screens/voice_hub_screen.dart`, `lib/widgets/voice_console_bar.dart`)
    - `SC-04` Sprint Audits Dashboard with 4-stage pipeline steppers & Sticky Action Items Sidebar (`lib/screens/sprint_audits_screen.dart`)
    - `SC-05` Task Detail Verification (`PROJ-412` AC-by-AC breakdown, code/diff modal, thumbs up/down feedback, linked decision history) (`lib/screens/story_detail_screen.dart`)
    - `SC-06` Project Memory & Chronological Decision Timeline (`lib/screens/project_memory_screen.dart`)
    - `SC-07` & `SC-08` Notes, Pending Approvals, Saved MOMs & Multi-Audience Report Builder with PDF Export (`lib/screens/notes_reports_screen.dart`)
    - `SC-09` Settings, Commute Mode, Auto-Mute Privacy, Project Glossary & JSON Export (`lib/screens/settings_screen.dart`)
    - `SC-12` Web Admin Connector, RBAC Audit Logs, SSO Revocation & Pod COGS Console (`lib/screens/admin_console_screen.dart`)

## Running Locally

### 1. Start the Backend
```bash
cd backend
npm install
# Optional: copy .env.example to .env and set GEMINI_API_KEY=...
npm run dev
```
The API server starts on `http://localhost:8080` and WebSocket voice stream at `ws://localhost:8080/ws/voice`.

### 2. Run Backend Tests
```bash
cd backend
npm run build
npm test
```

### 3. Run the Flutter Frontend
```bash
cd frontend
flutter pub get
flutter run -d chrome
```

### 4. Run Flutter Verification
```bash
cd frontend
flutter analyze
flutter test
flutter build web
```
