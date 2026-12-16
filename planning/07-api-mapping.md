# API mapping

Base origin uses environment configuration; no hardcoded URL. Actual route prefix: `/api/mobile/partner`.

| Capability | Actual paths |
|---|---|
| Auth | `/login`, `/register`, `/apply`, `/me` |
| Jobs | `/dashboard`, `/jobs`, `/jobs/:id`, `/jobs/:id/action`, `/jobs/:id/complete`, `/jobs/:id/prescriptions`, `/jobs/:id/call` |
| Bookings | `/bookings`, `/bookings/:id`, `verify-otp`, `start`, `reveal-phone`, `confirm`, `reject`, `request-review`, `finish`, `recommend-home`, `proof`, `voucher` |
| Availability | `/availability`, `/availability/schedule`, `/availability/presence`, `/availability/online`, `/availability/heartbeat`, `/availability/emergency` |
| Profile/area | `/profile`, `/public-profile`, `/public-profile/media`, `/area`, `/area/children`, `/location` |
| Services | `/services`, `/services/:id`, `/services/:id/images`, `/services/:id/video`, `/doctor/fees` |
| Documents | `/documents`, `/documents/:id` |
| Technician care | `/vaccination/*`, `/deworming/*` |
| Free zone | `/free-zone/feed`, `/queue`, `/queue/:id/claim`, `/slots`, `/slots/:id/book`, `/points`, `/leaderboard`, `/rewards/*` |
| Notifications | `/api/mobile/notifications/*` |

HTTP methods must be read from each route handler before implementation; inventory preserves paths without guessing methods where source report lacked them. Partner guard and active session required.
