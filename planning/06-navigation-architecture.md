# Navigation architecture

Boot → partner auth → role/status/verification gate → role dashboard.

Shared shell: Dashboard, Work, Customers/Tasks, Notifications, Profile. Keep maximum five destinations. Role dashboard content and available Work tabs derive from server capabilities, not client-selected role.

Doctor: appointments, clinical/service requests, work history, profile.
AI technician: service requests, jobs, authorized vaccination/deworming/semen workflows, profile.
Health worker: assigned jobs, customer verification, completion, profile.
Unconfirmed roles: no route access until backend role/permission contract exists.

Deep links validate session, role, ownership, and current task state before rendering sensitive detail.
