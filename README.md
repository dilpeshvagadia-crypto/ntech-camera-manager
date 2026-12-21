# N-TECH Camera Manager V3.0

## Included in this V3 source
- ONVIF WS-Discovery scan on the local LAN (UDP multicast 239.255.255.250:3702).
- Add RTSP cameras manually using IP/hostname, port, credentials and stream path.
- Multi-camera live grid selector: 4, 9 or 16 tiles.
- Android APK and Windows release build workflows through GitHub Actions.

## Important current limitations
This is a V3 starter build, not the complete feature list originally discussed.
- ONVIF discovery lists devices but does not yet authenticate to ONVIF or call GetProfiles/GetStreamUri.
- RTSP stream paths must be entered manually and vary by camera/NVR model.
- PTZ, snapshot, local recording and NVR/DVR channel enumeration are not implemented in this build.
- The camera login fields are held in memory only; they are not saved between app launches.
- Only cameras that expose a compatible RTSP stream can show video. Proprietary vendor protocols may not work.

## GitHub upload instructions
1. Extract this ZIP.
2. Upload the `.github` folder and `ntech_camera_manager` folder to the repository root (same level).
3. In GitHub, open Actions → `NTECH Camera Manager V3 Build` → Run workflow.
4. Download the Android APK artifact or Windows artifact after the workflow succeeds.

## Build locally
From `ntech_camera_manager`:
```bash
flutter pub get
flutter run
flutter build apk --release
flutter build windows --release
```

Use only cameras and networks you own or are authorized to manage. Do not share camera passwords in chat.
