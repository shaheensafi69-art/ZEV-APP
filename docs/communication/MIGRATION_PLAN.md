# ZEV Communication Engine — Phased Migration Plan
**Document:** `MIGRATION_PLAN.md`  
**Phase:** Phase 1 (Audit & Baselining)  
**Strategy:** Additive, non-destructive phased migration with zero downtime

---

## 1. Migration Principles

1. **Zero Downtime & Zero Regression:**
   Existing calling and Live broadcasting systems must remain 100% operational throughout all phases. No working file may be deleted or modified in a breaking manner.
2. **Abstracted Media Layer:**
   The UI (`CallScreen`) must interface with an abstract interface (`IZevMediaEngine`), never directly coupling to Agora SDK or WebRTC APIs.
3. **Parallel Testing:**
   New media engines must be evaluated via an internal feature flag (`communication_engine_mode: 'agora' | 'webrtc_p2p' | 'sfu'`) before general release.

---

## 2. Phased Roadmap Overview

```mermaid
flowchart LR
    Phase0["Phase 0 / 1\nAudit & Discovery\n(COMPLETED)"]
    Phase2["Phase 2\nAgora RTC\nOptimization & Pre-warm"]
    Phase3["Phase 3\nP2P WebRTC Engine\n(1-to-1 Calls)"]
    Phase4["Phase 4\nSFU Engine\n(Group Calls & Live)"]
    Phase5["Phase 5\nHardening & Final Cutover"]

    Phase0 --> Phase2
    Phase2 --> Phase3
    Phase3 --> Phase4
    Phase4 --> Phase5
```

---

## 3. Phase Details & Deliverables

### Phase 0 & 1 — Comprehensive Audit & Baseline (Completed)
- Produce all 6 audit documents inside `docs/communication/`.
- Identify root causes of latency.
- Map all Agora dependencies and establish the performance baseline.

### Phase 2 — Agora RTC Engine Optimization & Pipelining
- **Goal:** Cut calling delay in the existing Agora infrastructure from 8s down to < 2.0s without changing third-party providers.
- **Tasks:**
  1. Implement RTC Engine pre-warming upon incoming ringing.
  2. Implement speculative token pre-fetching during ringing phase.
  3. Pre-start camera preview immediately on both caller and receiver screens.
  4. Optimize VideoEncoderConfiguration for Web (1280x720) and Mobile (720x1280) with dynamic bitrate allocation.
  5. Configure audio scenario to `AudioScenarioType.audioScenarioGameStreaming` / `audioScenarioChatRoom` with hardware AEC.

### Phase 3 — Independent P2P WebRTC Engine for 1-to-1 Calls
- **Goal:** Introduce independent WebRTC P2P engine with zero third-party SDK dependencies for direct calls.
- **Tasks:**
  1. Define `IZevMediaEngine` abstract interface.
  2. Implement `ZevWebRtcEngine` using `flutter_webrtc`.
  3. Build Coturn STUN/TURN infrastructure for NAT traversal.
  4. Implement WebSocket signaling via Supabase Realtime / dedicated gateway.
  5. Real-device testing (iOS, Android, Web) under diverse network conditions (Wi-Fi, 4G, 5G).

### Phase 4 — SFU Media Server for Group Calling & Native Live
- **Goal:** Scale beyond 2 participants and build a native Live broadcasting pipeline.
- **Tasks:**
  1. Deploy SFU media server (LiveKit / Mediasoup).
  2. Multi-participant audio/video mixing and simulcast (High, Medium, Low quality layers).
  3. Seamless co-host and PK Battle switching.
  4. Integration with ZEV Coin and Gift transactions.

### Phase 5 — Production Hardening & OS Native Call Services
- **Goal:** Production-grade calling experience matching WhatsApp/Telegram.
- **Tasks:**
  1. Apple CallKit & PushKit integration for iOS lock-screen incoming calls.
  2. Android ConnectionService & TelecomManager for native phone dialer integration.
  3. Wi-Fi to cellular seamless handover with zero dropped audio.
  4. Stress testing, battery consumption profiling, and telemetry reporting.
