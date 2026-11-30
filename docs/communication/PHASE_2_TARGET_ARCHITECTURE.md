# ZEV Communication Engine — Target Architecture & Media Engine Specs (Phase 2)
**Project:** ZEV Communication Engine  
**Version:** 2.0.0 (Phase 2 — Target Architecture Specification)  
**Status:** Approved Architecture Blueprint  

---

## 1. Architectural Vision

The target architecture transitions ZEV into an enterprise-grade real-time communication platform rivaling WhatsApp and Telegram. It establishes a multi-tiered media transport system combining:
1. **Low-Latency P2P WebRTC** for direct 1v1 calls when network topology allows (STUN reflexive candidates).
2. **Global SFU (Selective Forwarding Unit) Media Server Cluster** (LiveKit / mediasoup engine) for group calls, PK battles, multi-guest live rooms, and NAT-restricted P2P fallbacks.
3. **Decoupled High-Speed WebSocket Signaling Engine** (`zev-signaling-gateway`) with sub-50ms message round-trip time, eliminating database-polling bottlenecks.
4. **Resilient Hardware-Accelerated Audio Pipeline** supporting 48kHz Opus full-band stereo, AI-driven acoustic echo cancellation (AEC), noise suppression (WebRTC NS/RNNoise), and automatic gain control (AGC).
5. **Native Operating System Call Handlers**: Apple CallKit (`PKPushRegistry` VoIP Push) on iOS and Android Telecom `ConnectionService` on Android.

---

## 2. High-Level Target Architecture

```mermaid
flowchart TD
    subgraph Clients["ZEV Cross-Platform Clients"]
        iOS["iOS (Flutter + CallKit + PushKit)"]
        Android["Android (Flutter + ConnectionService)"]
        Web["Web (WASM + WebRTC AudioWorklet)"]
    end

    subgraph EdgeSignaling["ZEV Signaling Edge"]
        WS["Signaling Gateway (Node.js / Go WebSocket Cluster)"]
        RedisCluster[("Redis Cluster\nPresence & Pub/Sub")]
        PushRelay["Push Relay Service (APNs VoIP + FCM High-Priority)"]
    end

    subgraph MediaPlane["ZEV Real-Time Media Plane"]
        subgraph P2PLink["P2P Engine (1v1 Direct)"]
            ICE["Interactive Connectivity Establishment (ICE)"]
            STUN_TURN["Coturn Cluster (STUN/TURN over TLS 443)"]
        end
        
        subgraph SFULink["SFU Media Cluster (LiveKit / Mediasoup)"]
            SFUNode1["SFU Edge Node EU"]
            SFUNode2["SFU Edge Node US"]
            SFUNode3["SFU Edge Node ASIA"]
            MediaRouter["Dynamic Geo-DNS Media Router"]
        end
    end

    Clients <-->|WebSocket wss://| WS
    WS <--> RedisCluster
    WS --> PushRelay
    PushRelay -->|APNs VoIP| iOS
    PushRelay -->|FCM Data| Android

    Clients <-.->|Direct P2P DTLS-SRTP| Clients
    Clients <-->|P2P ICE/STUN/TURN| STUN_TURN
    Clients <-->|Selective Forwarding SRTP| SFULink
```

---

## 3. Technology Evaluation & Selection Matrix

| Criterion | Agora (Current) | Pure WebRTC P2P | Mediasoup SFU | LiveKit SFU (Target Choice) |
| :--- | :--- | :--- | :--- | :--- |
| **Vendor Dependency** | 100% Proprietary Vendor Lock-in | None (Open Source) | None (Self-Hosted Node/C++) | None (Open Source Go/Rust) |
| **1v1 Latency** | 200–400ms (via SD-RTN) | 50–120ms (Direct P2P) | 80–150ms | 60–120ms |
| **Group Calls (5+ Users)** | Expensive per-minute pricing | Unfeasible (N*(N-1) mesh) | High performance | High performance (Simulcast + Dynacast) |
| **Mobile Battery & CPU** | Moderate | Poor in groups | Low-to-Moderate | Very Low (Adaptive bandwidth management) |
| **Flutter SDK Maturity** | High | Community package | Partial bindings | Official Production-grade Flutter SDK |
| **Web Browser Support** | High (WASM) | Native WebRTC | Native WebRTC | Native WebRTC + WebAudio Worklets |
| **Self-Hosting Capability**| Impossible | Full | Full | Full (Docker/Kubernetes ready) |

---

## 4. Key Protocol Specifications

### 4.1 Signaling Protocol (JSON-RPC over Secure WebSocket)
- Endpoint: `wss://calls.zevapp.com/v1/signaling`
- Connection Authentication: JWT passed in subprotocol or `Authorization` header.
- Message Types:
  - `call:invite`: Caller sends SDP offer, media constraints (audio/video), and session UUID.
  - `call:ringing`: Callee signals phone is ringing.
  - `call:accept`: Callee returns SDP answer and ICE candidates.
  - `call:reject`: Callee declines with reason code (`busy`, `declined`, `unsupported`).
  - `call:ice_candidate`: Trickle ICE candidate exchange.
  - `call:leave`: Participant hangs up.

### 4.2 Network Fallback & Relay Chain
1. **Candidate Pair Priority 1 (Host/Local)**: Direct local network connection (LAN/Wi-Fi).
2. **Candidate Pair Priority 2 (Server Reflexive / STUN)**: Public IP exchange via `stun:stun.zevapp.com:3478`.
3. **Candidate Pair Priority 3 (TURN UDP)**: Relay via `turn:turn.zevapp.com:3478`.
4. **Candidate Pair Priority 4 (TURN TLS over Port 443)**: Firewalled network bypass mimicking HTTPS traffic.
5. **SFU Seamless Fallback**: If P2P ICE fails within 3.5 seconds, signaling transparently switches session to SFU room without dropping the call.
