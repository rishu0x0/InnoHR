# App Feature Requirements: Site & Role Management

## Overview
This document outlines the requirements for implementing role promotion/demotion functionalities, a new site management dashboard, geolocation integration, and specific business rules for site-coordinator assignments. These features are strictly governed by Admin-level permissions.

---

## Task 1: Role Management (Promote / Demote)
**Target File:** `workers_in_my_sites.dart`
**Description:** Implement Admin-only controls to upgrade or downgrade user roles between Worker and Site Coordinator.

* **Visibility & Permissions:**
    * The "3 dots" contextual menu on a user's list item must conditionally render the Promote/Demote options **only** if the logged-in user is an `Admin`.
* **Business Logic:**
    * **Worker:** The lowest rank. The Admin should only see the option to **"Promote to Site Coordinator"**.
    * **Site Coordinator:** A higher rank. The Admin should only see the option to **"Demote to Worker"**.
* **Action:** Triggering these options should immediately update the user's role in the database and refresh the UI to reflect the new state.

---

## Task 2: Manage Sites Dashboard
**Target File:** `manage_sites.dart` (New Screen)
**Description:** A new dashboard for Admins to view, filter, and manage the operational status of all work sites.

* **UI Components:**
    * **Search Bar:** Allow the Admin to search sites by name or relevant identifiers.
    * **Filters:** A "3 dots" menu or filter icon at the top to filter the list by `Active Sites` and `Inactive Sites`.
    * **Site List:** Display sites as Cards.
    * **Status Toggle:** Inside each Site Card, provide an actionable element (e.g., a toggle or menu) allowing the Admin to mark the site as **Active** or **Inactive**.
    * **Floating Action Button (FAB):** Located at the bottom right corner, labeled "Add Site".
* **Navigation & State:**
    * Clicking the FAB redirects the Admin to `add_site_screen.dart`.
    * Upon successfully creating a new site and popping back to `manage_sites.dart`, the site list must dynamically update to include the newly added site.

---

## Task 3: Geolocation Integration for Site Creation
**Target File:** `add_site_screen.dart`
**Description:** Enhance the site creation process by utilizing device GPS functionality.

* **Feature:** Add a "Use Current Location" button.
* **Behavior:** When tapped, the app should request location permissions (if not already granted), fetch the current latitude and longitude, and automatically populate the corresponding coordinate fields in the form.

---

## Task 4: Site-Coordinator Assignment Constraints
**Target Component:** Assignment Logic / Database Layer
**Description:** Enforce strict business rules regarding how coordinators are attached to sites.

* **Rule 1 (1-to-N):** A single site can have **multiple** Site Coordinators assigned to it.
* **Rule 2 (Exclusive Assignment):** A single Site Coordinator can only be assigned to **one** site at any given time. If they are assigned to a new site, their previous assignment must be overwritten or cleared.