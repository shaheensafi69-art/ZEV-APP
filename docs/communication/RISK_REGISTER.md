# ZEV Communication Engine — Risk Register & Mitigation Strategy
**Document:** `RISK_REGISTER.md`  
**Phase:** Phase 1 (Audit & Baselining)  
**Status:** Active Tracking

---

## 1. Risk Matrix Summary

| ID | Category | Risk Description | Severity | Likelihood | Mitigation Strategy |
| :---: | :--- | :--- | :---: | :---: | :--- |
| **R-01** | Platform | **Web Browser Autoplay Policy:** Browsers block remote audio playback if the user has not interacted with the DOM. | **High** | High | Require user gesture before joining on Web; attach audio to user interaction handlers; provide visual "Click to unmute" banner when blocked. |
| **R-02** | OS Integration | **iOS PushKit / CallKit Requirements:** iOS terminates VoIP push tokens if incoming calls are not immediately reported to CallKit. | **Critical** | High | Integrate `flutter_callkit_incoming` with CallKit provider, reporting all VoIP pushes synchronously to iOS before performing network requests. |
| **R-03** | OS Integration | **Android OEM Battery Optimization:** Aggressive background app killers (Xiaomi MIUI, Samsung OneUI) terminate calls when screen locks. | **High** | High | Use Android Foreground Service with `FOREGROUND_SERVICE_TYPE_MICROPHONE` and `PHONE_CALL` notification channels. |
| **R-04** | Network | **Symmetric NAT / Firewall Traversal:** P2P direct WebRTC fails when both users are behind restrictive symmetric NATs. | **High** | Medium | Deploy redundant Coturn TURN servers over port 443 (TLS) to guarantee 99.9% connection success even behind corporate firewalls. |
| **R-05** | Financial / Live | **Live Monetization Regression:** Migration of call engine might inadvertently affect Live streaming, gift animations, or coins. | **Critical** | Low | Strict architectural isolation: Live streaming channels and calling channels use distinct credentials and isolated service classes. |
| **R-06** | Dependency | **Agora SDK Deprecation:** Future Agora SDK upgrades could deprecate legacy initialization and token structures. | **Medium** | Low | Pin exact SDK versions in `pubspec.yaml`; build against official Agora API v4.x/6.x specifications. |
| **R-07** | Performance | **Device Overheating / Battery Drain:** High-resolution video encoding on budget phones causes thermal throttling and frame drops. | **High** | Medium | Dynamic resolution switching: 720p on Wi-Fi, 480p on cellular/battery saver mode; disable hardware effects if battery drops below 15%. |

---

## 2. Detailed Threat & Mitigation Analysis

### R-01: Web Autoplay Audio Policy
- **Symptom:** Callee on Web answers call, but hears no sound from caller.
- **Root Cause:** Chrome/Safari autoplay policy suspends AudioContext until a direct pointerdown/click event occurs on the page.
- **Solution:**
  In `lib/core/utils/web_url_helper.dart` and `call_screen.dart`, resume `AudioContext` inside the user's "Accept" button `onTap` handler before asynchronous calls begin.

### R-02: iOS CallKit Mandatory Reporting
- **Symptom:** App crashes in background or VoIP pushes cease delivering on iOS devices.
- **Root Cause:** Apple requires apps using PushKit to invoke `CXProvider.reportNewIncomingCall` immediately upon receiving the payload. If an app performs an HTTP network call before reporting, iOS revokes VoIP push entitlements.
- **Solution:**
  Decode the caller details directly from the APNs payload and report to CallKit before executing Supabase queries.

### R-05: Live Monetization Isolation Guarantee
- **Guarantee:**
  `LiveRoomScreen` uses `ChannelProfileType.channelProfileLiveBroadcasting` with dedicated channel naming convention `live_<streamId>`. Calling uses `ChannelProfileType.channelProfileCommunication` with naming convention `call_<callSessionId>`.
  Gift records and coin transactions operate exclusively via Supabase RPCs (`send_live_gift`) independent of the media transport layer.
