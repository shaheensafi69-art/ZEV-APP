# ZEV Communication Engine — Existing Call Flow Audit
**Document:** `EXISTING_CALL_FLOW.md`  
**Phase:** Phase 1 (Audit & Baselining)  
**Scope:** Complete Step-by-Step Call Lifecycle, Signaling, Media Handshake & Teardown

---

## 1. End-to-End Sequence Diagram

The following sequence diagram illustrates the lifecycle of a 1-to-1 voice/video call in ZEV from initiation to teardown:

```mermaid
sequenceDiagram
    autonumber
    actor Caller as Caller (User A)
    participant UI_A as Caller UI (CallScreen)
    participant Supa as Supabase (Postgres & Realtime)
    participant FCM as Firebase Cloud Messaging
    participant UI_B as Callee UI (CallScreen)
    actor Callee as Callee (User B)
    participant API as ZEV API (/api/v1/agora/token)
    participant Agora as Agora SD-RTN

    Note over Caller,UI_A: Phase 1: Call Placement
    Caller->>UI_A: Tap Voice or Video Call button
    UI_A->>UI_A: Check & Request Local Permissions (Mic/Cam)
    UI_A->>UI_A: Start Local Video Preview (Instant UI feedback)
    UI_A->>Supa: RPC initiate_call_session(peerId, type, convId)
    Supa-->>UI_A: Returns ZevCallSession (status: 'ringing', agora_channel)
    UI_A->>UI_A: Start Outgoing Ringtone (ZevCallAudioService)

    Note over Supa,Callee: Phase 2: Callee Alerting
    par Realtime & Push Notification
        Supa->>UI_B: Postgres Change via WebSocket (if online)
        and
        Supa->>FCM: Dispatch High-Priority Push Notification
        FCM->>UI_B: Wake device & show incoming banner / screen
    end
    UI_B->>UI_B: Play Incoming Ringtone
    UI_B->>UI_B: (Optimization) Pre-warm Agora Engine & Pre-fetch Token

    Note over Callee,Agora: Phase 3: Call Acceptance & Media Join
    Callee->>UI_B: Tap "Accept" (Green Button)
    UI_B->>UI_B: Stop Ringtone & Switch Audio Scenario (VoiceChat)
    par Atomic Accept & Fast Join
        UI_B->>Supa: RPC respond_call_session(callId, 'accept')
        and
        UI_B->>API: POST /api/v1/agora/token (if not pre-fetched)
        API-->>UI_B: Token + Credentials (uid, channelName)
        UI_B->>Agora: joinChannel(token, channelName, uid)
    end

    Supa->>UI_A: Realtime broadcast status -> 'accepted'
    UI_A->>UI_A: Stop Outgoing Calling Tone
    UI_A->>API: POST /api/v1/agora/token
    API-->>UI_A: Token + Credentials
    UI_A->>Agora: joinChannel(token, channelName, uid)

    Note over Agora,UI_B: Phase 4: Media Flow & Rendering
    Agora-->>UI_A: onJoinChannelSuccess & onUserJoined(remoteUid)
    Agora-->>UI_B: onJoinChannelSuccess & onUserJoined(remoteUid)
    Agora-->>UI_A: onFirstRemoteVideoFrame / onFirstRemoteAudioFrame
    Agora-->>UI_B: onFirstRemoteVideoFrame / onFirstRemoteAudioFrame
    UI_A->>UI_A: Render Remote Agora VideoViewController
    UI_B->>UI_B: Render Remote Agora VideoViewController
    Note over Caller,Callee: Connected! Bi-directional Audio & Video flowing

    Note over Caller,Callee: Phase 5: Termination
    Caller->>UI_A: Tap "End Call"
    UI_A->>Supa: RPC respond_call_session(callId, 'ended')
    UI_A->>Agora: leaveChannel() & release()
    UI_A->>UI_A: Reset Audio Route & Close Screen
    Supa->>UI_B: Realtime broadcast status -> 'ended'
    UI_B->>Agora: leaveChannel() & release()
    UI_B->>UI_B: Play End Tone & Close Screen
```

---

## 2. Detailed Lifecycle Stages

### Stage 1: Call Placement & Local Hardware Activation
- **Source:** `lib/features/calls/screens/call_screen.dart:450-515`
- The caller checks microphone/camera permissions via `Permission.microphone` and `Permission.camera`.
- The caller starts their local preview immediately to ensure the camera begins capturing without waiting for the network response.
- `ZevRtcService.instance.initiateCall()` calls PostgreSQL RPC `initiate_call_session`.
- The caller starts playing the outgoing ringtone via `ZevCallAudioService.instance.startOutgoingCallingTone()`.

### Stage 2: Callee Notification & Incoming Screen
- **Source:** `lib/core/services/zev_rtc_service.dart:390-440`
- Callee device receives the call via two redundant paths:
  1. **Supabase Realtime Channel (`incoming_calls:$userId`)**: Instant if the app is foregrounded or WebSocket is connected.
  2. **FCM High-Priority Push Notification (`NotificationService`)**: Handled by Android `FirebaseMessagingService` and iOS APNs for background wake-up.
- `CallScreen.openIncoming()` opens the incoming call overlay or full-screen UI.
- Ringtone starts via `ZevCallAudioService.instance.startIncomingRingtone()`.

### Stage 3: Answer & Token Negotiation
- **Source:** `lib/features/calls/screens/call_screen.dart:1030-1065`
- Callee taps "Accept":
  - `respond_call_session(action: 'accept')` is submitted to Supabase.
  - Ringtone is stopped immediately.
  - Agora Token is fetched from `/api/v1/agora/token`.
  - Callee executes `engine.joinChannel()` with role `ClientRoleType.clientRoleBroadcaster`.
  - Caller receives `accepted` event from Supabase Realtime, stops outgoing ringtone, and joins the channel.

### Stage 4: Remote Stream Subscription & Rendering
- **Source:** `lib/features/calls/screens/call_screen.dart:900-960`
- Agora callbacks:
  - `onUserJoined(RtcConnection connection, int remoteUid, int elapsed)`: Discovered peer in room.
  - `onFirstRemoteVideoFrame(..., int remoteUid, ...)`: First frame received.
  - `onFirstRemoteAudioFrame(...)`: First audio packet decoded.
- UI builds `AgoraVideoView(controller: VideoViewController.remote(...))` to display the remote video.

### Stage 5: In-Call Controls & State Sync
- **Mute Microphone:** `engine.muteLocalAudioStream(bool)`.
- **Disable Camera:** `engine.muteLocalVideoStream(bool)`.
- **Switch Camera:** `engine.switchCamera()`.
- **Speakerphone / Earpiece:** `engine.setEnableSpeakerphone(bool)`.
- **Picture-in-Picture (PiP):** Android `ZevPipService.enableAutoPip()`.

### Stage 6: Termination & Teardown
- Either user taps "End Call" or network times out (60-second ringing timeout).
- `respond_call_session(action: 'ended' | 'rejected' | 'busy' | 'cancelled')` sets row state.
- Both devices call:
  - `engine.leaveChannel()`
  - `engine.stopPreview()`
  - Audio session reset to standard mode.
  - Call duration recorded and screen popped.
