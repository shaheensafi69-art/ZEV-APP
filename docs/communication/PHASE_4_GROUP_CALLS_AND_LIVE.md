# ZEV Communication Engine — Group Calls, SFU & Live Integration (Phase 4)
**Project:** ZEV Communication Engine  
**Version:** 4.0.0 (Phase 4 — Group Calling & Live Stage Architecture)  
**Status:** Architecture & Implementation Blueprint  

---

## 1. Scope & System Goals

Phase 4 scales the real-time communication platform from 1v1 sessions to:
1. **Multi-Party Group Voice & Video Calls**: Supporting up to 50 participants simultaneously.
2. **Selective Forwarding Unit (SFU) Architecture**: Optimizing client uplink and downlink bandwidth through dynamic track forwarding.
3. **Active Speaker Detection & Dominant Speaker Switching**: Audio energy calculation driving automated video layout prioritization.
4. **Live Stage & PK Battle Bridge**: Unifying ZEV Live broadcasting with interactive co-hosting and competitive PK matching.

---

## 2. Multi-Party Group Architecture via SFU

```mermaid
flowchart TD
    subgraph Broadcasters["Active Broadcasters (Up to 9 on screen)"]
        P1["Participant 1 (Audio + Video)"]
        P2["Participant 2 (Audio + Video)"]
        P3["Participant 3 (Audio + Video)"]
    end

    subgraph Listeners["Audience / Passive Members (Up to 41)"]
        L1["Participant 4 (Audio only / Muted)"]
        L2["Participant 5..50 (Subscribers)"]
    end

    subgraph SFUServer["ZEV SFU Media Engine"]
        VRouter["Dynamic Video Router (Dynacast)"]
        AudioMixer["Server-side Audio Level Detector"]
        SimulcastMgr["Simulcast Layer Selector"]
    end

    P1 -->|1 Upstream (Audio + 3 Video Layers)| SFUServer
    P2 -->|1 Upstream (Audio + 3 Video Layers)| SFUServer
    P3 -->|1 Upstream (Audio + 3 Video Layers)| SFUServer

    SFUServer -->|High Res Dominant Speaker| P1
    SFUServer -->|Thumbnails for Grid View| P2
    SFUServer -->|Audio Only / Low-res Downlinks| L2
```

---

## 3. Dynamic Video Grid & Layout Optimization

### 3.1 Adaptive Screen Management
- **1-2 Participants**: Split screen 50/50 vertical (mobile) or horizontal (web/desktop).
- **3-4 Participants**: 2x2 symmetrical grid with aspect ratio preservation.
- **5-9 Participants**: 3x3 responsive grid with active speaker highlighted by a colored halo (`#0072FF` / `#10B981`).
- **10+ Participants**: Gallery carousel showing dominant speaker in main viewport and bottom horizontal strip for other members.

### 3.2 Bandwidth Optimization via Dynacast
- The SFU pauses video transmission of hidden tiles or minimized participants, saving over 70% of downstream bandwidth for participants in large group calls.
- When a user speaks, the server-side audio level detector switches their video track to high-resolution (`720p@30fps`) within 100ms.

---

## 4. Live Broadcast & PK Battle Bridge

### 4.1 Stage Guest Escalation
- Audience members requesting stage entry undergo real-time role elevation:
  1. Hand-raise request stored in `live_stage_requests`.
  2. Host accepts request -> Server sends notification via WebSocket signaling.
  3. Client acquires publisher token and starts upstream video/audio tracks.
  4. Remote viewers receive `onFirstRemoteVideoDecoded` and mount the guest video stream with a unique epoch key.

### 4.2 PK Battle Mode Execution
- Host vs Challenger split screen with real-time score updates via Supabase Realtime channel.
- Desktop Web renders PK stage with flexible responsive sizing (`70% viewport height`, 460–720px), preventing mobile-clamped letterboxing.
- Audio from both broadcasters is routed through full-band stereo mixer to ensure battle background music and voice clarity remain balanced.
