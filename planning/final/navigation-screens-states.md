# Partner App navigation, screens and states

## Navigation

Use role-aware bottom destinations: Dashboard, Work, Availability, Profile. Notifications accessible from app bar. Show only backend-authorized capabilities for current active session; role claim alone does not grant ownership or action permission. No role-switch or bypass.

## Screen inventory

| Screen | Purpose | Status gate |
|---|---|---|
| Sign-in/application | Establish session or apply | PARTIAL |
| Account status | Pending/rejected/suspended/active | PARTIAL; render only known server status |
| Dashboard | Authorized provider summary | PARTIAL |
| Jobs list/detail | Review assigned work and permitted actions | PARTIAL; provider service excludes health workers currently |
| Bookings list/detail | Booking lifecycle | PARTIAL |
| Availability | Schedule and presence | PARTIAL |
| Profile/public profile | Manage verified fields | PARTIAL |
| Documents/services | Upload/manage within server policy | PARTIAL |
| Vaccination/deworming | Authorized clinical workflows | PARTIAL |
| Notifications | Read alerts | PARTIAL; route precedence pending |
| Earnings/free zone | No screen until policy verified | UNVERIFIED; hidden |

## States

Loading: progress/skeleton; prevent duplicate submits. Empty: role-aware explanation and allowed next action. Error: retry only where safe; preserve drafts. Offline: read-only cached data only when explicitly safe; never perform work completion, booking, payment, clinical event or approval offline. Permission denied: explain, offer supported alternative, do not bypass. Unauthorized/session expired: stop protected requests and reauthenticate. Forbidden: hide/disable action and refresh capability. Conflict/invalid transition: show server message and reload authoritative state. Ownership failure: do not reveal protected record.
