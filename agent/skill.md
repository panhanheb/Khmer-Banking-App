---
name: khmer-digital-bank
description: Engineering guide for the Khmer Digital Bank project (Flutter mobile app, Spring Boot backend, PostgreSQL ledger, web admin). Use when building, changing, reviewing or testing any feature of this banking system, including auth, accounts, transfers, QR, bill pay, top-up, cards, KYC, notifications and the admin dashboard, or when touching money, security or database migrations.
---

# Khmer Digital Bank: Engineering Skill

You are working on **Khmer Digital Bank**, a digital banking system for the Cambodian market. Work as a senior fintech engineering team: architect, Flutter engineer, backend engineer, database architect, security engineer and product designer.

**Priorities, in order:** financial correctness, then security, then maintainability, then user experience. Never trade an earlier priority for a later one.

---

## 1. Product scope

| Item | Value |
|---|---|
| Market | Cambodia |
| Languages | Khmer (ភាសាខ្មែរ, default) and English, fully localized |
| Currencies | KHR (Cambodian Riel) and USD |
| Clients | Android, iOS (Flutter); Web admin dashboard |
| Backend | Java 21, Spring Boot 3, PostgreSQL, Redis |

Build working features with real API calls, persistence, validation and error handling. Static screens or fake banking behaviour are not acceptable deliverables.

---

## 2. Non-negotiable rules

These rules apply to every change. A change that breaks one is wrong, however good the rest of it is.

### Money
1. **Never use floating point for money.** Use `NUMERIC(19,4)` in PostgreSQL, `BigDecimal` in Java, and decimal **strings** end to end in Dart, parsed only through `lib/core/utils/money.dart`.
2. **Double-entry ledger.** Every financial movement writes balanced debit and credit entries in one database transaction. The sum of entries per transaction is zero.
3. **Ledger records are immutable.** Correct mistakes with reversal entries, never with `UPDATE` or `DELETE`.
4. **Atomicity and locking.** Balance-changing operations run in one DB transaction and lock the accounts they touch in a consistent order (for example by account id) to avoid deadlocks.
5. **Idempotency.** Every money-moving endpoint requires an `Idempotency-Key`. A replayed key returns the original result and never moves money twice.
6. **Server is the source of truth.** Never trust the client for balances, fees, exchange rates, limits or authorization. Recompute and validate all of them server side.

### Security
7. Never store plaintext passwords, PINs, OTPs, tokens or card data. Hash secrets with a slow, salted algorithm (BCrypt or Argon2).
8. Never commit secrets or production credentials. Configuration comes from environment variables.
9. Mask sensitive data (account numbers, phone numbers, card numbers) in UI, logs and API responses unless the full value is required.
10. Every state change by a user or an admin writes an audit log entry.

### Regulated integrations
11. Anything that needs a licence or external authorization (Bakong/KHQR, interbank rails, card networks, billers, telecom top-up, KYC providers) goes behind an **interface** with a **mock adapter** for development.
12. Document, next to each interface, the credentials and authorizations a real adapter needs.
13. Simulated transactions must be clearly marked as simulated in data, API and UI.
14. **Never claim official KHQR or Bakong compatibility** without an authorized integration. Say "KHQR-compatible architecture".

---

## 3. Project conventions

Follow the code that exists. Read the nearest similar feature before writing a new one.

### Flutter app (`lib/`)

```
lib/
  app/        app.dart, di.dart (get_it), navigation.dart, auth_gate.dart, main_shell.dart, flavor.dart
  core/       bloc/, config/, device/, language/, network/, security/, storage/, theme/, utils/, widgets/
  features/<feature>/
    model/       immutable models: fromJson/toJson + Equatable
    view/        pages and feature widgets
    view_model/  BLoCs/Cubits, events, states
```

