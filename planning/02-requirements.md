# Requirements

## Confirmed
- Partner login/register/apply, profile/public profile, documents, area/location, availability.
- Dashboard/jobs, job actions/completion, prescriptions where role permits.
- Partner bookings lifecycle, service requests, vaccination/deworming workflows for authorized technician roles.
- Notifications, profile/settings, uploads; earnings only where endpoint and authorization support.

## Role safety
Backend authorization is authoritative. UI must hide unavailable surfaces and backend must still reject unauthorized requests. Never accept role from client header or local label.

## Requested role decisions
Veterinary Assistant, Field Staff, Delivery Staff, Pet Shop Partner, Medicine Shop Partner, Other authorized roles need explicit backend mapping, credentials, permissions, and workflow contracts before implementation.

## UX
Low bandwidth, Bengali/English ready, large targets, location permission transparency, clear online/offline/pending states, minimal customer PII, task-first navigation.
