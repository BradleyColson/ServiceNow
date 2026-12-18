-- =============================================================================
-- IT Service Desk Ticket & SLA Performance Analysis (MySQL 8.0+)
-- Synthetic ServiceNow-style dataset: 2,000 tickets (Dec 2025 – Nov 2026)
-- Stack: SQL (MySQL 8.0+ CTEs, Window Functions), Excel, Power BI / Tableau
-- Author: Bradley Colson | github.com/BradleyColson
-- =============================================================================

-- 0. Table Setup (Optional schema for CSV ingestion)
DROP TABLE IF EXISTS it_service_desk_tickets;

CREATE TABLE it_service_desk_tickets (
    ticket_id                    VARCHAR(20) PRIMARY KEY,
    created_at                   DATETIME NOT NULL,
    resolved_at                  DATETIME NOT NULL,
    tier                         VARCHAR(30) NOT NULL,  -- 'Tier 1 - FCR' / 'Tier 2/3 - Escalated'
    fcr                          TINYINT(1) NOT NULL,   -- 1 = First-Contact Resolution, 0 = Escalated
    priority                     CHAR(2) NOT NULL,      -- P1, P2, P3, P4
    category                     VARCHAR(60) NOT NULL,
    assignment_group             VARCHAR(60) NOT NULL,
    handle_time_minutes          DECIMAL(6, 1) NOT NULL, -- Service desk talk/triage time (minutes)
    escalation_resolution_hours  DECIMAL(8, 2) NULL,     -- NULL for Tier 1 FCR; queue hours for Tier 2/3
    sla_target_hours             DECIMAL(6, 1) NOT NULL,
    sla_breached                 TINYINT(1) NOT NULL,   -- 0 = met, 1 = breached
    reopened                     TINYINT(1) NOT NULL,   -- 0 = no, 1 = yes
    channel                      VARCHAR(40) NOT NULL
);

-- Example bulk load (adjust path for local MySQL secure_file_priv folder)
-- LOAD DATA INFILE 'C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/it_service_desk_tickets.csv'
-- INTO TABLE it_service_desk_tickets
-- FIELDS TERMINATED BY ',' ENCLOSED BY '"' LINES TERMINATED BY '\n'
-- IGNORE 1 ROWS
-- (ticket_id, created_at, resolved_at, tier, fcr, priority, category,
--  assignment_group, handle_time_minutes, @esc_hrs, sla_target_hours,
--  sla_breached, reopened, channel)
-- SET escalation_resolution_hours = NULLIF(@esc_hrs, '');


