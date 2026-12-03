# Project Specification: Enterprise Order & Payment Orchestration Hub (IBM ACE v12 + Angular)

Act as Senior Enterprise Integration Architect (IBM App Connect Enterprise v12) and Senior Angular Frontend Engineer. Build complete, graduation-level full-stack integration project:
1. Multi-application **IBM App Connect Enterprise (ACE) v12** backend deployed to local ACE v12 runtime.
2. Modern **Angular** web app — interactive test bench and monitoring dashboard for every ACE endpoint, message flow, and integration pattern.

Work systematically in phases, verify each phase against local environment before next.

---

## Local Environment Context
- **OS:** [Windows / Linux — or auto-detect]
- **IBM ACE v12 Install Path:** [e.g., C:\Program Files\IBM\ACE\12.0.x.x — or auto-detect]
- **Integration Server / Node:** [e.g., local independent Integration Server on HTTP port 7800, Admin port 7600 — or create new workdir]
- **Database (ODBC):** [e.g., MS SQL Server / PostgreSQL / SQLite via ODBC DSN name — or specify if DDL scripts + ODBC config needed]
- **IBM MQ:** [Available with Queue Manager name / Not installed — if unavailable, simulate async queues using ACE local File/HTTP loopback or embedded flows, prefer real MQInput/MQOutput if MQ detected]
- **Workspace Root Directory:** [e.g., ./ace-graduation-project]

---

## Phase 1: Environment Discovery & Project Architecture
Before generating files:
1. Inspect local machine — verify IBM ACE v12 installation (`mqsiprofile`, `ibmint`, `mqsilist`), Node.js/Angular CLI version, IBM MQ and ODBC data source availability.
2. Create clean monorepo layout:
   - `/ace-workspace/` — ACE Toolkit-compatible projects (`.project`, descriptors, `.msgflow`, `.subflow`, `.esql`, `swagger.json`, DFDL schemas)
   - `/database/` — SQL DDL scripts (`Orders`, `OrderItems`, `AuditLogs`, `ErrorLogs`) + seed data + ODBC setup instructions
   - `/mq/` — `.mqsc` script defining local queues (`ORDER.EVENTS.IN`, `ORDER.AUDIT.Q`, `ORDER.DLQ`)
   - `/scripts/` — Automated build, package (`ibmint package`), BAR override, and deploy (`ibmint deploy`) scripts
   - `/angular-frontend/` — Standalone Angular app with `proxy.conf.json`

---

## Phase 2: IBM ACE v12 Backend Requirements

Design **Enterprise Order & Payment Orchestration Hub** split across **3 ACE Artifacts** for enterprise modularity:

### 1. Shared Library: `Common_SharedLib`
- **Reusable Error Handler Subflow (`ErrorHandler.subflow`)**:
  - Catch exceptions from `TryCatch` failure/catch terminals.
  - Traverse `InputExceptionList` using ESQL `REFERENCE` + `WHILE LASTMOVE()` to extract deepest root-cause BIP code, severity, insert values, node label.
  - Log failure into `ErrorLogs` (Database or fallback file/log), format standardized JSON error payload (`errorCode`, `message`, `correlationId`, `timestamp`, `failedNode`) with proper HTTP status codes (`400`, `404`, `422`, `500`).
- **Reusable Audit Logger Subflow (`AuditLogger.subflow`)**:
  - Record transaction metadata (`CorrelationId`, `FlowName`, `Action`, `PayloadSummary`, `Status`, `Timestamp`) into `AuditLogs`.
- **Reusable ESQL Utilities (`com.hub.common.Utils.esql`)**:
  - `BROKER SCHEMA com.hub.common` with shared `FUNCTION`s and `PROCEDURE`s (`IN`, `OUT`, `INOUT` parameters) for correlation ID generation (`UUIDASCHAR`), ISO timestamp formatting, currency/tax calculation, input sanitization.
- **DFDL Schema (`BatchOrderCSV.xsd`)**:
  - Parse CSV or delimited batch order files into logical message tree.

### 2. Callable Backend Application: `FulfillmentEngine_App`
Demonstrates decoupled inter-flow communication using **Callable Flows**:
- **Synchronous Pricing & Fraud Scoring Flow (`PricingAndFraud_Callable.msgflow`)**:
  - `CallableInput` (Endpoint: `EvaluateOrder`) -> `Compute` (dynamic tier discounts, VAT, fraud risk score using ESQL `SHARED` cache + `ATOMIC` block) -> `CallableReply`.
- **Asynchronous Inventory Reservation Flow (`InventoryAsync_Callable.msgflow`)**:
  - `CallableInput` (Endpoint: `ReserveInventory`) -> simulate warehouse allocation & stock validation -> `CallableReply`.

### 3. Main REST API Application: `OrderHub_API` (OpenAPI 2.0 / `swagger.json`)
Expose these endpoints (CORS enabled in `server.conf.yaml` AND proxied in Angular):

