# Role permission matrix

Legend: confirmed route family, but backend response/role policy must remain authority.

| Capability | DOCTOR | AI_TECHNICIAN | HEALTH_WORKER | Requested unconfirmed roles |
|---|---:|---:|---:|---:|
| Login/profile | Yes | Yes | Yes | No grant |
| Dashboard/jobs | Yes | Yes | Yes | Resolve |
| Bookings | Backend route; verify policy | Backend route; verify policy | Backend route; verify policy | Resolve |
| Clinical service/treatment | Doctor only unless explicit | No assumption | No assumption | Resolve |
| AI/semen technician workflows | No assumption | Yes where service enabled | No assumption | Resolve |
| Vaccination/deworming | Only authorized workflow | Technician workflow | Only explicit policy | Resolve |
| Customer minimum data | Assigned task only | Assigned task only | Assigned task only | Resolve |
| Phone reveal | Guarded backend action | Guarded backend action | Guarded backend action | Resolve |
| Service management | Provider authorization | Provider authorization | Provider authorization | Resolve |
| Availability | Yes if provider | Yes if provider | Yes if provider | Resolve |
| Earnings | Endpoint/policy verify | Endpoint/policy verify | Endpoint/policy verify | Resolve |
| Admin/system functions | No | No | No | No |

Role claims, session status, ownership, permissions, and server response beat this planning matrix. Divergent backend role enums are a release blocker.
