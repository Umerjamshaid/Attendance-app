# Phase 6.3: Optional office check-in area

Switch to the office, then open Manage Offices > Check-in area as its owner.
Use the current position while onsite or enter decimal coordinates and a
radius of 25 to 5,000 meters. Save to enable. Turning the switch off and
saving removes the coordinates. Non-owners cannot read or edit the center.

The database uses the reported GPS accuracy as a margin. Only a fix whose
accuracy circle fits inside the area passes. A fix definitely outside returns
an out-of-area message; an overlapping or unusable fix returns a GPS message.
The office's existing hours and photo check remain independent. There is no
background location collection and no new tracking data. A geofence evaluates
the coordinates submitted by the device; it is not proof against GPS spoofing.

## Staging

1. Apply `20261208125437_office_geofence.sql` first, then deploy the updated
   `submit-attendance` Edge Function. The database also checks finalization for
   older functions and an area changed while a photo was uploading.
2. Install the Flutter build and leave the area off for one office. Verify an
   ordinary check-in still saves. Configure the second office while onsite.
3. Test a clear fix inside, a clear fix outside, and an approximate fix near
   the edge. For deliberate rejections, verify no new check-in or evidence
   row appears. Preflight rejects before uploading; a rejected finalization
   after upload follows the existing orphan-photo cleanup.
4. Switch offices and try a check-in in each. Check that a non-owner cannot
   open settings and that disabling restores the original check-in flow.

Test with real devices before applying to production. No plan, quota, or
location configuration is enabled by the migration itself.
