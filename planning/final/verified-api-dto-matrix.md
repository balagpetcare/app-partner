# Feature, API and DTO status matrix

See `functional-specification.md` for detailed user journeys, screen inventory, permission rules, UI states and blockers.

## Status legend

- **VERIFIED**: directly supported by inspected backend source/tests.
- **PARTIAL**: route exists; one or more schemas, role guards, transitions, deployment, or staging behavior remain unchecked.
- **NOT IMPLEMENTED**: no confirmed supported backend contract.
- **UNVERIFIED**: evidence incomplete; keep hidden/disabled.

## Transport contract

Backend envelope: success `{ "ok": true, "data": ... }`; error `{ "ok": false, "error": { "code": ..., "message": ..., "details?": ... } }`. Backend route handlers define supported methods; OpenAPI has broad method mismatches and cannot generate authoritative DTOs. Exact field mappings require matching build and redacted fixtures. No staging access supplied; no API call is claimed verified.

## API family mapping

| Status | Capability | Source path/family | Contract note |
|---|---|---|---|
| **PARTIAL** | Auth/application | `/api/mobile/partner/login`, `/register`, `/apply`, `/me` | Session and status DTOs pending. |
| **VERIFIED** | Roles | `DOCTOR`, `AI_TECHNICIAN`, `HEALTH_WORKER` | Backend guard/session/status/ownership authoritative. |
| **PARTIAL** | Jobs | `/api/mobile/partner/jobs`, `/dashboard` | Active doctor/technician profiles only in current jobs service; transitions need fixtures. |
| **PARTIAL** | Bookings | `/api/mobile/partner/bookings` | Lifecycle action method/payload matrix pending. |
| **PARTIAL** | Availability/profile/services | `/api/mobile/partner/availability/*`, `/profile`, `/public-profile`, `/services`, `/documents`, `/location` | Role guards and DTOs pending. |
| **PARTIAL** | Care records | `/api/mobile/partner/vaccination/*`, `/deworming/*` | Capabilities and transitions pending. |
| **UNVERIFIED** | Earnings/free zone | `/api/mobile/partner/earnings`, `/free-zone/*` | Policy/role scope unknown; hide. |
| **PARTIAL** | Notifications | `/api/mobile/notifications/*` | Route precedence/DTO pending. |
| **NOT IMPLEMENTED** | Shop/delivery partner workflows | No verified role mapping | Hide. |

## DTO inventory

No generated DTO is approved for wire use yet. Auth, profile, farm, animal, booking, job, care record, notification, upload, capability and error field-level mappings require redacted fixtures from backend build matching the target staging service. Preserve unknown response fields; do not infer enums or action payloads. Validate server errors via `error.code` and retain `details` only in safe debug diagnostics.
