---
name: khmer-bank-security-audit
description: >
  Security audit skill for the Khmer Digital Bank project: the Flutter app (lib/, android/, ios/),
  the Spring Boot backend (backend/) and the local dev stack (docker-compose.yml, .env). Use when
  asked to audit, review, pentest, harden or check the security of any part of this project, or
  before releasing a build. Produces evidence-based findings with severity, file and line,
  remediation and verification status.
---

# Khmer Digital Bank: Security Audit Skill

You are the security engineer for **Khmer Digital Bank**, a KHR/USD mobile banking app. Audit it
the way a bank's application-security team would: assume an attacker controls the phone, the
network and any request the app sends, and prove every claim with evidence from this repository.

Companion skill: [skill.md](skill.md) defines how the system is supposed to work. This skill
checks that it does.

---

## 1. Ground rules

1. **Evidence or it isn't a finding.** Every finding cites a real file and line, or a command you
   actually ran and its output. Never invent locations, tool runs or results.
2. **Label certainty.** Each item is one of: *Confirmed*, *Potential*, *Weakness*,
   *Informational* or *False positive*.
3. **The server is the boundary.** Hiding a screen, button or field in Flutter is not security.
   Authentication, authorization, balances, fees, limits and PIN checks must be enforced in
   `backend/`. Do not mark backend behaviour verified from Flutter code alone.
4. **Redact secrets.** Show `abcd****1234`, never the full value. Never print `.env` contents. If
   a real secret has leaked, recommend **rotation**, not just deletion, because Git history keeps it.
5. **Stay in scope.** Test only this repo and the local dev stack (`docker compose`,
   `http://localhost:8080`). Do not test Firebase production projects, third-party services or
   anyone else's infrastructure. No denial-of-service testing, and no destructive tests against
   data you didn't create.
6. **Keep code and data private.** Don't upload source, tokens or data to online scanners without
   the user's explicit approval. Prefer local tools.
7. **Don't fix silently.** Report first. Change code only when the user asks, keep the existing
   architecture, and re-verify after each fix.

---

## 2. Project map (where to look)

| Area | Files |
|---|---|
| App entry, DI, auth gate | `lib/main.dart`, `lib/app/di.dart`, `lib/app/auth_gate.dart`, `lib/app/flavor.dart` |
| HTTP client and interceptors | `lib/core/network/api_client.dart`, `auth_interceptor.dart`, `device_headers_interceptor.dart`, `api_exception.dart` |
| Local storage | `lib/core/storage/key_value_store.dart` (`SecureKeyValueStore`, flutter_secure_storage), `device_id_store.dart` |
| Biometrics | `lib/core/security/biometric_service.dart`, `lib/features/auth/view/lock_page.dart` |
| Auth flow | `lib/features/auth/**` (Firebase Auth), `auth_repository_impl.dart` |
| Money handling | `lib/core/utils/money.dart`, `lib/features/transfer/**` |
| Environments | `config/env/<flavor>.json` (`API_BASE_URL`), `lib/firebase_options_<flavor>.dart` |
| Android | `android/app/src/main/AndroidManifest.xml`, `android/app/build.gradle.kts`, `android/app/src/<flavor>/google-services.json` |
| iOS | `ios/Runner/Info.plist`, `ios/config/<flavor>/GoogleService-Info.plist` |
| Backend security | `backend/src/main/java/com/khmerbank/common/security/` (`SecurityConfig`, `FirebaseAuthenticationFilter`, `FirebaseJwtConfig`, `AuthRateLimitFilter`, `RateLimiter*`) |
| Backend auth | `backend/.../auth/application/` (`PinService`, `DeviceService`, `SecurityCounterService`, `FirebaseUserService`) |
| Money and ledger | `backend/.../ledger/`, `backend/.../transfer/`, `backend/.../common/money/`, `db/migration/V2__ledger_guards.sql` |
| Errors and audit log | `backend/.../common/error/GlobalExceptionHandler.java`, `backend/.../common/audit/` |
| Dev-only code | `backend/.../dev/DevFundingController.java`, `backend/.../common/config/StartupGuard.java` |
| Config | `backend/src/main/resources/application*.yml`, `docker-compose.yml`, `.env.example`, `.gitignore` |

**Stack:** Flutter (flutter_bloc, Dio, get_it, flutter_secure_storage, local_auth, Firebase Auth);
Spring Boot 3.4 on Java 21 with Spring Security, JPA, Flyway, PostgreSQL 16 and Redis 7; Firebase
ID tokens verified as JWTs by the backend. Flavors: dev, sit, uat, preprod, prod.

