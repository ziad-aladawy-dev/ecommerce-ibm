# Enterprise Order & Payment Orchestration Hub

IBM App Connect Enterprise 12.0.3.0, IBM MQ, SQL Server, and Angular 22.3.0. A live integration workbench for demonstrating routing, callable flows, database persistence, MQ events, XML transformation, error handling, and observability.

**New machine?** Follow [SETUP.md](SETUP.md) for the dedicated `OrderHubQM`, managed `OrderHubNode/HUBServer`, Toolkit import, deployment, and verification.

## Architecture

```mermaid
flowchart LR
    UI["Angular workbench<br/>localhost:4200"] -->|"/api proxy"| API["OrderHub_API<br/>REST /api/v1 · port 7800"]
    API --> LIB["Common_SharedLib<br/>ErrorHandler · AuditLogger · Utils"]
    API -->|CallableFlowInvoke| PRICE["FulfillmentEngine_App<br/>EvaluateOrder"]
    API -->|CallableFlowAsyncInvoke| INVENTORY["FulfillmentEngine_App<br/>ReserveInventory"]
    INVENTORY -->|CallableFlowAsyncResponse| ASYNC["Inventory reply flow"]
    API --> DB[("SQL Server<br/>AceAppDB")]
    LIB --> DB
    ASYNC --> DB
    API -->|MQOutput / MQMD / MQRFH2| EVENTS[("Playground<br/>ORDER.EVENTS.IN")]
    EVENTS -->|MQInput| CONSUMER["OrderEventConsumer"]
    CONSUMER --> DB
    CONSUMER --> AUDITQ[("ORDER.AUDIT.Q")]
    ASYNC --> AUDITQ
```

```mermaid
flowchart LR
    Input["POST /orders"] --> Try["TryCatch"] --> Parse["JSON reset"] --> Validate["Validate + enrich"]
    Validate --> Filter{"Express?"}
    Filter -->|true| Express["PROPAGATE TO LABEL EXPRESS"]
    Filter -->|false| Route["RouteToLabel: VIP / Standard"]
    Express --> Final["FINALIZE_LABEL → transactional INSERT"]
    Route --> Final
    Final -->|out1| Audit["AuditLogger"]
    Final -->|out2| Reply["HTTP 201"]
    Try -->|catch| Error["ErrorHandler → ErrorLogs → HTTP 4xx/5xx"]
```

**Implementation note:** The orchestration endpoint returns synchronous pricing immediately with `asyncReservation.status = PENDING`. The asynchronous inventory reply is recorded later in `/audit` and `ORDER.AUDIT.Q`; the HTTP response does not wait for that reply. The supplied DFDL XSD is compile-validated; runtime batch CSV uses an ESQL splitter for per-row rejection and propagation.

## Run locally

Prerequisites: Windows, ACE 12.0.3.0 at `C:\Program Files\IBM\ACE\12.0.3.0`, IBM MQ queue manager `Playground`, SQL Server `AceAppDB`, 64-bit ODBC Driver 17, Node.js 24+, and an ACE-accessible user DSN `ACEHUBDB`. The integration server runs as the interactive user who owns the DSN, not as a Windows service. Setup details: [database/odbc-setup.md](database/odbc-setup.md), [database/README.md](database/README.md), [mq/README.md](mq/README.md).

Open PowerShell in this repository:

```powershell
.\scripts\build-deploy.ps1
.\scripts\start-server.ps1
```

Keep that server window open. The deployment script creates the work directory when absent, installs [scripts/server.override.yaml](scripts/server.override.yaml) if no override exists, packages each project into `build/`, and deploys in dependency order. Existing server configuration is not overwritten. If source changes while ACE runs, run `build-deploy.ps1` again and restart the server to reload it. Avoid running two integration servers against the same work directory.

In another terminal:

```powershell
.\scripts\smoke-test.ps1
cd angular-frontend
npm ci
npm start
```

Open `http://localhost:4200/`. Angular proxies `/api` to ACE `localhost:7800`. The header's **API BASE** field can instead target an absolute ACE base URL. Admin API: `http://localhost:7600/`; health: `http://localhost:7800/api/v1/health`. For a production frontend build, run `npm run build`; for component tests, `npm test -- --watch=false`.

The smoke test writes uniquely named demo orders and errors. It checks all REST operations, SQL reads, MQ publishing, synchronous pricing, CSV splitting, XML conversion, and both monitoring endpoints. Background audit records may arrive just after the HTTP response; the workbench refreshes them every 10 seconds.

## ACE Toolkit and managed Integration Node

The three `ace-workspace/` directories are **ACE Toolkit projects**, not loose ESQL scripts. Each has an Eclipse `.project` with its ACE nature; `OrderHub_API` is a REST API project with `restapi.descriptor`, generated `gen/OrderHub_API.msgflow`, and operation `.subflow` diagrams. The background MQ and async diagrams are `.msgflow` files. Compute and Filter nodes in these diagrams use `esql://routine/#...Main` bindings to the separate `.esql` source files. In Toolkit, open a diagram and select a Compute node to see its linked ESQL module. ESQL is stored separately by ACE; copying it into diagram XML would break the native editor.

