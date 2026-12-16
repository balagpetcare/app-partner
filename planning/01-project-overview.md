# Partner project overview

## Scope
Phase 1 planning and visual planning only. New role-aware partner Flutter app. No production implementation or source changes outside `app-partner`.

## Source of truth
Backend `pranidoctor-backend`; partner reference recovered at `PHONE_RECOVERY/GIT_SALVAGE/partner_recovery/main`. Reference uses Riverpod 3.3.1, GoRouter 17.2.3, Dio 5.9.2, secure storage, workspace/session architecture. User and partner dependency versions differ; select one compatible pinned set during implementation.

## Confirmed backend partner roles
Database enum includes `DOCTOR`, `AI_TECHNICIAN`, `HEALTH_WORKER`; partner guard accepts these roles and partner role hierarchy defines DOCTOR rank 3, AI_TECHNICIAN rank 2, HEALTH_WORKER rank 1. Requested Veterinary Assistant, Field Staff, Delivery Staff, Pet Shop Partner, Medicine Shop Partner, and Other roles are not confirmed in audited role source. Do not grant access based on labels.

## Backend
Partner routes are legacy mobile adapters under `src/legacy/web/routes/mobile/partner/*`, services under `src/modules/partner-auth/*`. Auth uses active session/JWT and role/status checks.