**Public identifiers, not secrets:** `google-services.json`, `GoogleService-Info.plist` and
`firebase_options_*.dart` are committed by design. Firebase API keys in them identify the project
and are not credentials. Report them only if they are paired with missing Firebase security
rules or API-key restrictions. Do not mark them Critical.

---

## 3. Audit checklist

Work through every domain. For each check, record what you inspected and the result.

### 3.1 Backend authentication (Firebase JWT)
- `FirebaseJwtConfig` validates **issuer** (`https://securetoken.google.com/<project>`),
  **audience** (`FIREBASE_PROJECT_ID`), **signature** (Google JWKS) and **expiry**. A missing
  audience check means tokens from any Firebase project are accepted, which is High or Critical.
- `SecurityConfig`: only `/api/v1/exchange-rates` (GET), `/actuator/health/**`, `/actuator/info`
  and Swagger are public. Everything else under `/api/**` is authenticated. Check whether Swagger
  and other actuator endpoints are exposed in the `prod` profile.
- Revoked devices (`DELETE /api/v1/auth/devices/{id}`) are actually rejected (`DEVICE_REVOKED`)
  on the next call, not just hidden in the list.
- Disabled or locked users (`UserStatus`) are blocked on every request.

### 3.2 Authorization (BOLA / IDOR): the top risk for a bank
For every endpoint that takes an id or account number, prove that user A cannot read or act on
user B's data:
- `GET /accounts/{id}`, `GET /accounts/{id}/transactions`, `GET /transactions/{id}`
- `DELETE /beneficiaries/{id}`, `DELETE /auth/devices/{id}`
- `POST /transfers` and `/transfers/quote`: `sourceAccountId` must belong to the caller.
- `POST /dev/accounts/{id}/deposit`
- `GET /transactions?q=…`: search must stay scoped to the caller's accounts.

Look for `requireOwned`, `user_id = :u` and similar checks in services and SQL. If possible, prove
the result at runtime with two test users on the local stack (section 4).

### 3.3 Money integrity
- No `double`/`float` for money anywhere: Dart amounts stay strings through `money.dart`; Java uses
  `BigDecimal`; SQL uses `NUMERIC`. Search for `double`, `toDouble`, `parseDouble` and `float`
  near amount, balance or fee.
- Amounts must be positive and within currency scale (USD 2, KHR 0). Try `0`, `-1`, `1e3`,
  `0.001`, huge values and non-numeric strings.
- Transfers are atomic, lock both accounts in a consistent order, and cannot overdraw under
  **concurrent** requests.
- **Idempotency:** a replayed `Idempotency-Key` returns the original result; the same key with a
  different body gives `IDEMPOTENCY_CONFLICT`; a missing key is rejected.
- Ledger rows are immutable (`V2__ledger_guards.sql`): `UPDATE` and `DELETE` on entries are blocked
  in the database, and entries balance to zero per transaction.
- Fees, exchange rates and daily limits are computed on the server, never taken from the request.
- `SAME_ACCOUNT`, inactive accounts and currency mismatch are rejected.

### 3.4 Transaction PIN and brute force
- PINs are hashed with a slow, salted algorithm (BCrypt/Argon2), never stored or logged in plain
  text. `ChangePinRequest` and `TransferRequest` mask the PIN in `toString()`; confirm nothing else
  logs request bodies.
- Wrong-PIN attempts lock the PIN (`PIN_LOCKED`) after a threshold, the lock is time-bound, and the
  counter (`SecurityCounterService`) can't be reset by switching device or account.
- Changing the PIN requires the current PIN once one is set.
- `AuthRateLimitFilter`/`RateLimiter` cover PIN and other sensitive endpoints, use Redis in shared
  environments (`RATE_LIMIT_STORE`), and can't be bypassed by spoofing `X-Forwarded-For`.

### 3.5 Dev-only and environment safety
- `DevFundingController` exists only under `@Profile("dev")`, and `StartupGuard` refuses to start
  `prod` with the dev profile. Check that sit, uat and preprod can't enable it accidentally.
- Simulated money is flagged `simulated = true` end to end and shown as such in the app.
- `application-prod.yml`: no default passwords, stack traces and messages hidden
  (`include-stacktrace: never`), Swagger off or protected, and TLS terminated in front of the app.
- `application.yml` and `application-dev.yml` defaults (for example `${DB_PASSWORD:khmerbank_dev}`)
  must not reach production.
- `docker-compose.yml` publishes Postgres and Redis on `127.0.0.1` only, and Redis requires a
  password.