1. Run `.\scripts\open-toolkit.ps1`. It opens Toolkit with a separate workspace in `ace-toolkit-workspace/`. Existing Toolkit windows are unaffected.
2. In **Application Development**, choose **File → Import → General → Existing Projects into Workspace**. Select the repository's `ace-workspace/` as root. Select `Common_SharedLib`, `FulfillmentEngine_App`, and `OrderHub_API`; **uncheck “Copy projects into workspace.”** Do not import the repository root as an ACE project.
3. Expand `OrderHub_API` → `gen` → `OrderHub_API.msgflow` to see the REST routing diagram. Open `createOrder.subflow` to see TryCatch, validation, Filter, RouteToLabel, labels, persistence, audit, and error wiring. Open `OrderEventConsumer.msgflow` and `FulfillmentEngine_App/PricingAndFraud_Callable.msgflow` for the background flows.
4. To see the required **Integration Node → Integration Server → deployed flows** tree, create the dedicated `OrderHubNode/HUBServer` below. In Toolkit's **Integration Explorer**, connect to `localhost:7610` if it is not discovered automatically, then expand the node and server. This is separate from the independent server on `7600/7800`.

**Managed setup needs administrator rights.** Keep the independent server running. In an **elevated PowerShell** opened at this repository, create the dedicated MQ queue manager before the ACE node:

```powershell
.\scripts\setup-orderhub-mq.ps1
.\scripts\setup-managed-node.ps1
```

`OrderHubQM` owns `ORDER.EVENTS.IN`, `ORDER.AUDIT.Q`, `ORDER.DLQ` and `ORDER.EVENTS.ALIAS`; its dead-letter queue is `ORDER.DLQ`. In **IBM MQ Explorer**, expand **Queue Managers → OrderHubQM → Queues** to see them. MQOutput nodes publish status events, MQInput consumes them, and async replies are archived to its audit queue. No public MQ channel or listener is created: the local ACE node uses a bindings connection. The independent server stays on `Playground`, and neither its queue manager nor its queues are deleted or replaced.

The managed-node script creates a **system-scope** `ACEHUBDB` DSN (the `LocalSystem` service cannot read your user-scope DSN), creates `OrderHubNode`, then `HUBServer` with node admin **7610**, server admin **7611**, REST HTTP **7801**, and default MQ queue manager **OrderHubQM**. MQ nodes select their integration server's default queue manager, so the same project sources work on both servers. `NT AUTHORITY\SYSTEM` must have SQL Server reader/writer permissions in `AceAppDB`; see `database/03_ace_security.sql`. It will not modify an existing `OrderHubNode` unless you explicitly pass `-ReuseExistingNode`. If setup stops partway through, inspect the node before retrying with that flag.

After setup, in a normal PowerShell:

```powershell
.\scripts\deploy-managed.ps1
cmd /c 'call "C:\Program Files\IBM\ACE\12.0.3.0\server\bin\mqsiprofile.cmd" && mqsilist OrderHubNode -r'
Invoke-RestMethod http://localhost:7801/api/v1/health
```

Run the API checks against the managed port with `.\scripts\smoke-test.ps1 -BaseUrl http://localhost:7801/api/v1 -ManagedNode`; in Angular's **API BASE** control use `http://localhost:7801/api/v1`. The managed deployment is not claimed complete until its node and server are created and its health and flow tree are verified.

## REST operations

| Method | Path | Demonstration |
|---|---|---|
| GET | `/api/v1/health` | Server and database health |
| GET / POST | `/api/v1/orders` | Parameterized filters / validation, routing, DB insert, audit |
| GET | `/api/v1/orders/{orderId}` | Order and repeated item tree |
| PUT | `/api/v1/orders/{orderId}/status` | DB update + MQMD/MQRFH2 publication and consumer |
| POST | `/api/v1/orders/{orderId}/orchestrate` | Synchronous pricing + asynchronous inventory |
| POST | `/api/v1/orders/batch` | CSV loop propagation, per-row result aggregation |
| POST | `/api/v1/transform/xml-to-json` | Namespaced XMLNSC to JSON |
| POST | `/api/v1/simulate/error` | Validation, business, SQL, and unhandled faults |
| GET | `/api/v1/audit`, `/api/v1/errors` | Persisted activity and failure logs |

OpenAPI document: [ace-workspace/OrderHub_API/OrderHub-swagger.json](ace-workspace/OrderHub_API/OrderHub-swagger.json). The active REST descriptor references `Common_SharedLib`; **do not** add an `application.descriptor` next to `restapi.descriptor`, as ACE rejects multiple root descriptors.

## ESQL technique index

Paths below are relative to `ace-workspace/`; line numbers point to verified implementation sites.

