# Feature inventory

| Feature | Backend evidence | Availability |
|---|---|---|
| Partner auth | `/api/mobile/partner/login`, `/register`, `/apply`, `/me` | Confirmed, role/status gated |
| Dashboard/jobs | `/partner/dashboard`, `/partner/jobs` and actions/complete | Confirmed; per role contract needed |
| Bookings | `/partner/bookings` lifecycle | Confirmed; per role |
| Availability | `/partner/availability/*` | Confirmed |
| Profile/public profile | `/partner/profile`, `/public-profile`, media | Confirmed |
| Documents/verification | `/partner/documents` | Confirmed |
| Services | `/partner/services` | Confirmed for authorized providers |
| Customer info | job/booking detail, reveal phone guarded | Confirmed, minimum necessary |
| Vaccination/deworming | partner workflow routes | Confirmed for authorized technicians |
| Notifications | `/api/mobile/notifications/*` | Confirmed |
| Earnings | `/partner/earnings` | Endpoint exists; policy/role response verify |
| Free zone | `/partner/free-zone/*` | Confirmed route family; role/policy verify |
| Delivery/shop partner workflows | No confirmed role mapping | Gap |