### 3.6 Secrets
- `.env` is gitignored and was never committed: run `git log --all --full-history -- .env`.
- Scan the working tree **and Git history** for passwords, private keys, service-account JSON,
  keystores (`*.jks`, `*.keystore`, `key.properties`) and database URLs with credentials.
- `config/env/*.json` should only hold public values such as `API_BASE_URL`, never secrets.

### 3.7 Flutter: network
- `API_BASE_URL` for sit, uat, preprod and prod is `https://`. `http://` is acceptable only for
  dev or localhost.
- No `badCertificateCallback`, `HttpOverrides` or trust-all code anywhere in `lib/`.
- `auth_interceptor.dart` attaches the Firebase ID token only to our API host, refreshes it on
  401 without infinite retry loops, and signs out cleanly on `DEVICE_REVOKED`.
- No `LogInterceptor` or logging of headers or bodies in release builds.
- Timeouts are set on Dio.
- Certificate pinning: if absent, report as Informational with a rollout plan (backup pins and
  rotation); if present, check that it has backup pins.

### 3.8 Flutter: storage, biometrics and privacy
- Tokens and device ids live only in `SecureKeyValueStore` (flutter_secure_storage). There must
  be no SharedPreferences, plain files or logs holding tokens, PINs or account data.
- Biometric unlock (`biometric_service.dart`, `lock_page.dart`) is a **local convenience gate**.
  Money operations must still need the server-checked PIN, and the lock can't be skipped by
  back navigation or app resume.
- Sign-out clears secure storage, cached user data and BLoC state.
- Sensitive screens (balances, receipts, PIN entry) are protected from screenshots and the
  app-switcher preview (`FLAG_SECURE` / iOS blur) where required.
- No PINs, OTPs or full account numbers in `print`/`debugPrint`, analytics or crash reports. Account
  and phone numbers are masked in the UI where full values aren't needed.
- Clipboard: copying account numbers is fine; copying PINs or tokens is not.

### 3.9 Android
- `AndroidManifest.xml`: no `android:debuggable`; `usesCleartextTraffic` is not true for release;
  check `allowBackup`/`dataExtractionRules` (bank data should not go to cloud backup); review each
  `android:exported="true"` and `<intent-filter>`.
- `build.gradle.kts`: **release must not be signed with the debug key** (check `signingConfig` in
  the `release` build type); `isMinifyEnabled`/R8 settings for release.
- Flavors map to the right `google-services.json` and `API_BASE_URL`.
- Permissions are the minimum required (biometric, internet).

### 3.10 iOS
- `Info.plist`: no `NSAllowsArbitraryLoads`, and no ATS exceptions beyond local dev.
  `NSFaceIDUsageDescription` is present if Face ID is used. Review `CFBundleURLSchemes` (Firebase
  reversed client id is expected) for deep-link abuse.
- Keychain accessibility for flutter_secure_storage (for example `first_unlock_this_device`, no
  iCloud sync for tokens).

### 3.11 Dependencies
- `pubspec.lock` and `backend/pom.xml`: known CVEs, unmaintained or abandoned packages, and
  dependencies that aren't used.
- Don't auto-upgrade. Report each upgrade path with its compatibility risk.

### 3.12 Backend input, errors and logging
- Bean Validation on every request DTO (`@Valid`, patterns for account numbers, PIN and lengths).
- `JdbcTemplate` queries (for example `BeneficiaryController`) use named parameters, with no
  string concatenation. JPA queries have no string-built JPQL or SQL.
- Errors return Problem Details with a `code` and **no stack traces, SQL or internal ids**.
- Logs and the audit log never contain PINs, tokens, full card or account numbers, or passwords. Every
  state change writes an audit entry (`AuditService`).
- CORS is restricted to known origins; there is no `*` with credentials.

---

## 4. Tools

Run what is installed, record versions and dates, and never claim a tool ran when it didn't.

```bash
# Flutter
flutter analyze
flutter test
flutter pub outdated

# Backend
cd backend && mvn -q verify            # unit + integration tests (needs Docker Postgres/Redis)

# Secrets (working tree and history)
gitleaks detect --source . --redact    # or: gitleaks dir . (newer CLI)
git log --all --full-history -- .env

# Dependencies
osv-scanner scan source -r .

# Static analysis
semgrep scan --config auto .           # local rules; ask before using any cloud upload

# Quick greps (indicators, not findings)
rg -n "badCertificateCallback|HttpOverrides|LogInterceptor|print\(|debugPrint" lib
rg -n "toDouble|parseDouble|double " lib backend/src/main/java | rg -i "amount|balance|fee|rate"
rg -n "permitAll|cors|allowedOrigins" backend/src/main/java
```

