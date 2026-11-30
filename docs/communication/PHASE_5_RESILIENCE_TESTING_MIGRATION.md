# ZEV Communication Engine — Resilience, Security & Migration (Phase 5)
**Project:** ZEV Communication Engine  
**Version:** 5.0.0 (Phase 5 — Quality, Resilience, Security & Zero-Downtime Migration)  
**Status:** Architecture & Implementation Blueprint  

---

## 1. Scope & Reliability Targets

Phase 5 ensures that the ZEV Communication Engine performs reliably across challenging real-world network conditions (e.g., weak Wi-Fi, tunnels, edge-of-cell 3G/4G), enforces zero-trust security standards, and executes a seamless zero-downtime migration from Agora to the target engine.

---

## 2. Network Resilience & Chaos Testing Matrix

| Network Condition | Simulation Parameter | Target User Experience | Recovery Mechanism |
| :--- | :--- | :--- | :--- |
| **High Packet Loss** | 30% - 40% random packet loss | Audio remains intelligible; video drops FPS before freezing | Opus In-band FEC, RED (Redundant Audio Data), NACK / RTX |
| **High Jitter** | 150ms - 250ms packet jitter | Continuous smooth playback without audio robotic artifacts | NetEQ dynamic adaptive jitter buffer |
| **Severe Congestion** | Bandwidth throttled to 64 kbps | Video automatically disabled; audio prioritized | GCC bandwidth estimator, silence suppression |
| **Network Handover** | Wi-Fi to 4G/5G switch | Connection sustained without call drop (<1.5s freeze) | ICE Restart with Trickle ICE, dual-homed media flow |
| **Firewalled NAT** | Strict Symmetric NAT | Seamless connection via secure relay | Auto-fallback to TURN over TLS Port 443 |

---

## 3. Real-Time Telemetry & Quality Monitoring

```mermaid
flowchart LR
    ClientEngine["Client WebRTC / RTC Engine"] -->|Stats every 2.5s| TelemetryCollector["ZEV Telemetry Collector"]
    TelemetryCollector --> MetricsStore[("ClickHouse / Prometheus")]
    MetricsStore --> Grafana["Real-Time Call Health Dashboard"]
    MetricsStore --> AnomalyAlerter["Automated Quality Alerting"]
```

### Key Tracked Metrics:
- **Audio Mean Opinion Score (MOS)**: Calculated continuously using E-model (Target: >= 4.1).
- **Round-Trip Time (RTT)**: Monitored per peer and per relay (Target: < 150ms).
- **Frame Rate (FPS) & Resolution**: Monitored for adaptive degradation smoothness.
- **Audio Levels & Voice Activity**: Validating microphone capture without hardware leaks.

---

## 4. End-to-End Security & Privacy Architecture

1. **Transport Encryption**: 100% of media packets are encrypted using DTLS 1.3 and SRTP (AES-GCM-256).
2. **Ephemeral Token Security**: Signaling and media access tokens are cryptographically signed (HMAC-SHA256) with a strictly enforced 60-minute maximum lifespan.
3. **No In-Flight Media Recording without Consent**: Media streams pass through the SFU memory buffer without disk persistence unless an authenticated host explicitly triggers recorded broadcast mode.
4. **Hardware Sandbox Protection**: Camera and microphone hardware access is strictly bound to active visible call widgets; leaving or backgrounding non-active streams releases hardware locks immediately.

---

## 5. Zero-Downtime Safe Migration Strategy

```
Phase A: Parallel Shadow Architecture (Current state)
[ Agora RTC Engine (Active Production) ] ◄── Users live & calling
[ ZEV WebRTC/LiveKit Engine (Staging / Canary) ] ◄── Internal testers

Phase B: Feature-Flagged 1v1 Calls (10% -> 50% -> 100%)
- Supabase remote config flags route 1v1 calls to new P2P/SFU engine.
- Instant rollback flag to Agora if MOS drops below 3.8.

Phase C: Group Calls & Audio Spaces Transition
- Group calls switched to self-hosted SFU cluster.
- Significant reduction in per-minute third-party vendor billing.

Phase D: Live Streaming & PK Battle Cutover
- Broadcast channels transitioned to hybrid SFU edge CDN.
- Decommissioning legacy Agora SDK dependencies from pubspec.yaml.
```