-- =============================================================================
-- 1. OVERALL EXECUTIVE KPI SUMMARY (FCR vs. ESCALATED QUEUE)
-- Expected output: 2,000 tickets | 72.3% FCR (1,446) | 27.7% Escalated (554) |
--                  5.2 min FCR median handle | 25.59 hr escalated avg |
--                  86.8% SLA compliance (264 breaches) | 6.8% reopen rate
-- =============================================================================
SELECT
    COUNT(*)                                                                  AS total_tickets,
    SUM(fcr)                                                                  AS fcr_tickets,
    ROUND(AVG(fcr) * 100.0, 1)                                                AS fcr_rate_pct,
    SUM(CASE WHEN fcr = 0 THEN 1 ELSE 0 END)                                  AS escalated_tickets,
    ROUND(SUM(CASE WHEN fcr = 0 THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 1)     AS escalation_rate_pct,
    ROUND(AVG(CASE WHEN fcr = 1 THEN handle_time_minutes END), 1)             AS avg_fcr_handle_min,
    ROUND(AVG(handle_time_minutes), 1)                                        AS avg_all_handle_min,
    ROUND(AVG(escalation_resolution_hours), 2)                                AS avg_escalated_hrs,
    SUM(sla_breached)                                                         AS total_sla_breaches,
    ROUND((1 - SUM(sla_breached) * 1.0 / COUNT(*)) * 100.0, 1)                AS sla_compliance_pct,
    SUM(reopened)                                                             AS total_reopened,
    ROUND(AVG(reopened) * 100.0, 1)                                           AS reopen_rate_pct
FROM it_service_desk_tickets;

-- Median Tier 1 FCR Handle Time (MySQL 8.0+ window function)
WITH ranked_fcr AS (
    SELECT
        handle_time_minutes,
        ROW_NUMBER() OVER (ORDER BY handle_time_minutes) AS rn,
        COUNT(*) OVER ()                                 AS cnt
    FROM it_service_desk_tickets
    WHERE fcr = 1
)
SELECT ROUND(AVG(handle_time_minutes), 1) AS median_fcr_handle_min
FROM ranked_fcr
WHERE rn IN (FLOOR((cnt + 1) / 2), CEIL((cnt + 1) / 2));


-- =============================================================================
-- 2. CATEGORY VOLUME VS. FCR %, HANDLE TIME, ESCALATION & SLA BREACH SHARE
-- Uses CTEs + PERCENT_RANK() to surface automation targets vs. SLA risk
-- =============================================================================
WITH category_stats AS (
    SELECT
        category,
        COUNT(*)                                                              AS ticket_volume,
        ROUND(AVG(fcr) * 100.0, 1)                                            AS fcr_pct,
        ROUND(AVG(handle_time_minutes), 1)                                    AS avg_handle_min,
        SUM(CASE WHEN fcr = 0 THEN 1 ELSE 0 END)                              AS escalated_count,
        ROUND(AVG(escalation_resolution_hours), 2)                            AS avg_esc_hrs,
        SUM(sla_breached)                                                     AS total_breaches,
        ROUND(SUM(sla_breached) * 100.0 / COUNT(*), 1)                        AS breach_rate_pct,
        ROUND(AVG(reopened) * 100.0, 1)                                       AS reopen_rate_pct
    FROM it_service_desk_tickets
    GROUP BY category
),
totals AS (
    SELECT SUM(ticket_volume) AS all_tix, SUM(total_breaches) AS all_breaches
    FROM category_stats
)
SELECT
    c.category,
    c.ticket_volume,
    ROUND(c.ticket_volume * 100.0 / t.all_tix, 1)                             AS vol_share_pct,
    c.fcr_pct,
    c.avg_handle_min,
    c.escalated_count,
    c.avg_esc_hrs,
    c.total_breaches,
    c.breach_rate_pct,
    ROUND(c.total_breaches * 100.0 / t.all_breaches, 1)                       AS share_of_breaches_pct,
    c.reopen_rate_pct,
    ROUND(PERCENT_RANK() OVER (ORDER BY c.breach_rate_pct), 2)                AS breach_pct_rank
FROM category_stats c
CROSS JOIN totals t
ORDER BY c.breach_rate_pct DESC;


-- =============================================================================
-- 3. PRIORITY (P1–P4) & ASSIGNMENT GROUP BOTTLENECK RANKING
-- =============================================================================
-- 3A. Priority Breakdown
SELECT
    priority,
    COUNT(*)                                                                  AS tickets,
    ROUND(AVG(fcr) * 100.0, 1)                                                AS fcr_pct,
    ROUND(AVG(handle_time_minutes), 1)                                        AS avg_handle_min,
    ROUND(AVG(escalation_resolution_hours), 2)                                AS avg_esc_hrs,
    ROUND(AVG(sla_target_hours), 1)                                           AS sla_target_hrs,
    SUM(sla_breached)                                                         AS breaches,
    ROUND(SUM(sla_breached) * 100.0 / COUNT(*), 1)                            AS breach_rate_pct
FROM it_service_desk_tickets
GROUP BY priority
ORDER BY priority ASC;

-- 3B. Assignment Group Bottleneck Ranking (RANK())
SELECT
    RANK() OVER (ORDER BY SUM(sla_breached) * 1.0 / COUNT(*) DESC)            AS breach_rank,
    assignment_group,
    COUNT(*)                                                                  AS tickets,
    ROUND(AVG(handle_time_minutes), 1)                                        AS avg_handle_min,
    ROUND(AVG(escalation_resolution_hours), 2)                                AS avg_esc_hrs,
    SUM(sla_breached)                                                         AS breaches,
    ROUND(SUM(sla_breached) * 100.0 / COUNT(*), 1)                            AS breach_rate_pct,
    ROUND(AVG(reopened) * 100.0, 1)                                           AS reopen_rate_pct
FROM it_service_desk_tickets
GROUP BY assignment_group
ORDER BY breach_rank ASC;


-- =============================================================================
-- 4. DAY-OF-WEEK & SHIFT-HANDOFF SURGE ANALYSIS
-- =============================================================================
SELECT
    DAYNAME(created_at)                                                       AS day_of_week,
    COUNT(*)                                                                  AS tickets,
    ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM it_service_desk_tickets), 1)
                                                                              AS share_of_week_pct,
    ROUND(AVG(handle_time_minutes), 1)                                        AS avg_handle_min,
    ROUND(SUM(sla_breached) * 100.0 / COUNT(*), 1)                            AS breach_rate_pct
FROM it_service_desk_tickets
GROUP BY DAYNAME(created_at), WEEKDAY(created_at)
ORDER BY WEEKDAY(created_at) ASC;


-- =============================================================================
-- 5. MONTHLY TREND WITH MoM VOLUME & BREACH-RATE DELTAS (LAG + ROLLING AVG)
-- =============================================================================
WITH monthly_metrics AS (
    SELECT
        DATE_FORMAT(created_at, '%Y-%m')                                      AS year_month,
        COUNT(*)                                                              AS tickets,
        ROUND(AVG(fcr) * 100.0, 1)                                            AS fcr_pct,
        ROUND(SUM(sla_breached) * 100.0 / COUNT(*), 1)                        AS breach_rate_pct
    FROM it_service_desk_tickets
    GROUP BY DATE_FORMAT(created_at, '%Y-%m')
)
SELECT
    year_month,
    tickets,
    tickets - LAG(tickets) OVER (ORDER BY year_month)                         AS mom_volume_delta,
    fcr_pct,
    breach_rate_pct,
    ROUND(breach_rate_pct - LAG(breach_rate_pct) OVER (ORDER BY year_month), 1)
                                                                              AS mom_breach_pp_delta,
    ROUND(AVG(breach_rate_pct) OVER (
        ORDER BY year_month
        ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
    ), 1)                                                                     AS rolling_3m_breach_pct
FROM monthly_metrics
ORDER BY year_month ASC;