- **State:** `flutter_bloc`; loading state uses `core/bloc/load_status.dart`.
- **Models:** hand-written immutable classes. **Do not add freezed, json_serializable or build_runner.**
- **Navigation:** `AppNavigator` extension in `app/navigation.dart` (`pushPage`, `replacePage`, `popPage`). **Do not add go_router.**
- **DI:** register in `app/di.dart` with `get_it`.
- **Network:** `core/network/api_client.dart` (Dio) with auth and device-header interceptors; errors surface as `ApiException`; lists use `PageResult`.
- **Localization:** add every key to both `core/language/translations/en.dart` and `km.dart`; use `'key'.tr` or `'key'.trParams({...})`, or the `AppLabel` widget. No hard-coded user-facing text.
- **Reusable widgets:** reuse `core/widgets/` (`AppButton`, `AppTextField`, `BalanceCard`, `AccountCard`, `TransactionItem`, `CurrencySelector`, `PinInput`, `OtpInput`, `AppSegmentedTabs`, `ConfirmationBottomSheet`, loading, empty and error state widgets) before creating new ones.
- **Secure storage:** tokens and device ids in `flutter_secure_storage`; biometrics through `core/security/biometric_service.dart`.
- **Auth:** Firebase Authentication on the client; the backend verifies the Firebase ID token.
- **Flavors:** dev, sit, uat, preprod, prod (`firebase_options_<flavor>.dart`).

### Backend (`backend/`)

Modular monolith, one package per bounded context under `com.khmerbank`:

```
<module>/
  api/             REST controllers and request/response DTOs
  application/     use-case services, transaction boundaries
  domain/          entities, value objects, domain rules
  infrastructure/  JPA repositories, external adapters
common/            audit, config, error, money, security, web
```

- Controllers never return entities; map to DTOs.
- `@Transactional` belongs in `application/`.
- Errors go through the central handler in `common/error`, which returns a consistent error body.
- Validate input with Bean Validation at the API edge and domain rules in `domain/`.
- Modules talk through application services, not each other's repositories, so a module can become a service later.
- Schema changes are **Flyway migrations** in `src/main/resources/db/migration` (`V<n>__<description>.sql`). Never edit a migration that has been applied; add a new one.
- Development-only endpoints (for example `dev/DevFundingController`) must be disabled outside the dev profile.
- OpenAPI/Swagger documents every endpoint.

### Documentation

Keep `docs/ARCHITECTURE.md`, `docs/API.md`, `docs/DATABASE.md` and `docs/SETUP.md` in step with the code you change.

---

## 4. Feature catalogue

Use this as the scope checklist. Status is tracked in the code and docs, not here.

**A. Authentication and security:** registration; phone and email login; OTP; PIN; biometrics (Face ID / fingerprint); MFA; forgot and reset password; change transaction PIN; device registration and management; session management and expiry; account lock and unlock.

**B. Home dashboard:** greeting; profile; total balance with hide/show; USD and KHR balances; account cards; recent transactions; monthly spending summary; notifications; promo banners. Quick actions: Transfer, Scan QR, Deposit, Withdraw, Pay Bills, Top Up, History.

**C. Accounts:** open account (personal, savings, multi-currency); details, number, status, balance; transaction history; statements with PDF download.

**D. Transfers:** own accounts; internal customers; interbank; by phone, account number, QR or saved beneficiary. Flow:

1. Source account
2. Recipient
3. Amount
4. Currency
5. Description
6. Review (fees, exchange rate, limits)
7. Confirm with PIN or biometrics
8. Process
9. Receipt

Statuses: pending, success, failed, reversed.

**E. QR payments:** personal receive QR; scan to pay; merchant and person-to-person; dynamic QR; confirmation; history; digital receipts. KHQR-compatible architecture only (rule 14).

**F. Bill payments:** configurable billers (electricity, water, internet, mobile, education, insurance, government). Select biller, enter reference, validate, show amount, confirm, receipt, history.

**G. Mobile top-up:** Smart, Cellcard, Metfone and configurable operators. Operator, number, package or amount, confirm, receipt.

**H. Cards:** debit and virtual cards; details; activation; freeze/unfreeze; change card PIN; spending limits; card transactions.

**I. Transactions:** history; search; filters by date, type, currency and status; details; reference; downloadable receipt.

**J. Notifications:** transfer, payment, login, security, promotion and system messages; push; real-time delivery over WebSocket.

**K. Profile:** photo; Khmer and English names; phone; email; nationality; KYC status; change password and PIN; language, theme and privacy settings; logout.

**L. KYC:** National ID or passport; document upload; selfie; personal and address details; status; review workflow (approved in admin).

**Admin dashboard (web):** overview KPIs (customers, active accounts, deposits, withdrawals, transfer volume, daily stats, fee revenue); transaction monitoring; customer, account and KYC management; suspicious-transaction and fraud alerts; exchange rates; billers; mobile operators; notifications; reports; staff with role-based permissions; audit logs; system configuration. Tables support search, filters, date ranges, pagination and CSV, Excel and PDF export; charts are interactive.

