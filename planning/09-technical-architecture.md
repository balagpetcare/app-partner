# Technical architecture

Feature-first Flutter: presentation → application/state → domain → repositories → Dio client. Shared core: environment, auth/session, capability resolver, centralized API client, typed failures, secure storage, refresh/logout, connectivity, outbox, notifications, localization, redacted logging.

Role safety: server capability payload controls UI; route guards enforce session and role; repositories expose capability-specific operations; no role-specific bypass. Keep customer and partner tokens/contexts separate if backend context requires it.

Offline: cache non-sensitive assigned work where approved; queue idempotent actions with idempotency key; show pending state; conflict resolution server-led. No offline completion for high-risk actions without backend policy.

Riverpod/GoRouter/Dio versions must be pinned as one compatible set. Do not combine user Riverpod 2 and partner Riverpod 3 APIs casually.
