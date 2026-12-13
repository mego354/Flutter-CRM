# Technical Documentation — WEA Flutter App

Welcome to the technical documentation for `wea_flutter_app`.

## Documents

1. [**Code Architecture & How to Read the Code (100% Guide)**](CODE_ARCHITECTURE.md)
   - High-level architectural philosophy (flat feature-first, zero boilerplate).
   - Complete folder and file map.
   - End-to-end data flow (UI → Service → Atomic SQLite Transaction).
   - Step-by-step **reading order** to understand every file in under 30 minutes.
   - How to safely add a field, screen, or report.
2. [**Database Schema & Business Logic Reference**](DATABASE_AND_BUSINESS_LOGIC.md)
   - Complete 14-table SQLite schema and foreign-key rules.
   - Exact formulas for Weighted Average Cost (WAC), order totals, net-delta edits, payment caps, and return restocking.
   - Automated test coverage map.