1. **`POST /api/v1/orders` — Order Intake, Routing & Multi-Terminal Propagation**
   - **Nodes:** `Input` -> `TryCatch` -> `Compute` (Validation & Enrichment) -> `Filter` (high-value threshold) -> `RouteToLabel` + `Label` nodes (`EXPRESS_LABEL`, `STANDARD_LABEL`, `VIP_LABEL`) -> `Compute` (Multi-target `PROPAGATE`) -> `AuditLogger` subflow + `Output`.
   - **Propagation Requirements:** Demonstrate:
     - `PROPAGATE TO TERMINAL 'out1' DELETE NONE;` (fan-out to Audit/Notification without destroying `OutputRoot` tree)
     - `PROPAGATE TO LABEL labelName FINALIZE NONE DELETE NONE;`
     - `RETURN FALSE;` after manual propagation to prevent duplicate default propagation.

2. **`POST /api/v1/orders/{orderId}/orchestrate` — Sync & Async Callable Flows + Fan-Out/Fan-In**
   - **Nodes:** `CallableFlowInvoke` (calls `EvaluateOrder` synchronously) + `CallableFlowAsyncInvoke` & `CallableFlowAsyncResponse` (or `AggregateControl` / `AggregateRequest` / `AggregateReply` fan-out/fan-in) for parallel fulfillment checks, merge responses in `Compute` node using `Environment` / `InputRoot.ComIbmAggregateReplyBody`.

3. **`POST /api/v1/orders/batch` — Message Splitter Pattern (DFDL / Delimited Payload + Loop Propagation)**
   - Accept multi-line CSV batch payload (or JSON batch), apply `ResetContentDescriptor` / DFDL parsing (or ESQL parsing), loop through each record using `WHILE LASTMOVE()`, use `PROPAGATE` inside loop to emit each order individually to processing/audit, return aggregated batch summary JSON array (`IDENTITY (JSON.Array)`).

4. **`GET /api/v1/orders` & `GET /api/v1/orders/{orderId}` — Database Querying & Dynamic Tree Construction**
   - Read URI parameters and query string filters (`status`, `tier`, `minAmount`) from `InputLocalEnvironment.HTTP.Input.QueryString` and `REST.Input.Parameters`.
   - Use parameterized `PASSTHRU` SQL queries (`?` placeholders) to prevent SQL injection, build clean `JSON.Data` arrays even for single-row or zero-row results.

5. **`PUT /api/v1/orders/{orderId}/status` — Event-Driven MQ Integration**
   - Update order status in database, publish event message with custom `MQMD` (`CorrelId`, `Format`) and `MQRFH2` (`usr` folder properties) headers via `MQOutput`.
   - Include companion consumer flow (`OrderEventConsumer.msgflow` with `MQInput` -> `Compute` -> `AuditLogger`) that consumes message asynchronously, writes confirmation record to `AuditLogs` (so frontend can verify async execution).

6. **`POST /api/v1/transform/xml-to-json` — XMLNSC Namespace Handling & Format Transformation**
   - Accept XML order payload with XML namespaces (`xmlns`), parse using `XMLNSC` with `DECLARE ns NAMESPACE`, map attributes and repeating elements using `FOR ... AS ... DO`, output structured JSON payload (plus optional `Mapping` node or `Compute` comparison).

7. **`POST /api/v1/simulate/error` — Exception Handling & Transaction Rollback Showcase**
   - Accept error type (`VALIDATION_ERROR`, `BUSINESS_RULE_EXCEPTION`, `DB_FAILURE`, `UNHANDLED_FAULT`).
   - Use `THROW USER EXCEPTION CATALOG ... MESSAGE ... VALUES(...)` and `DECLARE EXIT HANDLER FOR SQLSTATE LIKE '%'` to demonstrate `TryCatch` routing into `ErrorHandler.subflow`.

8. **`GET /api/v1/audit` & `GET /api/v1/errors` — Observability Endpoints**
   - Return recent audit trails and exception logs so Angular frontend displays live proof of background propagations, callable executions, MQ events, error captures.

---