| Technique | Implementation |
|---|---|
| `InputRoot`, `OutputRoot`, `Environment`, `OutputLocalEnvironment` | `OrderHub_API/createOrder_Validate_Compute.esql:7–112` |
| `InputLocalEnvironment`, REST/query params | `OrderHub_API/getOrders_Compute.esql:9–28` |
| `InputExceptionList`, `REFERENCE`, `MOVE FIRSTCHILD/NEXTSIBLING`, `LASTMOVE`, `FIELDVALUE` | `Common_SharedLib/com/hub/common/ErrorHandler_Compute.esql:18–109` |
| `CopyMessageHeaders()`, `CopyEntireMessage()` | `FulfillmentEngine_App/PricingAndFraud_Compute.esql:65–75` |
| `EXTERNAL`, overrideable tax rate | `FulfillmentEngine_App/PricingAndFraud_Compute.esql:4` |
| `SHARED`, `CONSTANT`, `BEGIN ATOMIC` | `Common_SharedLib/com/hub/common/Utils.esql:6–9,31–36` |
| `IN`, `OUT`, `INOUT` parameters | `Common_SharedLib/com/hub/common/Utils.esql:73–80`; `OrderHub_API/createBatchOrders_Compute.esql:5–15` |
| `NAMESPACE`, `(XMLNSC.Attribute)` creation | `OrderHub_API/transformXmlToJson_Compute.esql:5,27–34` |
| `FIELDNAME`, `FIELDTYPE`, `DETACH`, `ATTACH` | `OrderHub_API/transformXmlToJson_Compute.esql:46–73` |
| `CARDINALITY`, list `EXISTS()` | `OrderHub_API/createOrder_Validate_Compute.esql:25`; `OrderHub_API/getOrderById_Compute.esql:36` |
| `CREATE LASTCHILD ... DOMAIN('JSON')`, `IDENTITY(JSON.Array)` | `OrderHub_API/getOrderById_Compute.esql:50,70`; `OrderHub_API/createBatchOrders_Compute.esql:229` |
| `PROPAGATE TO LABEL`, `FINALIZE NONE`, `DELETE NONE` | `OrderHub_API/createOrder_ExpressRoute_Compute.esql:19`; `OrderHub_API/createOrder_Route_Compute.esql:20` |
| `PROPAGATE TO TERMINAL`, `RETURN FALSE` | `OrderHub_API/createOrder_Finalize_Compute.esql:78–80`; `OrderHub_API/createBatchOrders_Compute.esql:210,248` |
| `CASE/WHEN`, `FOR ... AS ... DO`, `WHILE` | `OrderHub_API/createOrder_Validate_Compute.esql:38–73`; `OrderHub_API/createBatchOrders_Compute.esql:61–213` |
| Parameterized `PASSTHRU`, `INSERT`, `UPDATE` | `OrderHub_API/getOrders_Compute.esql:47–60`; `OrderHub_API/createOrder_Finalize_Compute.esql:28–53`; `OrderHub_API/updateOrderStatus_Compute.esql:53–55` |
| `THE(SELECT ...)`, `INTERVAL` | `OrderHub_API/getHealth_Compute.esql:11,21` |
| `SQLCODE`, `SQLSTATE`, `SQLERRORTEXT`, `EXIT HANDLER`, `THROW USER EXCEPTION` | `OrderHub_API/simulateError_Compute.esql:17–48`; `Common_SharedLib/com/hub/common/ErrorHandler_Compute.esql:138–155` |
| `CAST`, `COALESCE`, `NULLIF`, `SUBSTRING`, `TRIM`, `UPPER`, `POSITION`, `CURRENT_TIMESTAMP`, `UUIDASCHAR`, `ROUND` | `Common_SharedLib/com/hub/common/Utils.esql:11–46`; `OrderHub_API/createBatchOrders_Compute.esql:5–129` |

## Five-minute presentation walkthrough

1. **0:00–0:40 — Architecture:** Show the diagram, explain the shared library, REST API, callable application, SQL Server, and real IBM MQ.
2. **0:40–1:25 — Routing:** In Order intake, create Standard, VIP, and Express orders. Point at `Filter`, `RouteToLabel`, `PROPAGATE TO LABEL`, and the audit side branch.
3. **1:25–2:10 — Callable flows:** Orchestrate the new order. Show synchronous `pricing` in HTTP and the later `INVENTORY_ASYNC_REPLY` activity with matching correlation ID.
4. **2:10–2:55 — MQ event:** Change order status; highlight the `MQMD` / `MQRFH2` event and `OrderEventConsumer` confirmation in the activity drawer.
5. **2:55–3:35 — Batch + XML:** Submit CSV with a bad row; show per-row acceptance/rejection. Convert namespaced XML and inspect typed JSON arrays.
6. **3:35–4:20 — Error handling:** Trigger validation, business, and database exceptions; compare HTTP 400/422/500 and persisted ErrorLogs.
7. **4:20–5:00 — Verification:** Open Orders explorer and monitoring, then run `scripts/smoke-test.ps1` to demonstrate reproducibility.
