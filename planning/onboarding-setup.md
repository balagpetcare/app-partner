# Partner onboarding setup

## Android development

Start the backend on port 3000 and run from the partner app folder:

```powershell
flutter run -d emulator-5554
```

For a physical phone, replace the device ID with the ID shown by `flutter devices`. Android debug builds use the PC's routed private IPv4 on port 3000 for physical devices and `10.0.2.2:3000` for emulators. Gradle tracks changes to the routed address. Rebuild after changing networks. The backend and Windows firewall must allow incoming connections on port 3000 on the active network profile. VPNs can change the selected route.

Check `http://PC_LAN_IP:3000/api/health` in the phone browser. To override the detected address on a trusted development LAN:

```powershell
flutter run -d DEVICE_ID --dart-define=PARTNER_API_URL=http://192.168.10.111:3000
```

HTTP is enabled only in the Android debug manifest. Use test accounts on a trusted development network. The build fails to discover a host when the PC has no routed private IPv4 address.

USB tethering and common virtual adapters are excluded from automatic host selection. If multiple LANs are connected, specify the router address explicitly. After installation, the app can use Wi-Fi independently of USB debugging.

## HTTPS builds

For staging and release, pass the HTTPS origin of the deployed PraniDoctor backend:

```powershell
flutter run --dart-define=PARTNER_API_URL=https://YOUR_BACKEND_HOST
flutter build apk --release --dart-define=PARTNER_API_URL=https://YOUR_BACKEND_HOST
```

Use a trusted TLS certificate. The origin must not include an API path, query, credentials or fragment. An explicit origin overrides debug discovery. Release builds require an HTTPS origin.

## Server prerequisites

- Mobile JWT signing and session/refresh configuration must be available on the backend.
- Prisma database access and the existing migrations must be ready in the target environment.
- Private file storage must be configured and reachable for partner documents.
- Admin panel access and the partner verification queue must be available.
- Verify registration, login, refresh, upload, review and status against a staging environment using test accounts.

The backend creates the application on `POST /apply` and accepts documents individually via `POST /documents`. There is no separate final-submit endpoint in the inspected contract. The app displays server status and document checklists. Approval must remain a server decision.

## Security and release checks

The existing mobile logout endpoint revokes all mobile sessions for the user. The app asks for confirmation before invoking it. If the server is unreachable, local credentials are removed and server-side revocation cannot be guaranteed.

The inspected review service did not enforce approval of all required documents before activating a provider. Add and test a server-side approval guard before production rollout. The app's checklist cannot enforce this security boundary.

The current implementation requires staging validation of real uploads, token rotation and admin decisions. Dashboard and service execution after approval are outside this onboarding implementation.

## Identity capture and online access

NID front, NID back and selfie use the camera in the partner app. The selfie is checked locally for one visible, roughly forward-facing face. The user previews the image before submission. Other certificates can be selected as files.

Face detection does not establish identity, compare faces or prove liveness. An administrator must compare the NID and selfie and review each required document. The existing upload API accepts file bytes and cannot prove camera provenance. Automated identity matching, anti-spoofing and authoritative NID ownership verification require a separately approved identity verification service and server-side evidence integration.

Partners can edit their profile, service districts and service details while verification is pending. The backend checks readiness before switching online and during heartbeat. Required document approvals, profile details, an area and an eligible service must be present.
