# Partner branding and integration plan

The Android launcher uses `assets/brand/app_icons/prani_doctor_app_icon.png` at the five standard densities. Android's native launch screen uses the launcher icon. Android 12+ may mask it according to system rules. The original artwork remains unchanged.

## Screen image selection

| Asset under `assets/brand/` | Proposed use |
| --- | --- |
| `illustrations/splash_farm_livestock.png` | Hold for revision: contains a farmer-app mockup and an unverified phone number. Use the launcher icon for native startup instead. |
| `illustrations/onboarding_farmer_livestock.png` | Farmer-facing introduction only; omit from the primary partner flow |
| `illustrations/doctor_visit_cow_farm.png` | Doctor role introduction and service guidance |
| `illustrations/ai_technician_cattle_service.png` | AI technician role introduction |
| `illustrations/service_tracking_livestock_app.png` | Job tracking explanation or empty state |
| `illustrations/farm_service_banner.png` | Optional service overview banner |
| `logos/app_header_logo.png` | Login and account header |
| `logos/prani_doctor_primary_logo.png` | Brand information and about screen |

Prefer text and standard icons for forms, navigation and statuses. Keep illustrations optional and responsive. Review artwork for readability and role accuracy before shipping.

## Data flow

Brand artwork is bundled locally. It needs no database record. The app should obtain account and service data through the authenticated backend API, which owns Prisma/database access.

1. Register or sign in using `POST /api/mobile/partner/register` or `/login`. Store session credentials securely and handle expiry and revocation.
2. Read `GET /api/mobile/partner/me` to determine role and application status.
3. Submit role-specific details with `POST /api/mobile/partner/apply`.
4. Read the checklist with `GET /api/mobile/partner/documents`; upload required files using multipart `POST` with role, type and file.
5. Admin reviews via `/admin/partner-verifications` in the web app. Refresh `/me` to show pending, correction, rejected or approved status.
6. For approved providers, connect dashboard, jobs, services and availability to their respective `/api/mobile/partner/` routes. Enforce server permissions on every request.

## Implementation and verification remaining

The current Flutter app has only a foundation screen. Implement a configured HTTPS API client, secure session storage, login and registration, role forms, document uploads, status refresh and role-specific navigation. Use the existing backend response schemas and validate with redacted staging fixtures. Include loading, offline, validation and retry states. Verify required document approval gates before enabling production onboarding.

If remotely managed banners are needed later, define an authorized media API and metadata contract first. No remote asset catalog or direct database connection is configured by this change.
