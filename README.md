# N-TECH Camera Manager (starter source)

Cross-platform Flutter starter for Android and Windows. Version 1.0.0 implements ONVIF WS-Discovery on the current local network and displays responding devices, IP addresses, XAddrs and scopes. It is designed for multi-vendor ONVIF-compatible equipment rather than one camera brand.

## What is included
- Flutter UI branded N-TECH
- ONVIF WS-Discovery multicast probe (239.255.255.250:3702)
- Device response parsing and list
- Android network/Wi-Fi/multicast permissions
- Windows support through Dart UDP sockets

## Build requirements
- Flutter stable SDK (Dart 3.3+)
- Android Studio + Android SDK for APK
- Visual Studio 2022 with **Desktop development with C++** workload for Windows EXE

## Run
```bash
flutter pub get
flutter run
```

## Build Android APK
```bash
flutter build apk --release
```
APK output: `build/app/outputs/flutter-apk/app-release.apk`

## Build Windows
Run on Windows:
```bash
flutter config --enable-windows-desktop
flutter create --platforms=windows .
flutter pub get
flutter build windows --release
```
EXE output is under `build/windows/x64/runner/Release/`.

## Network notes
- Phone/PC and cameras must be on the same LAN/VLAN.
- Enable ONVIF on each camera/NVR and create an ONVIF user if the device requires one.
- Guest Wi-Fi/client isolation, VLAN ACLs, Windows Firewall or multicast filtering can block discovery.
- Some vendors disable WS-Discovery or use proprietary discovery; those devices will not appear in this MVP.
- Android may restrict multicast in some device/OS combinations. If discovery is unreliable, a platform multicast-lock implementation may be required.
- This MVP discovers devices only. It does not yet authenticate, fetch profiles, play RTSP video, change camera settings, or scan arbitrary IP ranges.

## Security
No camera credentials are collected or stored. Do not expose camera services directly to the public internet. Use authorized networks only.


## Multi-vendor compatibility policy
The app is intended to work with ONVIF-compatible cameras and recorders from many manufacturers (including Dahua, Hikvision, CP Plus and others), provided ONVIF discovery is enabled and the devices are reachable on the same LAN. Brand names alone do not guarantee compatibility: some models/firmware use proprietary discovery, disable ONVIF, or expose incomplete ONVIF services. RTSP streams can often be opened across brands when a valid stream URL and credentials are supplied, but stream URL formats vary by manufacturer/model.

## Planned production features (not implemented in this starter)
- Manual IP/range scan with configurable ports and rate limits
- Authenticated ONVIF device information, profiles and stream URI retrieval
- RTSP live playback with platform-tested H.264/H.265 decoding
- Camera/NVR configuration, PTZ, audio and two-way talk where supported
- Export/import inventory and network diagnostics
These require additional implementation and testing against actual hardware; they are not represented as working in v1.0.0.


## Cloud build with GitHub Actions (APK + Windows)
1. Create a new **public or private** GitHub repository (for example `ntech-camera-manager`).
2. Extract this ZIP and upload/push all files and folders, including the hidden `.github` folder, to the repository's `main` branch.
3. Open the repository's **Actions** tab. If prompted, enable GitHub Actions.
4. Select **Build N-TECH Camera Manager** and click **Run workflow** (it also runs on each push to `main`).
5. When both jobs finish, open the workflow run and download:
   - `NTECH-Camera-Manager-Android-APK`
   - `NTECH-Camera-Manager-Windows`
6. The APK artifact contains `app-release.apk`. The Windows artifact contains the release application files; keep the complete folder together when running the EXE.

The workflow generates fresh native Android/Windows project scaffolding in CI before building. GitHub Actions must finish successfully before artifacts exist. This workflow does not claim that builds have already run or that hardware compatibility has been verified.