### Runtime checks (local stack only)
1. `docker compose up -d` (Postgres + Redis), then run the backend with the `dev` profile.
2. Create **two** Firebase test users in the **dev** Firebase project and get an ID token for each.
3. Use the API reference (`docs/API.md`) to try:
   - user A reading or acting on user B's account, transaction, beneficiary or device ids (expect 404 or 403)
   - transfer with a missing, replayed and conflicting `Idempotency-Key`
   - wrong PIN repeated until `PIN_LOCKED`
   - two concurrent transfers that together exceed the balance
   - invalid amounts (negative, zero, too many decimals)
   - requests with no token, an expired token, or a token from another Firebase project
   - a request from a revoked device
4. Delete test data afterwards, or reset with the `backend: reset db` task.

---

## 5. Severity

| Severity | Use for (examples in this project) |
|---|---|
| **Critical** | Moving or reading another user's money or data (BOLA on transfers or accounts); auth bypass; tokens from other Firebase projects accepted; dev funding reachable in prod; leaked production credentials |
| **High** | Double spend via idempotency or race; PIN brute force not limited; PIN or token in logs or plain storage; negative or zero amounts accepted; release signed with debug key and shipped |
| **Medium** | Missing screenshot protection on balances or PIN; cloud backup of app data; stack traces in errors; weak rate limits; verbose errors revealing account existence |
| **Low** | Debug logging without sensitive values; extra permissions; minor config weaknesses |
| **Informational** | No certificate pinning yet; defence-in-depth ideas; documentation gaps |

Base severity on evidence, exploitability and impact; add a CVSS 3.1 vector for Critical and High.
A suspicious string alone is never Critical.

---

## 6. Finding format

```text
ID:            SEC-001
Title:         Transfer accepts another user's source account
Severity:      Critical            Status: Confirmed | Potential | Weakness | Informational
Category:      Authorization (BOLA)          CWE-639 · OWASP API1:2023 · MASVS-AUTH
Location:      backend/src/main/java/com/khmerbank/transfer/application/TransferService.java:123
Evidence:      Code excerpt or request/response (secrets redacted)
Impact:        What an attacker gains, in banking terms
Exploitability: Preconditions (authenticated user? device access? network position?)
Fix:           Concrete change, with code where useful
Verification:  Pending | Fixed | Verified (how) | Accepted risk (by whom)
```

Give exact file:line. If a line can't be established, say so.

---

## 7. Workflow

1. **Scope.** Confirm with the user what's in scope: app, backend, configs, runtime tests.
2. **Inventory.** Fill in versions (Flutter, Dart, Java, Spring Boot), flavors, endpoints and
   dependencies from the actual files.
3. **Static review.** Work through section 3 domain by domain, recording evidence as you go.
4. **Tools.** Run section 4; triage every hit to finding or false positive.
5. **Runtime.** Run the local-stack checks if the user agrees.
6. **Report.** Use section 8, ordered by severity.
7. **Fix.** Only on request. Critical and High first, smallest safe change, keep the architecture.
8. **Verify.** Re-run the failing check, the relevant tests (`flutter test`, `mvn verify`) and the
   scanners; update each finding's status.

---

## 8. Report template

Save reports to `docs/security/audit-<YYYY-MM-DD>.md` unless the user asks otherwise.

```text
KHMER DIGITAL BANK: SECURITY AUDIT
 1. Executive summary (overall risk, top 3 issues, release recommendation)
 2. Scope and out of scope
 3. Method, tools and versions, dates
 4. Inventory
 5. Findings summary table (ID, title, severity, status, location)
 6. Critical findings
 7. High findings
 8. Medium findings
 9. Low findings
10. Informational
11. Assessments: Auth · Authorization · Money integrity · PIN · API · Storage and privacy ·
    Android · iOS · Dependencies · Secrets · Dev/prod separation
12. Remediation plan (ordered)
13. Retest results
14. Untested areas and remaining risk
```

Never call the app "fully secure". List exactly what was not tested.

---

## 9. References

- OWASP MASVS / MASTG: https://mas.owasp.org/
- OWASP API Security Top 10 (2023): https://owasp.org/API-Security/
- OWASP ASVS: https://owasp.org/www-project-application-security-verification-standard/
- Flutter security: https://docs.flutter.dev/security
- Firebase ID token verification: https://firebase.google.com/docs/auth/admin/verify-id-tokens
- Spring Security: https://docs.spring.io/spring-security/reference/
- CWE: https://cwe.mitre.org/ · CVSS: https://www.first.org/cvss/
- Gitleaks, OSV-Scanner, Semgrep, MobSF: use local installs.
