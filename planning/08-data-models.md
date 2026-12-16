# Data models

Client aggregates: PartnerSession, RoleCapabilities, PartnerProfile, PublicProfile, VerificationDocument, ServiceOffering, AvailabilitySchedule, Area, Job, Appointment/Booking, ServiceRequest, CustomerSummary, Prescription, WorkHistory, Notification, EarningsSummary, FreeZoneTask, Upload, SyncItem.

Backend evidence: `User`, `DoctorProfile`, `AiTechnicianProfile`, `HealthWorkerProfile`, partner applications/services, ServiceRequest, ServiceInstance, notifications, booking/telemed/clinical models. Read exact Prisma fields and route DTOs before codegen.

Security: customer details scoped to assignment; phone reveal explicit action; no local persistence of unnecessary sensitive data. Money uses explicit BDT policy.

Unresolved: Veterinary Assistant, Field Staff, Delivery, pet shop, medicine shop model/role/permission and settlement entities.