## Mandatory ESQL Techniques Checklist
Every technique below must be authentically implemented and clearly commented across `.esql` files:
- **Tree & Scope Mastery:** `InputRoot`, `OutputRoot`, `InputLocalEnvironment`, `OutputLocalEnvironment`, `Environment`, `InputExceptionList`, `CopyMessageHeaders()`, `CopyEntireMessage()`.
- **Variables & Concurrency:** `DECLARE`, `EXTERNAL` (User-Defined Properties overrideable in BAR), `SHARED` (with `BEGIN ATOMIC ... END;` for thread-safe in-memory sequence/cache), `CONSTANT`, `NAMESPACE`.
- **High-Performance Navigation:** `REFERENCE TO`, `MOVE ref FIRSTCHILD`, `MOVE ref NEXTSIBLING`, `LASTMOVE(ref)`, `EXISTS()`, `CARDINALITY()`, `FIELDNAME()`, `FIELDVALUE()`, `FIELDTYPE()`.
- **JSON & XML Construction:** `CREATE LASTCHILD OF OutputRoot DOMAIN('JSON')`, `CREATE FIELD ... IDENTITY (JSON.Array) ...`, `XMLNSC` attribute creation (`(XMLNSC.Attribute)`), `DETACH` / `ATTACH`.
- **Flow Control & Propagation:** `PROPAGATE TO TERMINAL`, `PROPAGATE TO LABEL`, `DELETE NONE`, `FINALIZE NONE`, `RETURN TRUE/FALSE`, `CASE/WHEN`, `WHILE`, `FOR ref AS ... DO`.
- **Database & Error Handling:** `PASSTHRU` with `?` parameters, `THE(SELECT ...)`, `INSERT`/`UPDATE`, `SQLCODE`, `SQLSTATE`, `SQLERRORTEXT`, `DECLARE EXIT HANDLER`, `THROW USER EXCEPTION`, deep `InputExceptionList` traversal.
- **Built-in Functions:** `CAST`, `COALESCE`, `NULLIF`, `SUBSTRING`, `TRIM`, `UPPER`, `POSITION`, `CURRENT_TIMESTAMP`, `INTERVAL`, `UUIDASCHAR`, `ROUND`.

---

## Phase 3: Build, Deploy & Backend Verification
1. All `.msgflow`, `.subflow`, `.esql`, `swagger.json`, and descriptor files must conform strictly to IBM ACE v12 XML/XMI schemas so `ibmint` compiles cleanly without Toolkit GUI manual fixes.
2. Write and run script that:
   - Sets up ACE work directory and `server.conf.yaml` (enabling CORS and REST Admin API).
   - Packages `Common_SharedLib`, `FulfillmentEngine_App`, and `OrderHub_API` into deployable artifacts using `ibmint package` / `ibmint deploy`.
   - Starts Integration Server, verifies all flows running with zero `BIP` startup errors.
3. Run automated `curl` (or PowerShell `Invoke-RestMethod`) smoke tests against every endpoint, fix any runtime or ESQL errors before moving to frontend.

---

## Phase 4: Angular Frontend Requirements (`angular-frontend`)
Build polished, responsive **Angular** (latest standalone components, Signals, `HttpClient`, Reactive Forms) **IBM ACE Integration Workbench** for demonstrating and testing entire backend during live graduation presentation:

1. **Architecture & Connectivity:**
   - Dedicated `AceApiService` calling all backend endpoints.
   - `proxy.conf.json` forwarding `/api` to `http://localhost:7800` (configurable base URL in UI header if ACE port changes).
   - Live **ACE Health & Status indicator** in top navigation bar.

2. **Interactive Endpoint Tester Workspace:**
   - Left nav menu grouped by ACE pattern:
     - *Order Intake (Routing + PROPAGATE)*
     - *Order Orchestrator (Sync & Async Callable Flows)*
     - *Batch Splitter (DFDL / CSV Loop PROPAGATE)*
     - *Orders Explorer (DB CRUD & Query Params)*
     - *Status & MQ Event Publisher (MQMD / MQRFH2)*
     - *XMLNSC to JSON Transformer*
     - *Exception & Rollback Simulator*
     - *Live Audit & Error Logs Monitor*
   - For each endpoint panel:
     - **Architecture Badge Strip:** Displays exact ACE nodes (`RouteToLabel`, `CallableFlowInvoke`, `TryCatch`, etc.) and ESQL techniques exercised when clicked.
     - **One-Click Payload Presets:** Buttons for *Happy Path*, *VIP/Express Route*, *Edge Case*, *Invalid Payload* that pre-fill form/editor.
     - **Form + Raw Payload Toggle:** Test via structured Angular Reactive Forms OR edit raw JSON/XML/CSV directly.
     - **Rich Response Inspector:** HTTP Status badge, execution time (ms), returned `X-Correlation-Id`, response headers, syntax-highlighted formatted JSON output.
     - **Auto-Refreshing Activity Drawer:** Queries `GET /api/v1/audit` and `GET /api/v1/errors` after any request so presenter can visually prove background `PROPAGATE`, Callable Flows, MQ consumers, `ErrorHandler.subflow` executed.

3. **Documentation & Demo Guide:**
   - Generate `README.md` with architecture diagrams (Mermaid), step-by-step local startup instructions, ESQL technique index (mapping each ESQL concept to exact file and line number), 5-minute graduation presentation walkthrough script.

---

## Execution Rules
- Do NOT leave placeholder `TODO`s in ESQL or Angular code.
- If local dependency (IBM MQ or ODBC database) not installed/configured, inform immediately during Phase 1 and offer (a) exact setup commands to configure now, or (b) clean fallback mode so every flow still deploys and runs end-to-end.
- Begin with **Phase 1: Environment Discovery** now.