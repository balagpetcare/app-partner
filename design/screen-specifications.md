# Partner screen specifications

| Screen | Role variants | Primary action | Backend evidence |
|---|---|---|---|
| Authentication | Doctor, AI technician, health worker; other requested types unresolved | Sign in / apply | `/api/mobile/partner/login`, register, apply |
| Dashboard | Doctor: bookings; AI technician: requests/AI work; health worker: jobs; generic: authorized queue | Open next task | partner dashboard/jobs/bookings routes |
| Appointments | Doctor and eligible provider roles | Confirm/start/reject | `/api/mobile/partner/bookings` |
| Service requests | Doctor/technician/health worker by authorization | Accept/action | `/api/mobile/partner/jobs`, service requests |
| Task management | Field/AI technician-style work queue | Complete task | jobs action/complete; vaccination/deworming routes |
| Customer information | Minimum necessary fields per task | Call/view case | job/bookings detail; reveal phone guarded |
| Work history | Completed jobs/bookings | Open record | jobs/bookings history response to verify |
| Notifications | All authenticated partner roles | Open notification | `/api/mobile/notifications` |
| Profile/settings | All authorized roles | Save profile/availability | profile, public-profile, availability, documents |
| Earnings | Roles/routes that backend authorizes | View period | `/api/mobile/partner/earnings`; no UI promise otherwise |

Preview must show role badges and different dashboard cards, but not imply unauthorized roles. Delivery staff, pet shop, medicine shop, and “other” need backend confirmation.
