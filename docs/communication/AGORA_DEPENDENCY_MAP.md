# ZEV Communication Engine — Agora Dependency Map
**Document:** `AGORA_DEPENDENCY_MAP.md`  
**Phase:** Phase 1 (Audit & Baselining)  
**SDK Version:** `agora_rtc_engine: ^6.6.4` (Current installed in `pubspec.yaml`)

---

## 1. Direct Agora Dependencies in Codebase

| File Path | Agora Classes & Methods Used | Purpose / Context | Breaking Risk if Removed |
| :--- | :--- | :--- | :--- |
| **`lib/core/config/app_config.dart`** | `AppConfig.agoraAppId` | Central Agora App ID configuration | None (Config value) |
| **`lib/core/services/zev_rtc_service.dart`** | `RtcEngine`, `createAgoraRtcEngine()`, `RtcEngineContext`, `ChannelProfileType`, `AudioScenarioType` | Pre-warming engine, channel management, token fetching | **High** (Core call manager) |
| **`lib/features/calls/screens/call_screen.dart`** | `RtcEngine`, `RtcEngineEventHandler`, `ChannelMediaOptions`, `VideoViewController`, `AgoraVideoView`, `VideoCanvas`, `VideoEncoderConfiguration` | Voice & Video 1-to-1 and group calling UI & media controls | **High** (Primary call screen) |
| **`lib/features/calls/models/zev_call_effects.dart`** | `BeautyOptions`, `LighteningContrastLevel` | Video filters, skin smoothing, face illumination | **Medium** (Call video beauty) |
| **`lib/features/calls/screens/audio_space_screen.dart`** | `RtcEngine`, `ChannelProfileType.channelProfileLiveBroadcasting`, `ClientRoleType` | Multi-speaker drop-in audio spaces | **Medium** (Audio space feature) |
| **`lib/features/calls/widgets/zev_floating_call_banner.dart`** | `AgoraVideoView`, `VideoViewController` | In-app floating PiP tile during multitasking | **Low** (UI wrapper) |
| **`lib/features/live/screens/live_room_screen.dart`** | `RtcEngine`, `VideoViewController`, `ChannelMediaOptions`, `AudienceLatencyLevelType`, `ClientRoleType`, `VideoStreamType` | Live video broadcasting, PK battles, co-hosting, viewer playback | **CRITICAL (DO NOT MODIFY)** |

---

## 2. API Endpoints & Backend Contracts

### 1. Token Dispatch Endpoint
- **URL:** `POST /api/v1/agora/token`
- **Caller:** `ZevRtcService.fetchCallToken()`, `ZevRtcService.fetchLiveToken()`
- **Request Payload:**
  ```json
  {
    "mode": "call" | "live",
    "callSessionId": "uuid-here",
    "streamId": "uuid-here"
  }
  ```
- **Response Payload:**
  ```json
  {
    "appId": "agora_app_id_string",
    "channelName": "channel_identifier",
    "token": "007eJxTY...rtc_token_string",
    "uid": 12345678,
    "role": "publisher" | "subscriber",
    "expiresAt": "2026-11-30T12:00:00Z"
  }
  ```

---

## 3. Agora Channel Profiles in Use

```mermaid
graph TD
    subgraph AgoraProfiles["Agora Channel Profiles in ZEV"]
        Comm["ChannelProfileCommunication\n(Used in CallScreen for 1-to-1 Calls)"]
        LiveBroadcast["ChannelProfileLiveBroadcasting\n(Used in LiveRoomScreen & AudioSpaceScreen)"]
    end

    subgraph RolesComm["Roles: Communication"]
        Broadcaster1["ClientRoleBroadcaster\n(Caller & Callee)"]
    end

    subgraph RolesLive["Roles: Live Broadcasting"]
        HostBroadcaster["ClientRoleBroadcaster\n(Host & Co-host & PK Challenger)"]
        AudienceSub["ClientRoleAudience\n(UltraLowLatency Audience Viewers)"]
    end

    Comm --> Broadcaster1
    LiveBroadcast --> HostBroadcaster
    LiveBroadcast --> AudienceSub
```

---

## 4. Platform-Specific Agora Bindings

### iOS Platform:
- CocoaPods dependency: `AgoraRtcEngine_iOS`
- Frameworks: `AgoraRtcKit.xcframework`, `Agorafdkaac.xcframework`
- Permissions: `NSMicrophoneUsageDescription`, `NSCameraUsageDescription`
- Background modes: `audio` (required for background calling).

### Android Platform:
- Gradle dependency: `io.agora.rtc:full-sdk:6.6.4`
- Native libraries: `libagora-rtc-sdk.so`, `libagora-soundtouch.so`
- Permissions: `android.permission.RECORD_AUDIO`, `android.permission.CAMERA`, `android.permission.MODIFY_AUDIO_SETTINGS`.

### Web Platform:
- Agora Web SDK (`agora-rtc-sdk-ng` via JS interop).
- Autoplay policy restrictions: Browser blocks audio playback if the user hasn't interacted with the page document prior to audio track delivery.

---

## 5. Live Streaming & Financial Boundary (Isolation Safeguard)

> [!CAUTION]
> In ZEV, Live streaming is linked to the real-time monetization pipeline:
> - **Virtual Gifts & Coins:** `public.live_gifts`, `public.user_wallets`, `public.coin_transactions`.
> - **PK Battle Scoring:** Real-time score aggregation based on gifts sent during active battles.
> - **Leaderboards:** Hall of Fame, Daily, and Weekly streamer ranks.
>
> Under NO circumstances should changes to the 1-to-1 calling engine alter, disrupt, or refactor `LiveRoomScreen`'s Agora channel configuration.
