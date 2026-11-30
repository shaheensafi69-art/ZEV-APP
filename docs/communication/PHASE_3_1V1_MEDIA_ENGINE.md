# ZEV Communication Engine — 1v1 Media Engine & Device Management (Phase 3)
**Project:** ZEV Communication Engine  
**Version:** 3.0.0 (Phase 3 — 1v1 Real-Time Media Engine Implementation)  
**Status:** Architecture & Implementation Blueprint  

---

## 1. Scope & Objectives

Phase 3 specifies the implementation of the dedicated 1v1 voice and video calling engine. The goal is sub-second connect time (<800ms between answering and bidirectional audio/video playback), crystal-clear voice processing, and zero audio device leaks.

---

## 2. Core Audio & Video Engine Specifications

### 2.1 Audio Processing Pipeline
- **Codec**: Opus (`audio/opus`) at 48kHz sampling rate, stereo encoding with DTX (Discontinuous Transmission) and in-band FEC (Forward Error Correction).
- **Acoustic Echo Cancellation (AEC)**: Hardware AEC enabled by default; software AEC3 fallback on Android models with deficient hardware DSP.
- **Noise Suppression (NS)**: Deep-learning noise suppression (RNNoise) combined with standard spectral subtraction to eliminate background street and fan noise.
- **Automatic Gain Control (AGC)**: Dynamic voice leveling targeting -16 dBFS speech output.
- **iOS Hardware Yellow Dot Prevention**: Audio recording tracks are initialized in disabled/suspended state until the user actively joins as an active speaker or answers a call (`enableLocalAudio(false)` / audio track muted at native layer).

### 2.2 Adaptive Video Pipeline (Simulcast & SVC)
- **Codecs**: H.264 Baseline/High Profile (hardware accelerated via Apple VideoToolbox and Android MediaCodec) with VP9/AV1 fallback for modern desktop browsers.
- **Simulcast Layers (1v1 Video)**:
  - **High**: 1280x720 @ 30fps (1,500 - 2,500 kbps) — Wi-Fi / 5G.
  - **Medium**: 640x360 @ 24fps (400 - 800 kbps) — 4G LTE.
  - **Low**: 320x180 @ 15fps (120 - 250 kbps) — 3G / Poor Cell Connection.
- **Bandwidth Probing & Congestion Control**: Google Congestion Control (GCC) via Transport-Wide Congestion Control (TWCC). When packet loss exceeds 12%, video resolution gracefully drops before audio quality degrades.

---

## 3. Device Management & Native Call Integration

### 3.1 Audio Route Management Matrix
- **Earpiece Mode**: Default for 1v1 voice calls when held near the ear (proximity sensor enabled).
- **Speakerphone Mode**: Default for 1v1 video calls and group calls; toggleable with single tap.
- **Bluetooth SCO / A2DP**: Auto-routing to connected AirPods, Galaxy Buds, or car audio systems, with dynamic fallbacks when Bluetooth disconnects.
- **Wired Headset**: Automatic detection via OS broadcast intents.

### 3.2 Operating System VoIP Call Integration
```
[ Incoming Call Signaling (WebSocket / Push) ]
                    │
       ┌────────────┴────────────┐
       ▼                         ▼
   [ iOS ]                   [ Android ]
PushKit (VoIP Push)      FCM High-Priority Data
       │                         │
CallKit Framework        Telecom ConnectionService
       │                         │
Native System UI Ring    Native Fullscreen System UI
(Lockscren, Banner)      (Ringtone + Heads-up notification)
       │                         │
User taps "Accept"       User taps "Accept"
       │                         │
Flutter App Launches     Flutter App Launches
Join Media Channel       Join Media Channel
(<600ms to Media Flow)   (<600ms to Media Flow)
```

---

## 4. Key Performance Targets (Phase 3)

| Metric | Target | Measurement Method |
| :--- | :--- | :--- |
| **Call Setup Time** | < 800ms | Time from SDP offer to first remote audio frame |
| **Mouth-to-Ear Latency** | < 150ms | Loopback timestamp differential over standard 4G |
| **Audio Jitter** | < 25ms | WebRTC statistics API (`jitter`) |
| **Packet Loss Tolerance** | Up to 35% without audio artifacts | Opus in-band FEC + NACK recovery |
| **Battery Drain (1 hr call)** | < 12% on iPhone 15 / Galaxy S23 | Hardware codec acceleration |