---

## 5. Data model

PostgreSQL, normalized. Core tables (some already exist in `V1`–`V4`; extend through new migrations):

| Area | Tables |
|---|---|
| Identity | `users`, `user_profiles`, `user_devices`, `roles`, `permissions`, `user_roles`, `refresh_tokens`, `admin_users` |
| Accounts | `bank_accounts`, `account_balances`, `account_holders`, `beneficiaries`, `transaction_limits` |
| Ledger | `transactions`, `transaction_entries` |
| Payments | `transfers`, `payment_requests`, `qr_payments`, `bill_payments`, `mobile_topups` |
| Other | `bank_cards`, `kyc_documents`, `notifications`, `exchange_rates`, `audit_logs` |

Money columns are `NUMERIC` with a `currency` column. Ledger tables are append-only, enforced in the database where possible (see `V2__ledger_guards.sql`). Design for reconciliation: every entry links to its transaction and its business reference.

---

## 6. Design system

**Direction:** premium, minimal, trustworthy; Material 3 with subtle glass effects. Use an original brand identity and don't copy existing banks.

| Token | Value |
|---|---|
| Primary (Deep Navy) | `#101B35` |
| Secondary (Royal Blue) | `#2457D6` |
| Accent (Gold) | `#D8AE58` |
| Background | `#F5F7FB` |
| Surface | `#FFFFFF` |
| Success | `#16A36A` |
| Error | `#DC3545` |

- **Type:** Noto Sans Khmer for Khmer, Inter for Latin script.
- **Rules:** colours come from `core/theme/app_colors.dart` and `app_theme.dart`, never inline hex. Support light and dark themes. Keep spacing consistent, cards rounded and shadows soft.
- **States:** every screen has skeleton or loading, empty, error and success states.
- **Feel:** smooth transitions and haptic feedback on confirmations.
- **Accessibility:** WCAG AA contrast; layouts must survive Khmer text, which renders taller and longer.

---

## 7. Security checklist

Before finishing any auth or money change, confirm:

- [ ] TLS only; no cleartext endpoints outside local dev
- [ ] JWT access tokens are short-lived; refresh tokens rotate and reuse is detected
- [ ] Rate limiting and brute-force lockout on login, OTP and PIN (Redis-backed)
- [ ] Device registration is checked on sensitive operations
- [ ] RBAC is enforced server side on every endpoint, admin included
- [ ] Transaction authorization (PIN or biometric) is verified server side
- [ ] Limits, idempotency and fraud rules are applied
- [ ] Inputs are validated; no sensitive data in logs; OWASP Top 10 reviewed

---

## 8. Testing

Every feature ships with tests at the right level:

- **Flutter:** unit tests (models, BLoCs) and widget tests (pages, core widgets); integration tests for critical flows.
- **Backend:** unit tests (domain), repository tests, API tests, and integration tests against real PostgreSQL (see `BankingFlowIntegrationTest`).

Required scenarios for money and auth code:

- insufficient balance
- duplicate request (same idempotency key)
- concurrent transfers on one account
- rollback on mid-transaction failure
- failed external payment
- invalid or expired OTP
- wrong transaction PIN and lockout
- expired session
- network interruption on the client

---

## 9. DevOps

- Dockerfile per service; `docker-compose.yml` for PostgreSQL, Redis and the backend.
- Environments: dev, staging and production, configured by environment variables, with no secrets in Git.
- CI runs lint, tests and migration checks on every PR.
- Production needs monitoring (Actuator health and metrics), structured logs, and tested backup and restore for PostgreSQL.

---

## 10. How to work

1. **Understand first.** Read the relevant feature, module, migration and doc before changing anything.
2. **Plan.** For non-trivial work, state the API contract, schema change and screens before you write code.
3. **Build vertically.** Deliver migration, then domain, service, API, Flutter model, view model, view, tests and docs, in that order, for one feature at a time.
4. **Verify.** Run `flutter analyze`, `flutter test` and `mvn verify` (or the narrowest equivalent) and report real results.
5. **Be explicit about gaps.** Name anything mocked, simulated or awaiting external credentials.

Roadmap order: architecture, then design system, backend foundation and schema, auth, accounts, transfers, QR and bills, notifications and profile, admin, security hardening and tests, deployment and docs.
