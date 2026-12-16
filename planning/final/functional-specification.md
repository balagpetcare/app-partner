# Final functional specification — Partner App

Status vocabulary: **VERIFIED** = source-confirmed; **PARTIAL** = route/feature exists but behavior, methods, schema, policy, or deployment needs validation; **NOT IMPLEMENTED** = confirmed backend feature absent; **UNVERIFIED** = evidence insufficient. Backend route source outranks generated OpenAPI on HTTP methods. No staging integration was authorized or available.

## Requirements and feature inventory

| Capability | Status | Scope / limit |
|---|---|---|
| Login/register/apply/me | PARTIAL | `/api/mobile/partner/*` route family exists. Session, approval, role claims, status, and exact DTOs require staging verification. |
| Roles and access | VERIFIED | Confirmed roles: `DOCTOR`, `AI_TECHNICIAN`, `HEALTH_WORKER`; active JWT, user status, role/profile, ownership, and server guards remain authoritative. No client-side role bypass. |
| Dashboard and jobs | PARTIAL | Routes exist; active doctor/technician profiles drive provider job service. Health workers excluded from current provider booking/job flow. |
| Job actions | PARTIAL | `accept`, `reject`, `start`, `complete` actions exist; enforce backend state transitions, ownership and conflicts. |
| Bookings | PARTIAL | Route family exists with separate lifecycle actions; per-role availability and exact response states need authenticated testing. |
| Availability / location | PARTIAL | Routes exist; location permission is contextual and optional fallback needed if backend supports manual location. |
| Profile / public profile / documents | PARTIAL | Routes exist; document policy and media constraints need verification. |
| Service offerings | PARTIAL | Routes exist for authorized provider types; approval, species, modes, and coverage governed by backend. |
| Vaccination / deworming | PARTIAL | Routes exist; eligibility, authorization, event recording, and role capabilities require fixtures. |
| Health-worker services | PARTIAL | Profile/service routes exist; no current supported booking/job queue verified. Do not promise active jobs or earnings. |
| Earnings | UNVERIFIED | Endpoint exists; policy, role scope and DTO not verified. Hide. |
| Free zone | UNVERIFIED | Routes exist; role/policy and moderation contract not verified. Hide. |
| Notifications | PARTIAL | Route overlap/precedence needs integration test. |
| Delivery/shop partner, payout | NOT IMPLEMENTED | No verified role mapping or contract. |

## Verified API mapping and DTO boundary

Partner route base `/api/mobile/partner`. Observed route families: `/login`, `/register`, `/apply`, `/me`, `/dashboard`, `/jobs`, `/bookings`, `/availability/*`, `/profile`, `/public-profile`, `/documents`, `/services`, `/location`, `/vaccination/*`, `/deworming/*`, `/earnings`, `/free-zone/*`; notifications also have mobile routes. Source route methods are authoritative; OpenAPI lists generic methods and is not reliable for operation methods.

Exact job/booking DTO fields, action payloads, capability payload shape, token lifecycle details, error codes, role-specific route matrix, and data retention rules remain **PARTIAL / awaiting staging fixtures**. Successful envelope is `{ "ok": true, "data": ... }`; error envelope `{ "ok": false, "error": { "code": ..., "message": ..., "details?": ... } }`. Treat server response as sole authority for permissions, status and ownership. Never log tokens or sensitive customer details.

## Navigation requirements / screen inventory

1. Auth: sign-in/application → session/profile status; pending, rejected, suspended, expired and active states must remain distinct when returned by backend.
2. Role-aware home: render only server-advertised/verified capability; no role selection to elevate access.
3. Jobs: list → detail → allowed action; hide/disable actions outside current backend state; refresh after mutation.
4. Bookings: list/detail → eligible lifecycle action → confirmation/proof/OTP only when route response and policy require it.
5. Availability: schedule/presence controls only after route contract verified; location access requested at use.
6. Profile/services/documents: review/edit/upload only with verified fields and file constraints.
7. Vaccination/deworming: expose only verified role-specific actions and server authorization.
8. Notifications: only after precedence/DTO validation.
9. Earnings/free zone/health-worker queue: not navigable until policy and capabilities verified.

## UI states

Every network-backed screen requires loading, refresh, populated, role-specific empty, retryable error, offline/stale-read, expired session, denied permission, forbidden role, not-found/ownership, and conflict/invalid-transition states. Offline mode is read-only unless backend defines safe replayable/idempotent mutations. Never complete bookings, jobs, payments, clinical records, or identity/approval actions offline. Preserve unsaved forms locally only when they contain no sensitive clinical/customer data and define safe cleanup. Location/document permissions are contextual, minimal, and explain purpose; denial must not bypass backend policy or grant a client-only substitute.

## Backend gaps / implementation gate

Need matching staging URL/build ID, authorized test accounts for each confirmed role and statuses, redacted job/booking lifecycle fixtures, capability/session contract, route guard and ownership checks, action transition/error matrix, isolated resources and cleanup, upload setup, matching OpenAPI, notification route precedence, health-worker capability outcome, and earnings/free-zone policies. Until verified, hide uncertain actions/features. No API integration until test environment and DTO evidence arrive.
