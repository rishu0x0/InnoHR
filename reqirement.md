# Product Requirement Document (PRD): Tiered Engineering Roles & Authentication Update

## 1. Overview
This update introduces a complex 4-tier engineering hierarchy (SE, EE, DEE, AE) into the existing Flutter application, alongside a unified, tab-based registration system. The architecture requires strict relational mapping to handle dynamic assignments, cross-site delegation, and isolated data visibility, as well as distinct onboarding flows for operational staff versus government authorities.

## 2. Existing System Context
* **Admin:** Unrestricted global access. Remains unchanged.
* **Site Coordinator:** Operational role. **Constraint:** Can only be assigned to *one* site at any given time (1:1 relationship with a Site).
* **Worker:** Operational role. Assigned to sites.

## 3. New Roles & Permission Matrices

### 3.1 Superintending Engineer (SE)
* **Hierarchy Level:** Highest Engineering Rank.
* **Scope:** Global (All Sites).
* **Permissions:** * **Read-Only:** Can exclusively view the **Attendance Management** screen for ALL sites in the system.
    * **Restriction:** Has no access to site creation, user assignment, or any other functional screens.

### 3.2 Execution Engineer (EE)
* **Hierarchy Level:** Top-tier operational authority.
* **Scope:** Strictly Isolated. Only has visibility/access to Sites they personally create.
* **Permissions:**
    * **Create:** Can add new Sites.
    * **Update:** Can mark their created Sites as Active/Inactive.
    * **Assign:** Can assign a Deputy Execution Engineer (DEE) to their created Sites.
    * **View:** Can access the Attendance Management screen *only* for their created Sites.

### 3.3 Deputy Execution Engineer (DEE)
* **Hierarchy Level:** Mid-tier operational authority.
* **Scope:** Assignment-based. Visibility is restricted to the specific Sites assigned to them by an EE.
* **Permissions:**
    * **Assign (Up/Down):** Can assign an Assistant Engineer (AE) to their designated Sites.
    * **Assign (Operational):** Can assign a Site Coordinator to their designated Sites.
    * **Manage:** Can promote or demote Site Coordinators and Workers within their designated Sites (existing conditions remain unchanged).
    * **Cross-Pollination Rule:** A DEE can be assigned to multiple sites by *different* EEs. However, the assigning authority strictly belongs to the EE who created the site.

### 3.4 Assistant Engineer (AE)
* **Hierarchy Level:** Ground-tier operational authority.
* **Scope:** Assignment-based. Visibility is restricted to the specific Sites assigned to them by a DEE.
* **Permissions:**
    * **Manage:** Can Add or Remove Workers to/from their assigned Sites.
    * **Action:** Can perform Proxy Attendance for Workers and Site Coordinators, but *only* within their assigned Sites.

## 4. Authentication & Registration UI Flow

### 4.1 Tabbed Registration Interface
The `Register` screen must utilize a tabbed layout (e.g., `DefaultTabController` and `TabBar` in Flutter) to separate the onboarding pipelines cleanly without bloating a single form.
* **Tab 1: Worker (Existing Flow)**
* **Tab 2: Government Official (New Flow)**

### 4.2 Tab 1: Worker Registration (Legacy)
Retain the existing UI and logic. Includes fields for: Profile Picture, Email Address (with OTP), Full Name, Mobile Number, Aadhar Number, Aadhar/Passbook Document Uploads, and Password.

### 4.3 Tab 2: Government Official Registration (New)
A streamlined, specialized form for engineering hierarchy roles.
* **Form Fields:**
    * **Name:** Text input only.
    * **Designation:** Dropdown / List of Values (LOV). Options must strictly be: `SE`, `EE`, `DEE`, `AE`.
    * **Office:** Free-text input field (e.g., Department or Branch name).
    * **Mobile Number:** Numeric input only. Must include an integrated "Send OTP" button adjacent to or within the field.
* **Verification & Routing Logic:**
    * The official must verify their mobile number via OTP before form submission is permitted.
    * Upon successful OTP verification and form submission, the system must create the user profile, assign the selected designation role, and immediately redirect the user to their specific role-based dashboard.

## 5. Critical Assignment Logic & Constraints (For Backend & UI)
1.  **The Creator-Owner Rule:** An Execution Engineer (EE) is the absolute gatekeeper of their sites. No other EE can view, alter, or assign personnel to a site they did not create.
2.  **The DEE Floating Rule:** DEEs operate independently of the EE that hired them. DEE1 can work on Site A (created by EE1) and Site E (created by EE2) simultaneously. 
3.  **The AE Floating Rule:** Assistant Engineers (AEs) can be assigned to multiple sites by different DEEs.
4.  **The Site Coordinator Singularity:** A Site Coordinator has a strict `1:1` limitation. The UI must disable or filter out Site Coordinators from the selection dropdown if they are already actively assigned to another site.

## 6. Recommended Database Relational Updates
* `Sites` Table: Must include `created_by_ee_id` to establish the absolute EE boundary.
* `Site_DEE_Map` Table: Junction table linking `site_id` and `dee_id`.
* `Site_AE_Map` Table: Junction table linking `site_id` and `ae_id`.
* `Site_Coordinator_Map` Table: Must enforce a unique constraint on `coordinator_id` to prevent multi-site assignment.

## 7. Frontend (Flutter) UI Requirements
* **Registration Routing:** Implement a single `RegisterScreen` wrapper containing the TabBar, ensuring state is managed independently for both forms so data isn't lost when toggling tabs.
* **Dynamic Routing:** The Bottom Navigation or Drawer must dynamically render menu items post-login based on the user's role and database mappings. 
* **SE View:** The SE dashboard should immediately load a global list of sites specifically for attendance tracking, hiding all administrative FABs (Floating Action Buttons).
* **Dropdown Filtering:** When an EE or DEE opens an "Assign User" bottom sheet or dialog, the API must filter the available list of users based on the assignment rules.