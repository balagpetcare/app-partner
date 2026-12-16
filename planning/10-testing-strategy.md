# Testing strategy

- Unit: role capability mapping, route guards, status transitions, DTO parsing, money/date handling, retry/idempotency.
- Repository: partner auth, 401 refresh/logout, 403 role denial, job action/completion, booking lifecycle, document upload.
- Widget: each dashboard role variant, forbidden state, empty/error/offline, Bengali expansion, semantic labels.
- Integration: doctor booking, AI technician job, health worker completion, phone reveal authorization, notification deep link, sync conflict.
- Security: token redaction, secure storage, revoked session, least-PII customer view, file MIME/size validation.
- Accessibility/golden: 48dp targets, contrast, text scale, keyboard/focus where desktop preview used.

No production implementation or test files in Phase 1.
