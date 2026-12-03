# Setup: Order & Payment Orchestration Hub

This guide covers a fresh Windows machine with IBM ACE v12.0.3.0, IBM MQ, SQL Server, and Node.js. The **managed** environment has its own queue manager, Integration Node, Integration Server, and Toolkit-visible flows. A separate **independent** server may continue running on different ports.

## 1. Prerequisites

- IBM ACE v12.0.3.0 at `C:\Program Files\IBM\ACE\12.0.3.0`, including Toolkit and `server\bin\mqsiprofile.cmd`.
- IBM MQ server and IBM MQ Explorer, with MQ administration permissions for the elevated setup account.
- SQL Server on `localhost,1433`, SQL command-line tool `sqlcmd`, and 64-bit ODBC Driver 17 for SQL Server.
- Node.js 24+ and npm for Angular.
- An **elevated PowerShell** for creating the MQ queue manager, ACE Integration Node, and system ODBC DSN. Normal PowerShell suffices for later build/deploy and frontend commands if the account has ACE/MQ administration rights.

Start at the repository root in PowerShell. Use absolute paths or pass `-AceHome` if your ACE install differs.

## 2. Database and service account

Create `AceAppDB` in SQL Server if it does not exist. Apply the rerun-safe schema and seed, using a SQL admin login:

```powershell
sqlcmd -b -S localhost,1433 -E -d AceAppDB -i database\01_schema.sql
sqlcmd -b -S localhost,1433 -E -d AceAppDB -i database\02_seed.sql
sqlcmd -b -S localhost,1433 -E -d AceAppDB -i database\03_ace_security.sql
```

`03_ace_security.sql` gives `NT AUTHORITY\SYSTEM`, the managed ACE service identity, reader/writer access. If the SQL Server service is remote or ACE runs under a custom account, use an appropriate login and DSN instead. No passwords belong in this repository.

## 3. Dedicated IBM MQ queue manager

Open **PowerShell as Administrator** and run:

```powershell
.\scripts\setup-orderhub-mq.ps1
& 'C:\Program Files\IBM\MQ\bin64\dspmq.exe'
```

Expected: `QMNAME(OrderHubQM) STATUS(Running)`. The script creates `OrderHubQM` (without making it the machine default), queues `ORDER.EVENTS.IN`, `ORDER.AUDIT.Q`, and `ORDER.DLQ`, plus `ORDER.EVENTS.ALIAS`. `ORDER.DLQ` is configured as the queue manager's dead-letter queue. It never uses `REPLACE` on existing queues. If a previous run partly succeeded, inspect the objects before `.\scripts\setup-orderhub-mq.ps1 -ReuseExistingQueueManager`.

In **IBM MQ Explorer**, expand **Queue Managers → OrderHubQM → Queues**. Check the three local queues, alias, and queue depths. Local ACE uses a bindings connection; no network listener, SVRCONN channel, or insecure channel authentication change is needed. The existing `Playground` manager and its messages remain untouched.

## 4. Managed ACE Node, server, and system ODBC DSN

In the **same elevated PowerShell**, run:

```powershell
.\scripts\setup-managed-node.ps1
Get-OdbcDsn -Name ACEHUBDB -DsnType System -Platform '64-bit'
```

Expected: `OrderHubNode/HUBServer` and a **system-scope** `ACEHUBDB` DSN for `AceAppDB`. The service runs as `LocalSystem`; it cannot see an interactive user's user-scope DSN. Node default queue manager: `OrderHubQM`. Managed endpoints: node admin `http://localhost:7610/`, server admin `http://localhost:7611/`, REST `http://localhost:7801/api/v1`. The independent server, if present, retains admin `7600`, REST `7800`, and manager `Playground`. If a partially completed node exists, inspect it and rerun with `-ReuseExistingNode` only when safe.

If the node starts but an MQ flow cannot start, check `OrderHubQM` service-account permissions and MQ error logs. If database health is DOWN, verify `NT AUTHORITY\SYSTEM` SQL permissions and the **system** DSN, not just the interactive user DSN.

## 5. Import actual ACE projects in Toolkit

```powershell
.\scripts\open-toolkit.ps1
```

In **Application Development**, choose **File → Import → General → Existing Projects into Workspace**. Select the repository's `ace-workspace` directory and import `Common_SharedLib`, `FulfillmentEngine_App`, and `OrderHub_API`. **Uncheck “Copy projects into workspace.”** These are real ACE projects with `.project` natures, visual `.msgflow` / `.subflow` diagrams, and Compute/Filter nodes linked to separate ESQL modules. Open `OrderHub_API/gen/OrderHub_API.msgflow`, `OrderHub_API/createOrder.subflow`, and `OrderHub_API/OrderEventConsumer.msgflow`; select a Compute node to inspect its ESQL binding.

## 6. Deploy and verify managed server

In PowerShell (with ACE administration permissions), run:

```powershell
.\scripts\deploy-managed.ps1
cmd /c 'call "C:\Program Files\IBM\ACE\12.0.3.0\server\bin\mqsiprofile.cmd" && mqsilist OrderHubNode -r'
.\scripts\verify-server.ps1 -ManagedNode -BaseUrl http://localhost:7801/api/v1
.\scripts\smoke-test.ps1 -ManagedNode -BaseUrl http://localhost:7801/api/v1
```

In Toolkit **Integration Explorer**, connect to `localhost:7610` if necessary, then expand **OrderHubNode → HUBServer → Common_SharedLib / FulfillmentEngine_App / OrderHub_API** and inspect their message flows. Use `GET http://localhost:7801/api/v1/health`. Create and update an order, then inspect `OrderHubQM/ORDER.AUDIT.Q` and the audit endpoint to confirm event consumption and asynchronous inventory. The smoke test writes demo rows to SQL Server; repeated runs use unique IDs.

Managed node and queue manager creation **require your elevated session**. Until you run these commands successfully, the dedicated manager and managed hierarchy are not installed; BAR compilation alone does not establish them.

## 7. Angular workbench

```powershell
cd angular-frontend
npm ci
npm start
```

Open `http://localhost:4200/`; set **API BASE** to `http://localhost:7801/api/v1` for the managed server. The default `/api/v1` uses the dev proxy pointing to independent port `7800`. Build/test with `npm run build` and `npm test -- --watch=false`. See `README.md` for architecture and the demo walkthrough.
