# ServiceNow
Digital Service Desk synthetic tickets for Service Level Adherence
# IT Service Desk Ticket & SLA Performance Analysis

**Tools:** SQL (MySQL 8.0+ CTEs, Window Functions, `RANK()`, `PERCENT_RANK()`, `LAG()`), Excel, Power BI / Tableau\
**Dataset:** `it_service_desk_tickets.csv` — **2,000 synthetic tickets** spanning **Dec 2025 – Nov 2026** (12 full months)

> **Privacy Note:** This is a **100% synthetic, anonymized ServiceNow-style dataset** modeled after healthcare IT service desk operations. It contains zero real patient, employee, or Mass General Brigham (MGB) data.

---

## Business Question & Stakeholder Context

Most Tier 1 service desk calls close in **\~5 minutes**, while escalated Tier 2/3 tickets sit in specialty queues for **hours**. Separating **frontline handle time (minutes)** from **escalated resolution time (hours)** answers three operational questions:

1. Where are **SLA breaches** actually concentrated?
2. Which high-volume, high-FCR tickets can be deflected to **self-service automation**?
3. When do demand spikes hit, and which specialty queues need staffing or triage fixes?

---

## Dataset Schema (`it_service_desk_tickets.csv`)

| Column | Type | Description |
| :--- | :--- | :--- |
| `ticket_id` | VARCHAR | Unique synthetic incident ID (`INC100001`–`INC102000`) |
| `created_at` / `resolved_at` | DATETIME | Ticket open and closure timestamps |
| `tier` | VARCHAR | `Tier 1 - FCR` vs. `Tier 2/3 - Escalated` |
| `fcr` | TINYINT | `1` = First-Contact Resolution, `0` = Escalated |
| `priority` | CHAR(2) | `P1` (2h SLA), `P2` (6h SLA), `P3` (24h SLA), `P4` (48h SLA) |
| `category` | VARCHAR | 6 support categories |
| `assignment_group` | VARCHAR | 6 queues across Tier 1, IAM, Clinical App, Network Ops, Field, Endpoint |
| `handle_time_minutes` | DECIMAL | Service desk talk/triage time in **minutes** (all tickets) |
| `escalation_resolution_hours` | DECIMAL | Blank (`NULL`) for Tier 1 FCR; **queue resolution hours** for escalated Tier 2/3 tickets only |
| `sla_target_hours` | DECIMAL | SLA target in hours by priority |
| `sla_breached` / `reopened` | TINYINT | Binary flags (`1` = yes, `0` = no) |
| `channel` | VARCHAR | `Phone`, `Self-Service Portal`, `Email`, or `Chat` |

---

## Key Analytical Findings (Verified in SQL)

### Overall KPI Summary

* **Total Tickets:** **`2,000`**
* **Tier 1 First-Contact Resolution (FCR):** **`1,446` tickets (`72.3%`)** · **Median handle time: `5.2 min`** (mean `5.5 min`) · **`0` SLA breaches**
* **Tier 2/3 Escalated:** **`554` tickets (`27.7%`)** · **Mean queue resolution: `25.59 hrs`** (median `17.11 hrs`) · drives **100% of SLA breaches (`264 / 264`)**
* **All-Ticket Handle Time:** Median **`6.2 min`** · Mean **`7.1 min`**
* **Overall SLA Compliance:** **`86.8%`** (`264` breaches · `13.2%` breach rate)
* **Overall Reopen Rate:** **`6.8%`** (`136` tickets reopened)

### 1. Category Breakdown: Automation Targets vs. SLA Risk

| Category | Tickets | % Vol | FCR % | Avg Handle | Escalated | Avg Esc (hrs) | Breaches | Breach Rate | % of Breaches |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **EHR / Clinical App Access** | 296 | 14.8% | 43.9% | 10.6 min | 166 | 27.66 | 124 | **41.9%** | **47.0%** |
| **Network & VPN** | 230 | 11.5% | 44.3% | 9.8 min | 128 | 26.86 | 84 | **36.5%** | **31.8%** |
| Hardware & Peripherals | 218 | 10.9% | 56.0% | 8.6 min | 96 | 29.95 | 36 | 16.5% | 13.6% |
| Software Requests | 219 | 11.0% | 67.1% | 7.6 min | 72 | 24.54 | 14 | 6.4% | 5.3% |
| Email & M365 | 352 | 17.6% | 80.7% | 6.4 min | 68 | 17.87 | 6 | 1.7% | 2.3% |
| **Password & MFA Reset** | **685** | **34.3%** | **96.5%** | **4.3 min** | **24** | **12.10** | **0** | **0.0%** | **0.0%** |

### 2. Assignment Group Bottlenecks

* **`Clinical App Support`** (`160` tickets): **`71.3%` breach rate** (`114` breaches), `28.19 hrs` avg queue time, `18.8%` reopen rate.
* **`Tier 2 Network Ops`** (`119` tickets): **`68.1%` breach rate** (`81` breaches), `27.72 hrs` avg queue time, `22.7%` reopen rate.
* Together, these two queues handle just **14.0% of volume (`279 / 2,000`)** yet drive **73.9% of all SLA breaches (`195 / 264`)**.
* **`Tier 1 Service Desk`** (`1,449` tickets): **`5.5 min` avg handle time**, **`0.0%` SLA breaches**.

### 3. Priority Exposure & Monday Surge

* **P1 Critical (2h SLA):** `86` tickets · `58.1%` FCR · `4.23 hrs` avg escalated queue · **`36.0%` breach rate**.
* **Monday Surge:** **`489` tickets (`24.5%` of weekly volume)**—**58% higher** than Tue–Fri avg (`309.5/day`) and **3.6×** weekends (`136.5/day`).

---

## Actionable Recommendations & Estimated Impact

1. **Automate Password & MFA Resets via Self-Service Portal** — Deflecting **40%–60%** of the `685` annual resets removes **`274–411` routine calls/year**, freeing Tier 1 capacity for higher-complexity intake and clinical escalations.
2. **Pre-Stage Monday Morning & Shift-Handoff Coverage** — Shift floating cross-trained analysts into **Monday 8:00–11:00 AM** (`489`-ticket day) and afternoon handoff windows without adding FTEs.
3. **Tighten Triage & SLA Alerts for Top-2 Queues** — Add pre-escalation diagnostic checklists and **75% elapsed-SLA alerts** for `Clinical App Support` and `Tier 2 Network Ops`. Cutting breaches in those two queues by **30%** eliminates **`~59` breaches/year**, lifting overall SLA compliance from **`86.8%` → `~89.7%`**.

---

## How to Reproduce

1. Import `it_service_desk_tickets.csv` into **MySQL 8.0+** using the schema and `LOAD DATA INFILE` template in `it_sla_analysis.sql` (converting blank `escalation_resolution_hours` to `NULL` via `NULLIF`).
2. Run sections **1–5** of `it_sla_analysis.sql` to reproduce every KPI, FCR/escalation comparison, bottleneck rank, Monday surge, and monthly MoM trend, then connect the views to **Excel**, **Power BI**, or **Tableau**.
